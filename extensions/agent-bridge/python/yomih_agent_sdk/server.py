# -*- coding: utf-8 -*-
"""High-level SDK server for building custom YOMI Hustle external agents."""

from __future__ import annotations

import asyncio
import logging
from dataclasses import dataclass
from typing import Any

from .protocol import (
    Obj,
    build_decision_payload,
    build_hello_ack,
    decode_envelope,
    encode_envelope,
)
from .ws_server import WebSocketClosedError, WebSocketConnection, WebSocketServer

LOG = logging.getLogger("yomih_agent_sdk")
VALID_SIDES = {"p1", "p2", "both"}


@dataclass(frozen=True)
class TurnRequest:
    match_id: str
    turn_id: int
    player_id: str
    observation: Obj
    legal_actions: list[Obj]
    raw: Obj

    def legal_action_names(self) -> list[str]:
        return [str(m.get("action", "")) for m in self.legal_actions]

    def find_action(self, name: str) -> Obj | None:
        return next((m for m in self.legal_actions if m.get("action") == name), None)


@dataclass(frozen=True)
class Decision:
    action: str
    data: Obj | None = None
    di: Obj | None = None
    feint: bool = False
    reverse: bool = False
    notes: str = ""


class BaseAgent:
    """Subclass and implement async decide(turn) -> Decision."""

    policy_id: str = "external_agent"

    async def decide(self, turn: TurnRequest) -> Decision:
        raise NotImplementedError

    def on_match_end(self, payload: Obj) -> None:
        pass


class SyncAgent(BaseAgent):
    """Convenience subclass for synchronous agents."""

    def decide_sync(self, turn: TurnRequest) -> Decision:
        raise NotImplementedError

    async def decide(self, turn: TurnRequest) -> Decision:
        return self.decide_sync(turn)


def _policy_mapping_for_side(side: str, policy_id: str) -> Obj:
    if side == "p1":
        return {"p1": policy_id, "p2": "human"}
    if side == "both":
        return {"p1": policy_id, "p2": policy_id}
    return {"p1": "human", "p2": policy_id}


def _side_allows(side: str, player_id: str) -> bool:
    if side == "both":
        return player_id in ("p1", "p2")
    return player_id == side


class AgentServer:
    """WebSocket bridge server connecting a BaseAgent to YomiGeminekoAgentBridge."""

    def __init__(
        self,
        agent: BaseAgent,
        host: str = "127.0.0.1",
        port: int = 18765,
        side: str = "p2",
        decision_timeout_ms: int = 120_000,
        daemon_version: str = "yomih-agent-sdk/1.0.0",
    ) -> None:
        if side not in VALID_SIDES:
            raise ValueError(f"side must be one of {sorted(VALID_SIDES)}, got {side!r}")
        self.agent = agent
        self.side = side
        self.decision_timeout_ms = int(decision_timeout_ms)
        self.daemon_version = daemon_version
        self._ws_server = WebSocketServer(self._handle_connection, host=host, port=port)

    @property
    def bound_port(self) -> int:
        return self._ws_server.bound_port

    async def start(self) -> None:
        await self._ws_server.start()
        LOG.info(
            "AgentServer listening on ws://%s:%d (side=%s, policy=%s)",
            self._ws_server.host,
            self.bound_port,
            self.side,
            self.agent.policy_id,
        )

    async def serve_forever(self) -> None:
        await self.start()
        await self._ws_server.serve_forever()

    async def close(self) -> None:
        await self._ws_server.close()

    async def _handle_connection(self, conn: WebSocketConnection) -> None:
        LOG.info("Client connected from %s", conn.peername)
        try:
            hello_raw = await conn.recv_text()
            msg_type, _hello_payload = decode_envelope(hello_raw)
            if msg_type != "hello":
                await conn.close(1002, "expected hello")
                return
            ack = build_hello_ack(
                daemon_version=self.daemon_version,
                policy_mapping=_policy_mapping_for_side(self.side, self.agent.policy_id),
                decision_timeout_ms=self.decision_timeout_ms,
            )
            await conn.send_text(encode_envelope("hello_ack", ack))

            while not conn.closed:
                raw = await conn.recv_text()
                kind, payload = decode_envelope(raw)
                if kind == "decision_request":
                    await self._handle_decision_request(conn, payload)
                elif kind == "match_ended":
                    self.agent.on_match_end(payload)
                    LOG.info("Match ended: %s (winner=%s)", payload.get("match_id"), payload.get("winner"))
        except WebSocketClosedError as exc:
            LOG.info("Client disconnected: %s", exc)
        except Exception as exc:
            LOG.warning("Session error: %s", exc)

    async def _handle_decision_request(self, conn: WebSocketConnection, payload: Obj) -> None:
        player_id = str(payload.get("player_id", "")).lower()
        if not _side_allows(self.side, player_id):
            LOG.warning("Ignoring request for uncontrolled side %s (configured=%s)", player_id, self.side)
            return
        turn = TurnRequest(
            match_id=str(payload["match_id"]),
            turn_id=int(payload["turn_id"]),
            player_id=player_id,
            observation=payload.get("observation", {}),
            legal_actions=payload.get("legal_actions", []),
            raw=payload,
        )
        decision = await self.agent.decide(turn)
        decision_payload = build_decision_payload(
            payload,
            action=decision.action,
            data=decision.data,
            di=decision.di,
            feint=decision.feint,
            reverse=decision.reverse,
            policy_id=self.agent.policy_id,
            notes=decision.notes,
        )
        await conn.send_text(encode_envelope("action_decision", decision_payload))


def run_agent(
    agent: BaseAgent,
    host: str = "127.0.0.1",
    port: int = 18765,
    side: str = "p2",
    decision_timeout_ms: int = 120_000,
) -> None:
    logging.basicConfig(level=logging.INFO, format="[%(name)s] %(levelname)s: %(message)s")
    server = AgentServer(
        agent=agent,
        host=host,
        port=port,
        side=side,
        decision_timeout_ms=decision_timeout_ms,
    )
    try:
        asyncio.run(server.serve_forever())
    except KeyboardInterrupt:
        pass
