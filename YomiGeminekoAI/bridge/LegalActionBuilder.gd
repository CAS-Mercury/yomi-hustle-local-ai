extends Reference

# Reads the action-button UI state to enumerate all legal actions for a fighter.


func build_legal_actions(game, fighter, action_buttons) -> Array:
	var result = []

	# Refresh button visibility from current game state
	action_buttons.update_buttons(false)

	for button in action_buttons.buttons:
		if button == null:
			continue
		if not button.visible:
			continue
		if button.disabled:
			continue

		var action_entry = {
			"action": str(button.action_name),
			"label": _get_button_label(button),
			"payload_spec": _build_payload_spec(button),
			"supports": {
				"di": true,
				"feint": _supports_feint(button, fighter),
				"reverse": _supports_reverse(button),
				"prediction": _supports_prediction(button),
			},
		}
		var prediction_spec = _build_prediction_spec(button)
		if prediction_spec != null:
			action_entry["prediction_spec"] = prediction_spec
		result.append(action_entry)

	return result


func _get_button_label(button) -> String:
	if button.state != null and button.state.has("title"):
		return str(button.state.title)
	return str(button.action_name)


func _supports_feint(button, fighter) -> bool:
	if button.state == null:
		return false
	if not button.state.has_method("can_feint"):
		return false
	if not bool(button.state.can_feint()):
		return false
	if fighter == null:
		return false
	if "feints" in fighter and int(fighter.feints) > 0:
		return true
	return false


func _supports_reverse(button) -> bool:
	if button.has_method("is_reversible"):
		return bool(button.is_reversible())
	if "reversible" in button:
		return bool(button.reversible)
	return false


func _build_payload_spec(button) -> Dictionary:
	var data_node = _read_property(button, "data_node", null)
	if data_node == null:
		return {}

	var properties = {}
	var required = []
	for child in _data_children(data_node):
		var field_name = str(_read_property(child, "name", ""))
		if field_name == "":
			continue
		var descriptor = _build_field_descriptor(child)
		if descriptor.empty():
			continue
		properties[field_name] = descriptor
		if bool(_read_property(child, "required", true)):
			required.append(field_name)

	if properties.empty():
		return {}

	var payload_spec = {
		"type": "object",
		"additionalProperties": false,
		"properties": properties,
	}
	if not required.empty():
		payload_spec["required"] = required
	return payload_spec


func _supports_prediction(button) -> bool:
	var explicit_support = _read_property(button, "supports_prediction", null)
	if explicit_support != null:
		return bool(explicit_support)
	var state = _read_property(button, "state", null)
	if state != null:
		var state_support = _read_property(state, "supports_prediction", null)
		if state_support != null:
			return bool(state_support)
	return (
		_read_property(button, "prediction_spec", null) is Dictionary
		or _read_property(state, "prediction_spec", null) is Dictionary
	)


func _build_prediction_spec(button):
	var direct_spec = _read_property(button, "prediction_spec", null)
	if direct_spec is Dictionary:
		return direct_spec.duplicate(true)
	var state = _read_property(button, "state", null)
	var state_spec = _read_property(state, "prediction_spec", null)
	if state_spec is Dictionary:
		return state_spec.duplicate(true)
	if _supports_prediction(button):
		return {
			"type": "object",
			"additionalProperties": false,
			"required": ["horizon"],
			"properties": {
				"horizon": {
					"type": "integer",
					"minimum": 1,
					"maximum": 3,
					"default": 1,
					"semantic_hint": "prediction_horizon_turns",
				},
				"opponent_action": {
					"type": "string",
					"default": "",
					"semantic_hint": "predicted_opponent_action",
				},
				"confidence": {
					"type": "string",
					"enum": ["low", "medium", "high"],
					"default": "medium",
					"semantic_hint": "prediction_confidence",
				},
			},
		}
	return null


func _data_children(data_node) -> Array:
	if data_node == null:
		return []
	if data_node is Dictionary:
		var children = data_node.get("children", [])
		return children if children is Array else []
	if data_node.has_method("get_children"):
		return data_node.get_children()
	return []


