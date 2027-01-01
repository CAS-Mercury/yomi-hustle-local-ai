extends Node

const USER_CONFIG_PATH := "user://yomi_gemineko_agent_bridge_config.json"
const VALID_AI_MODES := ["off", "p2", "p1", "ai_vs_ai"]
const VALID_TIMEOUT_BEHAVIORS := ["wait", "fallback"]

var bridge_client: Node = null
var turn_hook: Node = null
var options_ui: CanvasLayer = null
var kit_exporter = null
var mod_config = {}
var mod_metadata = {}


func _init(_mod_loader = null) -> void:
	pass


func _ready() -> void:
	var base_dir = _script_base_dir()
	mod_metadata = _load_json_document(base_dir + "/_metadata")
	var defaults = _load_json_document(base_dir + "/config/default_config.json")
	var user_overrides = _load_json_document(USER_CONFIG_PATH, true)
	mod_config = _normalize_config(defaults, user_overrides)

	var client_script = load(base_dir + "/bridge/BridgeClient.gd")
	var hook_script = load(base_dir + "/bridge/BridgeTurnHook.gd")
	if client_script == null or hook_script == null:
		printerr("[YomiGeminekoAgentBridge] failed to load bridge scripts")
		return

	bridge_client = client_script.new()
	add_child(bridge_client)
	bridge_client.configure(mod_config, mod_metadata)

	turn_hook = hook_script.new()
	add_child(turn_hook)
	turn_hook.connect("status_changed", self, "_on_turn_hook_status_changed")
	turn_hook.attach(mod_config, bridge_client)

	var exporter_script = load(base_dir + "/bridge/KitExporter.gd")
	if exporter_script != null:
		kit_exporter = exporter_script.new()
		var export_res = kit_exporter.ensure_exported(base_dir, mod_config, false)
		if bool(export_res.get("ok", false)):
			print("[YomiGeminekoAgentBridge] kit ready at %s" % str(export_res.get("kit_dir", "")))
		else:
			printerr("[YomiGeminekoAgentBridge] kit export warning: %s" % str(export_res.get("error", "")))

	var ui_script = load(base_dir + "/ui/BridgeOptions.gd")
	if ui_script != null:
		options_ui = ui_script.new()
		add_child(options_ui)
		options_ui.configure(mod_config)
		options_ui.connect("config_changed", self, "_on_config_changed")
		options_ui.connect("reconnect_requested", self, "_on_reconnect_requested")
		options_ui.connect("copy_mcp_requested", self, "_on_copy_mcp_requested")
		options_ui.connect("open_kit_requested", self, "_on_open_kit_requested")
		options_ui.update_runtime_snapshot(turn_hook.get_status())

	if str(mod_config.get("ai_mode", "p2")) != "off":
		bridge_client.connect_to_daemon()

	print("[YomiGeminekoAgentBridge] ready (mode=%s, endpoint=ws://%s:%s)" % [
		str(mod_config["ai_mode"]),
		str(mod_config["host"]),
		str(mod_config["port"]),
	])


func _on_turn_hook_status_changed(snapshot: Dictionary) -> void:
	if options_ui != null:
		options_ui.update_runtime_snapshot(snapshot)


func _on_config_changed(updated_config: Dictionary) -> void:
	mod_config = _normalize_config(mod_config, updated_config)
	_save_user_config(mod_config)
	if bridge_client != null:
		bridge_client.configure(mod_config, mod_metadata)
		if str(mod_config["ai_mode"]) == "off":
			bridge_client.disconnect_from_daemon("mode_off", true)
		else:
			bridge_client.connect_to_daemon(true)
	if turn_hook != null and turn_hook.has_method("update_config"):
		turn_hook.update_config(mod_config)
	if kit_exporter != null:
		kit_exporter.ensure_exported(_script_base_dir(), mod_config, false)


func _on_reconnect_requested() -> void:
	if bridge_client == null:
		return
	bridge_client.disconnect_from_daemon("manual_reconnect", false)
	bridge_client.connect_to_daemon(true)


func _on_copy_mcp_requested() -> void:
	if kit_exporter == null:
		if options_ui != null:
			options_ui.show_feedback("Kit exporter unavailable", true)
		return
	var res = kit_exporter.ensure_exported(_script_base_dir(), mod_config, false)
	if bool(res.get("ok", false)):
		OS.set_clipboard(str(res.get("mcp_json", "")))
		if options_ui != null:
			options_ui.show_feedback("Copied MCP JSON (port %s, %s)" % [str(res.get("port", "")), str(res.get("side", ""))], false)
	else:
		if options_ui != null:
			options_ui.show_feedback(str(res.get("error", "Export failed")), true)


