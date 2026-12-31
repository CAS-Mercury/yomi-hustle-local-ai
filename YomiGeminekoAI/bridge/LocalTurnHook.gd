extends Node

signal status_changed(snapshot)

# Local zero-dependency turn controller for Singleplayer matches only.
# Automatically disables itself in online multiplayer, lobby spectating, and replay mode.

const MATCH_LOG_DIR := "user://yomi_gemineko_ai_logs"

var _config = {}
var _game = null
var _game_connected = false
var _match_id = ""
var _turn_id = 0
var _match_ended = false
var _deferred_pending = false

var _observation_builder = null
var _legal_action_builder = null
var _decision_validator = null
var _action_applier = null
var _fallback_handler = null
var _identifier_factory = null
var _runtime_compatibility = null
var _combo_planner = null
var _policies = {}

var _turn_history = []
var _turn_decisions = {}
var _compatibility_signature = ""
var _status_snapshot = {
	"state": "waiting_for_game",
	"compatible": null,
	"match_id": "",
	"errors": [],
	"details": {},
	"match_ended": null,
}


func attach(config: Dictionary) -> void:
	_config = config.duplicate(true)
	var base = _get_script_dir()
	_observation_builder = load(base + "/ObservationBuilder.gd").new()
	_legal_action_builder = load(base + "/LegalActionBuilder.gd").new()
	_decision_validator = load(base + "/DecisionValidator.gd").new()
	_action_applier = load(base + "/ActionApplier.gd").new()
	_fallback_handler = load(base + "/FallbackHandler.gd").new()
	_identifier_factory = load(base + "/IdentifierFactory.gd").new()
	_runtime_compatibility = load(base + "/RuntimeCompatibility.gd").new()

	var policy_script = load(base + "/LocalPolicy.gd")
	var difficulty = str(_config.get("difficulty", "standard"))
	if policy_script != null and policy_script.can_instance():
		_policies = {
			"p1": policy_script.new(difficulty),
			"p2": policy_script.new(difficulty),
		}
		print("[YomiGeminekoAI] LocalPolicy compiled and ready")
	else:
		printerr("[YomiGeminekoAI] LocalPolicy.gd failed to compile; AI disabled.")
		_policies = {}

	var planner_script = load(base + "/ComboPlanner.gd")
	if planner_script != null and planner_script.can_instance():
		_combo_planner = planner_script.new()
		add_child(_combo_planner)
		_combo_planner.configure(bool(_config.get("combo_planner", true)), difficulty)
		print("[YomiGeminekoAI] ComboPlanner compiled and ready")
	else:
		printerr("[YomiGeminekoAI] ComboPlanner.gd failed to compile; combo planning disabled.")
		_combo_planner = null

	set_process(true)
	_publish_status("waiting_for_game", null, [], _base_details())


func update_config(config: Dictionary) -> void:
	_config = config.duplicate(true)
	var difficulty = str(_config.get("difficulty", "standard"))
	for pid in _policies.keys():
		if _policies[pid] != null and _policies[pid].has_method("configure"):
			_policies[pid].configure(difficulty)
	if _combo_planner != null and _combo_planner.has_method("configure"):
		_combo_planner.configure(bool(_config.get("combo_planner", true)), difficulty)

	var details = _status_snapshot.get("details", {}).duplicate(true)
	details["ai_mode"] = str(_config.get("ai_mode", "p2"))
	details["difficulty"] = difficulty
	_publish_status(
		str(_status_snapshot.get("state", "waiting_for_game")),
		_status_snapshot.get("compatible", null),
		_status_snapshot.get("errors", []),
		details,
		_status_snapshot.get("match_ended", null)
	)

	if _game_connected and _game != null and is_instance_valid(_game) and not _match_ended:
		_schedule_actionable_check()


func get_status() -> Dictionary:
	return _status_snapshot.duplicate(true)


func _process(_delta: float) -> void:
	if _game_connected:
		if not _has_global_game() or _game == null or not is_instance_valid(_game) or Global.current_game != _game:
			_detach_from_game()
		elif not _runtime_compatibility.is_singleplayer_safe(_game, get_tree().get_root()):
			_detach_from_game()
			_publish_status("multiplayer_disabled", false, [], _base_details())
		return

	if not _has_global_game():
		_publish_status("waiting_for_game", null, [], _base_details())
		return

	if _is_replay_mode():
		return

	var compatibility = _runtime_compatibility.check(
		Global.current_game,
		get_tree().get_root(),
		_config
	)
	var compat_state = str(compatibility.get("state", ""))
	if compat_state == "waiting_for_game":
		_publish_status("waiting_for_game", null, [], _base_details())
		return
	if compat_state == "multiplayer_disabled":
		_publish_status("multiplayer_disabled", false, [], _base_details())
		return
	if not bool(compatibility.get("compatible", false)):
		_publish_compatibility_failure(compatibility)
		return
	_attach_to_game(Global.current_game, compatibility)


