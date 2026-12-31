extends Reference

# Standalone zero-dependency heuristic policy for YOMI Hustle.
# Ported from yomih_policy.py for Godot 3.5.1 GDScript.

const TAGS := {
	"Punch": ["fast", "melee_strike"],
	"Slap": ["fast", "melee_strike"],
	"CommandGrab": ["melee_grab"],
	"Grab": ["melee_grab"],
	"DisembowelHitGrabNeutral": ["melee_grab"],
	"DisembowelHitGrab": ["melee_grab"],
	"Chainsaw": ["pressure"],
	"SideKick": ["reach_strike"],
	"CornerCarryHitGrab": ["reach_grab"],
	"DriveWheelieGrab": ["reach_grab"],
	"Vacuum": ["reach_grab", "vacuum"],
	"Magnetize": ["approach", "vacuum"],
	"AirKick": ["air_strike"],
	"SideKickAir": ["air_strike"],
	"OverflowGrab": ["air_grab"],
	"AirGrab": ["air_grab"],
	"CornerCarryHitGrabAir": ["air_grab"],
	"Plummet": ["dive"],
	"GroundPound": ["ground_oki", "oki"],
	"Flamethrower": ["flamethrower", "oki", "zone"],
	"Flamethrower2": ["flamethrower", "oki", "super", "zone"],
	"Lariat": ["antiair", "reach_strike"],
	"KillProcess": ["antiair", "super"],
	"EyeBeam": ["zone"],
	"EyeBeamAir": ["zone"],
	"Blast": ["zone"],
	"Missile": ["super", "zone"],
	"Grenade": ["zone"],
	"SawBlade": ["zone"],
	"LOIC": ["super", "zone"],
	"Galvanize": ["super"],
	"DisableLoic": ["passive"],
	"DriveBoost": ["approach", "drive_atk", "super"],
	"1000Cuts": ["super"],
	"TimeSplitter": ["super"],
	"1000CutsEnd": ["reach_strike", "super"],
	"FatalCut": ["reach_strike", "super"],
	"FastTeleport": ["approach", "super"],
	"TimeBullet": ["super", "zone"],
	"Impale": ["approach"],
	"ImpaleTeleport": ["approach"],
	"LightningSlice": ["reach_strike", "zone"],
	"LightningSliceNeutral": ["reach_strike", "zone"],
	"LightningSliceCancel": ["reach_strike", "zone"],
	"Pommel": ["fast", "melee_strike"],
	"PointBlank": ["fast", "melee_strike"],
	"PistolWhipGround": ["fast", "melee_strike"],
	"PistolWhipGroundCombo": ["fast", "melee_strike"],
	"AnkleCutter": ["melee_strike", "oki"],
	"BackSlash": ["melee_strike", "retreat"],
	"3Combo": ["air_strike", "melee_strike"],
	"3ComboDown": ["air_strike"],
	"HSlash": ["reach_strike"],
	"HSlash2": ["reach_strike"],
	"HSlashUp": ["reach_strike"],
	"Stinger": ["approach", "reach_strike"],
	"DownwardCleaveGround": ["oki", "reach_strike"],
	"VSlash": ["antiair", "reach_strike"],
	"UpwardSwipe": ["antiair", "melee_strike"],
	"UpwardSwipeAir": ["air_strike", "antiair"],
	"DownwardCleave": ["air_strike", "dive"],
	"VAirSlash": ["air_strike"],
	"HAirSlash": ["air_strike"],
	"PistolWhip": ["air_strike", "fast"],
	"PistolWhipCombo": ["air_strike", "fast"],
	"Lasso": ["reach_grab", "zone"],
	"LassoHold": ["reach_grab", "zone"],
	"LassoPull": ["melee_grab", "reach_grab"],
	"LassoReel": ["melee_grab", "reach_grab"],
	"GunThrow": ["zone"],
	"Shoot": ["zone"],
	"Shoot2": ["zone"],
	"GunReel": ["approach", "zone"],
	"ShootDodge": ["retreat", "zone"],
	"ShootDodge2": ["retreat", "zone"],
	"Brandish": ["zone"],
	"QuickerDraw": ["zone"],
	"ForesightExplosion": ["zone"],
	"Foresight": ["move"],
	"ForesightNeutral": ["move"],
	"ForesightTeleport": ["approach", "move"],
	"ForesightTeleportFromStance": ["approach", "move"],
	"StanceTeleport": ["approach", "move"],
	"Teleport": ["approach", "move"],
	"Shift": ["approach", "move"],
	"TPStance": ["move"],
	"Dash": ["approach", "move"],
	"Dash1k": ["approach", "move"],
	"DashForward": ["approach", "move"],
	"DashForward1k": ["approach", "move"],
	"SuperDash": ["approach", "move"],
	"ChargeDashForward": ["approach", "move"],
	"AirDash": ["approach", "move"],
	"AirDash2": ["approach", "move"],
	"AirDash1k": ["approach", "move"],
	"DoubleJump": ["move"],
	"DashBackward": ["retreat"],
	"AirDash2Back": ["retreat"],
	"AirDash1kBack": ["retreat"],
	"SpotDodge": ["defend"],
	"Guntrick": ["defend"],
	"Holster": ["passive"],
	"SlowHolster": ["passive"],
	"QuickSlash": ["approach", "super"],
	"QuickSlashAir": ["approach", "super"],
	"QuickSlashNeutral": ["approach", "super"],
	"QuickSlashAirNeutral": ["approach", "super"],
	"Caltrops": ["oki", "super", "zone"],
	"StoreMomentum": ["move"],
	"ReleaseMomentum": ["approach", "super"],
	"GroundedPunch": ["fast", "melee_strike"],
	"GroundedPunchQS": ["fast", "melee_strike"],
	"GroundedKick": ["fast", "melee_strike"],
	"PalmStrike": ["fast", "melee_strike"],
	"Stomp": ["ground_oki", "melee_strike", "oki"],
	"GroundedSweep": ["oki", "reach_strike"],
	"GroundedSweepQS": ["oki", "reach_strike"],
	"SlideKick": ["oki", "reach_strike"],
	"SlideKickOld": ["oki", "reach_strike"],
	"SlideKick2": ["oki", "reach_strike"],
	"DropKick": ["approach", "reach_strike"],
	"NunChukLight": ["pressure", "reach_strike"],
	"NunChukLightHigh": ["pressure", "reach_strike"],
	"NunChukHeavy": ["pressure", "reach_strike"],
	"NunChukHeavyQS": ["pressure", "reach_strike"],
	"NunChukJump": ["air_strike", "antiair"],
	"NunChukJumpFollowup": ["air_strike", "antiair"],
	"Uppercut": ["antiair", "melee_strike"],
	"UppercutAir": ["air_strike", "antiair"],
	"NunChukSpin": ["air_strike"],
	"NunChukSpinQS": ["air_strike"],
	"AirUpwardPunch": ["air_strike"],
	"AirUpwardPunchQS": ["air_strike"],
	"AirAttack": ["air_strike"],
	"AirAttackQS": ["air_strike"],
	"SlideKickAir": ["air_strike"],
	"JumpKick": ["air_strike", "approach"],
	"DiveKick": ["air_strike", "dive"],
	"DiveKick2": ["air_strike", "dive"],
	"Fireball": ["zone"],
	"AirFireball": ["zone"],
	"StickyBomb": ["zone"],
	"StickyBombThrow": ["zone"],
	"WhipWave": ["reach_strike", "zone"],
	"WhipWaveParriable": ["reach_strike", "zone"],
	"Summon": ["zone"],
	"GrapplingHook": ["approach", "zone"],
	"IzunaDrop": ["air_grab"],
	"HitGrab": ["melee_grab"],
	"HitGrab2": ["melee_grab"],
	"BackSway": ["defend", "retreat"],
	"Substitution": ["defend", "retreat"],
	"SuperLaunch": ["super", "zone"],
	"SparkBomb": ["oki", "super", "zone"],
	"Orb": ["super", "zone"],
	"OrbPush": ["super", "zone"],
	"OrbTether": ["approach", "super"],
	"OrbTetherAir": ["approach", "super"],
	"OrbTeleport": ["approach", "super"],
	"OrbTeleportCombo": ["approach", "super"],
	"LockOrb": ["passive"],
	"UnlockOrb": ["passive"],
	"OrbUntether": ["passive"],
	"TomeSlap": ["fast", "melee_strike"],
	"Kick": ["fast", "melee_strike"],
	"ZephyrThrow": ["melee_grab"],
	"ConfusingTouch": ["melee_grab"],
	"ConfusingTouch2": ["melee_grab"],
	"ManaStrike": ["air_strike", "pressure", "reach_strike"],
	"ConjureWeapon": ["air_strike", "antiair", "reach_strike"],
	"ConjureStorm": ["antiair", "reach_strike"],
	"IceSpikeGround": ["oki", "reach_strike"],
	"IceSpikeAir2": ["oki", "reach_strike"],
	"BoltOfMagma": ["oki", "reach_strike"],
	"IceSpikeAir": ["air_strike"],
	"Combust": ["air_strike"],
	"MagicMissile": ["zone"],
	"FlameWave": ["zone"],
	"Geyser": ["oki", "zone"],
	"Sandstorm": ["zone"],
	"Launch": ["zone"],
	"Telekinesis": ["zone"],
	"DrawMoisture": ["zone"],
	"Gust": ["defend", "zone"],
	"WindForce": ["defend", "zone"],
	"Liftoff": ["approach", "move"],
	"LiftoffSpark": ["approach", "move"],
	"VileClutch": ["antiair", "reach_grab"],
	"Hold": ["passive"],
	"AirHold": ["passive"],
	"CausticBarrage": ["pressure", "super"],
	"CausticBarrageAir": ["pressure", "super"],
	"JukeCharge": ["super"],
	"Rebirth": ["defend", "super"],
	"ForwardDashBackFollowup": ["reach_strike", "super"],
	"Swipe": ["fast", "melee_strike"],
	"Swipe2": ["fast", "melee_strike"],
	"SwipeDown": ["fast", "melee_strike"],
	"Slash": ["fast", "melee_strike"],
	"Sweep": ["melee_strike", "oki"],
	"OverheadClaw": ["melee_strike", "oki"],
	"SwipeUp": ["antiair", "melee_strike"],
	"GroundToAirSpin": ["antiair", "melee_strike"],
	"AirSpin": ["air_strike"],
	"AirSwipe": ["air_strike"],
	"ForwardDashFollowup": ["approach", "reach_strike"],
	"BiteGrab": ["melee_grab"],
	"CausticSpike": ["oki", "zone"],
	"GasBomb": ["oki", "zone"],
	"GroundSpike": ["oki", "zone"],
	"Shockwave": ["oki", "zone"],
	"AcidSlashH": ["approach", "reach_strike"],
	"AcidSlashV": ["air_strike", "approach"],
	"AcidSlashJ": ["approach", "reach_strike"],
	"AcidSlashJUp": ["antiair", "approach"],
	"TwistAttack": ["approach", "pressure"],
	"DashThroughAttack": ["approach", "pressure"],
	"ProjectileGrab": ["approach", "defend"],
	"ProjectileGrabGround": ["approach", "defend"],
	"ProjectileGrabJump": ["approach", "move"],
	"WallTrick": ["approach", "dive"],
	"WallTrickFollowup": ["reach_strike"],
	"WallTrickFollowup2": ["reach_strike"],
	"WallTrickFollowup3": ["reach_strike"],
	"AirDashForward": ["approach", "move"],
	"ShredLandCancel": ["passive"],
	"Return": ["approach", "move"],
	"DriveCancel": ["move"],
	"FastDriveCancel": ["move"],
	"UnDriveCancel": ["move"],
	"OffensiveBurst": ["burst"],
	"SuperFallStartup": ["dive"],
	"SuperFall": ["dive"],
	"DriveWheelie": ["drive_atk"],
	"Step": ["approach"],
	"Propel": ["approach"],
	"ChargeDash": ["approach"],
	"DriveForward": ["approach"],
	"Drive": ["approach", "drive_enter"],
	"DriveBackward": ["retreat"],
	"Jump": ["move"],
	"SuperJump": ["move"],
	"ClapJump": ["move"],
	"DriveJump": ["move"],
	"DriveDrift": ["move"],
	"ParryHigh": ["defend"],
	"ParrySuper": ["defend"],
	"ParryAfterWhiff": ["defend"],
	"Burst": ["burst"],
	"DefensiveBurst": ["burst"],
	"Getup": ["wakeup"],
	"TechRoll": ["wakeup"],
	"Wait": ["passive"],
	"DriveIdle": ["passive"],
	"Continue": ["passive"],
	"Fall": ["passive"],
	"WhiffInstantCancel": ["passive"],
	"InstantCancel": ["passive"],
	"Roll": ["defend", "move"],
	"Taunt": ["taunt"],
}