func _on_open_kit_requested() -> void:
	if kit_exporter == null:
		if options_ui != null:
			options_ui.show_feedback("Kit exporter unavailable", true)
		return
	var res = kit_exporter.ensure_exported(_script_base_dir(), mod_config, false)
	if bool(res.get("ok", false)):
		OS.shell_open(kit_exporter.get_shell_open_path(str(res.get("kit_dir", ""))))
		if options_ui != null:
			options_ui.show_feedback("Opened kit folder", false)
	else:
		if options_ui != null:
			options_ui.show_feedback(str(res.get("error", "Export failed")), true)


func _normalize_config(defaults: Dictionary, overrides: Dictionary) -> Dictionary:
	var merged = {
		"ai_mode": "p2",
		"host": "127.0.0.1",
		"port": 18765,
		"timeout_ms": 120000,
		"timeout_behavior": "wait",
		"auto_reconnect": true,
		"reconnect_interval_ms": 2000,
		"fallback_mode": "safe_continue",
		"logging": {
			"events": false,
		},
	}

	_apply_config_layer(merged, defaults)
	_apply_config_layer(merged, overrides)
	return merged


func _apply_config_layer(target: Dictionary, layer: Dictionary) -> void:
	if layer.has("ai_mode"):
		var mode = str(layer["ai_mode"]).strip_edges().to_lower()
		if VALID_AI_MODES.find(mode) != -1:
			target["ai_mode"] = mode
	if layer.has("host"):
		var host = str(layer["host"]).strip_edges().to_lower()
		if host == "127.0.0.1" or host == "localhost" or host == "::1":
			target["host"] = host
	if layer.has("port"):
		var port = int(layer["port"])
		if port >= 1 and port <= 65535:
			target["port"] = port
	if layer.has("timeout_ms"):
		target["timeout_ms"] = max(1000, int(layer["timeout_ms"]))
	if layer.has("timeout_behavior"):
		var tb = str(layer["timeout_behavior"]).strip_edges().to_lower()
		if VALID_TIMEOUT_BEHAVIORS.find(tb) != -1:
			target["timeout_behavior"] = tb
	if layer.has("auto_reconnect"):
		target["auto_reconnect"] = bool(layer["auto_reconnect"])
	if layer.has("reconnect_interval_ms"):
		target["reconnect_interval_ms"] = max(500, int(layer["reconnect_interval_ms"]))
	if layer.has("fallback_mode"):
		target["fallback_mode"] = str(layer["fallback_mode"])
	if layer.has("logging") and (layer["logging"] is Dictionary):
		target["logging"]["events"] = bool(layer["logging"].get("events", false))


func _load_json_document(path: String, optional: bool = false) -> Dictionary:
	var file = File.new()
	if not file.file_exists(path):
		if not optional:
			printerr("[YomiGeminekoAgentBridge] missing JSON document: %s" % path)
		return {}
	if file.open(path, File.READ) != OK:
		if not optional:
			printerr("[YomiGeminekoAgentBridge] failed to open %s" % path)
		return {}
	var raw_text = file.get_as_text()
	file.close()
	var parsed = JSON.parse(raw_text)
	if parsed.error != OK or not (parsed.result is Dictionary):
		if not optional:
			printerr("[YomiGeminekoAgentBridge] failed to parse JSON in %s" % path)
		return {}
	return parsed.result


func _save_user_config(config: Dictionary) -> void:
	var file = File.new()
	if file.open(USER_CONFIG_PATH, File.WRITE) != OK:
		printerr("[YomiGeminekoAgentBridge] failed to save user config to %s" % USER_CONFIG_PATH)
		return
	var payload = {
		"ai_mode": str(config.get("ai_mode", "p2")),
		"host": str(config.get("host", "127.0.0.1")),
		"port": int(config.get("port", 18765)),
		"timeout_behavior": str(config.get("timeout_behavior", "wait")),
	}
	file.store_string(JSON.print(payload, "  "))
	file.close()


func _script_base_dir() -> String:
	return get_script().resource_path.get_base_dir()
