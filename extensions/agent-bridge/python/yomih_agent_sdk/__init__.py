# -*- coding: utf-8 -*-
"""Zero-dependency Python SDK for YomiGeminekoAgentBridge."""

from .protocol import (
    PROTOCOL_VERSION,
    build_decision_payload,
    build_hello_ack,
    decode_envelope,
    encode_envelope,
    valid_di,
    validate_action_data,
)
from .server import AgentServer, BaseAgent, Decision, SyncAgent, TurnRequest, run_agent
from .ws_server import WebSocketClosedError, WebSocketConnection, WebSocketProtocolError, WebSocketServer

__all__ = [
    "PROTOCOL_VERSION",
    "AgentServer",
    "BaseAgent",
    "Decision",
    "SyncAgent",
    "TurnRequest",
    "WebSocketClosedError",
    "WebSocketConnection",
    "WebSocketProtocolError",
    "WebSocketServer",
    "build_decision_payload",
    "build_hello_ack",
    "decode_envelope",
    "encode_envelope",
    "run_agent",
    "valid_di",
    "validate_action_data",
]