func _build_field_descriptor(child) -> Dictionary:
	var inline_schema = _read_property(child, "schema", null)
	if inline_schema is Dictionary:
		return inline_schema.duplicate(true)

	var kind = str(_read_property(child, "kind", _classify_data_child(child))).to_lower()
	var semantic_hint = _read_property(child, "semantic_hint", null)

	if kind == "slider":
		var slider_descriptor = {
			"type": "integer",
			"minimum": int(_read_property(child, "minimum", _read_property(child, "min", 0))),
			"maximum": int(_read_property(child, "maximum", _read_property(child, "max", 100))),
			"default": int(_read_property(child, "default", _read_property(child, "minimum", _read_property(child, "min", 0)))),
			"ui_kind": "slider",
		}
		if semantic_hint != null:
			slider_descriptor["semantic_hint"] = str(semantic_hint)
		return slider_descriptor

	# CountOption nodes (e.g. Geyser Charge): get_data() returns {"count": int}
	if kind == "count":
		var min_val = int(_read_property(child, "min_value", 1))
		var max_val = int(_read_property(child, "max_value", 1))
		var count_descriptor = {
			"type": "object",
			"additionalProperties": false,
			"required": ["count"],
			"ui_kind": "count",
			"properties": {
				"count": {
					"type": "integer",
					"minimum": min_val,
					"maximum": max_val,
					"default": min_val,
				},
			},
		}
		if semantic_hint != null:
			count_descriptor["semantic_hint"] = str(semantic_hint)
		return count_descriptor

	# HorizSlider nodes (e.g. Robot DriveJump Height, LOIC Delay): get_data() returns {"x": int}
	if kind == "horiz_slider":
		var min_val = int(_read_property(child, "min_value", 0))
		var max_val = int(_read_property(child, "max_value", 100))
		var def_val = min_val
		if child is Node and child.has_node("Direction"):
			var dir_slider = child.get_node("Direction")
			min_val = int(round(float(_read_property(dir_slider, "min_value", min_val))))
			max_val = int(round(float(_read_property(dir_slider, "max_value", max_val))))
			def_val = int(round(float(_read_property(dir_slider, "value", min_val))))
		elif not bool(_read_property(child, "centered", true)):
			min_val = 0
		if max_val < min_val:
			max_val = min_val
		if def_val < min_val or def_val > max_val:
			def_val = min_val
		var hslider_descriptor = {
			"type": "object",
			"additionalProperties": false,
			"required": ["x"],
			"ui_kind": "horiz_slider",
			"properties": {
				"x": {
					"type": "integer",
					"minimum": min_val,
					"maximum": max_val,
					"default": def_val,
				},
			},
		}
		if semantic_hint != null:
			hslider_descriptor["semantic_hint"] = str(semantic_hint)
		return hslider_descriptor

	# 8Way nodes (e.g. LOIC Dir, Missile Direction, GunThrow, Grab, Roll, TechRoll):
	# get_data() returns {"x": int(-1..1), "y": int(-1..1)}.
	if kind == "8way_xy":
		var dir_map = {
			"NW": Vector2(-1, -1),
			"N": Vector2(0, -1),
			"NE": Vector2(1, -1),
			"W": Vector2(-1, 0),
			"Neutral": Vector2(0, 0),
			"E": Vector2(1, 0),
			"SW": Vector2(-1, 1),
			"S": Vector2(0, 1),
			"SE": Vector2(1, 1),
		}
		var enabled_vecs = []
		var def_vec = null
		if child is Node and child.has_method("get_buttons"):
			for btn in child.call("get_buttons"):
				if btn == null or bool(_read_property(btn, "disabled", false)):
					continue
				var bname = str(_read_property(btn, "name", ""))
				if not dir_map.has(bname):
					continue
				var v = dir_map[bname]
				enabled_vecs.append(v)
				if def_vec == null and bool(_read_property(btn, "pressed", false)):
					def_vec = v
		if enabled_vecs.empty():
			for dname in dir_map.keys():
				if bool(_read_property(child, dname, false)):
					enabled_vecs.append(dir_map[dname])
		var min_x = -1
		var max_x = 1
		var min_y = -1
		var max_y = 1
		var def_x = 0
		var def_y = 0
		if not enabled_vecs.empty():
			min_x = int(enabled_vecs[0].x)
			max_x = int(enabled_vecs[0].x)
			min_y = int(enabled_vecs[0].y)
			max_y = int(enabled_vecs[0].y)
			for v in enabled_vecs:
				if int(v.x) < min_x:
					min_x = int(v.x)
				if int(v.x) > max_x:
					max_x = int(v.x)
				if int(v.y) < min_y:
					min_y = int(v.y)
				if int(v.y) > max_y:
					max_y = int(v.y)
			if def_vec != null:
				def_x = int(def_vec.x)
				def_y = int(def_vec.y)
			else:
				def_x = int(enabled_vecs[0].x)
				def_y = int(enabled_vecs[0].y)
		var eightway_descriptor = {
			"type": "object",
			"additionalProperties": false,
			"required": ["x", "y"],
			"ui_kind": "xy",
			"properties": {
				"x": {
					"type": "integer",
					"minimum": min_x,
					"maximum": max_x,
					"default": def_x,
				},
				"y": {
					"type": "integer",
					"minimum": min_y,
					"maximum": max_y,
					"default": def_y,
				},
			},
		}
		if semantic_hint != null:
			eightway_descriptor["semantic_hint"] = str(semantic_hint)
		return eightway_descriptor

	# OptionButton nodes (e.g. Ninja QuickSlash Attack): get_data() returns {"id": int, "name": String}
	if kind == "option" and child is Object and child.has_method("get_item_count") and child.has_method("get_item_text"):
		var item_count = int(child.call("get_item_count"))
		var enabled_ids = []
		var option_names = []
		var min_id = 0
		var max_id = 0
		for i in range(item_count):
			if child.has_method("is_item_disabled") and bool(child.call("is_item_disabled", i)):
				continue
			var item_id = int(i)
			var item_text = str(child.call("get_item_text", i))
			if enabled_ids.empty():
				min_id = item_id
				max_id = item_id
			else:
				if item_id < min_id:
					min_id = item_id
				if item_id > max_id:
					max_id = item_id
			enabled_ids.append(item_id)
			option_names.append(item_text)
		var sel_id = int(_read_property(child, "selected", min_id))
		if not enabled_ids.empty() and enabled_ids.find(sel_id) == -1:
			sel_id = int(enabled_ids[0])
		var def_name = ""
		if sel_id >= 0 and sel_id < item_count:
			def_name = str(child.call("get_item_text", sel_id))
		elif not option_names.empty():
			def_name = str(option_names[0])
		var id_prop = {
			"type": "integer",
			"minimum": min_id,
			"maximum": max_id,
			"default": sel_id,
		}
		if not enabled_ids.empty():
			id_prop["enum"] = enabled_ids
		var name_prop = {
			"type": "string",
			"default": def_name,
		}
		if not option_names.empty():
			name_prop["enum"] = option_names
		var opt_btn_descriptor = {
			"type": "object",
			"additionalProperties": false,
			"required": ["id", "name"],
			"ui_kind": "option_button",
			"properties": {
				"id": id_prop,
				"name": name_prop,
			},
		}
		if semantic_hint != null:
			opt_btn_descriptor["semantic_hint"] = str(semantic_hint)
		return opt_btn_descriptor

	if kind == "option" or kind == "enum":
		var choices = _coerce_array(_read_property(child, "choices", []))
		var option_descriptor = {
			"type": "string",
			"default": str(_read_property(child, "default", choices[0] if not choices.empty() else "")),
			"ui_kind": "enum",
		}
		if not choices.empty():
			option_descriptor["enum"] = choices
		if semantic_hint != null:
			option_descriptor["semantic_hint"] = str(semantic_hint)
		return option_descriptor

	if kind == "check" or kind == "checkbox":
		var checkbox_descriptor = {
			"type": "boolean",
			"default": bool(_read_property(child, "default", false)),
			"ui_kind": "checkbox",
		}
		if semantic_hint != null:
			checkbox_descriptor["semantic_hint"] = str(semantic_hint)
		return checkbox_descriptor

	if kind == "8way" or kind == "direction" or kind == "direction8":
		var direction_choices = _coerce_array(
			_read_property(
				child,
				"choices",
				["neutral", "up", "down", "forward", "back", "up_forward", "up_back", "down_forward", "down_back"]
			)
		)
		var direction_descriptor = {
			"type": "direction",
			"enum": direction_choices,
			"default": str(_read_property(child, "default", direction_choices[0] if not direction_choices.empty() else "neutral")),
			"ui_kind": "direction8",
		}
		if semantic_hint != null:
			direction_descriptor["semantic_hint"] = str(semantic_hint)
		return direction_descriptor

	if kind == "xy_plot" or kind == "xy" or kind == "vector2":
		# XYPlot nodes use panel_radius and PERCENT_MAX to produce integer
		# percentage values in [-100, 100]. Detect this for proper bounds.
		var pct_max = int(_read_property(child, "PERCENT_MAX", 0))
		if pct_max <= 0:
			pct_max = 100  # XYPlot default
		var has_panel_radius = _read_property(child, "panel_radius", null) != null
		if has_panel_radius:
			# Real XYPlot: produces integer percentages via as_percentage_int_vec()
			var default_val = _read_property(child, "default_value", null)
			var default_x = 0
			var default_y = 0
			if default_val != null and default_val is Vector2:
				default_x = int(default_val.x * pct_max)
				default_y = int(default_val.y * pct_max)
			var xy_descriptor = {
				"type": "object",
				"additionalProperties": false,
				"required": ["x", "y"],
				"ui_kind": "xy",
				"properties": {
					"x": {
						"type": "integer",
						"minimum": -pct_max,
						"maximum": pct_max,
						"default": default_x,
					},
					"y": {
						"type": "integer",
						"minimum": -pct_max,
						"maximum": pct_max,
						"default": default_y,
					},
				},
			}
			if semantic_hint != null:
				xy_descriptor["semantic_hint"] = str(semantic_hint)
			return xy_descriptor
		# Fallback: generic xy from explicit bounds
		var x_bounds = _coerce_dictionary(_read_property(child, "x", {}))
		var y_bounds = _coerce_dictionary(_read_property(child, "y", {}))
		var xy_descriptor = {
			"type": "object",
			"additionalProperties": false,
			"required": ["x", "y"],
			"ui_kind": "xy",
			"properties": {
				"x": {
					"type": "number",
					"minimum": float(x_bounds.get("minimum", x_bounds.get("min", 0.0))),
					"maximum": float(x_bounds.get("maximum", x_bounds.get("max", 0.0))),
					"default": float(x_bounds.get("default", x_bounds.get("minimum", x_bounds.get("min", 0.0)))),
				},
				"y": {
					"type": "number",
					"minimum": float(y_bounds.get("minimum", y_bounds.get("min", 0.0))),
					"maximum": float(y_bounds.get("maximum", y_bounds.get("max", 0.0))),
					"default": float(y_bounds.get("default", y_bounds.get("minimum", y_bounds.get("min", 0.0)))),
				},
			},
		}
		if semantic_hint != null:
			xy_descriptor["semantic_hint"] = str(semantic_hint)
		return xy_descriptor

	return {}


