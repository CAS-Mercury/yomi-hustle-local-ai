# -*- coding: utf-8 -*-
"""Minimal pure-stdlib asyncio RFC 6455 WebSocket server for localhost bridges."""

from __future__ import annotations

import asyncio
import base64
import hashlib
import struct
from collections.abc import Awaitable, Callable

WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
LOOPBACK_HOSTS = {"127.0.0.1", "localhost", "::1"}
MAX_FRAME_BYTES = 16 * 1024 * 1024


class WebSocketClosedError(ConnectionError):
    """Raised when the peer closes the WebSocket connection."""


class WebSocketProtocolError(ValueError):
    """Raised on invalid RFC 6455 handshake or frames."""


def _compute_accept_key(client_key: str) -> str:
    digest = hashlib.sha1((client_key.strip() + WS_GUID).encode("ascii")).digest()
    return base64.b64encode(digest).decode("ascii")


def _encode_frame(opcode: int, payload: bytes) -> bytes:
    header = bytearray([0x80 | (opcode & 0x0F)])
    length = len(payload)
    if length < 126:
        header.append(length)
    elif length <= 0xFFFF:
        header.append(126)
        header.extend(struct.pack("!H", length))
    else:
        header.append(127)
        header.extend(struct.pack("!Q", length))
    return bytes(header) + payload


