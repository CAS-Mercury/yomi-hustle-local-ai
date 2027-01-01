# -*- coding: utf-8 -*-
"""Zero-dependency MCP stdio JSON-RPC 2.0 server for YomiGeminekoAgentBridge.

Exposes four MCP tools over stdio while hosting a localhost RFC 6455 WebSocket
bridge server on ws://127.0.0.1:18765:
  - get_status
  - wait_for_turn
  - submit_action
  - submit_and_wait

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
    {
        "name": "submit_and_wait",
        "description": "Validate and submit an action decision for the pending request_id, then immediately wait for the next actionable turn (saves one tool call per turn).",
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
                "timeout_seconds": {
                    "type": "number",
                    "minimum": 0.1,
                    "maximum": 120.0,
                    "default": 60.0,
                    "description": "Maximum seconds to wait for the next turn after submitting.",
                },
            },
            "required": ["request_id", "action"],
            "additionalProperties": False,
        },
    },
]


def _round_num(val: Any) -> Any:
    if isinstance(val, bool):
        return val
    if isinstance(val, float):
        return int(val) if val.is_integer() else round(val, 2)
    return val


def _compact_schema_node(node: Any) -> Any:
    if not isinstance(node, dict):
        return node
    props = node.get("properties")
    if isinstance(props, dict):
        required = node.get("required")
        req_set = set(required) if isinstance(required, list) else None
        out: Obj = {}
        for k, v in props.items():
            compacted = _compact_schema_node(v)
            if req_set is not None and k not in req_set and isinstance(compacted, str):
                compacted = f"{compacted}?"
            out[k] = compacted
        return out
    enum_vals = node.get("enum")
    if isinstance(enum_vals, list):
        return {"enum": enum_vals}
    ntype = node.get("type")
    if ntype == "integer":
        if "minimum" in node and "maximum" in node:
            return f"int[{node['minimum']}..{node['maximum']}]"
        return "int"
    if ntype == "number":
        if "minimum" in node and "maximum" in node:
            return f"num[{_round_num(node['minimum'])}..{_round_num(node['maximum'])}]"
        return "num"
    if ntype == "boolean":
        return "bool"
    if ntype in ("string", "direction"):
        return "str"
    return node


def _compact_legal_actions(legal_actions: list[Obj]) -> list[Any]:
    out: list[Any] = []
    for entry in legal_actions:
        if not isinstance(entry, dict):
            out.append(entry)
            continue
        action = entry.get("action")
        label = entry.get("label")
        payload_spec = entry.get("payload_spec") or {}
        supports = entry.get("supports") or {}
        is_standard = (
            not payload_spec
            and (not label or label == action)
            and not supports.get("feint")
            and not supports.get("reverse")
            and supports.get("di", True) is True
        )
        if is_standard:
            out.append(action)
            continue
        item: Obj = {"action": action}
        if label and label != action:
            item["label"] = label
        if payload_spec:
            item["data"] = _compact_schema_node(payload_spec)
        if supports.get("feint"):
            item["feint"] = True
        if supports.get("reverse"):
            item["reverse"] = True
        if supports.get("di", True) is False:
            item["di"] = False
        out.append(item)
    return out


def _compact_fighter(f: Obj) -> Obj:
    out: Obj = {}
    for key in ("id", "character"):
        if key in f:
            out[key] = f[key]
    for key in ("hp", "max_hp", "meter"):
        if key in f:
            out[key] = _round_num(f[key])
    if "burst" in f:
        out["burst"] = f["burst"]
    pos = f.get("position")
    if isinstance(pos, dict) and "x" in pos and "y" in pos:
        out["pos"] = [_round_num(pos["x"]), _round_num(pos["y"])]
    vel = f.get("velocity")
    if isinstance(vel, dict) and "x" in vel and "y" in vel:
        vx, vy = _round_num(vel["x"]), _round_num(vel["y"])
        if vx != 0 or vy != 0:
            out["vel"] = [vx, vy]
    if "facing" in f:
        out["facing"] = f["facing"]
    if "current_state" in f:
        out["state"] = f["current_state"]
    if "grounded" in f:
        out["grounded"] = f["grounded"]
    if "air_actions_remaining" in f:
        out["air_actions"] = f["air_actions_remaining"]
    char_data = f.get("character_data")
    if isinstance(char_data, dict) and char_data:
        out["character_data"] = {k: _round_num(v) for k, v in char_data.items()}

    optional_map = (
        ("combo_count", "combo"),
        ("blockstun", "blockstun"),
        ("hitlag", "hitlag"),
        ("state_interruptable", "interruptable"),
        ("can_feint", "can_feint"),
        ("feints_remaining", "feints"),
        ("initiative", "initiative"),
        ("sadness", "sadness"),
        ("wakeup_throw_immune", "wakeup_throw_immune"),
    )
    for src_key, dst_key in optional_map:
        val = f.get(src_key)
        if val:
            out[dst_key] = val

    proration = f.get("combo_proration")
    if isinstance(proration, (int, float)) and not isinstance(proration, bool) and proration < 0.999:
        out["combo_proration"] = round(float(proration), 2)
    return out


def _compact_observation(obs: Obj) -> Obj:
    out: Obj = {}
    if "tick" in obs:
        out["tick"] = _round_num(obs["tick"])
    if "active_player" in obs:
        out["active_player"] = obs["active_player"]
    frame = obs.get("frame")
    if frame:
        out["frame"] = frame
    fighters = obs.get("fighters")
    if isinstance(fighters, list):
        out["fighters"] = [_compact_fighter(f) if isinstance(f, dict) else f for f in fighters]
    objects = obs.get("objects")
    if isinstance(objects, list) and objects:
        comp_objs: list[Any] = []
        for obj in objects:
            if not isinstance(obj, dict):
                comp_objs.append(obj)
                continue
            item: Obj = {}
            for key in ("type", "category", "owner"):
                if key in obj:
                    item[key] = obj[key]
            pos = obj.get("position")
            if isinstance(pos, dict) and "x" in pos and "y" in pos:
                item["pos"] = [_round_num(pos["x"]), _round_num(pos["y"])]
            comp_objs.append(item)
        out["objects"] = comp_objs
    stage = obs.get("stage")
    if isinstance(stage, dict):
        comp_stage: Obj = {}
        if "width" in stage:
            comp_stage["w"] = _round_num(stage["width"])
        if "ceiling_height" in stage:
            comp_stage["ceil"] = _round_num(stage["ceiling_height"])
        if stage.get("has_ceiling") is False:
            comp_stage["has_ceiling"] = False
        if comp_stage:
            out["stage"] = comp_stage
    history = obs.get("history")
    if isinstance(history, list) and history:
        last = history[-1]
        if isinstance(last, dict):
            trimmed = {
                k: v
                for k, v in last.items()
                if k not in ("p1_pos", "p2_pos", "p1_hp", "p2_hp")
            }
            out["history"] = [trimmed]
        else:
            out["history"] = [last]
    return out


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

    def __init__(self, side: str = "p2", decision_timeout_ms: int = 300_000, compact: bool = True) -> None:
        self.side = side
        self.decision_timeout_ms = int(decision_timeout_ms)
        self.compact = bool(compact)
        self.conn: WebSocketConnection | None = None
        self._pending: dict[str, PendingTurn] = {}
        self._last_keys: dict[str, tuple[str, int]] = {}
        self._ended_match: str | None = None
        self._ended_match_info: Obj | None = None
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
        self._ended_match_info = None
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
                        info: Obj = {"match_id": match_id}
                        if "winner" in payload:
                            info["winner"] = payload["winner"]
                        if "total_turns" in payload:
                            info["total_turns"] = payload["total_turns"]
                        self._ended_match = match_id
                        self._ended_match_info = info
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
        self._ended_match_info = None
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
        status: Obj = {
            "connected": self.conn is not None and not self.conn.closed,
            "controlled_side": self.side,
            "pending_turns": pending_list,
            "ended_match_id": self._ended_match,
            "ignored_sides": sorted(self._ignored_sides),
        }
        if self._ended_match_info is not None:
            status["ended_match"] = dict(self._ended_match_info)
        return status

    async def wait_for_turn(self, timeout_seconds: float = 15.0) -> Obj:
        deadline = asyncio.get_running_loop().time() + max(0.1, min(120.0, float(timeout_seconds)))
        while True:
            self._expire_stale()
            if self._pending:
                turn = next(iter(self._pending.values()))
                raw_obs = turn.payload.get("observation", {})
                raw_actions = turn.payload.get("legal_actions", [])
                return {
                    "status": "ready",
                    "request_id": turn.request_id,
                    "match_id": turn.payload["match_id"],
                    "turn_id": turn.payload["turn_id"],
                    "player_id": turn.payload["player_id"],
                    "observation": _compact_observation(raw_obs) if self.compact and isinstance(raw_obs, dict) else raw_obs,
                    "legal_actions": _compact_legal_actions(raw_actions) if self.compact and isinstance(raw_actions, list) else raw_actions,
                    "remaining_ms": turn.remaining_ms,
                }
            if self._ended_match is not None and self.conn is not None:
                res: Obj = {"status": "match_ended", "match_id": self._ended_match}
                if self._ended_match_info is not None:
                    if "winner" in self._ended_match_info:
                        res["winner"] = self._ended_match_info["winner"]
                    if "total_turns" in self._ended_match_info:
                        res["total_turns"] = self._ended_match_info["total_turns"]
                return res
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
            await self.conn.send_text(encode_envelope("action_decision", decision_payload))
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

    async def submit_and_wait(
        self,
        request_id: str,
        action: str,
        data: Obj | None = None,
        di: Obj | None = None,
        feint: bool = False,
        reverse: bool = False,
        notes: str = "",
        timeout_seconds: float = 60.0,
    ) -> tuple[bool, Obj]:
        ok, submit_res = await self.submit_action(
            request_id=request_id,
            action=action,
            data=data,
            di=di,
            feint=feint,
            reverse=reverse,
            notes=notes,
        )
        if not ok:
            return False, submit_res
        next_turn = await self.wait_for_turn(timeout_seconds=timeout_seconds)
        return True, {
            "submitted": submit_res["action"],
            "submitted_turn_id": submit_res["turn_id"],
            **next_turn,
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
        elif name == "submit_and_wait":
            ok, result = await state.submit_and_wait(
                request_id=str(args.get("request_id", "")),
                action=str(args.get("action", "")),
                data=args.get("data"),
                di=args.get("di"),
                feint=bool(args.get("feint", False)),
                reverse=bool(args.get("reverse", False)),
                notes=str(args.get("notes", "") or ""),
                timeout_seconds=float(args.get("timeout_seconds", 60.0)),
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


async def run_mcp_stdio(host: str, port: int, side: str, timeout_ms: int, compact: bool = True) -> None:
    state = BridgeState(side=side, decision_timeout_ms=timeout_ms, compact=compact)
    ws_server = WebSocketServer(state.handle_ws, host=host, port=port)
    await ws_server.start()
    LOG.info("MCP WebSocket bridge listening on ws://%s:%d (side=%s)", host, ws_server.bound_port, side)

    loop = asyncio.get_running_loop()
    in_flight: set[asyncio.Task[None]] = set()

    async def _dispatch(message: Obj) -> None:
        resp = await handle_mcp_request(state, message)
        if resp is not None:
            _write_json_line(resp)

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
            task = asyncio.create_task(_dispatch(msg))
            in_flight.add(task)
            task.add_done_callback(in_flight.discard)
    finally:
        if in_flight:
            done, pending = await asyncio.wait(list(in_flight), timeout=2.0)
            for task in pending:
                task.cancel()
            if pending:
                await asyncio.gather(*pending, return_exceptions=True)
            for task in done:
                if not task.cancelled():
                    exc = task.exception()
                    if exc is not None:
                        LOG.warning("MCP request task error: %s", exc)
        await ws_server.close()


def main() -> int:
    parser = argparse.ArgumentParser(description="YomiGeminekoAgentBridge MCP stdio server")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=18765)
    parser.add_argument("--side", choices=("p1", "p2", "both"), default="p2")
    parser.add_argument("--timeout-ms", type=int, default=300_000)
    parser.add_argument("--no-compact", action="store_true", help="Return full uncompressed observation and legal_actions.")
    args = parser.parse_args()

    logging.basicConfig(
        level=logging.INFO,
        stream=sys.stderr,
        format="[%(name)s] %(levelname)s: %(message)s",
    )
    try:
        asyncio.run(run_mcp_stdio(args.host, args.port, args.side, args.timeout_ms, compact=not args.no_compact))
    except KeyboardInterrupt:
        pass
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
