extends Node

signal connection_state_changed(state, details)
signal handshake_completed(hello_ack)
signal handshake_failed(reason)
signal daemon_message(envelope)
signal daemon_disconnected(details)

const DEFAULT_HOST := "127.0.0.1"
const DEFAULT_PORT := 18765
const DEFAULT_SCHEMA_VERSION := "v2"
const DEFAULT_SUPPORTED_VERSIONS := ["v2"]

var _socket = WebSocketClient.new()
var _config = {}
var _metadata = {}
var _state = "disconnected"
var _hello_ack = {}
var _last_error = ""
var _last_close = {}
var _protocol_codec = null
var _reconnect_elapsed = 0.0
var _manual_disconnect = false


func _ready() -> void:
	var base = get_script().resource_path.get_base_dir()
	var codec_script = load(base + "/ProtocolCodec.gd")
	if codec_script != null:
		_protocol_codec = codec_script.new()
	_socket.connect("connection_established", self, "_on_connection_established")
	_socket.connect("connection_error", self, "_on_connection_error")
	_socket.connect("connection_closed", self, "_on_connection_closed")
	_socket.connect("server_close_request", self, "_on_server_close_request")
	_socket.connect("data_received", self, "_on_data_received")
	set_process(true)


func _process(delta: float) -> void:
	if _state == "disconnected":
		if _manual_disconnect:
			return
		if not bool(_config.get("auto_reconnect", true)):
			return
		if str(_config.get("ai_mode", "p2")).to_lower() == "off":
			return
		var interval_sec = max(0.5, float(_config.get("reconnect_interval_ms", 2000)) / 1000.0)
		_reconnect_elapsed += delta
		if _reconnect_elapsed >= interval_sec:
			_reconnect_elapsed = 0.0
			connect_to_daemon()
		return
	_socket.poll()


func configure(config: Dictionary, metadata: Dictionary = {}) -> void:
	_config = config.duplicate(true)
	if not metadata.empty():
		_metadata = metadata.duplicate(true)


func is_connected_to_daemon() -> bool:
	return _state == "connected"


func get_state() -> String:
	return _state


func get_daemon_version() -> String:
	var payload = _hello_ack.get("payload", {})
	if payload is Dictionary:
		return str(payload.get("daemon_version", ""))
	return ""


func get_last_error() -> String:
	return _last_error


func is_loopback_host(host: String) -> bool:
	var normalized = host.strip_edges().to_lower()
	return normalized == "127.0.0.1" or normalized == "localhost" or normalized == "::1"


func build_connection_url() -> String:
	var host = str(_config.get("host", DEFAULT_HOST)).strip_edges()
	var port = int(_config.get("port", DEFAULT_PORT))
	return "ws://%s:%s" % [host, str(port)]


func connect_to_daemon(force_manual: bool = false) -> int:
	if force_manual:
		_manual_disconnect = false
		_reconnect_elapsed = 0.0
	if _state == "connecting" or _state == "handshaking" or _state == "connected":
		return OK
	var host = str(_config.get("host", DEFAULT_HOST)).strip_edges()
	if not is_loopback_host(host):
		_fail_connection("non-loopback host refused: %s" % host)
		return ERR_UNAUTHORIZED
	var port = int(_config.get("port", DEFAULT_PORT))
	if port < 1 or port > 65535:
		_fail_connection("invalid port: %s" % str(port))
		return ERR_INVALID_PARAMETER

	var url = build_connection_url()
	var err = _socket.connect_to_url(url)
	if err != OK:
		_fail_connection("connect_to_url failed: %s" % str(err))
		return err

	_hello_ack = {}
	_last_error = ""
	_transition_to_state("connecting", {"url": url})
	return OK


func disconnect_from_daemon(reason: String = "bridge_disconnect", manual: bool = true) -> void:
	if manual:
		_manual_disconnect = true
	if _state == "disconnected":
		return
	_last_close = {
		"code": 1000,
		"reason": reason,
		"clean": true,
	}
	_socket.disconnect_from_host(1000, reason)
	_hello_ack = {}
	_transition_to_state("disconnected", {"reason": reason})


func send_envelope(message_type: String, payload: Dictionary) -> int:
	if _state != "connected":
		return ERR_UNAVAILABLE
	var codec = _ensure_protocol_codec()
	if codec == null:
		return ERR_DOES_NOT_EXIST
	var env = codec.build_envelope(message_type, payload, DEFAULT_SCHEMA_VERSION)
	return _send_json_message(env)