class WebSocketConnection:
    """Single RFC 6455 server-side WebSocket connection."""

    def __init__(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
        self._reader = reader
        self._writer = writer
        self._closed = False
        self._write_lock = asyncio.Lock()
        self.peername = writer.get_extra_info("peername")

    @property
    def closed(self) -> bool:
        return self._closed

    async def send_text(self, text: str) -> None:
        if self._closed:
            raise WebSocketClosedError("WebSocket is closed")
        data = text.encode("utf-8")
        await self._write_frame(0x1, data)

    async def recv_text(self) -> str:
        """Read the next complete text message, answering pings automatically."""
        fragments: list[bytes] = []
        assembling = False

        while not self._closed:
            try:
                head = await self._reader.readexactly(2)
            except (asyncio.IncompleteReadError, ConnectionError) as exc:
                self._closed = True
                raise WebSocketClosedError("peer disconnected") from exc

            b0, b1 = head[0], head[1]
            fin = bool(b0 & 0x80)
            opcode = b0 & 0x0F
            masked = bool(b1 & 0x80)
            length = b1 & 0x7F

            if length == 126:
                ext = await self._reader.readexactly(2)
                length = struct.unpack("!H", ext)[0]
            elif length == 127:
                ext = await self._reader.readexactly(8)
                length = struct.unpack("!Q", ext)[0]

            if length > MAX_FRAME_BYTES:
                await self.close(1009, "message too large")
                raise WebSocketProtocolError(f"Frame exceeds {MAX_FRAME_BYTES} bytes")

            mask_key = await self._reader.readexactly(4) if masked else b""
            raw_payload = await self._reader.readexactly(length) if length else b""
            if masked:
                payload = bytes(b ^ mask_key[i & 3] for i, b in enumerate(raw_payload))
            else:
                payload = raw_payload

            if opcode == 0x8:  # Close
                code = 1000
                reason = ""
                if len(payload) >= 2:
                    code = struct.unpack("!H", payload[:2])[0]
                    reason = payload[2:].decode("utf-8", errors="replace")
                await self.close(code, reason)
                raise WebSocketClosedError(f"closed ({code}: {reason})")
            if opcode == 0x9:  # Ping
                await self._write_frame(0xA, payload)
                continue
            if opcode == 0xA:  # Pong
                continue
            if opcode == 0x1:  # Text
                if assembling:
                    raise WebSocketProtocolError("Unexpected text frame during fragmentation")
                if fin:
                    return payload.decode("utf-8")
                fragments = [payload]
                assembling = True
                continue
            if opcode == 0x0:  # Continuation
                if not assembling:
                    raise WebSocketProtocolError("Unexpected continuation frame")
                fragments.append(payload)
                if fin:
                    text = b"".join(fragments).decode("utf-8")
                    fragments.clear()
                    assembling = False
                    return text
                continue
            if opcode == 0x2:  # Binary (unsupported)
                await self.close(1003, "text frames only")
                raise WebSocketProtocolError("Unsupported binary frame")
            await self.close(1002, f"unsupported opcode {opcode}")
            raise WebSocketProtocolError(f"Unsupported opcode {opcode}")

        raise WebSocketClosedError("WebSocket is closed")

    async def close(self, code: int = 1000, reason: str = "") -> None:
        if self._closed:
            return
        self._closed = True
        payload = struct.pack("!H", code) + reason.encode("utf-8")[:123]
        try:
            async with self._write_lock:
                self._writer.write(_encode_frame(0x8, payload))
                await self._writer.drain()
        except Exception:
            pass
        try:
            self._writer.close()
            await self._writer.wait_closed()
        except Exception:
            pass

    async def _write_frame(self, opcode: int, payload: bytes) -> None:
        async with self._write_lock:
            self._writer.write(_encode_frame(opcode, payload))
            await self._writer.drain()


async def _perform_handshake(reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> bool:
    try:
        header_bytes = await asyncio.wait_for(reader.readuntil(b"\r\n\r\n"), timeout=10.0)
    except Exception:
        return False

    text = header_bytes.decode("latin-1", errors="replace")
    lines = text.split("\r\n")
    if not lines or "HTTP/1." not in lines[0]:
        return False

    headers: dict[str, str] = {}
    for line in lines[1:]:
        if ":" in line:
            k, v = line.split(":", 1)
            headers[k.strip().lower()] = v.strip()

    ws_key = headers.get("sec-websocket-key")
    upgrade = headers.get("upgrade", "").lower()
    if not ws_key or upgrade != "websocket":
        writer.write(b"HTTP/1.1 400 Bad Request\r\nConnection: close\r\n\r\n")
        await writer.drain()
        return False

    accept = _compute_accept_key(ws_key)
    response = (
        "HTTP/1.1 101 Switching Protocols\r\n"
        "Upgrade: websocket\r\n"
        "Connection: Upgrade\r\n"
        f"Sec-WebSocket-Accept: {accept}\r\n"
        "\r\n"
    )
    writer.write(response.encode("ascii"))
    await writer.drain()
    return True


class WebSocketServer:
    """Asyncio WebSocket server bound to a loopback address by default."""

    def __init__(
        self,
        handler: Callable[[WebSocketConnection], Awaitable[None]],
        host: str = "127.0.0.1",
        port: int = 18765,
        allow_remote: bool = False,
    ) -> None:
        normalized = host.strip().lower()
        if not allow_remote and normalized not in LOOPBACK_HOSTS:
            raise ValueError(f"Refusing non-loopback host '{host}' (set allow_remote=True to override)")
        self.host = host
        self.port = port
        self._handler = handler
        self._server: asyncio.AbstractServer | None = None

    @property
    def bound_port(self) -> int:
        if self._server is None or not self._server.sockets:
            return self.port
        return int(self._server.sockets[0].getsockname()[1])

    async def start(self) -> None:
        self._server = await asyncio.start_server(self._on_client, self.host, self.port)

    async def serve_forever(self) -> None:
        if self._server is None:
            await self.start()
        assert self._server is not None
        async with self._server:
            await self._server.serve_forever()

    async def close(self) -> None:
        if self._server is not None:
            self._server.close()
            await self._server.wait_closed()
            self._server = None

    async def _on_client(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
        ok = await _perform_handshake(reader, writer)
        if not ok:
            try:
                writer.close()
                await writer.wait_closed()
            except Exception:
                pass
            return
        conn = WebSocketConnection(reader, writer)
        try:
            await self._handler(conn)
        finally:
            await conn.close()
