extends Node

# Headless ghost-rollout combo planner for singleplayer local AI.
# Reuses a single off-screen Game instance per match to evaluate candidate
# combo continuations, lethal enders, chase extensions, and whiff punishes.

const GAME_SCENE_PATH := "res://Game.tscn"

var _enabled = true
var _difficulty = "standard"
var _sim_viewport = null
var _sim_game = null
var _sim_game_source = null
var _disabled_for_match = false
var _combo_move_counts = {}
var _init_warned = false


func configure(enabled: bool, difficulty: String) -> void:
	_enabled = enabled
	var mode = difficulty.strip_edges().to_lower()
	if mode == "casual" or mode == "brutal":
		_difficulty = mode
	else:
		_difficulty = "standard"


func reset_for_game(real_game) -> void:
	cleanup()
	_sim_game_source = real_game
	_disabled_for_match = false
	_combo_move_counts.clear()
	_init_warned = false


func cleanup() -> void:
	if _sim_game != null and is_instance_valid(_sim_game):
		_sim_game.queue_free()
	_sim_game = null
	if _sim_viewport != null and is_instance_valid(_sim_viewport):
		_sim_viewport.queue_free()
	_sim_viewport = null
	_sim_game_source = null
	_combo_move_counts.clear()


func _exit_tree() -> void:
	cleanup()


func _warn_once(msg: String) -> void:
	if _init_warned:
		return
	_init_warned = true
	printerr("[YomiGeminekoAI] ComboPlanner: %s" % msg)


func _ensure_sim_game(real_game) -> bool:
	if _disabled_for_match:
		return false
	if _sim_game != null and is_instance_valid(_sim_game) and _sim_game_source == real_game:
		return true

	var prev_disabled = _disabled_for_match
	cleanup()
	_disabled_for_match = prev_disabled

	if real_game == null or not is_instance_valid(real_game):
		return false
	if not real_game.has_method("copy_to") or not real_game.has_method("tick"):
		_warn_once("live game missing copy_to/tick; combo planner disabled for match")
		_disabled_for_match = true
		return false
	if not ("match_data" in real_game) or not (real_game.match_data is Dictionary):
		_warn_once("live game missing match_data; combo planner disabled for match")
		_disabled_for_match = true
		return false
	if not real_game.match_data.has("selected_characters"):
		_warn_once("match_data missing selected_characters; combo planner disabled for match")
		_disabled_for_match = true
		return false
	if not ResourceLoader.exists(GAME_SCENE_PATH):
		_warn_once("res://Game.tscn not found; combo planner disabled for match")
		_disabled_for_match = true
		return false

	var scene = load(GAME_SCENE_PATH)
	if scene == null:
		_warn_once("failed to load res://Game.tscn; combo planner disabled for match")
		_disabled_for_match = true
		return false

	var inst = scene.instance()
	if inst == null:
		_warn_once("failed to instance res://Game.tscn; combo planner disabled for match")
		_disabled_for_match = true
		return false

	_sim_game = inst
	var sim_cam = _sim_game.get_node_or_null("Camera2D")
	if sim_cam != null:
		sim_cam.current = false
		if sim_cam.is_in_group("Camera"):
			sim_cam.remove_from_group("Camera")
		sim_cam.set_process(false)
		sim_cam.set_physics_process(false)

	_sim_game.is_ghost = true
	_sim_game.ghost_hidden = true
	_sim_game.prediction_enabled = true
	_sim_game.hide()

	_sim_viewport = Viewport.new()
	_sim_viewport.name = "GeminekoComboSimViewport"
	_sim_viewport.size = Vector2(2, 2)
	_sim_viewport.own_world = true
	_sim_viewport.disable_3d = true
	_sim_viewport.render_target_update_mode = Viewport.UPDATE_DISABLED
	_sim_viewport.audio_listener_enable_2d = false
	_sim_viewport.audio_listener_enable_3d = false
	_sim_viewport.gui_disable_input = true
	add_child(_sim_viewport)
	_sim_viewport.add_child(_sim_game)

	_sim_game.set_process(false)
	_sim_game.set_physics_process(false)
	if _sim_game.has_node("GhostStartTimer"):
		_sim_game.get_node("GhostStartTimer").stop()

	var md = real_game.match_data.duplicate(true)
	md["prediction_enabled"] = true
	md["p2_dummy"] = false
	md["spectating"] = false
	md.erase("replay")
	md.erase("replay_challenge")

	var started = _sim_game.start_game(true, md)
	var start_failed = (typeof(started) == TYPE_BOOL and not started)
	if start_failed or not bool(_sim_game.game_started) or _sim_game.p1 == null or _sim_game.p2 == null:
		_warn_once("headless sim_game.start_game() failed; combo planner disabled for match")
		cleanup()
		_disabled_for_match = true
		return false

	_sim_game.is_ghost = true
	_sim_game.ghost_hidden = true
	_sim_game.prediction_enabled = true
	_sim_game.hide()
	_sim_game.set_process(false)
	_sim_game.set_physics_process(false)
	_sim_game.p1.is_ghost = true
	_sim_game.p2.is_ghost = true
	if _sim_game.has_node("GhostStartTimer"):
		_sim_game.get_node("GhostStartTimer").stop()
	if sim_cam != null and is_instance_valid(sim_cam):
		sim_cam.current = false
	if "camera" in real_game and real_game.camera != null and is_instance_valid(real_game.camera):
		real_game.camera.current = true

	_sim_game_source = real_game
	print("[YomiGeminekoAI] ComboPlanner headless simulator ready")
	return true