const PROJECTILE_TYPES := [
	"Arrow",
	"BaseProjectile",
	"Bullet",
	"Fireball",
	"GunThrow",
	"LoicBeam",
	"Missile",
	"NewBullet",
	"Shuriken",
	"StickyBomb",
	"WindSlash",
	"Zap",
	"bullet",
]

const IGNORED_OBJ_TYPES := [
	"AfterImage",
	"GroundFire",
	"LandingShockwave",
	"OrbitalStrike",
	"RobotGrenade",
]

const CHAR_OWNED_OBJS := {
	"Robot": ["BaseProjectile", "LoicBeam", "Missile", "OrbitalStrike", "RobotGrenade"],
	"Cowboy": ["1000Cuts", "BaseProjectile", "Bullet", "Gun", "Lasso", "NewBullet", "bullet"],
	"Ninja": ["BaseProjectile", "Caltrop", "Fireball", "Kunai", "Shuriken", "StickyBomb"],
	"Wizard": ["BaseProjectile", "Dart", "Fireball", "FlameWave", "Geyser", "MissileForm", "Orb", "SparkBomb", "Zephyr"],
}

const PROJ_SPAWN_ACTIONS := [
	"AirFireball",
	"Caltrops",
	"CausticSpike",
	"Fireball",
	"FlameWave",
	"GasBomb",
	"Geyser",
	"Grenade",
	"GunThrow",
	"LOIC",
	"MagicMissile",
	"Missile",
	"Orb",
	"Shoot",
	"Shoot2",
	"ShootDodge2",
	"SparkBomb",
	"StickyBomb",
	"StickyBombThrow",
	"Substitution",
	"Summon",
	"TimeBullet",
]

const SUPER_THREAT_KEYWORDS := [
	"Impale",
	"1000Cuts",
	"TimeSplitter",
	"TimeBullet",
	"KillProcess",
	"LOIC",
	"LightningSlice",
	"TemporalRound",
	"QuickDraw",
	"QuickSlash",
	"SparkBomb",
	"CausticBarrage",
	"SuperLaunch",
	"FatalCut",
]

const RUSH_THREAT_KEYWORDS := [
	"SuperDash",
	"AirDash",
	"ChargeDash",
	"DriveForward",
	"DriveBoost",
	"VAirSlash",
	"HAirSlash",
	"FastTeleport",
	"Propel",
	"ClapJump",
	"Lasso",
	"Stinger",
	"Izuna",
	"GrapplingHook",
	"DropKick",
	"DiveKick",
	"JumpKick",
	"SlideKick",
	"Liftoff",
	"AcidSlash",
	"DashThrough",
	"WallTrick",
	"TwistAttack",
]

const ATTACKING_KEYWORDS := [
	"Slash",
	"Cleave",
	"Swipe",
	"Pommel",
	"Combo",
	"Kick",
	"Punch",
	"Slap",
	"Lariat",
	"Chainsaw",
	"GunThrow",
	"Shoot",
	"Brandish",
	"Stab",
	"Cut",
	"Blast",
	"Beam",
	"NunChuk",
	"WhipWave",
	"Stomp",
	"Uppercut",
	"PalmStrike",
	"HitGrab",
	"ManaStrike",
	"TomeSlap",
	"Conjure",
	"IceSpike",
	"FlameWave",
	"Geyser",
	"Combust",
	"VileClutch",
	"BoltOfMagma",
	"BiteGrab",
	"Shockwave",
	"GroundSpike",
	"PistolWhip",
	"PointBlank",
]

const SITUATION_WEIGHTS := {
	"point_blank": {
		"super": 4.0,
		"melee_strike": 3.4,
		"melee_grab": 3.2,
		"pressure": 3.5,
		"reach_strike": 2.8,
		"reach_grab": 3.3,
		"antiair": 2.2,
		"defend": 2.4,
		"oki": 2.8,
		"drive_atk": 2.6,
		"air_strike": 2.8,
		"air_grab": 2.6,
		"dive": 2.0,
		"zone": 0.7,
		"approach": 0.4,
		"move": 0.6,
		"retreat": 0.8,
		"wakeup": 3.5,
		"burst": 0.2,
		"passive": 0.01,
		"taunt": 0.005,
	},
	"close": {
		"super": 4.2,
		"reach_strike": 3.0,
		"reach_grab": 3.3,
		"antiair": 2.8,
		"oki": 3.2,
		"zone": 2.5,
		"drive_atk": 3.0,
		"approach": 2.0,
		"defend": 1.8,
		"air_strike": 2.4,
		"air_grab": 2.0,
		"dive": 2.0,
		"melee_strike": 0.4,
		"melee_grab": 0.4,
		"pressure": 2.8,
		"move": 1.0,
		"retreat": 0.6,
		"wakeup": 3.5,
		"burst": 0.1,
		"passive": 0.01,
		"taunt": 0.005,
	},
	"mid": {
		"super": 4.2,
		"drive_enter": 3.6,
		"zone": 3.5,
		"approach": 3.2,
		"drive_atk": 3.2,
		"vacuum": 2.8,
		"antiair": 1.4,
		"move": 1.4,
		"defend": 1.2,
		"oki": 0.8,
		"reach_strike": 0.3,
		"reach_grab": 0.2,
		"melee_strike": 0.05,
		"melee_grab": 0.05,
		"pressure": 0.05,
		"air_strike": 0.3,
		"air_grab": 0.1,
		"dive": 0.3,
		"retreat": 0.5,
		"wakeup": 3.5,
		"burst": 0.05,
		"passive": 0.01,
		"taunt": 0.005,
	},
	"far": {
		"super": 4.2,
		"drive_enter": 3.8,
		"zone": 3.8,
		"approach": 3.4,
		"move": 1.5,
		"defend": 0.8,
		"drive_atk": 2.4,
		"vacuum": 0.4,
		"antiair": 0.2,
		"reach_strike": 0.05,
		"reach_grab": 0.05,
		"melee_strike": 0.02,
		"melee_grab": 0.02,
		"pressure": 0.02,
		"oki": 0.05,
		"air_strike": 0.05,
		"air_grab": 0.02,
		"dive": 0.05,
		"retreat": 0.3,
		"wakeup": 3.5,
		"burst": 0.02,
		"passive": 0.01,
		"taunt": 0.005,
	},
}

const NON_SCORED_TAGS := ["fast", "flamethrower", "ground_oki"]

const MAX_RECENT := 5

var _rng = RandomNumberGenerator.new()
var _difficulty = "standard"
var _temperature = 0.55
var _defend_scale = 1.0
var _super_scale = 1.0
var _burst_combo_thresh = 3
var _burst_lost_thresh = 200
var _burst_low_hp_combo = 2
var _xy_relative = false

var _match_id = ""
var _use_counts = {}
var _recent = []
var _op_states = {}
var _combo_start_hp = null
var _last_tick = null
var _last_objs = {}
var _stale_objs = {}
var _last_proj_cast_tick = null
var _prev_objs_by_type = {}
var _cur_objs_by_type = {}
var _consec_defend = 0
var _consec_no_cancel = 0


func _init(difficulty: String = "standard", xy_relative: bool = false) -> void:
	_rng.randomize()
	_xy_relative = xy_relative
	configure(difficulty)


func configure(difficulty: String) -> void:
	var mode = difficulty.strip_edges().to_lower()
	if mode == "casual":
		_difficulty = "casual"
		_temperature = 1.05
		_defend_scale = 0.65
		_super_scale = 0.85
		_burst_combo_thresh = 5
		_burst_lost_thresh = 350
		_burst_low_hp_combo = 4
	elif mode == "brutal":
		_difficulty = "brutal"
		_temperature = 0.25
		_defend_scale = 1.15
		_super_scale = 1.15
		_burst_combo_thresh = 3
		_burst_lost_thresh = 180
		_burst_low_hp_combo = 2
	else:
		_difficulty = "standard"
		_temperature = 0.55
		_defend_scale = 1.0
		_super_scale = 1.0
		_burst_combo_thresh = 3
		_burst_lost_thresh = 200
		_burst_low_hp_combo = 2


func get_difficulty() -> String:
	return _difficulty


func reset_match(match_id: String) -> void:
	_match_id = match_id
	_use_counts.clear()
	_recent.clear()
	_op_states.clear()
	_combo_start_hp = null
	_last_tick = null
	_last_objs.clear()
	_stale_objs.clear()
	_last_proj_cast_tick = null
	_prev_objs_by_type.clear()
	_cur_objs_by_type.clear()
	_consec_defend = 0
	_consec_no_cancel = 0