func build_hello_envelope() -> Dictionary:
	var codec = _ensure_protocol_codec()
	var hello_payload = {
		"game_version": str(_metadata.get("game_version", "unknown")),
		"mod_version": str(_metadata.get("version", "1.0.0")),
		"schema_version": DEFAULT_SCHEMA_VERSION,
		"supported_protocol_versions": DEFAULT_SUPPORTED_VERSIONS.duplicate(),
	}
	return codec.build_envelope("hello", hello_payload, DEFAULT_SCHEMA_VERSION)


func validate_hello_ack(envelope: Dictionary) -> String:
	if str(envelope.get("type", "")) != "hello_ack":
		return "expected hello_ack envelope"
	if not (str(envelope.get("version", "")) in DEFAULT_SUPPORTED_VERSIONS):
		return "unsupported envelope version"
	if not envelope.has("payload") or not (envelope["payload"] is Dictionary):
		return "hello_ack payload must be an object"
	var payload = envelope["payload"]
	if not (str(payload.get("accepted_protocol_version", "")) in DEFAULT_SUPPORTED_VERSIONS):
		return "unsupported protocol version"
	if str(payload.get("accepted_schema_version", "")) != DEFAULT_SCHEMA_VERSION:
		return "unsupported schema version"
	if str(payload.get("daemon_version", "")) == "":
		return "missing daemon_version"
	if not payload.has("policy_mapping") or not (payload["policy_mapping"] is Dictionary):
		return "missing policy_mapping"
	return ""


func get_connection_snapshot() -> Dictionary:
	return {
		"state": _state,
		"url": build_connection_url(),
		"daemon_version": get_daemon_version(),
		"last_error": _last_error,
		"last_close": _last_close.duplicate(true),
	}


func _on_connection_established(_protocol: String = "") -> void:
	_transition_to_state("handshaking", {"url": build_connection_url()})
	var send_err = _send_json_message(build_hello_envelope())
	if send_err != OK:
		_fail_connection("failed to send hello: %s" % str(send_err))


func _on_connection_error() -> void:
	_fail_connection("connection failed")


func _on_connection_closed(was_clean: bool = false) -> void:
	var details = _last_close.duplicate(true)
	details["clean"] = was_clean
	_hello_ack = {}
	_transition_to_state("disconnected", details)
	emit_signal("daemon_disconnected", details)


func _on_server_close_request(code: int, reason: String) -> void:
	_last_close = {
		"code": code,
		"reason": reason,
		"clean": false,
	}


func _on_data_received() -> void:
	var peer = _socket.get_peer(1)
	if peer == null:
		_fail_connection("missing websocket peer")
		return
	var packet_text = peer.get_packet().get_string_from_utf8()
	var parsed = JSON.parse(packet_text)
	if parsed.error != OK or not (parsed.result is Dictionary):
		_fail_connection("malformed JSON envelope from agent")
		return
	var envelope = parsed.result
	if _state == "handshaking":
		_handle_hello_ack(envelope)
		return
	emit_signal("daemon_message", envelope.duplicate(true))


func _handle_hello_ack(envelope: Dictionary) -> void:
	var err = validate_hello_ack(envelope)
	if err != "":
		_last_close = {
			"code": 1002,
			"reason": err,
			"clean": false,
		}
		_socket.disconnect_from_host(1002, err)
		_fail_connection(err)
		return
	_hello_ack = envelope.duplicate(true)
	_reconnect_elapsed = 0.0
	_transition_to_state(
		"connected",
		{
			"url": build_connection_url(),
			"daemon_version": str(envelope["payload"]["daemon_version"]),
		}
	)
	emit_signal("handshake_completed", _hello_ack.duplicate(true))


func _send_json_message(message: Dictionary) -> int:
	var peer = _socket.get_peer(1)
	if peer == null:
		return ERR_DOES_NOT_EXIST
	peer.set_write_mode(WebSocketPeer.WRITE_MODE_TEXT)
	return peer.put_packet(to_json(message).to_utf8())


func _transition_to_state(state: String, details: Dictionary) -> void:
	_state = state
	emit_signal("connection_state_changed", state, details.duplicate(true))


func _fail_connection(reason: String) -> void:
	_last_error = reason
	var had_ack = not _hello_ack.empty()
	_hello_ack = {}
	_transition_to_state("disconnected", {"reason": reason})
	if had_ack:
		emit_signal("daemon_disconnected", {"reason": reason, "clean": false})
	else:
		emit_signal("handshake_failed", reason)


func _ensure_protocol_codec():
	if _protocol_codec == null:
		var base = get_script().resource_path.get_base_dir()
		var codec_script = load(base + "/ProtocolCodec.gd")
		if codec_script != null:
			_protocol_codec = codec_script.new()
	return _protocol_codec