func _is_replay_mode() -> bool:
	if "playback" in ReplayManager and bool(ReplayManager.playback):
		return true
	if _has_global_game() and _has_property(Global.current_game, "is_ghost") and bool(Global.current_game.is_ghost):
		return true
	return false


func _attach_to_game(game, compatibility: Dictionary) -> void:
	if _game_connected and _game == game:
		return

	_game = game
	_match_id = _identifier_factory.new_match_id("local")
	_turn_id = 0
	_match_ended = false
	_deferred_pending = false
	_compatibility_signature = ""
	_turn_history = []
	_turn_decisions = {}

	for pid in _policies.keys():
		if _policies[pid] != null and _policies[pid].has_method("reset_match"):
			_policies[pid].reset_match(_match_id)

	if _combo_planner != null and _combo_planner.has_method("reset_for_game"):
		_combo_planner.reset_for_game(_game)

	_game.connect("player_actionable", self, "_on_player_actionable")
	_game.connect("game_ended", self, "_on_game_ended")
	_game.connect("game_won", self, "_on_game_won")
	_game_connected = true

	var details = compatibility.get("details", {}).duplicate(true)
	details["ai_mode"] = str(_config.get("ai_mode", "p2"))
	details["difficulty"] = str(_config.get("difficulty", "standard"))
	details["turn_id"] = 0
	details["last_action"] = ""
	details["last_p1_action"] = ""
	details["last_p2_action"] = ""
	_publish_status("active", true, [], details)

	print("[YomiGeminekoAI] attached to singleplayer match %s" % _match_id)

	_schedule_actionable_check()


func _detach_from_game() -> void:
	if _game != null and is_instance_valid(_game):
		if _game.is_connected("player_actionable", self, "_on_player_actionable"):
			_game.disconnect("player_actionable", self, "_on_player_actionable")
		if _game.is_connected("game_ended", self, "_on_game_ended"):
			_game.disconnect("game_ended", self, "_on_game_ended")
		if _game.is_connected("game_won", self, "_on_game_won"):
			_game.disconnect("game_won", self, "_on_game_won")
	if _combo_planner != null and _combo_planner.has_method("cleanup"):
		_combo_planner.cleanup()
	_game = null
	_game_connected = false
	_match_ended = false
	_deferred_pending = false
	_turn_history = []
	_turn_decisions = {}
	_publish_status("waiting_for_game", null, [], _base_details())


func _on_player_actionable() -> void:
	_schedule_actionable_check()


func _schedule_actionable_check() -> void:
	if _deferred_pending or _game == null or _match_ended:
		return
	_deferred_pending = true
	call_deferred("_process_actionable_players")