func classify_action(action_name: String) -> Array:
	if TAGS.has(action_name):
		return TAGS[action_name]
	var lower = action_name.to_lower()
	if lower.find("getup") != -1 or lower.find("techroll") != -1:
		return ["wakeup"]
	if lower.find("parry") != -1 or lower.find("block") != -1:
		return ["defend"]
	if lower.find("grab") != -1 or lower.find("throw") != -1:
		return ["melee_grab"]
	if lower.find("burst") != -1:
		return ["burst"]
	if (
		lower.find("jump") != -1
		or lower.find("dash") != -1
		or lower.find("walk") != -1
		or lower.find("step") != -1
		or lower.find("roll") != -1
		or lower.find("drive") != -1
		or lower.find("fly") != -1
		or lower.find("hover") != -1
		or lower.find("teleport") != -1
	):
		return ["move"]
	if (
		lower.find("wait") != -1
		or lower.find("continue") != -1
		or lower.find("hold") != -1
		or lower.find("fall") != -1
		or lower.find("cancel") != -1
	):
		return ["passive"]
	if lower.find("taunt") != -1:
		return ["taunt"]
	return ["reach_strike"]


func _has_tag(tags: Array, tag: String) -> bool:
	return tags.find(tag) != -1


func _contains_any_keyword(text: String, keywords: Array) -> bool:
	for kw in keywords:
		if text.find(kw) != -1:
			return true
	return false


func _all_dict_values(d: Dictionary) -> bool:
	for k in d.keys():
		if not (d[k] is Dictionary):
			return false
	return true


func _normalize_spec(spec):
	if not (spec is Dictionary) or spec.empty():
		return null
	if not spec.has("properties") and not spec.has("type") and _all_dict_values(spec):
		return {
			"type": "object",
			"properties": spec,
			"additionalProperties": false,
		}
	return spec


func _has_zero_xy_spec(spec) -> bool:
	if not (spec is Dictionary) or spec.empty():
		return false
	var ui_kind = str(spec.get("ui_kind", "")).to_lower()
	var props = spec.get("properties", null)
	var is_xy_props = (props is Dictionary) and props.size() == 2 and props.has("x") and props.has("y")
	if ui_kind == "xy" or is_xy_props:
		if (props is Dictionary) and props.has("x") and props.has("y"):
			var xs = props["x"]
			var ys = props["y"]
			if (xs is Dictionary) and (ys is Dictionary):
				var x_min = float(xs.get("minimum", 0))
				var x_max = float(xs.get("maximum", 0))
				var y_min = float(ys.get("minimum", 0))
				var y_max = float(ys.get("maximum", 0))
				if x_min == 0.0 and x_max == 0.0 and y_min == 0.0 and y_max == 0.0:
					return true
	if props is Dictionary:
		for k in props.keys():
			if (props[k] is Dictionary) and _has_zero_xy_spec(props[k]):
				return true
	if not spec.has("type"):
		for k in spec.keys():
			if (spec[k] is Dictionary) and _has_zero_xy_spec(spec[k]):
				return true
	return false


func _clamp_float(val: float, lo: float, hi: float) -> float:
	if val < lo:
		return lo
	if val > hi:
		return hi
	return val


func _cast_bound_value(val: float, schema: Dictionary):
	var t = str(schema.get("type", "number"))
	var lo = float(schema.get("minimum", -100.0))
	var hi = float(schema.get("maximum", 100.0))
	var clamped = _clamp_float(val, lo, hi)
	if t == "integer":
		return int(round(clamped))
	return float(clamped)


func default_payload(spec):
	var norm = _normalize_spec(spec)
	if norm == null:
		return null
	var val = _default_value(norm)
	if val is Dictionary:
		return val
	return null


func _default_value(schema: Dictionary):
	if schema.has("default"):
		var val = schema["default"]
		var dt = str(schema.get("type", ""))
		if dt == "boolean":
			return bool(val)
		if dt == "integer":
			return int(val)
		if dt == "number":
			return float(val)
		if dt == "string" or dt == "direction":
			return str(val)
		return val
	var t = str(schema.get("type", ""))
	if t == "object" or schema.has("properties"):
		var props = schema.get("properties", {})
		var out = {}
		if props is Dictionary:
			for k in props.keys():
				if props[k] is Dictionary:
					out[k] = _default_value(props[k])
		return out
	if t == "boolean":
		return false
	if t == "integer":
		return int(schema.get("minimum", 0))
	if t == "number":
		return float(schema.get("minimum", 0.0))
	if t == "string" or t == "direction":
		var choices = schema.get("enum", [])
		if (choices is Array) and not choices.empty():
			return str(choices[0])
		return ""
	if t == "array":
		return []
	return null


func _hypot(dx: float, dy: float) -> float:
	return sqrt(dx * dx + dy * dy)


func _is_finite_num(v: float) -> bool:
	return not is_nan(v) and not is_inf(v)


func _obj_key(otype: String, ox: float, oy: float) -> String:
	return "%s|%d|%d" % [otype, int(round(ox)), int(round(oy))]


func _scan_incoming_threats(
	obs: Dictionary,
	me_x: float,
	me_y: float,
	my_id: String,
	me_char: String,
	op_char: String,
	me_state: String
) -> Dictionary:
	var objs = obs.get("objects", [])
	if not (objs is Array):
		objs = []

	var cur_unowned = {}
	var cur_by_type = {}
	for obj in objs:
		if not (obj is Dictionary):
			continue
		if obj.get("owner") != null:
			continue
		var pos = obj.get("position", {})
		if not (pos is Dictionary):
			pos = {}
		var ox = float(pos.get("x", 0))
		var oy = float(pos.get("y", 0))
		var otype = str(obj.get("type", ""))
		cur_unowned[_obj_key(otype, ox, oy)] = true
		if not cur_by_type.has(otype):
			cur_by_type[otype] = []
		cur_by_type[otype].append(Vector2(ox, oy))

	var tick = obs.get("tick", null)
	if _last_tick == null:
		_last_objs = cur_unowned
		_last_tick = tick
		_cur_objs_by_type = cur_by_type
		_prev_objs_by_type = {}
	elif tick != null and int(tick) != int(_last_tick):
		var next_stale = {}
		for k in _stale_objs.keys():
			if cur_unowned.has(k):
				next_stale[k] = true
		for k in cur_unowned.keys():
			if _last_objs.has(k):
				next_stale[k] = true
		_stale_objs = next_stale
		_last_objs = cur_unowned
		_last_tick = tick
		_prev_objs_by_type = _cur_objs_by_type
		_cur_objs_by_type = cur_by_type

	var me_owned = CHAR_OWNED_OBJS.get(me_char, [])
	var recent_own_spawn = (
		PROJ_SPAWN_ACTIONS.find(me_state) != -1
		or (
			_last_proj_cast_tick != null
			and tick != null
			and (int(tick) - int(_last_proj_cast_tick)) >= 0
			and (int(tick) - int(_last_proj_cast_tick)) <= 55
		)
	)

	var incoming_proj = false
	var proj_close = false
	var loic_threat = false
	var own_orb_active = false

	for obj in objs:
		if not (obj is Dictionary):
			continue
		var otype = str(obj.get("type", ""))
		var owner = obj.get("owner", null)
		if owner != null and str(owner) == my_id:
			if otype.find("Orb") != -1:
				own_orb_active = true
			continue
		var pos = obj.get("position", {})
		if not (pos is Dictionary):
			pos = {}
		var ox = float(pos.get("x", 0))
		var oy = float(pos.get("y", 0))
		if otype == "LoicBeam" and abs(ox - me_x) < 120.0:
			loic_threat = true
			continue
		if IGNORED_OBJ_TYPES.find(otype) != -1:
			continue
		var is_proj = (PROJECTILE_TYPES.find(otype) != -1) or (str(obj.get("category", "")) == "projectile")
		if not is_proj:
			continue
		var dist_to_me = _hypot(ox - me_x, oy - me_y)
		if owner == null:
			if me_char != "" and op_char != "" and me_char != op_char and me_owned.find(otype) != -1:
				continue
			if me_owned.find(otype) != -1 and recent_own_spawn and dist_to_me < 150.0:
				continue
			if _stale_objs.has(_obj_key(otype, ox, oy)):
				continue
			if dist_to_me >= 70.0:
				var prev_pts = _prev_objs_by_type.get(otype, [])
				var has_best = false
				var best_pt = Vector2.ZERO
				var best_move = 180.0
				for pt in prev_pts:
					var mv = _hypot(ox - pt.x, oy - pt.y)
					if mv < best_move:
						best_move = mv
						best_pt = pt
						has_best = true
				if has_best:
					var prev_dist = _hypot(best_pt.x - me_x, best_pt.y - me_y)
					if dist_to_me > prev_dist + 4.0:
						continue
		if otype == "Missile" and oy == 0.0 and abs(ox - me_x) > 150.0:
			continue
		if otype == "BaseProjectile" and oy >= -2.0 and dist_to_me > 80.0:
			continue
		if dist_to_me < 240.0:
			incoming_proj = true
		if dist_to_me < 155.0:
			proj_close = true
	return {
		"incoming_proj": incoming_proj,
		"proj_close": proj_close,
		"loic_threat": loic_threat,
		"own_orb_active": own_orb_active,
	}


