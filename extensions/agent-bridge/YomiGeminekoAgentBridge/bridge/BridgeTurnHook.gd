extends Node

signal status_changed(snapshot)

# Optional localhost-only external agent turn hook for Singleplayer matches only.
# Automatically disables itself in online multiplayer, lobby spectating, and replay mode.

var _config = {}
var _client = null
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

var _pending_requests = {}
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


func attach(config: Dictionary, bridge_client) -> void:
	_config = config.duplicate(true)
	_client = bridge_client
	var base = _get_script_dir()
	_observation_builder = load(base + "/ObservationBuilder.gd").new()
	_legal_action_builder = load(base + "/LegalActionBuilder.gd").new()
	_decision_validator = load(base + "/DecisionValidator.gd").new()
	_action_applier = load(base + "/ActionApplier.gd").new()
	_fallback_handler = load(base + "/FallbackHandler.gd").new()
	_identifier_factory = load(base + "/IdentifierFactory.gd").new()
	_runtime_compatibility = load(base + "/RuntimeCompatibility.gd").new()

	if _client != null:
		_client.connect("connection_state_changed", self, "_on_connection_state_changed")
		_client.connect("handshake_completed", self, "_on_handshake_completed")
		_client.connect("daemon_message", self, "_on_daemon_message")
		_client.connect("daemon_disconnected", self, "_on_daemon_disconnected")

	set_process(true)
	_publish_status("waiting_for_game", null, [], _base_details())


func update_config(config: Dictionary) -> void:
	var prev_mode = str(_config.get("ai_mode", "p2")).to_lower()
	_config = config.duplicate(true)
	var next_mode = str(_config.get("ai_mode", "p2")).to_lower()
	if prev_mode != next_mode:
		_pending_requests.clear()
	_refresh_status_details()
	if _game_connected and _game != null and is_instance_valid(_game) and not _match_ended:
		if next_mode != "off" and _is_agent_connected():
			_schedule_actionable_check()


func get_status() -> Dictionary:
	return _status_snapshot.duplicate(true)


func _process(_delta: float) -> void:
	if _game_connected:
		if not _has_global_game() or _game == null or not is_instance_valid(_game) or Global.current_game != _game:
			_detach_from_game()
			return
		if not _runtime_compatibility.is_singleplayer_safe(_game, get_tree().get_root()):
			_detach_from_game()
			_publish_status("multiplayer_disabled", false, [], _base_details())
			return
		_check_pending_timeouts()
		_refresh_conflict_status()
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


func _is_agent_connected() -> bool:
	return _client != null and _client.is_connected_to_daemon()


func _attach_to_game(game, compatibility: Dictionary) -> void:
	if _game_connected and _game == game:
		return

	_game = game
	_match_id = _identifier_factory.new_match_id("agent")
	_turn_id = 0
	_match_ended = false
	_deferred_pending = false
	_compatibility_signature = ""
	_pending_requests.clear()
	_turn_history = []
	_turn_decisions = {}

	_game.connect("player_actionable", self, "_on_player_actionable")
	_game.connect("game_ended", self, "_on_game_ended")
	_game.connect("game_won", self, "_on_game_won")
	_game_connected = true

	var details = _base_details()
	var compat_details = compatibility.get("details", {})
	if compat_details is Dictionary:
		for k in compat_details.keys():
			details[k] = compat_details[k]
	_publish_status("active", true, [], details)

	print("[YomiGeminekoAgentBridge] attached to singleplayer match %s" % _match_id)
	_schedule_actionable_check()


func _detach_from_game() -> void:
	if _game != null and is_instance_valid(_game):
		if _game.is_connected("player_actionable", self, "_on_player_actionable"):
			_game.disconnect("player_actionable", self, "_on_player_actionable")
		if _game.is_connected("game_ended", self, "_on_game_ended"):
			_game.disconnect("game_ended", self, "_on_game_ended")
		if _game.is_connected("game_won", self, "_on_game_won"):
			_game.disconnect("game_won", self, "_on_game_won")
	_game = null
	_game_connected = false
	_match_ended = false
	_deferred_pending = false
	_pending_requests.clear()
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
	if not _is_agent_connected():
		return
	if not (bool(_game.p1_turn) and bool(_game.p2_turn)):
		return

	_enrich_last_history_entry()

	var game_tick = int(_game.current_tick)
	var controlled = _get_controlled_players(ai_mode)
	var timeout_ms = max(1000, int(_config.get("timeout_ms", 120000)))
	for player_id in controlled:
		var is_turn = bool(_game.p1_turn) if player_id == "p1" else bool(_game.p2_turn)
		if not is_turn:
			continue
		var fighter = _game.p1 if player_id == "p1" else _game.p2
		if fighter == null or not bool(fighter.state_interruptable):
			continue
		if _pending_requests.has(player_id):
			var existing = _pending_requests[player_id]
			if str(existing.get("match_id", "")) == _match_id and int(existing.get("game_tick", -1)) == game_tick:
				continue
			_pending_requests.erase(player_id)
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
		var send_err = _client.send_envelope("decision_request", request)
		if send_err != OK:
			printerr("[YomiGeminekoAgentBridge] failed to send decision_request: %s" % str(send_err))
			continue

		_pending_requests[player_id] = {
			"match_id": _match_id,
			"turn_id": _turn_id,
			"player_id": player_id,
			"game_tick": game_tick,
			"request": request,
			"deadline_msec": OS.get_ticks_msec() + timeout_ms,
		}
		_refresh_status_details()
		if _turn_id <= 2 or bool(_config.get("logging", {}).get("events", false)):
			print("[YomiGeminekoAgentBridge] sent T%d %s (legal=%d)" % [_turn_id, player_id, legal_actions.size()])


