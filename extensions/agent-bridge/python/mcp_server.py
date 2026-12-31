# -*- coding: utf-8 -*-
"""Zero-dependency MCP stdio JSON-RPC 2.0 server for YomiGeminekoAgentBridge.

Exposes three MCP tools over stdio while hosting a localhost RFC 6455 WebSocket
bridge server on ws://127.0.0.1:18765:
  - get_status
  - wait_for_turn
  - submit_action

All diagnostics are logged to stderr; stdout carries only JSON-RPC messages.
"""

from __future__ import annotations

import argparse
import asyncio
import json
import logging
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any
from uuid import uuid4

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from yomih_agent_sdk.protocol import (  # noqa: E402
    Obj,
    build_decision_payload,
    build_hello_ack,
    decode_envelope,
    encode_envelope,
)
from yomih_agent_sdk.ws_server import (  # noqa: E402
    WebSocketClosedError,
    WebSocketConnection,
    WebSocketServer,
)

LOG = logging.getLogger("yomih_mcp")
MCP_PROTOCOL_VERSION = "2024-11-05"
SERVER_INFO = {"name": "yomih-agent-bridge", "version": "1.0.0"}

TOOLS: list[Obj] = [
    {
        "name": "get_status",
        "description": "Return bridge connection status, controlled side, and active pending turn summary.",
        "inputSchema": {
            "type": "object",
            "properties": {},
            "additionalProperties": False,
        },
    },
    {
        "name": "wait_for_turn",
        "description": "Wait for the next actionable turn request from the game.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "timeout_seconds": {
                    "type": "number",
                    "minimum": 0.1,
                    "maximum": 120.0,
                    "default": 15.0,
                    "description": "Maximum seconds to wait for a turn.",
                }
            },
            "additionalProperties": False,
        },
    },
    {
        "name": "submit_action",
        "description": "Validate and submit an action decision for the pending request_id.",
        "inputSchema": {
            "type": "object",
            "properties": {
                "request_id": {"type": "string"},
                "action": {"type": "string"},
                "data": {"type": ["object", "null"]},
                "di": {
                    "type": ["object", "null"],
                    "properties": {
                        "x": {"type": "integer", "minimum": -100, "maximum": 100},
                        "y": {"type": "integer", "minimum": -100, "maximum": 100},
                    },
                    "required": ["x", "y"],
                    "additionalProperties": False,
                },
                "feint": {"type": "boolean", "default": False},
                "reverse": {"type": "boolean", "default": False},
                "notes": {"type": "string"},
            },
            "required": ["request_id", "action"],
            "additionalProperties": False,
        },
    },
]


@dataclass(frozen=True)
class PendingTurn:
    request_id: str
    payload: Obj
    expires_at: float

    @property
    def remaining_ms(self) -> int:
        return max(0, int((self.expires_at - asyncio.get_running_loop().time()) * 1000))


def _side_allows(side: str, player_id: str) -> bool:
    if side == "both":
        return player_id in ("p1", "p2")
    return player_id == side