func _classify_data_child(child) -> String:
	var class_name_lower = str(child.get_class()).to_lower() if child != null and child.has_method("get_class") else ""
	var child_name = str(_read_property(child, "name", "")).to_lower()
	if class_name_lower.find("slider") != -1:
		return "slider"
	if class_name_lower.find("option") != -1:
		return "option"
	if class_name_lower.find("check") != -1:
		return "check"
	if child_name.find("8way") != -1:
		return "8way"
	if child_name.find("xy") != -1 or child_name.find("plot") != -1:
		return "xy_plot"
	# Detect XYPlot instances by characteristic properties (panel_radius, value_float)
	# or by directional child names (e.g. Geyser's "Direction" node is an XYPlot)
	if _read_property(child, "panel_radius", null) != null:
		return "xy_plot"
	# Detect HorizSlider instances (VBoxContainer with centered + $Direction HSlider)
	# These produce {"x": int} from get_data() (e.g. Robot DriveJump Height, LOIC Delay)
	if _read_property(child, "centered", null) != null or (child is Node and child.has_node("Direction")):
		return "horiz_slider"
	# Detect 8Way instances (Control with consider_facing + Neutral)
	# These produce {"x": int(-1..1), "y": int(-1..1)} from get_data()
	if _read_property(child, "consider_facing", null) != null and _read_property(child, "Neutral", null) != null:
		return "8way_xy"
	if child_name.find("direction") != -1 or child_name.find("dir") != -1:
		return "xy_plot"
	# Detect CountOption instances (VBoxContainer with min_value/max_value/HSlider)
	# These produce {"count": int} from get_data()
	if _read_property(child, "min_value", null) != null and _read_property(child, "max_value", null) != null:
		return "count"
	return "unknown"


func _read_property(subject, property_name: String, default_value):
	if subject == null:
		return default_value
	if subject is Dictionary:
		return subject.get(property_name, default_value)
	if subject is Object:
		for property_info in subject.get_property_list():
			if str(property_info.get("name", "")) == property_name:
				return subject.get(property_name)
	return default_value


func _coerce_array(value) -> Array:
	return value if value is Array else []


func _coerce_dictionary(value) -> Dictionary:
	return value if value is Dictionary else {}