func _on_connection_state_changed(_state: String, _details: Dictionary) -> void:
	_refresh_status_details()


func _on_handshake_completed(_hello_ack: Dictionary) -> void:
	_refresh_status_details()
	if _game_connected and _game != null and is_instance_valid(_game) and not _match_ended:
		_schedule_actionable_check()


func _on_daemon_disconnected(_details: Dictionary) -> void:
	_pending_requests.clear()
	_refresh_status_details()


func _on_daemon_message(envelope: Dictionary) -> void:
	var msg_type = str(envelope.get("type", ""))
	if msg_type != "action_decision" and msg_type != "decision":
		return
	if _game == null or not is_instance_valid(_game) or _match_ended:
		return
	var payload = envelope.get("payload", {})
	if not (payload is Dictionary):
		return
	var player_id = str(payload.get("player_id", "")).to_lower()
	if not _pending_requests.has(player_id):
		return
	var pending = _pending_requests[player_id]
	if str(payload.get("match_id", "")) != str(pending.get("match_id", "")):
		return
	if int(payload.get("turn_id", -1)) != int(pending.get("turn_id", -2)):
		return

	var fighter = _game.p1 if player_id == "p1" else _game.p2
	if fighter == null or not bool(fighter.state_interruptable):
		_pending_requests.erase(player_id)
		return

	var request = pending["request"]
	var validation_error = _decision_validator.validate_decision(envelope, request)
	var chosen_action = ""
	var was_fallback = false
	var timeout_behavior = str(_config.get("timeout_behavior", "wait")).to_lower()

	if validation_error == "":
		var apply_result = _action_applier.apply_decision(payload, fighter)
		if bool(apply_result.get("applied", false)):
			chosen_action = str(payload.get("action", ""))
			_fallback_handler.record_valid_decision(player_id, payload)
		else:
			validation_error = "apply_failed"

	if validation_error != "":
		if timeout_behavior == "fallback":
			was_fallback = true
			var fallback_mode = str(_config.get("fallback_mode", "safe_continue"))
			var fallback_decision = _fallback_handler.choose_fallback(request, validation_error, fallback_mode)
			_action_applier.apply_decision(fallback_decision, fighter)
			chosen_action = str(fallback_decision.get("action", ""))
		else:
			printerr("[YomiGeminekoAgentBridge] invalid decision for T%d %s: %s (waiting for retry)" % [
				int(pending["turn_id"]),
				player_id,
				validation_error,
			])
			return

	var game_tick = int(_game.current_tick)
	_pending_requests.erase(player_id)
	_record_turn_decision(int(pending["turn_id"]), game_tick, player_id, chosen_action, was_fallback)
	_update_ui_last_action(player_id, chosen_action)

	if _turn_id <= 2 or bool(_config.get("logging", {}).get("events", false)):
		print("[YomiGeminekoAgentBridge] applied T%d %s -> %s (fb=%s)" % [
			int(pending["turn_id"]),
			player_id,
			chosen_action,
			str(was_fallback),
		])

	var ai_mode = str(_config.get("ai_mode", "p2")).to_lower()
	if ai_mode == "ai_vs_ai" and _game != null and is_instance_valid(_game) and not _match_ended:
		_schedule_actionable_check()


func _check_pending_timeouts() -> void:
	if _pending_requests.empty() or _game == null or not is_instance_valid(_game) or _match_ended:
		return
	var now_msec = OS.get_ticks_msec()
	var timeout_behavior = str(_config.get("timeout_behavior", "wait")).to_lower()
	var timeout_ms = max(1000, int(_config.get("timeout_ms", 120000)))
	var expired_players = []
	for player_id in _pending_requests.keys():
		var pending = _pending_requests[player_id]
		if now_msec >= int(pending.get("deadline_msec", now_msec + 1)):
			expired_players.append(player_id)

	for player_id in expired_players:
		var pending = _pending_requests[player_id]
		if timeout_behavior != "fallback":
			pending["deadline_msec"] = now_msec + timeout_ms
			continue
		var fighter = _game.p1 if player_id == "p1" else _game.p2
		var chosen_action = ""
		if fighter != null and bool(fighter.state_interruptable):
			var fallback_mode = str(_config.get("fallback_mode", "safe_continue"))
			var fallback_decision = _fallback_handler.choose_fallback(
				pending["request"],
				"decision_timeout",
				fallback_mode
			)
			_action_applier.apply_decision(fallback_decision, fighter)
			chosen_action = str(fallback_decision.get("action", ""))
		_pending_requests.erase(player_id)
		_record_turn_decision(int(pending["turn_id"]), int(_game.current_tick), player_id, chosen_action, true)
		_update_ui_last_action(player_id, chosen_action)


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
	_pending_requests.clear()
	var winner = _normalize_winner(winner_override)
	var payload = {
		"match_id": _match_id,
		"winner": winner,
		"total_turns": _turn_id,
	}
	if _is_agent_connected():
		_client.send_envelope("match_ended", payload)
	_publish_status("match_ended", true, [], _base_details(), payload)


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