class BridgeState:
    """In-memory single-loop state shared between WebSocket and MCP handlers."""

    def __init__(self, side: str = "p2", decision_timeout_ms: int = 300_000) -> None:
        self.side = side
        self.decision_timeout_ms = int(decision_timeout_ms)
        self.conn: WebSocketConnection | None = None
        self._pending: dict[str, PendingTurn] = {}
        self._last_keys: dict[str, tuple[str, int]] = {}
        self._ended_match: str | None = None
        self._ignored_sides: set[str] = set()
        self._event = asyncio.Event()

    def _notify(self) -> None:
        self._event.set()
        self._event.clear()

    def _expire_stale(self) -> None:
        stale = [rid for rid, p in self._pending.items() if p.remaining_ms <= 0]
        for rid in stale:
            LOG.info("Turn expired: %s", rid)
            self._pending.pop(rid, None)

    def _reset_connection(self, conn: WebSocketConnection | None) -> None:
        self.conn = conn
        self._pending.clear()
        self._last_keys.clear()
        self._ended_match = None
        self._ignored_sides.clear()
        self._notify()

    async def handle_ws(self, conn: WebSocketConnection) -> None:
        self._reset_connection(conn)
        LOG.info("Game bridge connected from %s", conn.peername)
        try:
            hello_raw = await conn.recv_text()
            msg_type, _hello = decode_envelope(hello_raw)
            if msg_type != "hello":
                await conn.close(1002, "expected hello")
                return
            mapping = (
                {"p1": "mcp_agent", "p2": "mcp_agent"}
                if self.side == "both"
                else ({"p1": "mcp_agent", "p2": "human"} if self.side == "p1" else {"p1": "human", "p2": "mcp_agent"})
            )
            ack = build_hello_ack(
                daemon_version="yomih-agent-bridge-mcp/1.0.0",
                policy_mapping=mapping,
                decision_timeout_ms=self.decision_timeout_ms,
            )
            await conn.send_text(encode_envelope("hello_ack", ack))

            while not conn.closed:
                raw = await conn.recv_text()
                kind, payload = decode_envelope(raw)
                if kind == "decision_request":
                    self._receive_turn(payload)
                elif kind == "match_ended":
                    match_id = str(payload.get("match_id", ""))
                    if match_id:
                        self._ended_match = match_id
                        self._pending = {
                            rid: p for rid, p in self._pending.items() if p.payload.get("match_id") != match_id
                        }
                        self._notify()
        except WebSocketClosedError:
            LOG.info("Game bridge disconnected")
        except Exception as exc:
            LOG.warning("WebSocket session error: %s", exc)
        finally:
            if self.conn is conn:
                self._reset_connection(None)

    def _receive_turn(self, payload: Obj) -> None:
        player_id = str(payload.get("player_id", "")).lower()
        if not _side_allows(self.side, player_id):
            self._ignored_sides.add(player_id)
            return
        match_id = str(payload.get("match_id", ""))
        turn_id = payload.get("turn_id")
        if not match_id or type(turn_id) is not int:
            return
        if match_id == self._ended_match:
            return

        key = (match_id, turn_id)
        prev_key = self._last_keys.get(player_id)
        if prev_key is not None and prev_key[0] == match_id and turn_id <= prev_key[1]:
            return

        # Replace any older pending turn for the same player.
        self._pending = {
            rid: p for rid, p in self._pending.items() if p.payload.get("player_id") != player_id
        }
        expires_at = asyncio.get_running_loop().time() + self.decision_timeout_ms / 1000.0
        req_id = uuid4().hex
        self._last_keys[player_id] = key
        self._ended_match = None
        self._pending[req_id] = PendingTurn(req_id, payload, expires_at)
        self._notify()
        LOG.info("Queued %s request=%s match=%s turn=%d", player_id, req_id[:8], match_id, turn_id)

    def get_status(self) -> Obj:
        self._expire_stale()
        pending_list = [
            {
                "request_id": p.request_id,
                "match_id": p.payload["match_id"],
                "turn_id": p.payload["turn_id"],
                "player_id": p.payload["player_id"],
                "legal_action_count": len(p.payload.get("legal_actions", [])),
                "remaining_ms": p.remaining_ms,
            }
            for p in self._pending.values()
        ]
        return {
            "connected": self.conn is not None and not self.conn.closed,
            "controlled_side": self.side,
            "pending_turns": pending_list,
            "ended_match_id": self._ended_match,
            "ignored_sides": sorted(self._ignored_sides),
        }

    async def wait_for_turn(self, timeout_seconds: float = 15.0) -> Obj:
        deadline = asyncio.get_running_loop().time() + max(0.1, min(120.0, float(timeout_seconds)))
        while True:
            self._expire_stale()
            if self._pending:
                turn = next(iter(self._pending.values()))
                return {
                    "status": "ready",
                    "request_id": turn.request_id,
                    "match_id": turn.payload["match_id"],
                    "turn_id": turn.payload["turn_id"],
                    "player_id": turn.payload["player_id"],
                    "observation": turn.payload.get("observation", {}),
                    "legal_actions": turn.payload.get("legal_actions", []),
                    "remaining_ms": turn.remaining_ms,
                }
            if self._ended_match is not None and self.conn is not None:
                return {"status": "match_ended", "match_id": self._ended_match}
            remaining = deadline - asyncio.get_running_loop().time()
            if remaining <= 0:
                if self.conn is None or self.conn.closed:
                    return {"status": "disconnected", "controlled_side": self.side}
                return {"status": "waiting", "controlled_side": self.side}
            try:
                await asyncio.wait_for(self._event.wait(), timeout=remaining)
            except asyncio.TimeoutError:
                pass

    async def submit_action(
        self,
        request_id: str,
        action: str,
        data: Obj | None = None,
        di: Obj | None = None,
        feint: bool = False,
        reverse: bool = False,
        notes: str = "",
    ) -> tuple[bool, Obj]:
        self._expire_stale()
        pending = self._pending.get(request_id)
        if pending is None:
            return False, {
                "status": "error",
                "error": "Unknown or expired request_id. Call wait_for_turn to get the latest turn.",
            }
        if self.conn is None or self.conn.closed:
            return False, {"status": "error", "error": "Game bridge is not connected."}

        try:
            decision_payload = build_decision_payload(
                pending.payload,
                action=action,
                data=data,
                di=di,
                feint=bool(feint),
                reverse=bool(reverse),
                policy_id="mcp_agent",
                notes=notes or "",
            )
        except ValueError as exc:
            return False, {"status": "validation_error", "error": str(exc)}

        try:
            await self.conn.send_text(encode_envelope("decision", decision_payload))
        except WebSocketClosedError:
            return False, {"status": "error", "error": "Game bridge disconnected while sending."}

        self._pending.pop(request_id, None)
        return True, {
            "status": "sent",
            "match_id": decision_payload["match_id"],
            "turn_id": decision_payload["turn_id"],
            "player_id": decision_payload["player_id"],
            "action": decision_payload["action"],
        }