func _extract_context(payload: Dictionary) -> Dictionary:
	var obs = payload.get("observation", {})
	if not (obs is Dictionary):
		obs = {}
	var fighters = obs.get("fighters", [])
	if not (fighters is Array):
		fighters = []

	var my_id = str(payload.get("player_id", "p2")).to_lower()
	if my_id != "p1" and my_id != "p2":
		my_id = "p2"
	var op_id = "p1" if my_id == "p2" else "p2"

	var me = null
	var op = null
	for f in fighters:
		if not (f is Dictionary):
			continue
		var fid = str(f.get("id", "")).to_lower()
		if fid == my_id:
			me = f
		elif fid == op_id:
			op = f
	if me == null and fighters.size() >= 2:
		me = fighters[0] if my_id == "p1" else fighters[1]
	if op == null and fighters.size() >= 2:
		op = fighters[1] if my_id == "p1" else fighters[0]
	if me == null:
		me = {}
	if op == null:
		op = {}

	var me_pos = me.get("position", {"x": 0, "y": 0})
	var op_pos = op.get("position", {"x": 0, "y": 0})
	var me_x = float(me_pos.get("x", 0))
	var me_y = float(me_pos.get("y", 0))
	var op_x = float(op_pos.get("x", 0))
	var op_y = float(op_pos.get("y", 0))

	var dx = op_x - me_x
	var dy = op_y - me_y
	var toward = 1 if dx >= 0.0 else -1
	var dist = abs(dx)
	var dy_abs = abs(dy)
	var euclid_dist = _hypot(dx, dy)

	# Game reports grounded as pos.y <= 0; rely on y < -8 for airborne checks.
	var op_air = op_y < -8.0
	var me_air = me_y < -8.0
	var op_high = op_y < -30.0

	var me_hp = int(me.get("hp", 1500))
	var me_max_hp = int(max(1, int(me.get("max_hp", 1500))))
	var op_hp = int(op.get("hp", 1500))
	var op_max_hp = int(max(1, int(op.get("max_hp", 1500))))
	var me_hp_ratio = float(me_hp) / float(me_max_hp)
	var op_hp_ratio = float(op_hp) / float(op_max_hp)

	var me_state = str(me.get("current_state", ""))
	var op_state = str(op.get("current_state", ""))

	var me_hurt = (me_state.find("Hurt") != -1) or (me_state.find("Knockdown") != -1)
	var op_hurt = op_state.find("Hurt") != -1
	var op_down = (op_state.find("Knockdown") != -1) or (op_state.find("TechRoll") != -1)
	var op_blockstun = int(op.get("blockstun", 0)) > 0
	var me_combo = int(me.get("combo_count", 0))
	var op_combo = int(op.get("combo_count", 0))
	var comboing = me_combo > 0
	var being_comboed = op_combo > 0

	var band = "far"
	if euclid_dist < 95.0:
		band = "point_blank"
	elif euclid_dist < 175.0:
		band = "close"
	elif euclid_dist < 360.0:
		band = "mid"

	var me_char = str(me.get("character", ""))
	var op_char = str(op.get("character", ""))
	var me_char_data = me.get("character_data", {})
	if not (me_char_data is Dictionary):
		me_char_data = {}
	var threats = _scan_incoming_threats(obs, me_x, me_y, my_id, me_char, op_char, me_state)
	var op_super_threat = _contains_any_keyword(op_state, SUPER_THREAT_KEYWORDS)
	var op_rush_threat = _contains_any_keyword(op_state, RUSH_THREAT_KEYWORDS)
	var op_attacking = _contains_any_keyword(op_state, ATTACKING_KEYWORDS)

	return {
		"me": me,
		"op": op,
		"my_id": my_id,
		"me_char": me_char,
		"op_char": op_char,
		"me_char_data": me_char_data,
		"me_feints": int(me.get("feints_remaining", 0)),
		"me_x": me_x,
		"me_y": me_y,
		"op_x": op_x,
		"op_y": op_y,
		"dx": dx,
		"dy": dy,
		"dy_abs": dy_abs,
		"euclid_dist": euclid_dist,
		"toward": toward,
		"dist": dist,
		"band": band,
		"me_corner": abs(me_x) > 600.0,
		"op_corner": abs(op_x) > 600.0,
		"me_facing": str(me.get("facing", "left")),
		"me_meter": int(me.get("meter", 0)),
		"me_burst": int(me.get("burst", 0)),
		"me_can_feint": bool(me.get("can_feint", false)),
		"me_hp": me_hp,
		"op_hp": op_hp,
		"me_hp_ratio": me_hp_ratio,
		"op_hp_ratio": op_hp_ratio,
		"me_state": me_state,
		"op_state": op_state,
		"me_hurt": me_hurt,
		"op_hurt": op_hurt,
		"op_down": op_down,
		"op_blockstun": op_blockstun,
		"op_air": op_air,
		"me_air": me_air,
		"op_high": op_high,
		"me_combo": me_combo,
		"op_combo": op_combo,
		"comboing": comboing,
		"being_comboed": being_comboed,
		"incoming_proj": bool(threats["incoming_proj"]),
		"proj_close": bool(threats["proj_close"]),
		"loic_threat": bool(threats["loic_threat"]),
		"own_orb_active": bool(threats["own_orb_active"]),
		"op_super_threat": op_super_threat,
		"op_rush_threat": op_rush_threat,
		"op_attacking": op_attacking,
	}


func _count_recent(action_name: String) -> int:
	var occ = 0
	for item in _recent:
		if str(item) == action_name:
			occ += 1
	return occ


func _score_move(move: Dictionary, ctx: Dictionary) -> float:
	var name = str(move.get("action", ""))
	var tags = classify_action(name)

	# Hard suppression checks before base scoring or modifiers.
	if _has_zero_xy_spec(move.get("payload_spec", null)):
		return 0.005
	if _has_tag(tags, "passive"):
		return 0.005
	if _has_tag(tags, "taunt"):
		return 0.005
	if name == "KillProcess" and not (bool(ctx["op_high"]) and float(ctx["dist"]) < 235.0):
		return 0.005
	if bool(ctx["op_hurt"]) and not bool(ctx["incoming_proj"]) and name.begins_with("Parry"):
		return 0.005

	var table = SITUATION_WEIGHTS[str(ctx["band"])]
	var has_scored = false
	var weight = 0.0
	for t in tags:
		if NON_SCORED_TAGS.find(t) != -1:
			continue
		var tw = float(table.get(t, 0.5))
		if not has_scored or tw > weight:
			weight = tw
			has_scored = true
	if not has_scored:
		weight = 0.5

	var dist = float(ctx["dist"])
	var euclid_dist = float(ctx["euclid_dist"])
	var dy_abs = float(ctx["dy_abs"])
	var op_high = bool(ctx["op_high"])
	var op_air = bool(ctx["op_air"])
	var me_air = bool(ctx["me_air"])
	var op_down = bool(ctx["op_down"])
	var op_hurt = bool(ctx["op_hurt"])
	var comboing = bool(ctx["comboing"])
	var incoming_proj = bool(ctx["incoming_proj"])
	var op_super_threat = bool(ctx["op_super_threat"])
	var op_rush_threat = bool(ctx["op_rush_threat"])
	var op_attacking = bool(ctx["op_attacking"])
	var me_hp_ratio = float(ctx["me_hp_ratio"])
	var me_corner = bool(ctx["me_corner"])

	var op_state_str = str(ctx["op_state"])
	var proj_close = bool(ctx.get("proj_close", false))
	var loic_threat = bool(ctx.get("loic_threat", false))
	var own_orb_active = bool(ctx.get("own_orb_active", false))
	var me_char = str(ctx.get("me_char", ""))
	var me_char_data = ctx.get("me_char_data", {})
	if not (me_char_data is Dictionary):
		me_char_data = {}
	var op_super_ranged = (
		op_state_str.find("LOIC") != -1
		or op_state_str.find("TimeBullet") != -1
		or op_state_str.find("SuperLaunch") != -1
		or op_state_str.find("SparkBomb") != -1
	)
	var op_super_in_range = op_super_threat and (euclid_dist < 190.0 or (op_super_ranged and proj_close))
	var active_threat = proj_close or op_super_in_range
	var real_defend_threat = (
		active_threat
		or (op_attacking and euclid_dist < 130.0 and dy_abs < 95.0)
		or (op_rush_threat and euclid_dist < 195.0 and dy_abs < 105.0)
	)

	if name == "ParryAfterWhiff" and not real_defend_threat:
		return 0.005
	if (name == "ParryHigh" or name == "ParryAfterWhiff") and not proj_close and (euclid_dist >= 135.0 or dy_abs >= 100.0):
		return 0.005
	if name == "ParrySuper" and not proj_close and (euclid_dist >= 185.0 or dy_abs >= 125.0):
		return 0.005

	# Range and height gating.
	if (
		(_has_tag(tags, "melee_strike") or _has_tag(tags, "melee_grab"))
		and not (me_air and _has_tag(tags, "air_strike"))
		and (dist >= 105.0 or op_high or dy_abs >= 75.0)
	):
		weight *= 0.02
	if _has_tag(tags, "melee_grab") and op_air:
		weight *= 0.02
	if (
		["Grab", "HitGrab", "HitGrab2", "BiteGrab", "CommandGrab", "DisembowelHitGrab", "DisembowelHitGrabNeutral"].find(name) != -1
		and (dist >= 50.0 or op_air or dy_abs >= 45.0)
	):
		weight *= 0.02
	if _has_tag(tags, "pressure") and (dist >= 130.0 or op_high or dy_abs >= 90.0):
		weight *= 0.02
	if _has_tag(tags, "reach_grab") and not _has_tag(tags, "vacuum") and (dist >= 180.0 or op_high or dy_abs >= 105.0):
		weight *= 0.02
	if (
		_has_tag(tags, "reach_strike")
		and not _has_tag(tags, "antiair")
		and not (me_air and _has_tag(tags, "air_strike"))
		and (dist >= 150.0 or op_high or dy_abs >= 100.0)
	):
		weight *= 0.03
	if _has_tag(tags, "antiair") and name != "KillProcess" and (euclid_dist >= 185.0 or dy_abs >= 145.0):
		weight *= 0.05
	if (
		name == "LightningSlice"
		or name == "LightningSliceNeutral"
		or name == "LightningSliceCancel"
	) and dy_abs >= 110.0:
		weight *= 0.15
	if name == "Lasso" and euclid_dist >= 220.0:
		weight *= 0.25
	if _has_tag(tags, "ground_oki") and (dist >= 145.0 or op_air):
		weight *= 0.02
	if _has_tag(tags, "flamethrower") and (dist >= 220.0 or op_high):
		weight *= 0.03
	if _has_tag(tags, "air_grab") and (euclid_dist >= 145.0 or dy_abs >= 80.0):
		weight *= 0.02
	if _has_tag(tags, "air_strike") and euclid_dist >= 160.0:
		weight *= 0.03
	if _has_tag(tags, "dive") and (euclid_dist >= 175.0 or float(ctx["op_y"]) < float(ctx["me_y"])):
		weight *= 0.03
	if name == "LOIC" and dist < 115.0 and not op_down:
		weight *= 0.05
	if (name == "Grenade" or name == "Missile") and dist < 85.0 and not op_down:
		weight *= 0.25
	if (name == "Grenade" or name == "Missile" or name == "LOIC") and dist < 95.0 and (
		op_attacking or op_rush_threat or op_super_threat
	):
		weight *= 0.1
	if name == "Impale" or name == "ImpaleTeleport":
		if dist >= 270.0:
			weight *= 0.3
		elif dist < 95.0 and not (comboing or op_down):
			weight *= 0.35
	if name == "FastTeleport" and not comboing and not op_down:
		if euclid_dist < 165.0:
			weight *= 0.12
		else:
			weight *= 0.40
	if name == "Foresight" or name == "ForesightNeutral":
		if euclid_dist < 140.0 or comboing or me_air:
			weight *= 0.08
	if name == "Brandish" or name == "QuickerDraw":
		if euclid_dist < 120.0 or me_air:
			weight *= 0.10
		else:
			weight *= 0.35
	if (name == "1000Cuts" or name == "Orb" or name == "Caltrops" or name == "JukeCharge") and dist < 95.0 and (
		op_attacking or op_rush_threat or op_super_threat
	):
		weight *= 0.1
	if name == "JukeCharge":
		if euclid_dist < 165.0 or dist < 110.0 or me_air or op_attacking or op_rush_threat or op_super_threat:
			weight *= 0.04
		if int(_use_counts.get("JukeCharge", 0)) >= 2:
			weight *= 0.35
	if (name == "Substitution" or name == "BackSway") and euclid_dist < 65.0 and not real_defend_threat:
		weight *= 0.12
	if name == "UpwardSwipeAir":
		if not me_air and not op_air:
			weight *= 0.05
		elif float(ctx["op_y"]) > float(ctx["me_y"]) + 4.0:
			weight *= 0.08
		elif float(ctx["op_y"]) >= float(ctx["me_y"]) - 10.0:
			weight *= 0.32
	if name == "3Combo" and float(ctx["op_y"]) > float(ctx["me_y"]) + 4.0:
		weight *= 0.08
	if name == "ConjureStorm" and euclid_dist < 100.0 and not op_air and not comboing:
		weight *= 0.08
	if name == "Orb" and (euclid_dist < 115.0 or own_orb_active):
		weight *= 0.06
	if name == "GunThrow":
		var bullets_left_gt = int(me_char_data.get("bullets_left", 0))
		if bullets_left_gt > 0 or euclid_dist < 165.0:
			weight *= 0.12
	if me_char == "Cowboy" and (name == "Shoot" or name == "Shoot2"):
		var bullets_left_sh = int(me_char_data.get("bullets_left", 0))
		if bullets_left_sh > 0 and euclid_dist >= 115.0 and euclid_dist <= 420.0 and not active_threat:
			weight *= 2.3

	# Escape continuous LOIC beams instead of standing inside and parrying.
	if loic_threat:
		if name == "ParryHigh" or name == "ParrySuper" or name == "ParryAfterWhiff":
			weight *= 0.15
		if _has_tag(tags, "move") or _has_tag(tags, "approach") or _has_tag(tags, "retreat"):
			weight *= 2.2

	# Empty-air defense suppression.
	if not real_defend_threat:
		if name == "ParryHigh" or name == "ParrySuper" or name == "ParryAfterWhiff":
			weight *= 0.06 if euclid_dist >= 115.0 else 0.40
		elif name == "SpotDodge" or name == "Roll":
			weight *= 0.08 if (euclid_dist >= 150.0 or me_air) else 0.45

	# Signature move tuning.
	if name == "LOIC" and (dist >= 130.0 or op_down) and not active_threat:
		weight *= 1.5
	if _has_tag(tags, "super") and not active_threat:
		var me_meter = int(ctx["me_meter"])
		if me_meter >= 400:
			weight *= 1.45 * _super_scale
		elif me_meter >= 200:
			weight *= 1.25 * _super_scale
	if name == "Drive" and int(_use_counts.get("Drive", 0)) >= 3:
		weight *= 0.6

	# Tactical modifiers.
	if op_air:
		if _has_tag(tags, "antiair"):
			if name == "KillProcess" and op_high and dist < 235.0:
				weight *= 3.2
			elif name != "KillProcess":
				weight *= 2.4
		if _has_tag(tags, "air_grab") and me_air and euclid_dist < 145.0:
			weight *= 2.0
		if _has_tag(tags, "air_strike") and me_air and euclid_dist < 160.0:
			weight *= 1.8

	if bool(ctx["op_blockstun"]):
		if _has_tag(tags, "melee_grab") and dist < 105.0:
			weight *= 3.2
		if _has_tag(tags, "reach_grab") and dist < 180.0:
			weight *= 3.0

	if op_down:
		if _has_tag(tags, "oki") and (
			(_has_tag(tags, "ground_oki") and dist < 145.0)
			or (_has_tag(tags, "flamethrower") and dist < 220.0)
			or (not _has_tag(tags, "ground_oki") and not _has_tag(tags, "flamethrower"))
		):
			weight *= 3.0
		if _has_tag(tags, "pressure") and dist < 120.0:
			weight *= 2.2
		if _has_tag(tags, "approach") and dist >= 160.0:
			weight *= 1.8
		if _has_tag(tags, "zone"):
			weight *= 1.4

	if op_hurt and not incoming_proj and _has_tag(tags, "defend"):
		weight *= 0.05

	# Threat responses.
	if active_threat:
		if name == "ParrySuper":
			weight = max(weight * 4.5, 11.0) * _defend_scale
		elif name == "ParryHigh" or name == "ParryAfterWhiff":
			weight = max(weight * 3.0, 8.5) * _defend_scale

	if op_rush_threat and euclid_dist < 220.0:
		if name == "Lariat":
			weight *= 1.8
		elif name == "ParrySuper":
			weight *= 2.2 * _defend_scale
		elif name == "ParryHigh":
			weight *= 2.0 * _defend_scale
		elif name == "CornerCarryHitGrab" and dist < 165.0 and not op_high:
			weight *= 1.5
		elif name == "Flamethrower" and dist < 200.0 and not op_high:
			weight *= 1.4

	if op_attacking and euclid_dist < 135.0:
		if _has_tag(tags, "defend"):
			weight *= 2.2 * _defend_scale
		if _has_tag(tags, "fast"):
			weight *= 1.6

	if me_hp_ratio < 0.30:
		if _has_tag(tags, "defend"):
			weight *= 1.5
		if _has_tag(tags, "retreat"):
			weight *= 1.3

	# Retreat and spacing in Drive stance.
	if _has_tag(tags, "retreat") and not me_corner and dist < 175.0:
		if me_hp_ratio < 0.35:
			weight *= 3.5
		elif op_attacking or op_rush_threat:
			weight *= 2.5

	# Air chase and corner escape jumps.
	if name == "Jump" or name == "SuperJump" or name == "ClapJump":
		if op_high and dist >= 175.0:
			weight *= 2.8
		if me_corner and dist < 175.0:
			weight *= 2.6

	if comboing:
		if _has_tag(tags, "antiair") and op_air:
			weight *= 2.0
		if _has_tag(tags, "melee_strike") and dist < 105.0 and not op_high:
			weight *= 1.6
		if _has_tag(tags, "reach_strike") and dist < 150.0 and not op_high:
			weight *= 1.6
		if _has_tag(tags, "air_strike") and euclid_dist < 160.0:
			weight *= 1.6

	# Opponent model.
	var total_obs = 0
	var parry_obs = 0
	var air_obs = 0
	for s in _op_states.keys():
		var c = int(_op_states[s])
		total_obs += c
		var ss = str(s)
		if ss.find("Parry") != -1:
			parry_obs += c
		if (
			ss.find("Dash") != -1
			or ss.find("Jump") != -1
			or ss.find("Air") != -1
			or ss.find("Fly") != -1
		):
			air_obs += c
	if total_obs > 0:
		var f_parry = float(parry_obs) / float(total_obs)
		var f_air = float(air_obs) / float(total_obs)
		if _has_tag(tags, "melee_grab") and dist < 105.0 and not op_air:
			weight *= 1.0 + 1.5 * f_parry
		if _has_tag(tags, "reach_grab") and (_has_tag(tags, "vacuum") or (dist < 180.0 and not op_high)):
			weight *= 1.0 + 1.5 * f_parry
		if _has_tag(tags, "antiair"):
			weight *= 1.0 + 1.5 * f_air

	# Per-match variety shaping and hard consecutive defense decay.
	if _has_tag(tags, "defend"):
		if _consec_defend >= 2:
			weight *= 0.06
		elif _consec_defend == 1:
			weight *= 0.30
	var use_count = int(_use_counts.get(name, 0))
	if use_count == 0 and weight >= 1.0:
		weight *= 1.5
	var occ = _count_recent(name)
	if occ > 0:
		weight *= max(0.15, pow(0.45, float(occ)))
	if weight >= 0.5 and use_count > 0:
		weight /= min(3.5, 1.0 + 0.35 * float(use_count))

	return max(0.0001, weight)


