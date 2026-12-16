## Chooses a rig pose from simulation state (docs/RIG_PLAN.md step 5). Read-only on FighterSim:
## the pose is a pure function of the sim, so hitstop freezes it, replays reproduce it, and changing a
## move's frame data retimes its animation. Pose data: res://data/poses/poses.json (format documented there).
class_name RigPoses
extends RefCounted

const DIR := "res://data/poses"
const PATH := DIR + "/poses.json"

## Attack timing shapes (Phase A step 3), all view-side: the sim's frame data stays the timing.
const STRIKE_SHARE := 0.3      # the last part of startup (startups of 4+ frames) accelerates toward the hit pose
const CARRY := 0.35            # through the hit frames the pose carries on this far toward a follow-through pose
const OVERSHOOT := 0.12        # moves without one go this far past the hit pose along the strike

static var _libs: Dictionary = {}    # rig id ("" = shared) -> library
static var _holds: Dictionary = {}   # rig id -> how its weapon is held: {"pole_aim": .., "far_grip": ..} or {}


## Called when a rig is loaded with a weapon: the weapon's "hold" keys go into every pose that doesn't name them.
static func set_hold(rig_id: String, hold: Dictionary) -> void:
	if _holds.get(rig_id, {}) != hold:
		_libs.erase(rig_id)
	_holds[rig_id] = hold


## The shared library, merged with res://data/poses/<rig_id>.json when that exists. An override file has the
## same layout; each pose in it replaces single bone angles of the shared pose (or adds a new pose).
static func library(rig_id := "") -> Dictionary:
	if _libs.has(rig_id):
		return _libs[rig_id]
	var lib: Dictionary
	if rig_id == "":
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		lib = d if d is Dictionary else {"poses": {}, "loops": {}, "attacks": {}}
		if not lib.has("props"):
			lib["props"] = {}
	else:
		lib = library("").duplicate(true)
		var path := "%s/%s.json" % [DIR, rig_id]
		if FileAccess.file_exists(path):
			var o = JSON.parse_string(FileAccess.get_file_as_string(path))
			if o is Dictionary:
				for section in ["poses", "loops", "attacks", "props"]:
					var add: Dictionary = o.get(section, {})
					for k in add:
						if section == "poses" and lib["poses"].has(k):
							lib["poses"][k].merge(add[k], true)
						else:
							lib[section][k] = add[k]
		if Rig3D.enabled:
			_merge_depth(lib, rig_id)
		for k in lib["poses"]:
			lib["poses"][k].merge(_holds.get(rig_id, {}))
	_libs[rig_id] = lib
	return lib


## Rig3D pilot: res://data/poses/depth/<rig_id>.json adds "@twist"/"@swing" keys to the rig's poses. "defaults"
## go into every pose that doesn't name them; "poses" entries add keys to (or make) single poses.
static func _merge_depth(lib: Dictionary, rig_id: String) -> void:
	var path := "%s/%s.json" % [Rig3D.DEPTH_DIR, rig_id]
	if not FileAccess.file_exists(path):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (d is Dictionary):
		return
	var add: Dictionary = d.get("poses", {})
	for k in add:
		if lib["poses"].has(k):
			lib["poses"][k].merge(add[k], true)
		else:
			lib["poses"][k] = add[k]
	for k in lib["poses"]:
		lib["poses"][k].merge(d.get("defaults", {}))


static func clear_cache() -> void:
	_libs.clear()


static func named(name: String, rig_id := "") -> Dictionary:
	var poses: Dictionary = library(rig_id)["poses"]
	return poses.get(name, poses.get("guard", {}))


## Blend two poses. Angles lerp; "plant" comes from whichever side dominates.
static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for k in a:
		if k != "plant":
			out[k] = a[k]
	for k in b:
		if k == "plant":
			continue
		if b[k] is String:                      # a string value switches at the halfway point
			out[k] = b[k] if t >= 0.5 or not a.has(k) else a[k]
			continue
		out[k] = lerpf(float(a.get(k, 0.0)), float(b[k]), t)
	for k in a:
		if k != "plant" and not b.has(k) and not (a[k] is String):
			out[k] = lerpf(float(a[k]), 0.0, t)
	var pa: String = a.get("plant", "feet")
	var pb: String = b.get("plant", "feet")
	out["plant"] = pb if t >= 0.5 else pa
	return out