func _is_fighter_hurt(fighter) -> bool:
	if fighter == null or not is_instance_valid(fighter):
		return false
	if fighter.has_method("is_in_hurt_state"):
		return bool(fighter.call("is_in_hurt_state"))
	if fighter.has_method("current_state"):
		var st = fighter.current_state()
		if st != null and "state_name" in st:
			return str(st.state_name).find("Hurt") != -1
	return false


func _is_trivial_prompt(legal_actions: Array) -> bool:
	var names = []
	for item in legal_actions:
		if item is Dictionary:
			var n = str(item.get("action", ""))
			if n != "" and names.find(n) == -1:
				names.append(n)
	if names.empty():
		return true
	if names.size() == 1 and names[0] == "Continue":
		return true
	if _all_in(names, ["Continue", "WhiffInstantCancel", "InstantCancel"]):
		return true
	if _all_in(names, ["Burst", "Continue"]):
		return true
	return false


func _all_in(names: Array, allowed: Array) -> bool:
	for n in names:
		if allowed.find(n) == -1:
			return false
	return true


func _sync_ghost_flags(sim_game) -> void:
	sim_game.is_ghost = true
	sim_game.ghost_hidden = true
	sim_game.prediction_enabled = true
	if sim_game.p1 != null and is_instance_valid(sim_game.p1):
		sim_game.p1.is_ghost = true
	if sim_game.p2 != null and is_instance_valid(sim_game.p2):
		sim_game.p2.is_ghost = true
	if "objs_map" in sim_game and (sim_game.objs_map is Dictionary):
		for obj_name in sim_game.objs_map.keys():
			var obj = sim_game.objs_map[obj_name]
			if obj != null and is_instance_valid(obj) and ("is_ghost" in obj):
				obj.is_ghost = true


func _pos_to_vec2(pos) -> Vector2:
	if pos is Vector2:
		return pos
	if pos is Dictionary:
		return Vector2(float(pos.get("x", 0.0)), float(pos.get("y", 0.0)))
	return Vector2.ZERO


func _dist_between(a, b) -> float:
	var va = _pos_to_vec2(a)
	var vb = _pos_to_vec2(b)
	var dx = va.x - vb.x
	var dy = va.y - vb.y
	return sqrt(dx * dx + dy * dy)


func _total_meter(fighter) -> int:
	if fighter == null or not is_instance_valid(fighter):
		return 0
	var supers = int(fighter.supers_available) if "supers_available" in fighter else 0
	var max_m = int(fighter.MAX_SUPER_METER) if "MAX_SUPER_METER" in fighter else 100
	var cur_m = int(fighter.super_meter) if "super_meter" in fighter else 0
	return supers * max_m + cur_m