func _sort_scored_desc(a: Dictionary, b: Dictionary) -> bool:
	return float(a["score"]) > float(b["score"])


func _pick_weighted(candidates: Array, ctx: Dictionary) -> Dictionary:
	var scored = []
	var max_s = -1.0
	for m in candidates:
		var s = _score_move(m, ctx)
		scored.append({"move": m, "score": s})
		if s > max_s:
			max_s = s
	var threshold = max_s * 0.25
	var kept = []
	for item in scored:
		if float(item["score"]) >= threshold:
			kept.append(item)
	kept.sort_custom(self, "_sort_scored_desc")
	if kept.size() > 8:
		kept.resize(8)

	var inv_temp = 1.0 / _temperature
	var weights = []
	var total = 0.0
	for item in kept:
		var w = pow(float(item["score"]), inv_temp)
		weights.append(w)
		total += w
	if total <= 0.0 or not _is_finite_num(total):
		return kept[0]["move"]
	var r = _rng.randf() * total
	var acc = 0.0
	for i in range(kept.size()):
		acc += float(weights[i])
		if r <= acc:
			return kept[i]["move"]
	return kept[kept.size() - 1]["move"]


func fill(spec, field_name: String, ctx: Dictionary, action_name: String = ""):
	var norm = _normalize_spec(spec)
	if norm == null:
		return null

	var ui_kind = str(norm.get("ui_kind", "")).to_lower()
	var props = norm.get("properties", null)
	var t = str(norm.get("type", ""))

	# CountOption descriptor: {"count": int}
	if ui_kind == "count" or (
		(props is Dictionary)
		and props.size() == 1
		and props.has("count")
		and (props["count"] is Dictionary)
		and (str(props["count"].get("type", "")) == "integer" or str(props["count"].get("type", "")) == "number")
	):
		var c_schema = props["count"]
		var lo = int(c_schema.get("minimum", 1))
		var hi = int(c_schema.get("maximum", lo))
		if hi < lo:
			hi = lo
		var fname_low = field_name.to_lower()
		var n = lo
		if fname_low.find("parry") != -1 or fname_low.find("timing") != -1:
			n = _rng.randi_range(lo, int(min(hi, lo + 7)))
		elif fname_low.find("delay") != -1:
			n = _rng.randi_range(lo, int(min(hi, lo + 10)))
		else:
			n = _rng.randi_range(lo, hi)
		if str(c_schema.get("type", "")) == "number":
			return {"count": float(n)}
		return {"count": int(n)}

	# HorizSlider descriptor: {"x": int}
	if ui_kind == "horiz_slider" or (
		(props is Dictionary)
		and props.size() == 1
		and props.has("x")
		and (props["x"] is Dictionary)
		and (str(props["x"].get("type", "")) == "integer" or str(props["x"].get("type", "")) == "number")
	):
		var x_schema = props["x"]
		var lo = int(x_schema.get("minimum", 0))
		var hi = int(x_schema.get("maximum", lo))
		if hi < lo:
			hi = lo
		var fname_low = field_name.to_lower()
		var n = lo
		if fname_low.find("delay") != -1:
			n = _rng.randi_range(lo, int(min(hi, lo + 35)))
		elif fname_low.find("height") != -1:
			n = _rng.randi_range(int(max(lo, min(hi, 25))), hi)
		elif fname_low.find("distance") != -1:
			n = _rng.randi_range(int(max(lo, min(hi, 30))), hi)
		else:
			n = _rng.randi_range(lo, hi)
		if str(x_schema.get("type", "")) == "number":
			return {"x": float(n)}
		return {"x": int(n)}

	# OptionButton descriptor: {"id": int, "name": String}
	if ui_kind == "option_button" or (
		(props is Dictionary)
		and props.size() == 2
		and props.has("id")
		and props.has("name")
		and (props["id"] is Dictionary)
		and (props["name"] is Dictionary)
	):
		var id_schema = props["id"]
		var name_schema = props["name"]
		var ids = id_schema.get("enum", [])
		var names = name_schema.get("enum", [])
		if (ids is Array) and (names is Array) and not ids.empty() and ids.size() == names.size():
			var idx = 0
			if names.size() > 1 and str(names[0]).to_lower().find("no ") != -1:
				if bool(ctx["comboing"]) or _rng.randf() < 0.80:
					idx = _rng.randi_range(1, names.size() - 1)
				else:
					idx = 0
			else:
				idx = _rng.randi_range(0, names.size() - 1)
			return {"id": int(ids[idx]), "name": str(names[idx])}
		return {
			"id": int(id_schema.get("default", id_schema.get("minimum", 0))),
			"name": str(name_schema.get("default", "")),
		}

	# XY descriptor: {"x": num, "y": num}
	if ui_kind == "xy" or ((props is Dictionary) and props.size() == 2 and props.has("x") and props.has("y")):
		var x_schema = props["x"]
		var y_schema = props["y"]
		var dx = float(ctx["dx"])
		var dy = float(ctx["dy"])
		var toward = int(ctx["toward"])
		var x_lo = float(x_schema.get("minimum", -100))
		var x_hi = float(x_schema.get("maximum", 100))
		var y_lo = float(y_schema.get("minimum", -100))
		var y_hi = float(y_schema.get("maximum", 100))
		if x_lo >= -1.0 and x_hi <= 1.0 and y_lo >= -1.0 and y_hi <= 1.0:
			var u_wx = 0.0
			var u_wy = 0.0
			if action_name == "Roll":
				u_wx = float(toward if _rng.randf() < 0.5 else -toward)
				u_wy = 0.0
			else:
				u_wx = float(toward)
				if dy < -20.0:
					u_wy = -1.0
				elif dy > 20.0:
					u_wy = 1.0
				else:
					u_wy = 0.0
			var ix = int(_cast_bound_value(u_wx, x_schema))
			var iy = int(_cast_bound_value(u_wy, y_schema))
			if action_name == "Missile" and ix == 0 and iy == 0:
				if x_lo < 0.0:
					ix = -1
				elif x_hi > 0.0:
					ix = 1
				elif y_lo < 0.0:
					iy = -1
				elif y_hi > 0.0:
					iy = 1
			if _xy_relative and str(ctx["me_facing"]) == "left" and x_lo < 0.0 and x_hi > 0.0:
				ix = -ix
			return {"x": ix, "y": iy}

		var mag = _hypot(dx, dy)
		var aim_x = float(toward * 100)
		var aim_y = 0.0
		if mag > 0.000001:
			aim_x = (dx / mag) * 100.0
			aim_y = (dy / mag) * 100.0

		var wx = 0.0
		var wy = 0.0
		if field_name == "Trajectory":
			wx = float(toward) * _rng.randf_range(40.0, 80.0)
			wy = -_rng.randf_range(30.0, 70.0)
		elif field_name == "JumpArc":
			var dir_sign = -toward if (float(ctx["me_hp_ratio"]) < 0.30 and float(ctx["dist"]) < 130.0) else toward
			wx = float(dir_sign) * _rng.randf_range(20.0, 80.0)
			wy = -_rng.randf_range(50.0, 100.0)
		elif field_name == "Start":
			wx = float(toward * 30)
			wy = 0.0
		elif field_name == "End":
			wx = float(toward * 90)
			wy = aim_y
		elif action_name == "Roll" and field_name == "Direction":
			wx = float((toward if _rng.randf() < 0.5 else -toward) * 100)
			wy = 0.0
		elif action_name == "LightningSlice" or action_name == "LightningSliceCancel":
			# LightningSlice.gd offsets its hitbox from (me_x + facing * 128, me_y - 16)
			# by xy_to_dir(data.x, data.y, 86.0) in world space.
			var ls_facing = -1.0 if str(ctx["me_facing"]).to_lower() == "left" else 1.0
			var off_x = dx - ls_facing * 128.0
			var off_y = dy
			wx = (off_x / 86.0) * 100.0
			wy = (off_y / 86.0) * 100.0
			var ls_mag = _hypot(wx, wy)
			if ls_mag > 100.0:
				wx = (wx / ls_mag) * 100.0
				wy = (wy / ls_mag) * 100.0
		else:
			wx = aim_x + _rng.randf_range(-10.0, 10.0)
			wy = aim_y + _rng.randf_range(-10.0, 10.0)
			if abs(dx) >= 20.0 and abs(dx) >= abs(dy) * 0.25:
				if wx * float(toward) <= 0.0:
					wx = float(toward * 10)

		if (action_name == "QuickSlash" or action_name == "QuickSlashNeutral") and not bool(ctx["me_air"]) and wy > 0.0:
			wy = 0.0

		if _xy_relative and str(ctx["me_facing"]) == "left":
			wx = -wx

		return {
			"x": _cast_bound_value(wx, x_schema),
			"y": _cast_bound_value(wy, y_schema),
		}

	# Generic object: populate every property (required first).
	if t == "object" or (props is Dictionary):
		var pdict = props if (props is Dictionary) else {}
		var ordered_keys = []
		var req = norm.get("required", [])
		if req is Array:
			for rk in req:
				if ordered_keys.find(rk) == -1:
					ordered_keys.append(rk)
		for k in pdict.keys():
			if ordered_keys.find(k) == -1:
				ordered_keys.append(k)
		var out = {}
		for k in ordered_keys:
			if pdict.has(k) and (pdict[k] is Dictionary):
				out[k] = fill(pdict[k], str(k), ctx, action_name)
		return out

	if t == "boolean" or ui_kind == "checkbox":
		if field_name == "Self":
			return false
		if field_name == "Auto":
			return true
		if field_name == "Jump":
			return bool(ctx["op_air"])
		if field_name == "Dash":
			if action_name == "Grab":
				return float(ctx["dist"]) >= 42.0 and float(ctx["dist"]) <= 85.0
			return float(ctx["dist"]) > 130.0
		return _rng.randf() < 0.3

	if t == "integer":
		var lo = int(norm.get("minimum", 0))
		var hi = int(norm.get("maximum", lo))
		if hi < lo:
			hi = lo
		return int(_rng.randi_range(lo, hi))

	if t == "number":
		var lo = float(norm.get("minimum", 0.0))
		var hi = float(norm.get("maximum", lo))
		if hi < lo:
			hi = lo
		return float(_rng.randf_range(lo, hi))

	if t == "string" or t == "direction" or ui_kind == "enum" or ui_kind == "direction8":
		var raw_choices = norm.get("enum", [])
		var choices = []
		if raw_choices is Array:
			for c in raw_choices:
				choices.append(str(c))
		if choices.empty():
			return str(norm.get("default", ""))
		var preferred = ["up_forward", "forward"] if bool(ctx["op_air"]) else ["forward", "up_forward"]
		for p in preferred:
			if choices.find(p) != -1:
				return p
		return str(choices[_rng.randi_range(0, choices.size() - 1)])

	return _default_value(norm)


