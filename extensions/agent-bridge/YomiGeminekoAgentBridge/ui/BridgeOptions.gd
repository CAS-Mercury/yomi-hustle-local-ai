extends CanvasLayer

signal config_changed(updated_config)
signal reconnect_requested()
signal copy_mcp_requested()
signal open_kit_requested()

const MODE_OPTIONS := [
	{"id": "off", "label": "Off"},
	{"id": "p2", "label": "P2"},
	{"id": "p1", "label": "P1"},
	{"id": "ai_vs_ai", "label": "AIvAI"},
]

const TIMEOUT_OPTIONS := [
	{"id": "wait", "label": "Wait"},
	{"id": "fallback", "label": "Fallback"},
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
var _feedback_label: Label = null
var _warning_label: Label = null
var _mode_buttons = {}
var _timeout_buttons = {}


func _ready() -> void:
	layer = 121
	_build_ui()
	_refresh_ui()


func _unhandled_input(event) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.scancode == KEY_F9:
		_on_toggle_pressed()


func configure(config: Dictionary) -> void:
	_config = config.duplicate(true)
	_refresh_ui()


func update_runtime_snapshot(snapshot: Dictionary) -> void:
	_runtime_snapshot = snapshot.duplicate(true)
	_refresh_ui()


func _build_ui() -> void:
	_panel = PanelContainer.new()
	_panel.name = "GeminekoAgentBridgePanel"
	_panel.anchor_left = 0.0
	_panel.anchor_top = 0.0
	_panel.margin_left = 4
	_panel.margin_top = 28
	_panel.rect_scale = Vector2(0.68, 0.68)
	_panel.mouse_filter = Control.MOUSE_FILTER_PASS

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.10, 0.14, 0.80)
	style.border_color = Color(0.28, 0.72, 0.92, 0.85)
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
	_dot.color = Color(0.95, 0.74, 0.25, 1.0)
	header.add_child(_dot)

	_title_label = Label.new()
	_title_label.text = "Agent Bridge: P2 (18765)"
	_title_label.add_color_override("font_color", Color(0.94, 0.97, 1.0, 1.0))
	header.add_child(_title_label)

	_toggle_btn = Button.new()
	_toggle_btn.text = "[F9]"
	_toggle_btn.flat = true
	_toggle_btn.focus_mode = Control.FOCUS_NONE
	_toggle_btn.add_color_override("font_color", Color(0.68, 0.86, 0.98, 1.0))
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
	mode_lbl.rect_min_size = Vector2(56, 0)
	mode_lbl.add_color_override("font_color", Color(0.84, 0.88, 0.94, 1.0))
	mode_row.add_child(mode_lbl)
	for opt in MODE_OPTIONS:
		var btn = Button.new()
		btn.text = str(opt["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.toggle_mode = true
		btn.connect("pressed", self, "_on_mode_selected", [str(opt["id"])])
		mode_row.add_child(btn)
		_mode_buttons[str(opt["id"])] = btn

	var timeout_row = HBoxContainer.new()
	timeout_row.add_constant_override("separation", 4)
	_detail_box.add_child(timeout_row)
	var timeout_lbl = Label.new()
	timeout_lbl.text = "Timeout:"
	timeout_lbl.rect_min_size = Vector2(56, 0)
	timeout_lbl.add_color_override("font_color", Color(0.84, 0.88, 0.94, 1.0))
	timeout_row.add_child(timeout_lbl)
	for opt in TIMEOUT_OPTIONS:
		var btn = Button.new()
		btn.text = str(opt["label"])
		btn.focus_mode = Control.FOCUS_NONE
		btn.toggle_mode = true
		btn.connect("pressed", self, "_on_timeout_selected", [str(opt["id"])])
		timeout_row.add_child(btn)
		_timeout_buttons[str(opt["id"])] = btn

	var reconnect_btn = Button.new()
	reconnect_btn.text = "Reconnect"
	reconnect_btn.focus_mode = Control.FOCUS_NONE
	reconnect_btn.connect("pressed", self, "_on_reconnect_pressed")
	timeout_row.add_child(reconnect_btn)

	var kit_row = HBoxContainer.new()
	kit_row.add_constant_override("separation", 4)
	_detail_box.add_child(kit_row)
	var kit_lbl = Label.new()
	kit_lbl.text = "Kit:"
	kit_lbl.rect_min_size = Vector2(56, 0)
	kit_lbl.add_color_override("font_color", Color(0.84, 0.88, 0.94, 1.0))
	kit_row.add_child(kit_lbl)

	var copy_mcp_btn = Button.new()
	copy_mcp_btn.text = "Copy MCP"
	copy_mcp_btn.focus_mode = Control.FOCUS_NONE
	copy_mcp_btn.connect("pressed", self, "_on_copy_mcp_pressed")
	kit_row.add_child(copy_mcp_btn)

	var open_kit_btn = Button.new()
	open_kit_btn.text = "Open Kit"
	open_kit_btn.focus_mode = Control.FOCUS_NONE
	open_kit_btn.connect("pressed", self, "_on_open_kit_pressed")
	kit_row.add_child(open_kit_btn)

	_detail_label = Label.new()
	_detail_label.text = ""
	_detail_label.add_color_override("font_color", Color(0.80, 0.87, 0.94, 1.0))
	_detail_box.add_child(_detail_label)

	_feedback_label = Label.new()
	_feedback_label.text = ""
	_feedback_label.visible = false
	_feedback_label.add_color_override("font_color", Color(0.45, 0.94, 0.78, 1.0))
	_detail_box.add_child(_feedback_label)

	_warning_label = Label.new()
	_warning_label.text = ""
	_warning_label.visible = false
	_warning_label.add_color_override("font_color", Color(1.0, 0.82, 0.25, 1.0))
	_detail_box.add_child(_warning_label)


func _on_toggle_pressed() -> void:
	_expanded = not _expanded
	if _detail_box != null:
		_detail_box.visible = _expanded
	_refresh_ui()


func _on_mode_selected(mode_id: String) -> void:
	_config["ai_mode"] = mode_id
	emit_signal("config_changed", _config.duplicate(true))
	_refresh_ui()


func _on_timeout_selected(timeout_id: String) -> void:
	_config["timeout_behavior"] = timeout_id
	emit_signal("config_changed", _config.duplicate(true))
	_refresh_ui()


func _on_reconnect_pressed() -> void:
	emit_signal("reconnect_requested")


func _on_copy_mcp_pressed() -> void:
	emit_signal("copy_mcp_requested")


func _on_open_kit_pressed() -> void:
	emit_signal("open_kit_requested")


func show_feedback(message: String, is_error: bool = false) -> void:
	if _feedback_label == null:
		return
	_feedback_label.text = message
	_feedback_label.visible = message != ""
	if is_error:
		_feedback_label.add_color_override("font_color", Color(1.0, 0.48, 0.44, 1.0))
	else:
		_feedback_label.add_color_override("font_color", Color(0.45, 0.94, 0.78, 1.0))


func _refresh_ui() -> void:
	if _title_label == null:
		return
	var mode = str(_config.get("ai_mode", "p2")).to_lower()
	var timeout_mode = str(_config.get("timeout_behavior", "wait")).to_lower()
	var port = int(_config.get("port", 18765))
	var state = str(_runtime_snapshot.get("state", "waiting_for_game"))
	var details = _runtime_snapshot.get("details", {})
	if not (details is Dictionary):
		details = {}
	var conn_state = str(details.get("conn_state", "disconnected"))
	var endpoint = str(details.get("endpoint", "ws://127.0.0.1:%s" % str(port)))
	var daemon_ver = str(details.get("daemon_version", ""))
	var turn_id = int(details.get("turn_id", 0))
	var last_action = str(details.get("last_action", ""))
	var last_actor = str(details.get("last_actor", ""))
	var warning = str(details.get("conflict_warning", ""))

	for mid in _mode_buttons.keys():
		_mode_buttons[mid].set_pressed_no_signal(mid == mode)
	for tid in _timeout_buttons.keys():
		_timeout_buttons[tid].set_pressed_no_signal(tid == timeout_mode)

	var mode_label = mode.to_upper()
	if mode == "ai_vs_ai":
		mode_label = "AIvAI"

	if state == "multiplayer_disabled":
		_dot.color = Color(0.95, 0.30, 0.30, 1.0)
		_title_label.text = "Agent Bridge: Multiplayer Disabled"
	elif warning != "":
		_dot.color = Color(0.98, 0.38, 0.30, 1.0)
		_title_label.text = "Agent Bridge: %s (CONFLICT)" % mode_label
	elif mode == "off":
		_dot.color = Color(0.55, 0.58, 0.65, 1.0)
		_title_label.text = "Agent Bridge: Off"
	elif conn_state == "connected":
		_dot.color = Color(0.25, 0.90, 0.52, 1.0)
		if last_action != "":
			_title_label.text = "Agent Bridge: %s -> %s" % [last_actor.to_upper(), last_action]
		else:
			_title_label.text = "Agent Bridge: %s (Connected:%s)" % [mode_label, str(port)]
	else:
		_dot.color = Color(0.95, 0.74, 0.25, 1.0)
		_title_label.text = "Agent Bridge: %s (Waiting:%s)" % [mode_label, str(port)]

	if _detail_label != null:
		var lines = []
		lines.append("Endpoint: %s (%s)" % [endpoint, conn_state])
		if daemon_ver != "":
			lines.append("Agent: %s" % daemon_ver)
		lines.append("Match state: %s | Turn: %s" % [state, str(turn_id)])
		if last_action != "":
			lines.append("Last: %s -> %s" % [last_actor.to_upper(), last_action])
		_detail_label.text = PoolStringArray(lines).join("\n")

	if _warning_label != null:
		_warning_label.visible = warning != ""
		_warning_label.text = warning
