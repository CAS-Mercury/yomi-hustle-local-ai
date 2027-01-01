# -*- coding: utf-8 -*-
"""Zero-dependency unit & integration tests for YomiGeminekoAgentBridge Python SDK & MCP server."""

from __future__ import annotations

import asyncio
import base64
import hashlib
import json
import os
import struct
import subprocess
import sys
import tempfile
import threading
import unittest
import zipfile
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from typing import Any

PY_ROOT = Path(__file__).resolve().parent.parent
if str(PY_ROOT) not in sys.path:
    sys.path.insert(0, str(PY_ROOT))

import mcp_server  # noqa: E402
from examples.heuristic_bot import HeuristicAgent  # noqa: E402
from examples.openai_llm_bot import OpenAILLMAgent  # noqa: E402
from yomih_agent_sdk import (  # noqa: E402
    AgentServer,
    Decision,
    SyncAgent,
    TurnRequest,
    WebSocketServer,
    encode_envelope,
    valid_di,
    validate_action_data,
)

WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"


class MinimalWSClient:
    """Tiny RFC 6455 masked client for testing the pure-stdlib server."""

    def __init__(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
        self._reader = reader
        self._writer = writer

    @classmethod
    async def connect(cls, host: str, port: int) -> "MinimalWSClient":
        reader, writer = await asyncio.open_connection(host, port)
        key = base64.b64encode(os.urandom(16)).decode("ascii")
        req = (
            f"GET / HTTP/1.1\r\n"
            f"Host: {host}:{port}\r\n"
            f"Upgrade: websocket\r\n"
            f"Connection: Upgrade\r\n"
            f"Sec-WebSocket-Key: {key}\r\n"
            f"Sec-WebSocket-Version: 13\r\n\r\n"
        )
        writer.write(req.encode("ascii"))
        await writer.drain()
        header = (await reader.readuntil(b"\r\n\r\n")).decode("latin-1")
        expected = base64.b64encode(hashlib.sha1((key + WS_GUID).encode("ascii")).digest()).decode("ascii")
        if "101 Switching Protocols" not in header or expected not in header:
            raise AssertionError(f"Bad WS upgrade response: {header!r}")
        return cls(reader, writer)

    async def send_frame(self, opcode: int, payload: bytes) -> None:
        mask = b"\x37\xfa\x21\x3d"
        header = bytearray([0x80 | (opcode & 0x0F)])
        n = len(payload)
        if n < 126:
            header.append(0x80 | n)
        elif n <= 0xFFFF:
            header.append(0x80 | 126)
            header.extend(struct.pack("!H", n))
        else:
            header.append(0x80 | 127)
            header.extend(struct.pack("!Q", n))
        header.extend(mask)
        masked = bytes(b ^ mask[i & 3] for i, b in enumerate(payload))
        self._writer.write(bytes(header) + masked)
        await self._writer.drain()

    async def send_text(self, text: str) -> None:
        await self.send_frame(0x1, text.encode("utf-8"))

    async def recv_frame(self) -> tuple[int, bytes]:
        head = await self._reader.readexactly(2)
        opcode = head[0] & 0x0F
        length = head[1] & 0x7F
        if length == 126:
            length = struct.unpack("!H", await self._reader.readexactly(2))[0]
        elif length == 127:
            length = struct.unpack("!Q", await self._reader.readexactly(8))[0]
        payload = await self._reader.readexactly(length) if length else b""
        return opcode, payload

    async def recv_text(self) -> str:
        opcode, payload = await self.recv_frame()
        assert opcode == 0x1, f"Expected text frame, got opcode={opcode}"
        return payload.decode("utf-8")

    async def close(self) -> None:
        try:
            await self.send_frame(0x8, struct.pack("!H", 1000))
            await asyncio.wait_for(self.recv_frame(), timeout=2.0)
        except Exception:
            pass
        self._writer.close()
        await self._writer.wait_closed()


def _sample_turn_payload(turn_id: int = 1, player_id: str = "p2") -> dict[str, Any]:
    return {
        "match_id": "agent-test-001",
        "turn_id": turn_id,
        "player_id": player_id,
        "observation": {
            "tick": 12,
            "frame": 0,
            "active_player": player_id,
            "fighters": [
                {
                    "id": "p1",
                    "character": "Cowboy",
                    "hp": 1500,
                    "max_hp": 1500,
                    "position": {"x": 0, "y": 0},
                },
                {
                    "id": "p2",
                    "character": "Ninja",
                    "hp": 1400,
                    "max_hp": 1500,
                    "position": {"x": 60, "y": 0},
                },
            ],
            "objects": [],
        },
        "legal_actions": [
            {
                "action": "Slash",
                "payload_spec": {},
                "supports": {"di": True, "feint": False, "reverse": False},
            },
            {
                "action": "AimedShot",
                "payload_spec": {
                    "type": "object",
                    "properties": {
                        "x": {"type": "integer", "minimum": -100, "maximum": 100},
                        "y": {"type": "integer", "minimum": -100, "maximum": 100},
                    },
                    "required": ["x", "y"],
                    "additionalProperties": False,
                },
                "supports": {"di": True, "feint": True, "reverse": False},
            },
            {
                "action": "Wait",
                "payload_spec": {},
                "supports": {"di": True, "feint": False, "reverse": False},
            },
        ],
    }


class ProtocolValidationTests(unittest.TestCase):
    def test_validate_empty_spec(self) -> None:
        self.assertIsNone(validate_action_data({}, None))
        with self.assertRaises(ValueError):
            validate_action_data({}, {"x": 1})

    def test_validate_object_ranges_and_required(self) -> None:
        spec = {
            "type": "object",
            "properties": {
                "x": {"type": "integer", "minimum": -100, "maximum": 100},
                "dir": {"type": "direction", "enum": ["Left", "Right"]},
                "flag": {"type": "boolean"},
            },
            "required": ["x", "dir"],
            "additionalProperties": False,
        }
        data = {"x": 50, "dir": "Right", "flag": True}
        self.assertEqual(validate_action_data(spec, data), data)
        with self.assertRaises(ValueError):
            validate_action_data(spec, {"x": 150, "dir": "Right"})
        with self.assertRaises(ValueError):
            validate_action_data(spec, {"x": 0})
        with self.assertRaises(ValueError):
            validate_action_data(spec, {"x": 0, "dir": "Up"})
        with self.assertRaises(ValueError):
            validate_action_data(spec, {"x": 0, "dir": "Left", "extra": 1})

    def test_validate_shorthand_spec(self) -> None:
        spec = {"count": {"type": "integer", "minimum": 1, "maximum": 5}}
        self.assertEqual(validate_action_data(spec, {"count": 3}), {"count": 3})
        with self.assertRaises(ValueError):
            validate_action_data(spec, {"count": 9})

    def test_valid_di(self) -> None:
        self.assertEqual(valid_di({"x": -100, "y": 40}), {"x": -100, "y": 40})
        self.assertIsNone(valid_di({"x": 101, "y": 0}))
        self.assertIsNone(valid_di({"x": 0.5, "y": 0}))


class WebSocketAndSDKTests(unittest.IsolatedAsyncioTestCase):
    async def test_ws_medium_payload_ping_pong_and_close(self) -> None:
        async def echo_handler(conn) -> None:
            msg = await conn.recv_text()
            await conn.send_text(msg)

        server = WebSocketServer(echo_handler, host="127.0.0.1", port=0)
        await server.start()
        try:
            client = await MinimalWSClient.connect("127.0.0.1", server.bound_port)
            # Ping -> Pong
            await client.send_frame(0x9, b"ping!")
            pong_op, pong_data = await client.recv_frame()
            self.assertEqual(pong_op, 0xA)
            self.assertEqual(pong_data, b"ping!")
            # Medium payload (>125 bytes triggers 16-bit extended length)
            big = "x" * 1024
            await client.send_text(big)
            self.assertEqual(await client.recv_text(), big)
            await client.close()
        finally:
            await server.close()

    async def test_ws_rejects_non_loopback_by_default(self) -> None:
        async def noop(conn) -> None:
            pass

        with self.assertRaises(ValueError):
            WebSocketServer(noop, host="0.0.0.0", port=0)

    async def test_agent_server_full_roundtrip(self) -> None:
        ended: list[dict[str, Any]] = []

        class FixedAgent(SyncAgent):
            policy_id = "test/fixed"

            def decide_sync(self, turn: TurnRequest) -> Decision:
                return Decision(
                    action="AimedShot",
                    data={"x": 80, "y": -20},
                    di={"x": -50, "y": 10},
                    feint=True,
                )

            def on_match_end(self, payload: dict[str, Any]) -> None:
                ended.append(payload)

        server = AgentServer(FixedAgent(), host="127.0.0.1", port=0, side="p2")
        await server.start()
        try:
            client = await MinimalWSClient.connect("127.0.0.1", server.bound_port)
            await client.send_text(encode_envelope("hello", {"mod_version": "1.0.0", "schema_version": "v2"}))
            ack = json.loads(await client.recv_text())
            self.assertEqual(ack["type"], "hello_ack")
            self.assertEqual(ack["payload"]["accepted_protocol_version"], "v2")
            self.assertEqual(ack["payload"]["policy_mapping"]["p2"], "test/fixed")

            await client.send_text(encode_envelope("decision_request", _sample_turn_payload()))
            dec = json.loads(await client.recv_text())
            self.assertEqual(dec["type"], "action_decision")
            self.assertEqual(dec["payload"]["action"], "AimedShot")
            self.assertEqual(dec["payload"]["data"], {"x": 80, "y": -20})
            self.assertEqual(dec["payload"]["extra"]["di"], {"x": -50, "y": 10})
            self.assertTrue(dec["payload"]["extra"]["feint"])

            await client.send_text(encode_envelope("match_ended", {"match_id": "agent-test-001", "winner": "p2"}))
            await asyncio.sleep(0.05)
            self.assertEqual(len(ended), 1)
            self.assertEqual(ended[0]["winner"], "p2")
            await client.close()
        finally:
            await server.close()

    async def test_mcp_server_jsonrpc_flow(self) -> None:
        state = mcp_server.BridgeState(side="p2", decision_timeout_ms=60_000)
        ws_server = WebSocketServer(state.handle_ws, host="127.0.0.1", port=0)
        await ws_server.start()
        try:
            init_resp = await mcp_server.handle_mcp_request(state, {"jsonrpc": "2.0", "id": 1, "method": "initialize"})
            self.assertEqual(init_resp["result"]["serverInfo"]["name"], "yomih-agent-bridge")

            tools_resp = await mcp_server.handle_mcp_request(state, {"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
            names = [t["name"] for t in tools_resp["result"]["tools"]]
            self.assertEqual(names, ["get_status", "wait_for_turn", "submit_action", "submit_and_wait"])

            client = await MinimalWSClient.connect("127.0.0.1", ws_server.bound_port)
            await client.send_text(encode_envelope("hello", {"mod_version": "1.0.0"}))
            ack = json.loads(await client.recv_text())
            self.assertEqual(ack["type"], "hello_ack")

            await client.send_text(encode_envelope("decision_request", _sample_turn_payload(turn_id=7)))
            await asyncio.sleep(0.05)

            status_resp = await mcp_server.handle_mcp_request(
                state,
                {"jsonrpc": "2.0", "id": 3, "method": "tools/call", "params": {"name": "get_status", "arguments": {}}},
            )
            status_obj = json.loads(status_resp["result"]["content"][0]["text"])
            self.assertTrue(status_obj["connected"])
            self.assertEqual(len(status_obj["pending_turns"]), 1)

            wait_resp = await mcp_server.handle_mcp_request(
                state,
                {
                    "jsonrpc": "2.0",
                    "id": 4,
                    "method": "tools/call",
                    "params": {"name": "wait_for_turn", "arguments": {"timeout_seconds": 2.0}},
                },
            )
            turn_obj = json.loads(wait_resp["result"]["content"][0]["text"])
            self.assertEqual(turn_obj["status"], "ready")
            req_id = turn_obj["request_id"]

            # Invalid action returns self-correction error without dropping pending turn.
            bad_resp = await mcp_server.handle_mcp_request(
                state,
                {
                    "jsonrpc": "2.0",
                    "id": 5,
                    "method": "tools/call",
                    "params": {
                        "name": "submit_action",
                        "arguments": {"request_id": req_id, "action": "NotAMove"},
                    },
                },
            )
            self.assertTrue(bad_resp["result"]["isError"])

            good_resp = await mcp_server.handle_mcp_request(
                state,
                {
                    "jsonrpc": "2.0",
                    "id": 6,
                    "method": "tools/call",
                    "params": {
                        "name": "submit_action",
                        "arguments": {
                            "request_id": req_id,
                            "action": "AimedShot",
                            "data": {"x": 45, "y": 15},
                            "di": {"x": -100, "y": 0},
                        },
                    },
                },
            )
            self.assertFalse(good_resp["result"]["isError"])
            dec = json.loads(await client.recv_text())
            self.assertEqual(dec["type"], "action_decision")
            self.assertEqual(dec["payload"]["action"], "AimedShot")
            self.assertEqual(dec["payload"]["data"], {"x": 45, "y": 15})
            await client.close()
        finally:
            await ws_server.close()

    async def test_mcp_submit_and_wait_and_compact_output(self) -> None:
        state = mcp_server.BridgeState(side="p2", decision_timeout_ms=60_000, compact=True)
        ws_server = WebSocketServer(state.handle_ws, host="127.0.0.1", port=0)
        await ws_server.start()
        try:
            client = await MinimalWSClient.connect("127.0.0.1", ws_server.bound_port)
            await client.send_text(encode_envelope("hello", {"mod_version": "1.0.0"}))
            ack = json.loads(await client.recv_text())
            self.assertEqual(ack["type"], "hello_ack")

            t1 = _sample_turn_payload(turn_id=1)
            t1["observation"]["fighters"][0]["velocity"] = {"x": 0, "y": 0}
            t1["observation"]["fighters"][0]["combo_count"] = 0
            t1["observation"]["fighters"][0]["combo_proration"] = 1.0
            t1["observation"]["fighters"][1]["velocity"] = {"x": 3.0, "y": -1.256}
            t1["observation"]["stage"] = {"width": 500, "ceiling_height": 300, "has_ceiling": True}
            t1["observation"]["history"] = [
                {
                    "turn_id": 0,
                    "game_tick": 0,
                    "p1_action": "Wait",
                    "p2_action": "Wait",
                    "p1_hp": 1500,
                    "p2_hp": 1500,
                    "p1_pos": {"x": 0, "y": 0},
                    "p2_pos": {"x": 60, "y": 0},
                },
                {
                    "turn_id": 1,
                    "game_tick": 12,
                    "p1_action": "Slash",
                    "p2_action": "Block",
                    "p1_hp": 1500,
                    "p2_hp": 1400,
                    "p1_hp_delta": 0,
                    "p2_hp_delta": -100,
                    "p1_pos": {"x": 0, "y": 0},
                    "p2_pos": {"x": 60, "y": 0},
                },
            ]
            await client.send_text(encode_envelope("decision_request", t1))
            await asyncio.sleep(0.05)

            wait_resp = await mcp_server.handle_mcp_request(
                state,
                {
                    "jsonrpc": "2.0",
                    "id": 1,
                    "method": "tools/call",
                    "params": {"name": "wait_for_turn", "arguments": {"timeout_seconds": 2.0}},
                },
            )
            turn1 = json.loads(wait_resp["result"]["content"][0]["text"])
            obs1 = turn1["observation"]
            self.assertNotIn("objects", obs1)
            self.assertNotIn("frame", obs1)
            self.assertEqual(obs1["fighters"][0]["pos"], [0, 0])
            self.assertNotIn("vel", obs1["fighters"][0])
            self.assertNotIn("combo", obs1["fighters"][0])
            self.assertNotIn("combo_proration", obs1["fighters"][0])
            self.assertEqual(obs1["fighters"][1]["vel"], [3, -1.26])
            self.assertEqual(obs1["stage"], {"w": 500, "ceil": 300})
            self.assertEqual(len(obs1["history"]), 1)
            self.assertEqual(obs1["history"][0]["turn_id"], 1)
            self.assertNotIn("p1_pos", obs1["history"][0])
            self.assertNotIn("p1_hp", obs1["history"][0])
            self.assertEqual(obs1["history"][0]["p2_hp_delta"], -100)

            self.assertEqual(turn1["legal_actions"][0], "Slash")
            self.assertEqual(turn1["legal_actions"][2], "Wait")
            aimed = turn1["legal_actions"][1]
            self.assertIsInstance(aimed, dict)
            self.assertEqual(aimed["action"], "AimedShot")
            self.assertTrue(aimed["feint"])
            self.assertEqual(aimed["data"], {"x": "int[-100..100]", "y": "int[-100..100]"})

            # Queue turn 2 shortly after turn 1 decision arrives.
            async def send_turn_2() -> dict[str, Any]:
                dec = json.loads(await client.recv_text())
                t2 = _sample_turn_payload(turn_id=2)
                await client.send_text(encode_envelope("decision_request", t2))
                return dec

            recv_task = asyncio.create_task(send_turn_2())
            sw_resp = await mcp_server.handle_mcp_request(
                state,
                {
                    "jsonrpc": "2.0",
                    "id": 2,
                    "method": "tools/call",
                    "params": {
                        "name": "submit_and_wait",
                        "arguments": {
                            "request_id": turn1["request_id"],
                            "action": "AimedShot",
                            "data": {"x": 20, "y": -10},
                            "timeout_seconds": 2.0,
                        },
                    },
                },
            )
            dec1 = await recv_task
            self.assertEqual(dec1["payload"]["action"], "AimedShot")
            self.assertFalse(sw_resp["result"]["isError"])
            turn2 = json.loads(sw_resp["result"]["content"][0]["text"])
            self.assertEqual(turn2["submitted"], "AimedShot")
            self.assertEqual(turn2["submitted_turn_id"], 1)
            self.assertEqual(turn2["status"], "ready")
            self.assertEqual(turn2["turn_id"], 2)
            self.assertNotEqual(turn2["request_id"], turn1["request_id"])

            # Invalid action fails fast without dropping turn 2.
            bad_sw = await mcp_server.handle_mcp_request(
                state,
                {
                    "jsonrpc": "2.0",
                    "id": 3,
                    "method": "tools/call",
                    "params": {
                        "name": "submit_and_wait",
                        "arguments": {
                            "request_id": turn2["request_id"],
                            "action": "InvalidMove",
                            "timeout_seconds": 2.0,
                        },
                    },
                },
            )
            self.assertTrue(bad_sw["result"]["isError"])

            # Valid submit_and_wait followed by match_ended returns match_ended with winner & total_turns.
            async def send_match_end() -> None:
                _ = json.loads(await client.recv_text())
                await client.send_text(
                    encode_envelope(
                        "match_ended",
                        {"match_id": "agent-test-001", "winner": "p2", "total_turns": 2},
                    )
                )

            end_task = asyncio.create_task(send_match_end())
            end_sw = await mcp_server.handle_mcp_request(
                state,
                {
                    "jsonrpc": "2.0",
                    "id": 4,
                    "method": "tools/call",
                    "params": {
                        "name": "submit_and_wait",
                        "arguments": {
                            "request_id": turn2["request_id"],
                            "action": "Slash",
                            "timeout_seconds": 2.0,
                        },
                    },
                },
            )
            await end_task
            self.assertFalse(end_sw["result"]["isError"])
            end_obj = json.loads(end_sw["result"]["content"][0]["text"])
            self.assertEqual(end_obj["submitted"], "Slash")
            self.assertEqual(end_obj["status"], "match_ended")
            self.assertEqual(end_obj["winner"], "p2")
            self.assertEqual(end_obj["total_turns"], 2)

            status_after = await mcp_server.handle_mcp_request(
                state,
                {"jsonrpc": "2.0", "id": 5, "method": "tools/call", "params": {"name": "get_status", "arguments": {}}},
            )
            status_after_obj = json.loads(status_after["result"]["content"][0]["text"])
            self.assertEqual(
                status_after_obj["ended_match"],
                {"match_id": "agent-test-001", "winner": "p2", "total_turns": 2},
            )
            await client.close()
        finally:
            await ws_server.close()

        # compact=False preserves raw observation and legal_actions.
        raw_state = mcp_server.BridgeState(side="p2", decision_timeout_ms=60_000, compact=False)
        raw_ws = WebSocketServer(raw_state.handle_ws, host="127.0.0.1", port=0)
        await raw_ws.start()
        try:
            client = await MinimalWSClient.connect("127.0.0.1", raw_ws.bound_port)
            await client.send_text(encode_envelope("hello", {"mod_version": "1.0.0"}))
            _ = json.loads(await client.recv_text())
            raw_t = _sample_turn_payload(turn_id=1)
            await client.send_text(encode_envelope("decision_request", raw_t))
            await asyncio.sleep(0.05)
            raw_turn = await raw_state.wait_for_turn(timeout_seconds=2.0)
            self.assertEqual(raw_turn["observation"], raw_t["observation"])
            self.assertEqual(raw_turn["legal_actions"], raw_t["legal_actions"])
            await client.close()
        finally:
            await raw_ws.close()

    async def test_heuristic_bot_decision_validity(self) -> None:
        raw = _sample_turn_payload()
        turn = TurnRequest(
            match_id=raw["match_id"],
            turn_id=raw["turn_id"],
            player_id=raw["player_id"],
            observation=raw["observation"],
            legal_actions=raw["legal_actions"],
            raw=raw,
        )
        decision = await HeuristicAgent().decide(turn)
        self.assertEqual(decision.action, "Slash")
        self.assertEqual(decision.di, {"x": -100, "y": 0})

    async def test_openai_llm_bot_with_mock_server(self) -> None:
        class MockHandler(BaseHTTPRequestHandler):
            def do_POST(self) -> None:
                length = int(self.headers.get("Content-Length", "0"))
                _ = self.rfile.read(length)
                body = json.dumps({
                    "choices": [
                        {
                            "message": {
                                "content": '```json\n{"action":"AimedShot","data":{"x":12,"y":-34},"di":{"x":-80,"y":0}}\n```'
                            }
                        }
                    ]
                }).encode("utf-8")
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)

            def log_message(self, format: str, *args: Any) -> None:
                return

        httpd = HTTPServer(("127.0.0.1", 0), MockHandler)
        port = httpd.server_address[1]
        thread = threading.Thread(target=httpd.serve_forever, daemon=True)
        thread.start()
        try:
            raw = _sample_turn_payload()
            turn = TurnRequest(
                match_id=raw["match_id"],
                turn_id=raw["turn_id"],
                player_id=raw["player_id"],
                observation=raw["observation"],
                legal_actions=raw["legal_actions"],
                raw=raw,
            )
            agent = OpenAILLMAgent(base_url=f"http://127.0.0.1:{port}/v1", api_key="", model="mock-model")
            decision = await agent.decide(turn)
            self.assertEqual(decision.action, "AimedShot")
            self.assertEqual(decision.data, {"x": 12, "y": -34})
            self.assertEqual(decision.di, {"x": -80, "y": 0})
        finally:
            httpd.shutdown()
            httpd.server_close()
            thread.join(timeout=2.0)

    def test_bundled_kit_zip_extract_and_mcp_smoke(self) -> None:
        zip_path = PY_ROOT.parent / "YomiGeminekoAgentBridge.zip"
        self.assertTrue(zip_path.is_file(), f"Missing extension zip: {zip_path}")
        prefix = "YomiGeminekoAgentBridge/kit/"
        with tempfile.TemporaryDirectory() as tmpdir:
            tmp_path = Path(tmpdir)
            with zipfile.ZipFile(zip_path, "r") as zf:
                names = set(zf.namelist())
                manifest_arc = prefix + "manifest.json"
                self.assertIn(manifest_arc, names)
                manifest = json.loads(zf.read(manifest_arc).decode("utf-8"))
                files = manifest.get("files", [])
                self.assertTrue(files)
                for rel in files:
                    arc = prefix + rel
                    self.assertIn(arc, names, f"Missing bundled kit file: {arc}")
                    dst = tmp_path / rel
                    dst.parent.mkdir(parents=True, exist_ok=True)
                    dst.write_bytes(zf.read(arc))

            mcp_script = tmp_path / "python" / "mcp_server.py"
            self.assertTrue(mcp_script.is_file())

            env = os.environ.copy()
            env["PYTHONUTF8"] = "1"
            payload = (
                json.dumps({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {}}) + "\n"
                + json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n"
                + json.dumps({"jsonrpc": "2.0", "id": 2, "method": "tools/list", "params": {}}) + "\n"
            )
            proc = subprocess.run(
                [sys.executable, "-X", "utf8", "-u", str(mcp_script), "--port", "0", "--side", "p2"],
                input=payload,
                text=True,
                encoding="utf-8",
                capture_output=True,
                env=env,
                timeout=10,
            )
            self.assertEqual(proc.returncode, 0, f"stderr={proc.stderr}")
            responses = [json.loads(line) for line in proc.stdout.splitlines() if line.strip()]
            self.assertEqual(len(responses), 2)
            self.assertEqual(responses[0]["id"], 1)
            self.assertEqual(responses[0]["result"]["serverInfo"]["name"], "yomih-agent-bridge")
            self.assertEqual(responses[1]["id"], 2)
            tool_names = [t["name"] for t in responses[1]["result"]["tools"]]
            self.assertEqual(tool_names, ["get_status", "wait_for_turn", "submit_action", "submit_and_wait"])


if __name__ == "__main__":
    unittest.main()