## A curve through several key poses (Phase A step 1): each value keeps moving through a key instead of
## stopping there, as the two-pose blend() did (key -> stop -> key read as robotic). Cubic Hermite with
## tangents from the neighbouring keys, shaped so the curve never swings past an authored pose: where a value
## turns round at a key (the top of a swing) or a key repeats (a hold), it rests there.
## `times`: each key's time (ascending); `t`: the time to sample. closed = a loop of length `period`, the last key
## running back into the first. Open curves start and end at rest. Text values (like "plant") switch halfway.
static func curve(keys: Array[Dictionary], times: PackedFloat32Array, t: float, closed := false,
		period := 0.0) -> Dictionary:
	var n := keys.size()
	if n == 1:
		return keys[0].duplicate()
	if closed:
		t = fposmod(t - times[0], period) + times[0]
	var seg := n - 1 if closed else n - 2
	for i in range(n - 1):
		if t < times[i + 1]:
			seg = i
			break
	if not closed:
		t = clampf(t, times[0], times[n - 1])
	var i1 := (seg + 1) % n
	var t0 := times[seg]
	var t1 := times[i1] if i1 > seg else times[i1] + period
	var h := maxf(0.0001, t1 - t0)
	var u := clampf((t - t0) / h, 0.0, 1.0)
	var u2 := u * u
	var u3 := u2 * u
	var h00 := 2.0 * u3 - 3.0 * u2 + 1.0
	var h10 := u3 - 2.0 * u2 + u
	var h01 := -2.0 * u3 + 3.0 * u2
	var h11 := u3 - u2
	var out := {}
	var names := {}
	for k: Dictionary in keys:
		for name in k:
			names[name] = true
	for name in names:
		var a: Variant = keys[seg].get(name)
		var b: Variant = keys[i1].get(name)
		if a is String or b is String or name == "plant":
			var pick: Variant = (b if u >= 0.5 else a)
			if pick == null:
				pick = a if b == null else b
			if pick != null:                           # neither key of this stretch has it: leave it out
				out[name] = pick
			continue
		var pa := float(a) if a != null else 0.0
		var pb := float(b) if b != null else 0.0
		var ma := _tangent(keys, times, seg, name, closed, period)
		var mb := _tangent(keys, times, i1, name, closed, period)
		out[name] = h00 * pa + h10 * h * ma + h01 * pb + h11 * h * mb
	if not out.has("plant"):
		out["plant"] = "feet"
	return out


## Slope of one value at key i (units per time): from the keys either side, 0 at a turn, a hold or an open end.
static func _tangent(keys: Array[Dictionary], times: PackedFloat32Array, i: int, name: String, closed: bool,
		period: float) -> float:
	var n := keys.size()
	if not closed and (i == 0 or i == n - 1):
		return 0.0
	var ip := (i - 1 + n) % n
	var inx := (i + 1) % n
	var tp := times[ip] - (period if ip > i else 0.0)
	var tn := times[inx] + (period if inx < i else 0.0)
	var p := float(keys[i].get(name, 0.0))
	var dp := p - float(keys[ip].get(name, 0.0))
	var dn := float(keys[inx].get(name, 0.0)) - p
	if dp * dn <= 0.0:
		return 0.0                                 # turning round here, or holding: rest on the key
	var m := (dp + dn) / maxf(0.0001, tn - tp)
	# no swinging past the keys either side (Fritsch-Carlson): limit the slope to 3x each neighbouring chord
	var sp := dp / maxf(0.0001, times[i] - tp)
	var sn := dn / maxf(0.0001, tn - times[i])
	return signf(m) * minf(absf(m), 3.0 * minf(absf(sp), absf(sn)))


