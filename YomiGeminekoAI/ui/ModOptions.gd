extends CanvasLayer

signal config_changed(updated_config)

const MODE_OPTIONS := [
	{"id": "off", "label": "Off"},
	{"id": "p2", "label": "P2"},
	{"id": "p1", "label": "P1"},
	{"id": "ai_vs_ai", "label": "AIvAI"},
]

const DIFF_OPTIONS := [
	{"id": "casual", "label": "Casual"},
	{"id": "standard", "label": "Standard"},
	{"id": "brutal", "label": "Brutal"},
]

var _config = {}
var _runtime_snapshot = {}
var _expanded = false

var _panel: PanelContainer = null
var _dot: ColorRect = null
var _title_label: Label = null
var _toggle_btn: Button = null
var _detail_box: VBoxContainer = null
var _detail_label: Label = null
var _mode_buttons = {}
var _diff_buttons = {}
var _combo_buttons = {}
var _log_buttons = {}


func _ready() -> void:
	layer = 120
	_build_ui()
	_refresh_ui()


func _unhandled_input(event) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.scancode == KEY_F8:
		_on_toggle_pressed()


func configure(config: Dictionary) -> void:
	_config = config.duplicate(true)
	_refresh_ui()


func update_runtime_snapshot(snapshot: Dictionary) -> void:
	_runtime_snapshot = snapshot.duplicate(true)
	_refresh_ui()


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "GeminekoLocalAIPanel"
	_panel.anchor_left = 0.0
	_panel.anchor_top = 0.0
	_panel.margin_left = 4
	_panel.margin_top = 2
	_panel.rect_scale = Vector2(0.68, 0.68)
	_panel.mouse_filter = Control.MOUSE_FILTER_PASS

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.07, 0.14, 0.78)
	style.border_color = Color(0.58, 0.44, 0.96, 0.85)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	_panel.add_stylebox_override("panel", style)
	add_child(_panel)

	var root_vbox = VBoxContainer.new()
	root_vbox.add_constant_override("separation", 4)
	_panel.add_child(root_vbox)

	var header = HBoxContainer.new()
	header.add_constant_override("separation", 6)
	root_vbox.add_child(header)

	_dot = ColorRect.new()
	_dot.rect_min_size = Vector2(10, 10)
	_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dot.color = Color(0.25, 0.90, 0.52, 1.0)
	header.add_child(_dot)

	_title_label = Label.new()
	_title_label.text = "Local AI: P2 (Standard)"
	_title_label.add_color_override("font_color", Color(0.96, 0.95, 1.0, 1.0))
	header.add_child(_title_label)

	_toggle_btn = Button.new()
	_toggle_btn.text = "[F8]"
	_toggle_btn.flat = true
	_toggle_btn.focus_mode = Control.FOCUS_NONE
	_toggle_btn.add_color_override("font_color", Color(0.75, 0.72, 0.95, 1.0))
	_toggle_btn.connect("pressed", self, "_on_toggle_pressed")
	header.add_child(_toggle_btn)

	_detail_box = VBoxContainer.new()
	_detail_box.visible = false
	_detail_box.add_constant_override("separation", 4)
	root_vbox.add_child(_detail_box)

	var mode_row = HBoxContainer.new()
	mode_row.add_constant_override("separation", 4)
	_detail_box.add_child(mode_row)
	var mode_lbl = Label.new()
	mode_lbl.text = "Mode:"
	mode_lbl.rect_min_size = Vector2(40, 0)
	mode_lbl.add_color_override("font_color", Color(0.84, 0.84, 0.92, 1.0))
	mode_row.add_child(mode_lbl)
	for opt in MODE_OPTIONS:
		var btn = Button.new()
		btn.text = str(opt["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.toggle_mode = true
		btn.connect("pressed", self, "_on_mode_selected", [str(opt["id"])])
		mode_row.add_child(btn)
		_mode_buttons[str(opt["id"])] = btn

	var diff_row = HBoxContainer.new()
	diff_row.add_constant_override("separation", 4)
	_detail_box.add_child(diff_row)
	var diff_lbl = Label.new()
	diff_lbl.text = "Diff:"
	diff_lbl.rect_min_size = Vector2(40, 0)
	diff_lbl.add_color_override("font_color", Color(0.84, 0.84, 0.92, 1.0))
	diff_row.add_child(diff_lbl)
	for opt in DIFF_OPTIONS:
		var btn = Button.new()
		btn.text = str(opt["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.toggle_mode = true
		btn.connect("pressed", self, "_on_diff_selected", [str(opt["id"])])
		diff_row.add_child(btn)
		_diff_buttons[str(opt["id"])] = btn

	var combo_row = HBoxContainer.new()
	combo_row.add_constant_override("separation", 4)
	_detail_box.add_child(combo_row)
	var combo_lbl = Label.new()
	combo_lbl.text = "Combo:"
	combo_lbl.rect_min_size = Vector2(40, 0)
	combo_lbl.add_color_override("font_color", Color(0.84, 0.84, 0.92, 1.0))
	combo_row.add_child(combo_lbl)
	for opt in [{"id": "off", "label": "Off", "val": false}, {"id": "on", "label": "On", "val": true}]:
		var btn = Button.new()
		btn.text = str(opt["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.toggle_mode = true
		btn.connect("pressed", self, "_on_combo_selected", [bool(opt["val"])])
		combo_row.add_child(btn)
		_combo_buttons[str(opt["id"])] = btn

	var log_row = HBoxContainer.new()
	log_row.add_constant_override("separation", 4)
	_detail_box.add_child(log_row)
	var log_lbl = Label.new()
	log_lbl.text = "Log:"
	log_lbl.rect_min_size = Vector2(40, 0)
	log_lbl.add_color_override("font_color", Color(0.84, 0.84, 0.92, 1.0))
	log_row.add_child(log_lbl)
	for opt in [{"id": "off", "label": "Off", "val": false}, {"id": "on", "label": "On", "val": true}]:
		var btn = Button.new()
		btn.text = str(opt["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.toggle_mode = true
		btn.connect("pressed", self, "_on_log_selected", [bool(opt["val"])])
		log_row.add_child(btn)
		_log_buttons[str(opt["id"])] = btn

	_detail_label = Label.new()
	_detail_label.text = ""
	_detail_label.add_color_override("font_color", Color(0.84, 0.84, 0.92, 1.0))
	_detail_box.add_child(_detail_label)


func _on_toggle_pressed() -> void:
	_expanded = not _expanded
	if _detail_box != null:
		_detail_box.visible = _expanded


func _on_mode_selected(mode_id: String) -> void:
	_config["ai_mode"] = mode_id
	_refresh_ui()
	emit_signal("config_changed", _config.duplicate(true))


func _on_diff_selected(diff_id: String) -> void:
	_config["difficulty"] = diff_id
	_refresh_ui()
	emit_signal("config_changed", _config.duplicate(true))


func _on_combo_selected(enabled: bool) -> void:
	_config["combo_planner"] = enabled
	_refresh_ui()
	emit_signal("config_changed", _config.duplicate(true))


func _on_log_selected(enabled: bool) -> void:
	_config["save_match_log"] = enabled
	_refresh_ui()
	emit_signal("config_changed", _config.duplicate(true))


func _mode_label(mode_id: String) -> String:
	for opt in MODE_OPTIONS:
		if str(opt["id"]) == mode_id:
			return str(opt["label"])
	return "P2"


func _diff_label(diff_id: String) -> String:
	for opt in DIFF_OPTIONS:
		if str(opt["id"]) == diff_id:
			return str(opt["label"])
	return "Standard"


func _refresh_ui() -> void:
	if _title_label == null or _dot == null:
		return

	var ai_mode = str(_config.get("ai_mode", "p2")).to_lower()
	var difficulty = str(_config.get("difficulty", "standard")).to_lower()
	var rt_state = str(_runtime_snapshot.get("state", "waiting_for_game"))
	var rt_details = _runtime_snapshot.get("details", {})
	if not (rt_details is Dictionary):
		rt_details = {}
	var turn_id = int(rt_details.get("turn_id", 0))
	var last_actor = str(rt_details.get("last_actor", "")).to_upper()
	var last_action = str(rt_details.get("last_action", ""))
	var last_p1 = str(rt_details.get("last_p1_action", ""))
	var last_p2 = str(rt_details.get("last_p2_action", ""))

	for mode_id in _mode_buttons.keys():
		var active = (mode_id == ai_mode)
		var btn: Button = _mode_buttons[mode_id]
		btn.set_pressed_no_signal(active)
		btn.add_color_override("font_color", Color(1.0, 0.95, 0.55, 1.0) if active else Color(0.82, 0.82, 0.90, 1.0))

	for diff_id in _diff_buttons.keys():
		var active = (diff_id == difficulty)
		var btn: Button = _diff_buttons[diff_id]
		btn.set_pressed_no_signal(active)
		btn.add_color_override("font_color", Color(0.55, 0.98, 0.72, 1.0) if active else Color(0.82, 0.82, 0.90, 1.0))

	var combo_enabled = bool(_config.get("combo_planner", true))
	for combo_id in _combo_buttons.keys():
		var active = (combo_id == "on") if combo_enabled else (combo_id == "off")
		var btn: Button = _combo_buttons[combo_id]
		btn.set_pressed_no_signal(active)
		btn.add_color_override("font_color", Color(1.0, 0.72, 0.40, 1.0) if active else Color(0.82, 0.82, 0.90, 1.0))

	var save_log = bool(_config.get("save_match_log", false))
	for log_id in _log_buttons.keys():
		var active = (log_id == "on") if save_log else (log_id == "off")
		var btn: Button = _log_buttons[log_id]
		btn.set_pressed_no_signal(active)
		btn.add_color_override("font_color", Color(0.55, 0.85, 1.0, 1.0) if active else Color(0.82, 0.82, 0.90, 1.0))

	if rt_state == "multiplayer_disabled":
		_dot.color = Color(0.95, 0.30, 0.35, 1.0)
		_title_label.text = "Local AI: Online (Disabled)"
	elif ai_mode == "off":
		_dot.color = Color(0.60, 0.60, 0.68, 1.0)
		_title_label.text = "Local AI: Off"
	elif rt_state == "compatibility_failed":
		_dot.color = Color(0.98, 0.55, 0.20, 1.0)
		_title_label.text = "Local AI: Menu"
	elif rt_state == "active":
		_dot.color = Color(0.25, 0.90, 0.52, 1.0)
		if last_action != "" and last_actor != "":
			_title_label.text = "Local AI: %s -> %s" % [last_actor, last_action]
		else:
			_title_label.text = "Local AI: %s (%s)" % [_mode_label(ai_mode), _diff_label(difficulty)]
	elif rt_state == "match_ended":
		_dot.color = Color(0.45, 0.78, 0.98, 1.0)
		_title_label.text = "Local AI: GG"
	else:
		_dot.color = Color(0.25, 0.90, 0.52, 1.0)
		_title_label.text = "Local AI: %s (%s)" % [_mode_label(ai_mode), _diff_label(difficulty)]

	var lines = [
		"Match: %s | Turn: %d" % [rt_state, turn_id],
	]
	if last_p1 != "":
		lines.append("Last P1 Move: %s" % last_p1)
	if last_p2 != "":
		lines.append("Last P2 Move: %s" % last_p2)
	var rt_errors = _runtime_snapshot.get("errors", [])
	if (rt_errors is Array) and not rt_errors.empty():
		lines.append("Compat: %s" % str(rt_errors[0]))
	lines.append("Singleplayer only (disabled online)")
	_detail_label.text = PoolStringArray(lines).join("\n")