func _reset_sim_before_copy(sim_game) -> void:
	if sim_game == null or not is_instance_valid(sim_game):
		return
	var fighters = [sim_game.p1, sim_game.p2]
	for sim_f in fighters:
		if sim_f == null or not is_instance_valid(sim_f):
			continue
		sim_f.queued_action = null
		sim_f.queued_data = null
		sim_f.queued_extra = null
		if "state_machine" in sim_f and sim_f.state_machine != null and is_instance_valid(sim_f.state_machine):
			var sm = sim_f.state_machine
			sm.queued_states = []
			sm.queued_data = []
			sm.states_stack = []
			if (sm.states_map is Dictionary) and sm.states_map.has("Wait"):
				sm._change_state("Wait", null, false, false)


func _sanitize_sim_object_refs(sim_game) -> void:
	if sim_game == null or not is_instance_valid(sim_game):
		return
	if not ("objs_map" in sim_game) or not (sim_game.objs_map is Dictionary):
		return
	var ref_props = [
		"lasso_projectile",
		"cut_projectile",
		"gun_projectile",
		"after_image_object",
		"temporal_round",
		"bomb_projectile",
		"orb_projectile",
		"spike_projectile",
	]
	var fighters = [sim_game.p1, sim_game.p2]
	for sim_f in fighters:
		if sim_f == null or not is_instance_valid(sim_f):
			continue
		for prop in ref_props:
			if prop in sim_f:
				var val = sim_f.get(prop)
				if val != null and str(val) != "" and not sim_game.objs_map.has(val):
					sim_f.set(prop, null)


func _simulate_candidate(
	real_game,
	player_id: String,
	payload: Dictionary,
	action_applier,
	op_di: Dictionary,
	max_ticks: int
) -> Dictionary:
	_reset_sim_before_copy(_sim_game)
	real_game.copy_to(_sim_game)
	_sync_ghost_flags(_sim_game)
	_sanitize_sim_object_refs(_sim_game)

	var sim_me = _sim_game.p1 if player_id == "p1" else _sim_game.p2
	var sim_op = _sim_game.p2 if player_id == "p1" else _sim_game.p1

	sim_me.queued_action = null
	sim_me.queued_data = null
	sim_me.queued_extra = null
	sim_op.queued_action = null
	sim_op.queued_data = null
	sim_op.queued_extra = null
	sim_me.state_interruptable = false
	sim_me.state_hit_cancellable = false
	sim_op.state_interruptable = false
	sim_op.state_hit_cancellable = false

	sim_me.queued_action = str(payload.get("action", ""))
	sim_me.queued_data = action_applier.resolve_queued_data(payload.get("data"))
	sim_me.queued_extra = action_applier.resolve_queued_extra(payload.get("extra"))

	sim_op.queued_action = "Continue"
	sim_op.queued_data = null
	sim_op.queued_extra = {
		"DI": {
			"x": str(int(op_di.get("x", 0))),
			"y": str(int(op_di.get("y", 0))),
		},
		"feint": false,
		"reverse": false,
		"prediction": -1,
	}

	var start_op_hp = int(sim_op.hp)
	var start_me_hp = int(sim_me.hp)
	var start_combo = int(sim_me.combo_count)
	var start_meter = _total_meter(sim_me)
	var start_pos_me = sim_me.get_pos()
	var start_pos_op = sim_op.get_pos()
	var start_dist = _dist_between(start_pos_me, start_pos_op)

	var me_ready_tick = -1
	var op_ready_tick = -1
	var first_hit_tick = -1
	var op_escaped_before_hit = false

	for step in range(1, max_ticks + 1):
		_sim_game.tick()

		var me_busy = bool(sim_me.busy_interrupt) if "busy_interrupt" in sim_me else false
		var op_busy = bool(sim_op.busy_interrupt) if "busy_interrupt" in sim_op else false
		var me_int = bool(sim_me.state_interruptable) or bool(sim_me.state_hit_cancellable)
		var op_int = bool(sim_op.state_interruptable)

		if me_ready_tick == -1 and me_int and not me_busy:
			me_ready_tick = step
		if op_ready_tick == -1 and op_int and not op_busy:
			op_ready_tick = step

		var cur_dmg = start_op_hp - int(sim_op.hp)
		var cur_combo = int(sim_me.combo_count)
		if first_hit_tick == -1 and (cur_dmg > 0 or cur_combo > start_combo):
			first_hit_tick = step
			if op_ready_tick != -1 and op_ready_tick <= step:
				op_escaped_before_hit = true
		if op_ready_tick != -1 and first_hit_tick == -1:
			op_escaped_before_hit = true

		if int(sim_op.hp) <= 0:
			break
		if me_ready_tick != -1 and (first_hit_tick != -1 or op_ready_tick != -1 or step >= me_ready_tick + 2):
			break
		if op_escaped_before_hit:
			break

	var end_op_hp = int(sim_op.hp)
	var end_me_hp = int(sim_me.hp)
	var dmg = start_op_hp - end_op_hp
	var self_dmg = start_me_hp - end_me_hp
	var lethal = end_op_hp <= 0
	var end_combo = int(sim_me.combo_count)
	var op_still_hurt = _is_fighter_hurt(sim_op)
	var end_pos_me = _pos_to_vec2(sim_me.get_pos())
	var end_pos_op = _pos_to_vec2(sim_op.get_pos())
	var end_dist = _dist_between(end_pos_me, end_pos_op)
	var end_dy = abs(end_pos_op.y - end_pos_me.y)
	var meter_spent = int(max(0, start_meter - _total_meter(sim_me)))
	var combo_kept = (dmg > 0 or end_combo > start_combo) and not op_escaped_before_hit and (
		end_combo > start_combo or op_still_hurt or lethal
	)

	return {
		"dmg": dmg,
		"self_dmg": self_dmg,
		"lethal": lethal,
		"start_combo": start_combo,
		"end_combo": end_combo,
		"me_ready_tick": me_ready_tick,
		"op_ready_tick": op_ready_tick,
		"first_hit_tick": first_hit_tick,
		"op_escaped_before_hit": op_escaped_before_hit,
		"op_still_hurt": op_still_hurt,
		"start_dist": start_dist,
		"end_dist": end_dist,
		"end_dy": end_dy,
		"meter_spent": meter_spent,
		"combo_kept": combo_kept,
	}