func _compute_di(ctx: Dictionary):
	if bool(ctx["me_hurt"]) or bool(ctx["being_comboed"]):
		var me_x = float(ctx["me_x"])
		var me_y = float(ctx["me_y"])
		var away_sign = -int(ctx["toward"])
		var di_x = 0
		var di_y = -35
		if abs(me_x) > 540.0:
			di_x = 90 if me_x < 0.0 else -90
			di_y = -45
		elif me_y < -110.0:
			di_x = away_sign * 85
			di_y = 50 if _rng.randf() < 0.5 else -55
		else:
			var roll = _rng.randf()
			if roll < 0.34:
				di_x = away_sign * 90
				di_y = -35
			elif roll < 0.67:
				di_x = away_sign * 100
				di_y = 0
			else:
				di_x = away_sign * 85
				di_y = 40
		return {
			"x": int(_clamp_float(float(di_x), -100.0, 100.0)),
			"y": int(_clamp_float(float(di_y), -100.0, 100.0)),
		}
	return null


func _should_feint(move: Dictionary, ctx: Dictionary) -> bool:
	var supports = move.get("supports", {})
	if not (supports is Dictionary) or not bool(supports.get("feint", false)):
		return false
	var me_feints = int(ctx.get("me_feints", 0))
	if me_feints <= 0:
		return false
	var name = str(move.get("action", ""))
	if name == "" or name == "Continue" or name == "Burst" or name.begins_with("Parry"):
		return false
	var tags = classify_action(name)
	if (
		_has_tag(tags, "defend")
		or _has_tag(tags, "passive")
		or _has_tag(tags, "taunt")
		or _has_tag(tags, "wakeup")
		or _has_tag(tags, "burst")
		or _has_tag(tags, "retreat")
	):
		return false
	if bool(ctx["comboing"]) or bool(ctx["op_hurt"]):
		return false
	if float(ctx["euclid_dist"]) >= 225.0:
		return false
	var is_commit = (
		_has_tag(tags, "melee_strike")
		or _has_tag(tags, "reach_strike")
		or _has_tag(tags, "melee_grab")
		or _has_tag(tags, "reach_grab")
		or _has_tag(tags, "air_strike")
		or _has_tag(tags, "air_grab")
		or _has_tag(tags, "dive")
		or _has_tag(tags, "pressure")
		or _has_tag(tags, "antiair")
		or _has_tag(tags, "approach")
	)
	if not is_commit:
		return false
	var high_commit = (
		_has_tag(tags, "reach_strike")
		or _has_tag(tags, "melee_grab")
		or _has_tag(tags, "reach_grab")
		or _has_tag(tags, "pressure")
		or _has_tag(tags, "dive")
		or _has_tag(tags, "antiair")
	)
	var prob = 0.50
	if _difficulty == "brutal":
		if me_feints >= 2:
			prob = 0.80
		elif high_commit:
			prob = 0.55
		else:
			return false
	elif _difficulty == "casual":
		prob = 0.15
	return _rng.randf() < prob


func _valid_di(value):
	if not (value is Dictionary):
		return null
	if value.size() != 2 or not value.has("x") or not value.has("y"):
		return null
	var vx = value["x"]
	var vy = value["y"]
	var x_ok = (typeof(vx) == TYPE_INT or (typeof(vx) == TYPE_REAL and vx == floor(vx)))
	var y_ok = (typeof(vy) == TYPE_INT or (typeof(vy) == TYPE_REAL and vy == floor(vy)))
	if not x_ok or not y_ok:
		return null
	var ix = int(vx)
	var iy = int(vy)
	if ix < -100 or ix > 100 or iy < -100 or iy > 100:
		return null
	return {"x": ix, "y": iy}


