extends Node

const USER_CONFIG_PATH := "user://yomi_gemineko_ai_config.json"
const VALID_AI_MODES := ["off", "p2", "p1", "ai_vs_ai"]
const VALID_DIFFICULTIES := ["casual", "standard", "brutal"]

var turn_hook: Node = null
var options_ui: CanvasLayer = null
var mod_config = {}


func _init(_mod_loader = null) -> void:
	pass


func _ready() -> void:
	var base_dir = _script_base_dir()
	var defaults = _load_json_document(base_dir + "/config/default_config.json")
	var user_overrides = _load_json_document(USER_CONFIG_PATH, true)
	mod_config = _normalize_config(defaults, user_overrides)

	var turn_hook_script = load(base_dir + "/bridge/LocalTurnHook.gd")
	if turn_hook_script == null:
		printerr("[YomiGeminekoAI] failed to load LocalTurnHook.gd")
		return
	turn_hook = turn_hook_script.new()
	add_child(turn_hook)
	turn_hook.connect("status_changed", self, "_on_turn_hook_status_changed")
	turn_hook.attach(mod_config)

	var ui_script = load(base_dir + "/ui/ModOptions.gd")
	if ui_script != null:
		options_ui = ui_script.new()
		add_child(options_ui)
		options_ui.configure(mod_config)
		options_ui.connect("config_changed", self, "_on_config_changed")
		options_ui.update_runtime_snapshot(turn_hook.get_status())

	print("[YomiGeminekoAI] ready (mode=%s, difficulty=%s, combo_planner=%s)" % [
		str(mod_config["ai_mode"]),
		str(mod_config["difficulty"]),
		str(mod_config["combo_planner"]),
	])


func _on_turn_hook_status_changed(snapshot: Dictionary) -> void:
	if options_ui != null:
		options_ui.update_runtime_snapshot(snapshot)


func _on_config_changed(updated_config: Dictionary) -> void:
	mod_config = _normalize_config(mod_config, updated_config)
	_save_user_config(mod_config)
	if turn_hook != null and turn_hook.has_method("update_config"):
		turn_hook.update_config(mod_config)


func _normalize_config(defaults: Dictionary, overrides: Dictionary) -> Dictionary:
	var merged = {
		"ai_mode": "p2",
		"difficulty": "standard",
		"combo_planner": true,
		"save_match_log": false,
		"fallback_mode": "safe_continue",
		"logging": {
			"events": false,
		},
	}

	if defaults.has("ai_mode"):
		var dm = str(defaults["ai_mode"]).strip_edges().to_lower()
		if VALID_AI_MODES.find(dm) != -1:
			merged["ai_mode"] = dm
	if defaults.has("difficulty"):
		var dd = str(defaults["difficulty"]).strip_edges().to_lower()
		if VALID_DIFFICULTIES.find(dd) != -1:
			merged["difficulty"] = dd
	if defaults.has("combo_planner"):
		merged["combo_planner"] = bool(defaults["combo_planner"])
	if defaults.has("save_match_log"):
		merged["save_match_log"] = bool(defaults["save_match_log"])
	if defaults.has("fallback_mode"):
		merged["fallback_mode"] = str(defaults["fallback_mode"])
	if defaults.has("logging") and (defaults["logging"] is Dictionary):
		merged["logging"]["events"] = bool(defaults["logging"].get("events", false))

	if overrides.has("ai_mode"):
		var om = str(overrides["ai_mode"]).strip_edges().to_lower()
		if VALID_AI_MODES.find(om) != -1:
			merged["ai_mode"] = om
	if overrides.has("difficulty"):
		var od = str(overrides["difficulty"]).strip_edges().to_lower()
		if VALID_DIFFICULTIES.find(od) != -1:
			merged["difficulty"] = od
	if overrides.has("combo_planner"):
		merged["combo_planner"] = bool(overrides["combo_planner"])
	if overrides.has("save_match_log"):
		merged["save_match_log"] = bool(overrides["save_match_log"])

	return merged


func _load_json_document(path: String, optional: bool = false) -> Dictionary:
	var file = File.new()
	if not file.file_exists(path):
		if not optional:
			printerr("[YomiGeminekoAI] missing JSON document: %s" % path)
		return {}
	if file.open(path, File.READ) != OK:
		if not optional:
			printerr("[YomiGeminekoAI] failed to open %s" % path)
		return {}
	var raw_text = file.get_as_text()
	file.close()
	var parsed = JSON.parse(raw_text)
	if parsed.error != OK or not (parsed.result is Dictionary):
		if not optional:
			printerr("[YomiGeminekoAI] failed to parse JSON in %s" % path)
		return {}
	return parsed.result


func _save_user_config(config: Dictionary) -> void:
	var file = File.new()
	if file.open(USER_CONFIG_PATH, File.WRITE) != OK:
		printerr("[YomiGeminekoAI] failed to save user config to %s" % USER_CONFIG_PATH)
		return
	var payload = {
		"ai_mode": str(config.get("ai_mode", "p2")),
		"difficulty": str(config.get("difficulty", "standard")),
		"combo_planner": bool(config.get("combo_planner", true)),
		"save_match_log": bool(config.get("save_match_log", false)),
	}
	file.store_string(JSON.print(payload, "  "))
	file.close()


func _script_base_dir() -> String:
	return get_script().resource_path.get_base_dir()