func _score_rollout(res: Dictionary, cand: Dictionary, start_combo: int, combo_mode: bool) -> Dictionary:
	var dmg = int(res["dmg"])
	var self_dmg = int(res["self_dmg"])
	var lethal = bool(res["lethal"])
	var combo_kept = bool(res["combo_kept"])
	var first_hit_tick = int(res["first_hit_tick"])
	var me_ready_tick = int(res["me_ready_tick"])
	var op_ready_tick = int(res["op_ready_tick"])
	var op_still_hurt = bool(res["op_still_hurt"])
	var start_dist = float(res["start_dist"])
	var end_dist = float(res["end_dist"])
	var meter_spent = int(res["meter_spent"])

	if self_dmg > 0 and not lethal:
		return {"eligible": false, "kind": "", "score": -1.0}

	# Case 1: Lethal ender.
	if lethal and combo_kept and self_dmg == 0:
		var kill_score = 50000.0 - float(first_hit_tick) * 10.0 - float(meter_spent) * 0.4
		return {"eligible": true, "kind": "combo_kill", "score": kill_score}

	# Case 2: True combo hit or whiff punish.
	if combo_kept and dmg > 0:
		var score = 1000.0 + float(dmg) * 2.5 - float(first_hit_tick) * 4.0
		if me_ready_tick != -1 and op_ready_tick == -1 and op_still_hurt:
			score += 450.0 + max(0.0, 220.0 - end_dist) * 1.2
		elif me_ready_tick != -1 and op_ready_tick != -1 and me_ready_tick < op_ready_tick:
			score += 250.0 + float(op_ready_tick - me_ready_tick) * 15.0
		else:
			score += 50.0

		var prev_used = int(_combo_move_counts.get(str(cand["action"]), 0))
		score -= float(prev_used) * 85.0

		if not lethal and meter_spent > 0:
			if dmg < 90:
				score -= 420.0
			elif bool(cand["is_super"]) and dmg < 220 and start_combo < 3:
				score -= 240.0
			elif bool(cand["is_super"]):
				score -= 90.0

		score -= float(self_dmg) * 8.0
		if combo_mode and not lethal and end_dist > 155.0 and dmg < 80:
			score -= (end_dist - 155.0) * 2.5
		var kind = "combo_hit" if combo_mode else "whiff_punish"
		return {"eligible": true, "kind": kind, "score": score}

	# Case 3: Chase extend during combo when no direct hit is reachable this turn.
	var end_dy = float(res.get("end_dy", 0.0))
	if (
		combo_mode
		and dmg == 0
		and self_dmg == 0
		and bool(cand["is_chase"])
		and me_ready_tick != -1
		and op_ready_tick == -1
		and op_still_hurt
		and start_dist >= 80.0
		and end_dist < start_dist - 20.0
		and end_dist <= 155.0
		and end_dy <= 125.0
		and not (meter_spent > 0 and start_dist < 145.0)
	):
		var chase_score = 350.0 + (start_dist - end_dist) * 2.2 - end_dist * 0.8 - float(me_ready_tick) * 8.0
		if meter_spent > 0:
			chase_score -= 180.0
		return {"eligible": true, "kind": "combo_chase", "score": chase_score}

	return {"eligible": false, "kind": "", "score": -1.0}