async def handle_mcp_request(state: BridgeState, msg: Obj) -> Obj | None:
    method = msg.get("method")
    msg_id = msg.get("id")
    params = msg.get("params") or {}

    if method == "notifications/initialized":
        return None
    if method == "initialize":
        return {
            "jsonrpc": "2.0",
            "id": msg_id,
            "result": {
                "protocolVersion": MCP_PROTOCOL_VERSION,
                "capabilities": {"tools": {}},
                "serverInfo": SERVER_INFO,
            },
        }
    if method == "ping":
        return {"jsonrpc": "2.0", "id": msg_id, "result": {}}
    if method == "tools/list":
        return {"jsonrpc": "2.0", "id": msg_id, "result": {"tools": TOOLS}}
    if method == "tools/call":
        name = params.get("name")
        args = params.get("arguments") or {}
        if name == "get_status":
            result = state.get_status()
            is_error = False
        elif name == "wait_for_turn":
            result = await state.wait_for_turn(float(args.get("timeout_seconds", 15.0)))
            is_error = False
        elif name == "submit_action":
            ok, result = await state.submit_action(
                request_id=str(args.get("request_id", "")),
                action=str(args.get("action", "")),
                data=args.get("data"),
                di=args.get("di"),
                feint=bool(args.get("feint", False)),
                reverse=bool(args.get("reverse", False)),
                notes=str(args.get("notes", "") or ""),
            )
            is_error = not ok
        else:
            return {
                "jsonrpc": "2.0",
                "id": msg_id,
                "error": {"code": -32601, "message": f"Unknown tool: {name}"},
            }
        return {
            "jsonrpc": "2.0",
            "id": msg_id,
            "result": {
                "content": [{"type": "text", "text": json.dumps(result, ensure_ascii=False)}],
                "isError": is_error,
            },
        }
    if msg_id is None:
        return None
    return {
        "jsonrpc": "2.0",
        "id": msg_id,
        "error": {"code": -32601, "message": f"Method not found: {method}"},
    }


def _write_json_line(obj: Obj) -> None:
    sys.stdout.write(json.dumps(obj, ensure_ascii=False, separators=(",", ":")) + "\n")
    sys.stdout.flush()


async def run_mcp_stdio(host: str, port: int, side: str, timeout_ms: int) -> None:
    state = BridgeState(side=side, decision_timeout_ms=timeout_ms)
    ws_server = WebSocketServer(state.handle_ws, host=host, port=port)
    await ws_server.start()
    LOG.info("MCP WebSocket bridge listening on ws://%s:%d (side=%s)", host, ws_server.bound_port, side)

    loop = asyncio.get_running_loop()
    try:
        while True:
            line = await loop.run_in_executor(None, sys.stdin.readline)
            if not line:
                break
            line = line.strip()
            if not line:
                continue
            try:
                msg = json.loads(line)
            except json.JSONDecodeError as exc:
                _write_json_line({
                    "jsonrpc": "2.0",
                    "id": None,
                    "error": {"code": -32700, "message": f"Parse error: {exc}"},
                })
                continue
            resp = await handle_mcp_request(state, msg)
            if resp is not None:
                _write_json_line(resp)
    finally:
        await ws_server.close()


def main() -> int:
    parser = argparse.ArgumentParser(description="YomiGeminekoAgentBridge MCP stdio server")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=18765)
    parser.add_argument("--side", choices=("p1", "p2", "both"), default="p2")
    parser.add_argument("--timeout-ms", type=int, default=300_000)
    args = parser.parse_args()

    logging.basicConfig(
        level=logging.INFO,
        stream=sys.stderr,
        format="[%(name)s] %(levelname)s: %(message)s",
    )
    try:
        asyncio.run(run_mcp_stdio(args.host, args.port, args.side, args.timeout_ms))
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