func _build_decision_envelope(
	request: Dictionary,
	move: Dictionary,
	data,
	di,
	feint: bool,
	reverse: bool,
	reason: String
) -> Dictionary:
	var supports = move.get("supports", {})
	if not (supports is Dictionary):
		supports = {}
	return {
		"type": "action_decision",
		"version": "v2",
		"payload": {
			"match_id": str(request.get("match_id", "")),
			"turn_id": int(request.get("turn_id", 0)),
			"player_id": str(request.get("player_id", "p2")),
			"policy_id": "local_rule_ai/" + _difficulty,
			"action": str(move.get("action", "")),
			"data": data,
			"extra": {
				"di": _valid_di(di) if bool(supports.get("di", false)) else null,
				"feint": bool(supports.get("feint", false)) and feint,
				"reverse": bool(supports.get("reverse", false)) and reverse,
				"prediction": null,
			},
			"notes": reason,
		},
	}


func _record_choice(action: String, tick) -> void:
	_use_counts[action] = int(_use_counts.get(action, 0)) + 1
	if _recent.size() >= MAX_RECENT:
		_recent.pop_front()
	_recent.append(action)
	if _has_tag(classify_action(action), "defend"):
		_consec_defend += 1
	else:
		_consec_defend = 0
	if action != "Continue":
		_consec_no_cancel = 0
	if tick != null and PROJ_SPAWN_ACTIONS.find(action) != -1:
		_last_proj_cast_tick = int(tick)


func _all_names_in(names: Array, allowed: Array) -> bool:
	for n in names:
		if allowed.find(n) == -1:
			return false
	return true


func decide(request: Dictionary, validator) -> Dictionary:
	var match_id = str(request.get("match_id", ""))
	if match_id != _match_id:
		reset_match(match_id)

	var obs = request.get("observation", {})
	var tick = obs.get("tick", null) if (obs is Dictionary) else null
	var ctx = _extract_context(request)
	var op_state = str(ctx["op_state"])
	if op_state != "":
		_op_states[op_state] = int(_op_states.get(op_state, 0)) + 1

	if bool(ctx["being_comboed"]):
		if _combo_start_hp == null:
			_combo_start_hp = int(ctx["me_hp"])
	else:
		_combo_start_hp = null

	var legal_raw = request.get("legal_actions", [])
	if not (legal_raw is Array) or legal_raw.empty():
		return {}

	var legal = []
	var legal_names = []
	var legal_by_name = {}
	for m in legal_raw:
		if not (m is Dictionary):
			continue
		var mname = str(m.get("action", ""))
		if mname == "":
			continue
		legal.append(m)
		if not legal_by_name.has(mname):
			legal_by_name[mname] = m
			legal_names.append(mname)
	if legal.empty():
		return {}

	# 1. Only Continue available.
	if legal_names.size() == 1 and legal_names[0] == "Continue":
		var only_move = legal_by_name["Continue"]
		var di = _compute_di(ctx)
		_record_choice("Continue", tick)
		return _build_decision_envelope(request, only_move, null, di, false, false, "only_continue")

	# 2. Active-move cancel prompt -> smart cancel under close pressure, else finish cleanly.
	if legal_by_name.has("Continue") and _all_names_in(
		legal_names, ["Continue", "WhiffInstantCancel", "InstantCancel"]
	):
		var cancel_di = _compute_di(ctx)
		var cancel_dist = float(ctx["euclid_dist"])
		var cancel_danger = bool(ctx["op_attacking"]) or bool(ctx["op_rush_threat"]) or bool(ctx["op_super_threat"])
		if legal_by_name.has("InstantCancel") and cancel_dist < 120.0 and (cancel_danger or _consec_no_cancel >= 2):
			_consec_no_cancel = 0
			_record_choice("InstantCancel", tick)
			return _build_decision_envelope(request, legal_by_name["InstantCancel"], null, cancel_di, false, false, "smart_instant_cancel")
		if (
			legal_by_name.has("WhiffInstantCancel")
			and cancel_dist < 95.0
			and (cancel_danger or _consec_no_cancel >= 3)
			and (float(ctx["me_hp_ratio"]) < 0.60 or _consec_no_cancel >= 4)
		):
			_consec_no_cancel = 0
			_record_choice("WhiffInstantCancel", tick)
			return _build_decision_envelope(request, legal_by_name["WhiffInstantCancel"], null, cancel_di, false, false, "smart_whiff_cancel")
		var cont_move = legal_by_name["Continue"]
		_consec_no_cancel += 1
		_record_choice("Continue", tick)
		return _build_decision_envelope(request, cont_move, null, cancel_di, false, false, "no_cancel_continue")

	# 3. Forced hitstun Burst/Continue choice with range guard and anti-bait timing.
	if (
		_all_names_in(legal_names, ["Burst", "Continue"])
		and legal_by_name.has("Burst")
		and int(ctx["me_burst"]) > 0
	):
		var lost = (int(_combo_start_hp) - int(ctx["me_hp"])) if _combo_start_hp != null else 0
		var op_combo = int(ctx["op_combo"])
		var burst_in_range = float(ctx["euclid_dist"]) <= 105.0 and float(ctx["dy_abs"]) <= 95.0
		var low_hp_burst = float(ctx["me_hp_ratio"]) < 0.35 and op_combo >= _burst_low_hp_combo and lost >= 60
		var combo_burst = (
			(op_combo >= _burst_combo_thresh and (lost >= 100 or _rng.randf() < 0.65))
			or op_combo >= (_burst_combo_thresh + 1)
			or lost >= _burst_lost_thresh
		)
		var should_burst = burst_in_range and (combo_burst or low_hp_burst)
		var forced_name = "Burst" if should_burst else ("Continue" if legal_by_name.has("Continue") else "")
		if forced_name != "":
			var forced_move = legal_by_name[forced_name]
			var di = _compute_di(ctx)
			_record_choice(forced_name, tick)
			return _build_decision_envelope(
				request,
				forced_move,
				null,
				di,
				false,
				false,
				"burst_rule(combo=%d,lost=%d)" % [op_combo, lost]
			)

	# General weighted Top-K sampling with validation retry loop.
	var pool = legal.duplicate()
	for _attempt in range(6):
		if pool.empty():
			break
		var chosen = _pick_weighted(pool, ctx)
		var name = str(chosen.get("action", ""))
		var spec = chosen.get("payload_spec", {})
		var di = _compute_di(ctx)
		var use_feint = _should_feint(chosen, ctx)
		var data = null
		if (spec is Dictionary) and not spec.empty():
			data = fill(spec, name, ctx, name)
		var envelope = _build_decision_envelope(
			request,
			chosen,
			data,
			di,
			use_feint,
			false,
			"band=%s,dist=%d" % [str(ctx["band"]), int(ctx["dist"])]
		)
		if validator == null or validator.validate_decision(envelope, request) == "":
			_record_choice(name, tick)
			return envelope

		if use_feint:
			var no_feint_env = _build_decision_envelope(
				request,
				chosen,
				data,
				di,
				false,
				false,
				"band=%s,dist=%d" % [str(ctx["band"]), int(ctx["dist"])]
			)
			if validator.validate_decision(no_feint_env, request) == "":
				_record_choice(name, tick)
				return no_feint_env

		var fb_data = default_payload(spec)
		var fb_envelope = _build_decision_envelope(
			request, chosen, fb_data, di, false, false, "default_payload_fallback"
		)
		if validator.validate_decision(fb_envelope, request) == "":
			_record_choice(name, tick)
			return fb_envelope

		var next_pool = []
		for m in pool:
			if str(m.get("action", "")) != name:
				next_pool.append(m)
		pool = next_pool

	# Final guaranteed fallback.
	var final_move = legal[0]
	var final_data = null
	if legal_by_name.has("Continue"):
		final_move = legal_by_name["Continue"]
		final_data = null
	else:
		var found_empty = false
		for m in legal:
			var mspec = m.get("payload_spec", {})
			if not (mspec is Dictionary) or mspec.empty():
				final_move = m
				final_data = null
				found_empty = true
				break
		if not found_empty:
			final_data = default_payload(final_move.get("payload_spec", {}))

	var final_name = str(final_move.get("action", ""))
	var final_di = _compute_di(ctx)
	_record_choice(final_name, tick)
	return _build_decision_envelope(request, final_move, final_data, final_di, false, false, "final_fallback")


func extract_context_public(request: Dictionary) -> Dictionary:
	return _extract_context(request)


func record_external_choice(action: String, tick) -> void:
	_record_choice(action, tick)


func _score_combo_preselect(move: Dictionary, ctx: Dictionary) -> float:
	var name = str(move.get("action", ""))
	if (
		name == ""
		or name == "Continue"
		or name == "WhiffInstantCancel"
		or name == "InstantCancel"
		or name == "Burst"
		or name == "Brandish"
		or name == "QuickerDraw"
		or name == "Foresight"
		or name == "ForesightNeutral"
		or name == "TPStance"
		or name == "StoreMomentum"
	):
		return 0.0
	if _has_zero_xy_spec(move.get("payload_spec", null)):
		return 0.0

	var tags = classify_action(name)
	if (
		_has_tag(tags, "passive")
		or _has_tag(tags, "taunt")
		or _has_tag(tags, "defend")
		or _has_tag(tags, "burst")
		or _has_tag(tags, "wakeup")
	):
		return 0.0

	var dist = float(ctx["dist"])
	var euclid_dist = float(ctx["euclid_dist"])
	var dy_abs = float(ctx["dy_abs"])
	var op_air = bool(ctx["op_air"])
	var op_high = bool(ctx["op_high"])
	var me_air = bool(ctx["me_air"])
	var me_meter = int(ctx["me_meter"])
	var is_chase = _has_tag(tags, "approach") or _has_tag(tags, "move")
	var is_super = _has_tag(tags, "super")

	if _has_tag(tags, "melee_grab") and op_air:
		return 0.0
	if name == "KillProcess" and not op_high:
		return 0.0

	var score = 0.0
	if (_has_tag(tags, "melee_strike") or _has_tag(tags, "melee_grab")) and dist < 115.0 and not op_high and dy_abs < 85.0 and not me_air:
		score = max(score, 5.2)
	if _has_tag(tags, "reach_strike") and dist < 175.0 and dy_abs < 85.0 and not me_air:
		score = max(score, 4.8 if not op_high else 2.2)
	if _has_tag(tags, "reach_grab") and dist < 175.0 and dy_abs < 85.0 and not me_air:
		score = max(score, 4.4 if not op_high else 2.0)
	if _has_tag(tags, "antiair") and op_air and dy_abs < 155.0 and euclid_dist < 200.0:
		score = max(score, 5.0)
	if (_has_tag(tags, "air_strike") or _has_tag(tags, "air_grab") or _has_tag(tags, "dive")) and (op_air or me_air) and euclid_dist < 185.0:
		score = max(score, 5.0)
	if is_super and not is_chase and me_meter >= 100:
		score = max(score, 5.1 if (euclid_dist < 190.0 or _has_tag(tags, "zone")) else 2.2)
	if _has_tag(tags, "pressure") and dist < 135.0 and dy_abs < 85.0 and not me_air:
		score = max(score, 4.2)
	if _has_tag(tags, "zone") and dist >= 120.0:
		score = max(score, 2.8)
	if is_chase:
		if euclid_dist >= 145.0 and not is_super:
			score = max(score, 3.2)
		elif euclid_dist >= 155.0 and is_super and me_meter >= 100:
			score = max(score, 3.0)
		else:
			score = max(score, 0.8)

	if score <= 0.0:
		if dist < 140.0:
			score = 1.6
		elif op_air:
			score = 1.4
		else:
			score = 1.0

	if _has_tag(tags, "fast"):
		score *= 1.25

	return score