func _score_neutral_rollout(res: Dictionary, cand: Dictionary, baseline_self_dmg: int, max_ticks: int) -> Dictionary:
	var dmg = int(res["dmg"])
	var self_dmg = int(res["self_dmg"])
	var lethal = bool(res["lethal"])
	var first_hit_tick = int(res["first_hit_tick"])
	var me_ready_tick = int(res["me_ready_tick"])
	var op_still_hurt = bool(res["op_still_hurt"])
	var pscore = float(cand.get("policy_score", 0.0))

	if lethal and self_dmg == 0:
		return {
			"eligible": true,
			"kind": "neutral_kill",
			"score": 40000.0 - float(first_hit_tick) * 10.0,
		}

	if self_dmg > 0:
		if baseline_self_dmg > 0 and self_dmg < baseline_self_dmg - 25:
			return {
				"eligible": true,
				"kind": "neutral_evade",
				"score": 120.0 + float(baseline_self_dmg - self_dmg) * 1.2 + float(dmg) * 0.8 + pscore * 5.0,
			}
		return {"eligible": false, "kind": "", "score": -1.0}

	if dmg > 0 and self_dmg == 0:
		var hit_score = 900.0 + float(dmg) * 2.2 - float(first_hit_tick) * 4.0 + pscore * 12.0
		if op_still_hurt:
			hit_score += 220.0
		if baseline_self_dmg > 0:
			hit_score += 300.0
		return {"eligible": true, "kind": "neutral_hit", "score": hit_score}

	if baseline_self_dmg > 0 and self_dmg == 0:
		var ready_t = me_ready_tick if me_ready_tick != -1 else max_ticks
		var evade_score = 620.0 + float(baseline_self_dmg) * 1.5 - float(ready_t) * 5.0 + pscore * 10.0
		return {"eligible": true, "kind": "neutral_evade", "score": evade_score}

	return {"eligible": false, "kind": "", "score": -1.0}


func _sort_eval_desc(a: Dictionary, b: Dictionary) -> bool:
	return float(a["score"]) > float(b["score"])


func _run_neutral_plan(
	real_game,
	player_id: String,
	request: Dictionary,
	policy,
	validator,
	action_applier,
	max_candidates: int,
	min_tested: int,
	max_ticks: int,
	budget_ms: int
) -> Dictionary:
	if not policy.has_method("get_neutral_candidates"):
		return {}
	var n_candidates = policy.get_neutral_candidates(request, validator, max_candidates)
	if not (n_candidates is Array) or n_candidates.empty():
		return {}
	var n_t0 = OS.get_ticks_msec()
	var n_neutral_di = {"x": 0, "y": 0}
	var base_payload = {
		"action": "Continue",
		"data": null,
		"extra": {"di": null, "feint": false, "reverse": false, "prediction": null},
	}
	var base_res = _simulate_candidate(real_game, player_id, base_payload, action_applier, n_neutral_di, max_ticks)
	var baseline_self_dmg = int(base_res["self_dmg"])
	var n_evaluated = []
	var n_tested = 0
	for cand in n_candidates:
		if n_tested >= min_tested and (OS.get_ticks_msec() - n_t0) >= budget_ms:
			break
		var env = cand.get("envelope", {})
		if not (env is Dictionary) or env.empty():
			continue
		var payload = env.get("payload", {})
		if not (payload is Dictionary) or payload.empty():
			continue
		var n_res = _simulate_candidate(real_game, player_id, payload, action_applier, n_neutral_di, max_ticks)
		n_tested += 1
		var n_scored = _score_neutral_rollout(n_res, cand, baseline_self_dmg, max_ticks)
		if bool(n_scored["eligible"]):
			n_evaluated.append({
				"cand": cand,
				"envelope": env,
				"res": n_res,
				"kind": str(n_scored["kind"]),
				"score": float(n_scored["score"]),
			})
			if str(n_scored["kind"]) == "neutral_kill" and not bool(cand["is_super"]) and int(n_res["first_hit_tick"]) <= 12:
				break
	if n_evaluated.empty():
		return {}
	n_evaluated.sort_custom(self, "_sort_eval_desc")
	var n_best = n_evaluated[0]
	var n_best_res = n_best["res"]
	var n_best_env = n_best["envelope"]
	var n_best_kind = str(n_best["kind"])
	var n_elapsed_ms = OS.get_ticks_msec() - n_t0
	var n_note = "%s(dmg=%d,t=%d,base_dmg=%d,ms=%d)" % [
		n_best_kind,
		int(n_best_res["dmg"]),
		int(n_best_res["first_hit_tick"]),
		baseline_self_dmg,
		n_elapsed_ms,
	]
	n_best_env["payload"]["notes"] = n_note
	if validator != null and validator.validate_decision(n_best_env, request) != "":
		return {}
	return n_best_env