func _process_actionable_players() -> void:
	_deferred_pending = false
	if _game == null or not is_instance_valid(_game) or _match_ended:
		return
	if not _runtime_compatibility.is_singleplayer_safe(_game, get_tree().get_root()):
		_detach_from_game()
		_publish_status("multiplayer_disabled", false, [], _base_details())
		return

	var ai_mode = str(_config.get("ai_mode", "p2")).to_lower()
	if ai_mode == "off":
		return
	if _policies.empty():
		return

	# Wait for game.gd's 2-frame turn handshake (both p1_turn and p2_turn true)
	# before acting; acting on frame 1 causes frame 2 to mark this fighter
	# busy_interrupt and reset state_interruptable = true on the same tick.
	if not (bool(_game.p1_turn) and bool(_game.p2_turn)):
		return

	_enrich_last_history_entry()

	var controlled = _get_controlled_players(ai_mode)
	var acted = false
	for player_id in controlled:
		var is_turn = bool(_game.p1_turn) if player_id == "p1" else bool(_game.p2_turn)
		if not is_turn:
			continue
		var fighter = _game.p1 if player_id == "p1" else _game.p2
		if fighter == null or not bool(fighter.state_interruptable):
			continue
		var action_buttons = _find_action_buttons(player_id)
		if action_buttons == null:
			continue

		var legal_actions = _legal_action_builder.build_legal_actions(_game, fighter, action_buttons)
		if legal_actions.empty():
			continue

		_turn_id += 1
		var observation = _observation_builder.build_observation(_game, fighter, _turn_history)
		var request = {
			"match_id": _match_id,
			"turn_id": _turn_id,
			"player_id": player_id,
			"observation": observation,
			"legal_actions": legal_actions,
		}

		var policy = _policies.get(player_id)
		if policy == null or not policy.has_method("decide"):
			continue
		var envelope = {}
		if _combo_planner != null and _combo_planner.has_method("plan_combo_turn"):
			envelope = _combo_planner.plan_combo_turn(
				_game, player_id, request, policy, _decision_validator, _action_applier
			)
		if (envelope is Dictionary) and not envelope.empty():
			if policy.has_method("record_external_choice"):
				policy.record_external_choice(
					str(envelope["payload"]["action"]),
					observation.get("tick", null)
				)
		else:
			envelope = policy.decide(request, _decision_validator)
		var validation_error = (
			_decision_validator.validate_decision(envelope, request)
			if (envelope is Dictionary) and not envelope.empty()
			else "empty_decision"
		)

		var chosen_action = ""
		var chosen_data = null
		var chosen_di = null
		var chosen_feint = false
		var chosen_notes = ""
		var was_fallback = false
		if validation_error == "":
			var payload: Dictionary = envelope["payload"]
			var apply_result = _action_applier.apply_decision(payload, fighter)
			if bool(apply_result.get("applied", false)):
				chosen_action = str(payload.get("action", ""))
				chosen_data = payload.get("data", null)
				var payload_extra = payload.get("extra", {})
				if payload_extra is Dictionary:
					chosen_di = payload_extra.get("di", null)
					chosen_feint = bool(payload_extra.get("feint", false))
				chosen_notes = str(payload.get("notes", ""))
				_fallback_handler.record_valid_decision(player_id, payload)
			else:
				validation_error = "apply_failed"

		if validation_error != "":
			was_fallback = true
			chosen_notes = validation_error
			var fallback_mode = str(_config.get("fallback_mode", "safe_continue"))
			var fallback_decision = _fallback_handler.choose_fallback(
				request, validation_error, fallback_mode
			)
			_action_applier.apply_decision(fallback_decision, fighter)
			chosen_action = str(fallback_decision.get("action", ""))
			chosen_data = fallback_decision.get("data", null)
			var fb_extra = fallback_decision.get("extra", {})
			if fb_extra is Dictionary:
				chosen_di = fb_extra.get("di", null)
				chosen_feint = bool(fb_extra.get("feint", false))

		var game_tick = int(_game.current_tick)
		_record_turn_decision(_turn_id, game_tick, player_id, chosen_action, was_fallback)
		_append_match_log_turn(
			observation,
			player_id,
			chosen_action,
			chosen_data,
			chosen_di,
			chosen_feint,
			was_fallback,
			chosen_notes
		)
		_update_ui_last_action(player_id, chosen_action)
		acted = true

		if _turn_id <= 2 or bool(_config.get("logging", {}).get("events", false)):
			print("[YomiGeminekoAI] T%d %s -> %s (fb=%s)" % [_turn_id, player_id, chosen_action, str(was_fallback)])

	if acted and ai_mode == "ai_vs_ai" and _game != null and is_instance_valid(_game) and not _match_ended:
		# Check on the next idle frame if the other AI side also became actionable.
		if (bool(_game.p1_turn) and bool(_game.p1.state_interruptable)) or (
			bool(_game.p2_turn) and bool(_game.p2.state_interruptable)
		):
			_schedule_actionable_check()


func _get_controlled_players(ai_mode: String) -> Array:
	if ai_mode == "p1":
		return ["p1"]
	if ai_mode == "ai_vs_ai":
		return ["p1", "p2"]
	if ai_mode == "p2":
		return ["p2"]
	return []


func _find_action_buttons(player_id: String):
	var node_name = "P1ActionButtons" if player_id == "p1" else "P2ActionButtons"
	return get_tree().get_root().find_node(node_name, true, false)


func _on_game_ended() -> void:
	if _match_ended:
		return
	_finalize_match(null)


func _on_game_won(winner) -> void:
	if _match_ended:
		return
	_finalize_match(winner)


func _finalize_match(winner_override) -> void:
	if _match_ended:
		return
	_match_ended = true
	var winner = _normalize_winner(winner_override)
	var payload = {
		"match_id": _match_id,
		"winner": winner,
		"total_turns": _turn_id,
	}
	_append_match_log_end(winner)
	_publish_status("match_ended", true, [], _status_snapshot.get("details", {}), payload)