static func smooth(t: float) -> float:
	t = clampf(t, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Cycle through a loop's key poses; `t` in sim frames.
static func loop(name: String, t: int, rig_id := "") -> Dictionary:
	var loops: Dictionary = library(rig_id)["loops"]
	if not loops.has(name):
		return named("guard", rig_id)
	var spec: Dictionary = loops[name]
	var keys: Array = spec["keys"]
	var frames := maxi(1, int(spec.get("frames", 40)))
	var per := float(frames) / keys.size()
	var poses: Array[Dictionary] = []
	var times := PackedFloat32Array()
	for k in keys.size():
		poses.append(named(str(keys[k]), rig_id))
		times.append(k * per)
	return curve(poses, times, float(t), true, float(frames))


static func _attack_spec(a: AttackData, rig_id: String) -> Dictionary:
	var attacks: Dictionary = library(rig_id)["attacks"]
	var h: String = ["high", "mid", "low", "overhead"][a.height]
	var button := a.button if a.button == "kick" else "punch"
	var keys: Array[String] = ["attack:" + a.id]
	var kind := special_kind(a)
	if kind != "":
		keys.append(kind)
	keys.append_array(["%s_%s" % [button, h], "%s_mid" % button, "punch_mid"])
	for key in keys:
		if attacks.has(key):
			return attacks[key]
	return {}


## Which generic special pose a move uses when it has no "attack:<id>" entry ("" = not a special).
static func special_kind(a: AttackData) -> String:
	if a.move_type == FT.MoveType.SUPER:
		return "special_throw" if a.is_throw() else "super"
	if not a.is_special():
		return ""
	if a.is_projectile():
		return "special_projectile"
	if a.is_throw():
		return "special_throw"
	if a.teleport_behind:
		return "special_vanish"
	if a.has("launcher") and a.has("invincible_startup"):
		return "special_rising"
	if a.has("airborne"):
		return "special_air"
	return ""


## The pose for this fighter on this sim frame.
## ctx (from the match, optional): {"intro": frames since the round intro began} or
## {"result": "win"/"lose", "t": frames} once the round is decided. Victory/defeat only show while the fighter is
## free (a fighter still falling from the KO keeps falling).
static func pose_for(f: FighterSim, rig_id := "", ctx := {}) -> Dictionary:
	var S := FT.State
	if ctx.has("intro") and f.is_grounded and not f.in_attack:
		return loop("intro", int(ctx["intro"]), rig_id)
	if ctx.has("result") and f.is_grounded and not f.in_attack \
			and f.state in [S.IDLE, S.WALK_FORWARD, S.WALK_BACKWARD, S.CROUCH]:
		return loop("victory" if ctx["result"] == "win" else "defeat", int(ctx.get("t", 0)), rig_id)
	var airborne := not f.is_grounded
	var p: Dictionary
	if f.in_attack and f.current_attack:
		p = _attack_pose(f, rig_id)
	else:
		match f.state:
			S.WALK_FORWARD:
				p = loop("walk_forward", f.state_timer, rig_id)
			S.WALK_BACKWARD:
				p = named("block_stand", rig_id) if f.is_blocking else loop("walk_backward", f.state_timer, rig_id)
			S.JUMP:
				p = blend(named("jump_up", rig_id), named("jump_fall", rig_id), smooth(clampf((f.vel_y + 6.0) / 12.0, 0.0, 1.0)))
			S.CROUCH:
				p = named("block_crouch", rig_id) if f.is_blocking else named("crouch", rig_id)
			S.BLOCKSTUN:
				p = named("block_crouch", rig_id) if f.block_crouching else named("block_stand", rig_id)
			S.HITSTUN:
				p = blend(named("guard", rig_id), named("hit", rig_id), smooth(f.state_timer / 4.0))
			S.KNOCKDOWN:
				p = named("knockdown", rig_id) if f.is_grounded else blend(named("hit", rig_id), named("knockdown", rig_id), 0.4)
			S.DASH_FORWARD:
				p = named("dash_forward", rig_id)
			S.DASH_BACKWARD:
				p = named("dash_backward", rig_id)
			_:
				p = named("block_stand", rig_id) if f.is_blocking else loop("idle", f.state_timer, rig_id)
	if airborne and p.get("plant", "feet") != "body":
		p["plant"] = "none"
	return p


static func _attack_pose(f: FighterSim, rig_id: String) -> Dictionary:
	var a := f.current_attack
	var spec := _attack_spec(a, rig_id)
	var base_name: String = spec.get("base", "guard")
	if not f.is_grounded:
		base_name = "jump_fall"
	var base := named(base_name, rig_id)
	var startup := named(str(spec.get("startup", "punch_startup")), rig_id)
	var active := named(str(spec.get("active", "punch_active")), rig_id)
	var S := FT.State
	# Phase A step 3: the wind-up flows into a fast strike, and the body keeps moving through the hit frames
	# (it used to snap into the hit pose in one frame and freeze there until recovery: most of what the motion
	# lab measured as snaps and dead stops). The first hit frame is still exactly the hit pose, so it lines up
	# with the hitbox (tools/hitbox_check.gd measures that frame, test_rig the last one too).
	var finish := _hit_end(startup, active, spec, rig_id)
	match f.state:
		S.ATTACK_STARTUP:
			var n := a.startup
			var k := f.attack_frame + 1                                     # 1 .. startup
			var strike := strike_frames(n)
			var wind := n - strike
			if k <= wind:
				return blend(base, startup, smooth(float(k) / wind))
			# one steady acceleration that the first hit frame completes: each frame moves further than the last,
			# so the hit lands fast without a jump
			var u := float(k - wind) / (strike + 1)
			return blend(startup, active, u * u)
		S.ATTACK_ACTIVE:
			var u := float(f.attack_frame - a.startup) / maxi(1, a.active)  # 0 on the first hit frame
			return blend(active, finish, 1.0 - (1.0 - u) * (1.0 - u))
		_:
			var into := f.attack_frame - a.startup - a.active
			var t := float(into + 1) / maxi(1, a.recovery)
			if spec.has("follow"):
				# follow-through: the first third of recovery carries on past the target, then settles back,
				# without stopping at the follow pose
				var follow := named(str(spec["follow"]), rig_id)
				return curve([finish, follow, base] as Array[Dictionary], PackedFloat32Array([0.0, 0.33, 1.0]), t)
			return blend(finish, base, smooth(t))


## How many of a move's startup frames accelerate into the hit (the rest wind up). PoseBlender finishes its blend
## into a move before these start.
static func strike_frames(startup: int) -> int:
	return 0 if startup < 4 else maxi(1, roundi(startup * STRIKE_SHARE))


## Where the hit frames end up: part of the way to the follow-through pose, or (without one) a little past the
## hit pose along the line of the strike (overshoot), before recovery settles back.
static func _hit_end(startup: Dictionary, active: Dictionary, spec: Dictionary, rig_id: String) -> Dictionary:
	if spec.has("follow"):
		return blend(active, named(str(spec["follow"]), rig_id), CARRY)
	return blend(startup, active, 1.0 + OVERSHOOT)