func plan_combo_turn(
	real_game,
	player_id: String,
	request: Dictionary,
	policy,
	validator,
	action_applier
) -> Dictionary:
	if not _enabled or _difficulty == "casual" or _disabled_for_match:
		return {}
	if real_game == null or not is_instance_valid(real_game):
		return {}
	if policy == null or not policy.has_method("get_combo_candidates"):
		return {}
	if action_applier == null or not action_applier.has_method("resolve_queued_data"):
		return {}

	var legal_actions = request.get("legal_actions", [])
	if not (legal_actions is Array) or _is_trivial_prompt(legal_actions):
		return {}

	var me_fighter = real_game.p1 if player_id == "p1" else real_game.p2
	var op_fighter = real_game.p2 if player_id == "p1" else real_game.p1
	if me_fighter == null or op_fighter == null:
		return {}

	var in_combo = int(me_fighter.combo_count) > 0
	var op_hurt = _is_fighter_hurt(op_fighter)
	var me_hurt = _is_fighter_hurt(me_fighter)
	var op_busy = bool(op_fighter.busy_interrupt) if "busy_interrupt" in op_fighter else false
	var me_busy = bool(me_fighter.busy_interrupt) if "busy_interrupt" in me_fighter else false
	var euclid_dist = _dist_between(me_fighter.get_pos(), op_fighter.get_pos())

	if not (in_combo or op_hurt):
		_combo_move_counts.clear()

	var combo_mode = in_combo or op_hurt
	var punish_mode = (not combo_mode) and _difficulty == "brutal" and op_busy and euclid_dist < 190.0
	var has_ranged_threat = false
	if (
		(not combo_mode)
		and (not punish_mode)
		and (not me_hurt)
		and (not me_busy)
		and euclid_dist >= 155.0
		and (not op_busy)
		and policy.has_method("extract_context_public")
	):
		var p_ctx = policy.extract_context_public(request)
		if p_ctx is Dictionary:
			has_ranged_threat = bool(p_ctx.get("incoming_proj", false)) or bool(p_ctx.get("loic_threat", false))
	var neutral_mode = (
		(not combo_mode)
		and (not punish_mode)
		and (not me_hurt)
		and (not me_busy)
		and (_difficulty == "brutal" or _difficulty == "standard")
		and (euclid_dist < 155.0 or op_busy or has_ranged_threat)
	)
	if not combo_mode and not punish_mode and not neutral_mode:
		return {}
	if me_hurt or me_busy:
		return {}

	if not _ensure_sim_game(real_game):
		return {}

	if neutral_mode:
		var n_max_candidates = 6 if _difficulty == "brutal" else 4
		var n_min_tested = 2
		var n_max_ticks = 18 if _difficulty == "brutal" else 16
		var n_budget_ms = 115 if _difficulty == "brutal" else 75
		return _run_neutral_plan(
			real_game,
			player_id,
			request,
			policy,
			validator,
			action_applier,
			n_max_candidates,
			n_min_tested,
			n_max_ticks,
			n_budget_ms
		)

	var max_candidates = 6
	var min_tested = 3
	var max_ticks = 22
	var budget_ms = 110
	var check_away_di = false
	if _difficulty == "brutal":
		max_candidates = 10 if combo_mode else 6
		min_tested = 4 if combo_mode else 3
		max_ticks = 26 if combo_mode else 20
		budget_ms = 165
		check_away_di = combo_mode

	var candidates = policy.get_combo_candidates(request, validator, max_candidates)
	if not (candidates is Array) or candidates.empty():
		return {}

	var start_combo = int(me_fighter.combo_count)
	var neutral_di = {"x": 0, "y": 0}
	var t0 = OS.get_ticks_msec()
	var evaluated = []
	var tested_count = 0

	for cand in candidates:
		if tested_count >= min_tested and (OS.get_ticks_msec() - t0) >= budget_ms:
			break
		var env = cand.get("envelope", {})
		if not (env is Dictionary) or env.empty():
			continue
		var payload = env.get("payload", {})
		if not (payload is Dictionary) or payload.empty():
			continue
		var res = _simulate_candidate(real_game, player_id, payload, action_applier, neutral_di, max_ticks)
		tested_count += 1
		var scored = _score_rollout(res, cand, start_combo, combo_mode)
		if bool(scored["eligible"]):
			evaluated.append({
				"cand": cand,
				"envelope": env,
				"res": res,
				"kind": str(scored["kind"]),
				"score": float(scored["score"]),
				"di_checked": false,
				"di_ok": false,
			})
			# Stop early if we found a fast non-super lethal kill.
			if str(scored["kind"]) == "combo_kill" and not bool(cand["is_super"]) and int(res["first_hit_tick"]) <= 12:
				break

	if evaluated.empty():
		if punish_mode:
			var elapsed_punish = OS.get_ticks_msec() - t0
			if elapsed_punish < 135:
				var rem_budget = int(max(45, 190 - elapsed_punish))
				return _run_neutral_plan(
					real_game,
					player_id,
					request,
					policy,
					validator,
					action_applier,
					4,
					2,
					16,
					rem_budget
				)
		return {}

	evaluated.sort_custom(self, "_sort_eval_desc")

	if check_away_di:
		var me_pos = _pos_to_vec2(me_fighter.get_pos())
		var op_pos = _pos_to_vec2(op_fighter.get_pos())
		var away_x = -100 if op_pos.x < me_pos.x else 100
		var away_di = {"x": away_x, "y": -30}
		var checked = 0
		for item in evaluated:
			if checked >= 2:
				break
			if (OS.get_ticks_msec() - t0) >= (budget_ms + 55):
				break
			var k = str(item["kind"])
			if k != "combo_kill" and k != "combo_hit":
				continue
			var env_d = item["envelope"]
			var payload_d = env_d["payload"]
			var res_di = _simulate_candidate(real_game, player_id, payload_d, action_applier, away_di, max_ticks)
			item["di_checked"] = true
			if bool(res_di["combo_kept"]):
				item["di_ok"] = true
				item["score"] = float(item["score"]) + (450.0 if bool(res_di["lethal"]) else 220.0)
			else:
				item["di_ok"] = false
				item["score"] = float(item["score"]) - 120.0
			checked += 1
		evaluated.sort_custom(self, "_sort_eval_desc")

	var best = evaluated[0]
	var best_cand = best["cand"]
	var best_res = best["res"]
	var best_env = best["envelope"]
	var best_action = str(best_cand["action"])
	var best_kind = str(best["kind"])

	if combo_mode:
		_combo_move_counts[best_action] = int(_combo_move_counts.get(best_action, 0)) + 1

	var elapsed_ms = OS.get_ticks_msec() - t0
	var note = "%s(dmg=%d,t=%d,ms=%d)" % [
		best_kind,
		int(best_res["dmg"]),
		int(best_res["first_hit_tick"]),
		elapsed_ms,
	]
	if best_kind == "combo_chase":
		note = "%s(d=%d->%d,ms=%d)" % [
			best_kind,
			int(round(float(best_res["start_dist"]))),
			int(round(float(best_res["end_dist"]))),
			elapsed_ms,
		]
	if bool(best["di_checked"]):
		note += ",di_ok=%s" % ("true" if bool(best["di_ok"]) else "false")

	best_env["payload"]["notes"] = note
	if validator != null and validator.validate_decision(best_env, request) != "":
		return {}

	return best_env