func _normalize_winner(winner_override):
	if winner_override == 1 or str(winner_override).to_lower() == "p1":
		return "p1"
	if winner_override == 2 or str(winner_override).to_lower() == "p2":
		return "p2"
	if _game == null:
		return null
	var p1_hp = int(_game.p1.hp)
	var p2_hp = int(_game.p2.hp)
	if p1_hp > p2_hp:
		return "p1"
	if p2_hp > p1_hp:
		return "p2"
	return null


func _update_ui_last_action(player_id: String, action_name: String) -> void:
	var details = _status_snapshot.get("details", {}).duplicate(true)
	details["turn_id"] = _turn_id
	details["last_action"] = action_name
	details["last_actor"] = player_id
	if player_id == "p1":
		details["last_p1_action"] = action_name
	else:
		details["last_p2_action"] = action_name
	details["ai_mode"] = str(_config.get("ai_mode", "p2"))
	details["difficulty"] = str(_config.get("difficulty", "standard"))
	_publish_status(
		str(_status_snapshot.get("state", "active")),
		_status_snapshot.get("compatible", true),
		_status_snapshot.get("errors", []),
		details,
		_status_snapshot.get("match_ended", null)
	)


func _record_turn_decision(turn_id: int, game_tick: int, player_id: String, action_name: String, was_fallback: bool) -> void:
	var tick_key = str(game_tick)
	if not _turn_decisions.has(tick_key):
		_turn_decisions[tick_key] = {"turn_id": turn_id, "game_tick": game_tick}
	var entry = _turn_decisions[tick_key]
	entry[player_id + "_action"] = action_name
	entry[player_id + "_was_fallback"] = was_fallback

	if _game != null:
		var p1_pos = _game.p1.get_pos()
		var p2_pos = _game.p2.get_pos()
		entry["p1_hp"] = int(_game.p1.hp)
		entry["p2_hp"] = int(_game.p2.hp)
		entry["p1_pos"] = {"x": int(p1_pos.x), "y": int(p1_pos.y)}
		entry["p2_pos"] = {"x": int(p2_pos.x), "y": int(p2_pos.y)}

	var history_entry = {
		"turn_id": int(entry.get("turn_id", turn_id)),
		"game_tick": game_tick,
	}
	if entry.has("p1_action"):
		history_entry["p1_action"] = entry["p1_action"]
		history_entry["p1_was_fallback"] = entry.get("p1_was_fallback", false)
	if entry.has("p2_action"):
		history_entry["p2_action"] = entry["p2_action"]
		history_entry["p2_was_fallback"] = entry.get("p2_was_fallback", false)
	if entry.has("p1_hp"):
		history_entry["p1_hp"] = entry["p1_hp"]
		history_entry["p2_hp"] = entry["p2_hp"]
	if entry.has("p1_pos"):
		history_entry["p1_pos"] = entry["p1_pos"]
		history_entry["p2_pos"] = entry["p2_pos"]

	var found = false
	for i in range(_turn_history.size() - 1, -1, -1):
		if int(_turn_history[i].get("game_tick", -1)) == game_tick:
			_turn_history[i] = history_entry
			found = true
			break
	if not found:
		_turn_history.append(history_entry)
	_turn_history.sort_custom(self, "_sort_history_by_tick")


func _enrich_last_history_entry() -> void:
	if _turn_history.empty() or _game == null:
		return
	var last = _turn_history[_turn_history.size() - 1]
	if last.has("p1_hp_delta"):
		return
	var prev_p1_hp = int(last.get("p1_hp", int(_game.p1.hp)))
	var prev_p2_hp = int(last.get("p2_hp", int(_game.p2.hp)))
	var now_p1_hp = int(_game.p1.hp)
	var now_p2_hp = int(_game.p2.hp)
	last["p1_hp_delta"] = now_p1_hp - prev_p1_hp
	last["p2_hp_delta"] = now_p2_hp - prev_p2_hp
	last["p1_hp"] = now_p1_hp
	last["p2_hp"] = now_p2_hp
	var p1_pos = _game.p1.get_pos()
	var p2_pos = _game.p2.get_pos()
	last["p1_pos"] = {"x": int(p1_pos.x), "y": int(p1_pos.y)}
	last["p2_pos"] = {"x": int(p2_pos.x), "y": int(p2_pos.y)}


func _sort_history_by_tick(a: Dictionary, b: Dictionary) -> bool:
	return int(a.get("game_tick", 0)) < int(b.get("game_tick", 0))


func _base_details() -> Dictionary:
	return {
		"ai_mode": str(_config.get("ai_mode", "p2")),
		"difficulty": str(_config.get("difficulty", "standard")),
		"turn_id": _turn_id,
		"last_action": "",
		"last_p1_action": "",
		"last_p2_action": "",
	}