func _build_combo_ctx_with_lead(ctx: Dictionary) -> Dictionary:
	var lead = ctx.duplicate(true)
	var op = ctx.get("op", {})
	if not (op is Dictionary):
		return lead
	var vel = op.get("velocity", {})
	if not (vel is Dictionary):
		return lead
	var op_vx = float(vel.get("x", 0))
	var op_vy = float(vel.get("y", 0))
	var me_x = float(ctx["me_x"])
	var me_y = float(ctx["me_y"])
	var lead_op_x = float(ctx["op_x"]) + op_vx * 4.0
	var lead_op_y = float(ctx["op_y"]) + op_vy * 4.0
	if lead_op_y > 0.0:
		lead_op_y = 0.0
	var dx = lead_op_x - me_x
	var dy = lead_op_y - me_y
	lead["op_x"] = lead_op_x
	lead["op_y"] = lead_op_y
	lead["dx"] = dx
	lead["dy"] = dy
	lead["dy_abs"] = abs(dy)
	lead["dist"] = abs(dx)
	lead["euclid_dist"] = _hypot(dx, dy)
	lead["toward"] = 1 if dx >= 0.0 else -1
	lead["op_air"] = lead_op_y < -8.0
	lead["op_high"] = lead_op_y < -30.0
	return lead


func _sort_combo_candidates_desc(a: Dictionary, b: Dictionary) -> bool:
	return float(a["pre_score"]) > float(b["pre_score"])


func get_combo_candidates(request: Dictionary, validator, max_count: int) -> Array:
	var legal_raw = request.get("legal_actions", [])
	if not (legal_raw is Array) or legal_raw.empty() or max_count <= 0:
		return []

	var ctx = _extract_context(request)
	var lead_ctx = _build_combo_ctx_with_lead(ctx)

	var scored = []
	var seen_names = {}
	for m in legal_raw:
		if not (m is Dictionary):
			continue
		var mname = str(m.get("action", ""))
		if mname == "" or seen_names.has(mname):
			continue
		seen_names[mname] = true
		var ps = _score_combo_preselect(m, ctx)
		if ps <= 0.0:
			continue
		var tags = classify_action(mname)
		var is_chase = _has_tag(tags, "approach") or _has_tag(tags, "move")
		scored.append({
			"action": mname,
			"move": m,
			"tags": tags,
			"pre_score": ps,
			"is_super": _has_tag(tags, "super"),
			"is_chase": is_chase,
		})

	if scored.empty():
		return []

	var attack_items = []
	var chase_items = []
	for item in scored:
		if bool(item["is_chase"]):
			chase_items.append(item)
		else:
			attack_items.append(item)

	attack_items.sort_custom(self, "_sort_combo_candidates_desc")
	chase_items.sort_custom(self, "_sort_combo_candidates_desc")

	var euclid_dist = float(ctx["euclid_dist"])
	var chosen_items = []
	var chosen_names = {}

	if euclid_dist < 145.0:
		var attack_cap = int(max(1, max_count - 1))
		for item in attack_items:
			if chosen_items.size() >= attack_cap:
				break
			var aname = str(item["action"])
			chosen_items.append(item)
			chosen_names[aname] = true
		var chase_added = 0
		for item in chase_items:
			if chase_added >= 1 or chosen_items.size() >= max_count:
				break
			var cname = str(item["action"])
			if chosen_names.has(cname):
				continue
			chosen_items.append(item)
			chosen_names[cname] = true
			chase_added += 1
	else:
		var top_attack_cap = int(max(0, max_count - 2))
		for item in attack_items:
			if chosen_items.size() >= top_attack_cap:
				break
			if float(item["pre_score"]) < 4.0:
				break
			var aname = str(item["action"])
			chosen_items.append(item)
			chosen_names[aname] = true
		var chase_added = 0
		for item in chase_items:
			if chase_added >= 2 or chosen_items.size() >= max_count:
				break
			var cname = str(item["action"])
			if chosen_names.has(cname):
				continue
			chosen_items.append(item)
			chosen_names[cname] = true
			chase_added += 1
		for item in attack_items:
			if chosen_items.size() >= max_count:
				break
			var aname2 = str(item["action"])
			if chosen_names.has(aname2):
				continue
			chosen_items.append(item)
			chosen_names[aname2] = true

	var out = []
	for item in chosen_items:
		var move = item["move"]
		var aname = str(item["action"])
		var spec = move.get("payload_spec", {})
		var data = null
		if (spec is Dictionary) and not spec.empty():
			data = fill(spec, aname, lead_ctx, aname)
		var env = _build_decision_envelope(
			request, move, data, null, false, false, "combo_candidate"
		)
		if validator != null and validator.validate_decision(env, request) != "":
			var fb_data = default_payload(spec)
			env = _build_decision_envelope(
				request, move, fb_data, null, false, false, "combo_candidate"
			)
			if validator.validate_decision(env, request) != "":
				continue
		out.append({
			"action": aname,
			"move": move,
			"envelope": env,
			"tags": item["tags"],
			"is_super": bool(item["is_super"]),
			"is_chase": bool(item["is_chase"]),
		})
	return out


func _sort_neutral_candidates_desc(a: Dictionary, b: Dictionary) -> bool:
	return float(a["policy_score"]) > float(b["policy_score"])


func get_neutral_candidates(request: Dictionary, validator, max_count: int) -> Array:
	var legal_raw = request.get("legal_actions", [])
	if not (legal_raw is Array) or legal_raw.empty() or max_count <= 0:
		return []

	var ctx = _extract_context(request)
	var euclid_dist = float(ctx["euclid_dist"])
	var proj_close = bool(ctx.get("proj_close", false))

	var offense_items = []
	var move_items = []
	var defend_items = []
	var seen_names = {}

	for m in legal_raw:
		if not (m is Dictionary):
			continue
		var mname = str(m.get("action", ""))
		if (
			mname == ""
			or seen_names.has(mname)
			or mname == "Continue"
			or mname == "Burst"
			or mname == "WhiffInstantCancel"
			or mname == "InstantCancel"
		):
			continue
		seen_names[mname] = true
		var tags = classify_action(mname)
		if _has_tag(tags, "passive") or _has_tag(tags, "taunt"):
			continue
		var pscore = _score_move(m, ctx) * _rng.randf_range(0.88, 1.12)
		var is_defend = _has_tag(tags, "defend")
		var is_move = _has_tag(tags, "move") or _has_tag(tags, "retreat")
		var is_offense = (
			_has_tag(tags, "melee_strike")
			or _has_tag(tags, "reach_strike")
			or _has_tag(tags, "melee_grab")
			or _has_tag(tags, "reach_grab")
			or _has_tag(tags, "air_strike")
			or _has_tag(tags, "air_grab")
			or _has_tag(tags, "antiair")
			or _has_tag(tags, "dive")
			or _has_tag(tags, "pressure")
			or _has_tag(tags, "zone")
			or _has_tag(tags, "approach")
		)
		var entry = {
			"action": mname,
			"move": m,
			"tags": tags,
			"is_defend": is_defend,
			"is_move": is_move,
			"is_super": _has_tag(tags, "super"),
			"policy_score": pscore,
		}
		if is_defend:
			defend_items.append(entry)
		elif is_move and not is_offense:
			move_items.append(entry)
		else:
			offense_items.append(entry)

	offense_items.sort_custom(self, "_sort_neutral_candidates_desc")
	move_items.sort_custom(self, "_sort_neutral_candidates_desc")
	defend_items.sort_custom(self, "_sort_neutral_candidates_desc")

	var chosen_items = []
	var chosen_names = {}
	var allow_defend = (euclid_dist < 150.0) or proj_close or (bool(ctx.get("incoming_proj", false)) and not bool(ctx.get("loic_threat", false)))
	var reserved = 1 + (1 if allow_defend else 0)
	var off_cap = int(max(1, max_count - reserved))

	for item in offense_items:
		if chosen_items.size() >= off_cap:
			break
		chosen_items.append(item)
		chosen_names[str(item["action"])] = true

	if not move_items.empty() and chosen_items.size() < max_count:
		var m_item = move_items[0]
		if not chosen_names.has(str(m_item["action"])):
			chosen_items.append(m_item)
			chosen_names[str(m_item["action"])] = true

	if allow_defend and not defend_items.empty() and chosen_items.size() < max_count:
		var d_item = defend_items[0]
		if not chosen_names.has(str(d_item["action"])):
			chosen_items.append(d_item)
			chosen_names[str(d_item["action"])] = true

	for item in offense_items:
		if chosen_items.size() >= max_count:
			break
		var aname = str(item["action"])
		if chosen_names.has(aname):
			continue
		chosen_items.append(item)
		chosen_names[aname] = true

	for item in move_items:
		if chosen_items.size() >= max_count:
			break
		var mname2 = str(item["action"])
		if chosen_names.has(mname2):
			continue
		chosen_items.append(item)
		chosen_names[mname2] = true

	var out = []
	var di = _compute_di(ctx)
	for item in chosen_items:
		var move = item["move"]
		var aname = str(item["action"])
		var spec = move.get("payload_spec", {})
		var data = null
		if (spec is Dictionary) and not spec.empty():
			data = fill(spec, aname, ctx, aname)
		var use_feint = _should_feint(move, ctx)
		var env = _build_decision_envelope(
			request, move, data, di, use_feint, false, "neutral_candidate"
		)
		if validator != null and validator.validate_decision(env, request) != "":
			if use_feint:
				env = _build_decision_envelope(
					request, move, data, di, false, false, "neutral_candidate"
				)
			if validator.validate_decision(env, request) != "":
				var fb_data = default_payload(spec)
				env = _build_decision_envelope(
					request, move, fb_data, di, false, false, "neutral_candidate"
				)
				if validator.validate_decision(env, request) != "":
					continue
		out.append({
			"action": aname,
			"move": move,
			"envelope": env,
			"tags": item["tags"],
			"is_defend": bool(item["is_defend"]),
			"is_move": bool(item["is_move"]),
			"is_super": bool(item["is_super"]),
			"policy_score": float(item["policy_score"]),
		})
	return out