func _detect_local_ai_conflict(ai_mode: String) -> String:
	if ai_mode == "off":
		return ""
	var root = get_tree().get_root()
	if root == null:
		return ""
	var local_ai_node = _find_node_with_mod_config(root)
	if local_ai_node == null:
		return ""
	var other_cfg = local_ai_node.mod_config
	if not (other_cfg is Dictionary):
		return ""
	var other_mode = str(other_cfg.get("ai_mode", "off")).to_lower()
	if other_mode == "off":
		return ""
	var mine = _get_controlled_players(ai_mode)
	var theirs = _get_controlled_players(other_mode)
	var overlap = []
	for p in mine:
		if p in theirs:
			overlap.append(p.to_upper())
	if overlap.empty():
		return ""
	return "Conflict with Local AI on %s (set [F8] Mode to avoid overlap)" % PoolStringArray(overlap).join("/")


func _find_node_with_mod_config(node):
	if node == null or node == get_parent():
		return null
	if node.name.find("YomiGeminekoAI") != -1 and _has_property(node, "mod_config"):
		return node
	for child in node.get_children():
		var found = _find_node_with_mod_config(child)
		if found != null:
			return found
	return null


func _refresh_conflict_status() -> void:
	var warning = _detect_local_ai_conflict(str(_config.get("ai_mode", "p2")).to_lower())
	var current_warning = str(_status_snapshot.get("details", {}).get("conflict_warning", ""))
	if warning != current_warning:
		_refresh_status_details()


func _refresh_status_details() -> void:
	var details = _base_details()
	var prev = _status_snapshot.get("details", {})
	if prev is Dictionary:
		details["last_action"] = str(prev.get("last_action", ""))
		details["last_actor"] = str(prev.get("last_actor", ""))
	_publish_status(
		str(_status_snapshot.get("state", "waiting_for_game")),
		_status_snapshot.get("compatible", null),
		_status_snapshot.get("errors", []),
		details,
		_status_snapshot.get("match_ended", null)
	)


func _update_ui_last_action(player_id: String, action_name: String) -> void:
	var details = _base_details()
	details["last_action"] = action_name
	details["last_actor"] = player_id
	_publish_status(
		str(_status_snapshot.get("state", "active")),
		_status_snapshot.get("compatible", true),
		_status_snapshot.get("errors", []),
		details,
		_status_snapshot.get("match_ended", null)
	)


func _base_details() -> Dictionary:
	var conn_state = _client.get_state() if _client != null else "disconnected"
	var endpoint = _client.build_connection_url() if _client != null else ""
	var daemon_ver = _client.get_daemon_version() if _client != null else ""
	var last_err = _client.get_last_error() if _client != null else ""
	var ai_mode = str(_config.get("ai_mode", "p2")).to_lower()
	return {
		"ai_mode": ai_mode,
		"timeout_behavior": str(_config.get("timeout_behavior", "wait")).to_lower(),
		"turn_id": _turn_id,
		"last_action": "",
		"last_actor": "",
		"pending_count": _pending_requests.size(),
		"conn_state": conn_state,
		"endpoint": endpoint,
		"daemon_version": daemon_ver,
		"last_error": last_err,
		"conflict_warning": _detect_local_ai_conflict(ai_mode),
	}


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
	for k in entry.keys():
		history_entry[k] = entry[k]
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


func _publish_compatibility_failure(compatibility: Dictionary) -> void:
	var errors = compatibility.get("errors", [])
	var details = _base_details()
	var signature = to_json({"errors": errors, "details": details})
	_publish_status("compatibility_failed", false, errors, details)
	if signature == _compatibility_signature:
		return
	_compatibility_signature = signature
	for error_message in errors:
		printerr("[YomiGeminekoAgentBridge] compatibility check failed: %s" % error_message)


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


func _has_property(target, property_name: String) -> bool:
	if target == null or not target.has_method("get_property_list"):
		return false
	for property_data in target.get_property_list():
		if str(property_data.get("name", "")) == property_name:
			return true
	return false


func _get_script_dir() -> String:
	return get_script().resource_path.get_base_dir()