func _publish_compatibility_failure(compatibility: Dictionary) -> void:
	var errors = compatibility.get("errors", [])
	var details = compatibility.get("details", {}).duplicate(true)
	details["ai_mode"] = str(_config.get("ai_mode", "p2"))
	details["difficulty"] = str(_config.get("difficulty", "standard"))
	var signature = to_json({"errors": errors, "details": details})
	_publish_status("compatibility_failed", false, errors, details)
	if signature == _compatibility_signature:
		return
	_compatibility_signature = signature
	for error_message in errors:
		printerr("[YomiGeminekoAI] compatibility check failed: %s" % error_message)


func _publish_status(
	state: String,
	compatible,
	errors: Array,
	details: Dictionary,
	match_ended_payload = null
) -> void:
	var next_snapshot = {
		"state": state,
		"compatible": compatible,
		"match_id": _match_id,
		"errors": errors.duplicate(true),
		"details": details.duplicate(true),
		"match_ended": (
			match_ended_payload.duplicate(true)
			if match_ended_payload is Dictionary
			else match_ended_payload
		),
	}
	if to_json(next_snapshot) == to_json(_status_snapshot):
		return
	_status_snapshot = next_snapshot
	emit_signal("status_changed", get_status())


func _has_global_game() -> bool:
	if not ("current_game" in Global):
		return false
	var g = Global.current_game
	return g != null and is_instance_valid(g)


func _ensure_match_log_dir() -> bool:
	var dir = Directory.new()
	if dir.dir_exists(MATCH_LOG_DIR):
		return true
	return dir.make_dir_recursive(MATCH_LOG_DIR) == OK


func _append_match_log_line(entry: Dictionary) -> void:
	if not bool(_config.get("save_match_log", false)):
		return
	if _match_id == "":
		return
	if not _ensure_match_log_dir():
		return
	var path = MATCH_LOG_DIR + "/" + _match_id + ".jsonl"
	var file = File.new()
	var err = OK
	if file.file_exists(path):
		err = file.open(path, File.READ_WRITE)
		if err == OK:
			file.seek_end()
	else:
		err = file.open(path, File.WRITE)
	if err != OK:
		return
	file.store_line(to_json(entry))
	file.close()


func _append_match_log_turn(
	observation: Dictionary,
	player_id: String,
	action_name: String,
	data,
	di,
	feint: bool,
	was_fallback: bool,
	notes: String
) -> void:
	if not bool(_config.get("save_match_log", false)):
		return
	var fighters = observation.get("fighters", [])
	var p1 = {}
	var p2 = {}
	if fighters is Array:
		for f in fighters:
			if f is Dictionary:
				var fid = str(f.get("id", "")).to_lower()
				if fid == "p1":
					p1 = f
				elif fid == "p2":
					p2 = f
	var entry = {
		"event": "turn",
		"turn_id": _turn_id,
		"tick": int(observation.get("tick", 0)),
		"player_id": player_id,
		"difficulty": str(_config.get("difficulty", "standard")),
		"p1_char": str(p1.get("character", "")),
		"p2_char": str(p2.get("character", "")),
		"p1_hp": int(p1.get("hp", 0)),
		"p2_hp": int(p2.get("hp", 0)),
		"p1_pos": p1.get("position", {"x": 0, "y": 0}),
		"p2_pos": p2.get("position", {"x": 0, "y": 0}),
		"action": action_name,
		"data": data,
		"di": di,
		"feint": feint,
		"was_fallback": was_fallback,
		"notes": notes,
	}
	_append_match_log_line(entry)


func _append_match_log_end(winner) -> void:
	if not bool(_config.get("save_match_log", false)):
		return
	var p1_hp = 0
	var p2_hp = 0
	var end_tick = 0
	if _game != null and is_instance_valid(_game):
		p1_hp = int(_game.p1.hp)
		p2_hp = int(_game.p2.hp)
		end_tick = int(_game.current_tick)
	_append_match_log_line({
		"event": "match_ended",
		"match_id": _match_id,
		"winner": winner,
		"total_turns": _turn_id,
		"end_tick": end_tick,
		"p1_hp": p1_hp,
		"p2_hp": p2_hp,
	})


func _has_property(target, property_name: String) -> bool:
	if target == null or not target.has_method("get_property_list"):
		return false
	for property_data in target.get_property_list():
		if str(property_data.get("name", "")) == property_name:
			return true
	return false


func _get_script_dir() -> String:
	return get_script().resource_path.get_base_dir()
