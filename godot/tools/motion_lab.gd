## Motion lab: measures how a rig MOVES, frame by frame, in the real sim (docs/RELEASE_PLAN.md, Phase A).
## Claude can't watch motion, so smoothness is turned into numbers:
##   - speed: mean angular speed of the body bones (deg/frame);
##   - pops: a bone turning more than POP_DEG in one frame and POP_SPIKE times faster than on the frames either
##     side (a snap, e.g. a state change with no blend; a quick blended move isn't one);
##   - dead stops: the whole body nearly stops for a frame between two moving stretches (key -> stop -> key);
##   - jerk: RMS third difference of the bone angles (spiky = robotic);
##   - foot slide: px the planted foot travels along the ground while it should stay put.
## Hitstop frames are left out (frozen on purpose). Angles are in rig space, so facing doesn't matter.
## Recording only reads the sim and the view's pose functions; it never changes either.
## The command-line runner (strips, curves, move tables) is tools/motion_lab_run.gd.
class_name MotionLab
extends RefCounted

const POP_DEG := 20.0          # a bone turning this fast (deg/frame)...
const POP_SPIKE := 2.0         # ...and this many times faster than on the frames either side is a snap
const STOP_RATIO := 0.25       # a frame this slow compared with both sides...
const STOP_MIN := 1.5          # ...which both move at least this fast (deg/frame) is a dead stop
const STOP_WINDOW := 4
const SLIDE_STATES := [FT.State.IDLE, FT.State.WALK_FORWARD, FT.State.WALK_BACKWARD, FT.State.CROUCH,
	FT.State.ATTACK_STARTUP, FT.State.ATTACK_ACTIVE, FT.State.ATTACK_RECOVERY]

var rig: FighterRig
## Record what the fight view draws (the sim's pose blended across state changes by PoseBlender); false = the
## sim's own pose, for before/after numbers (--no-blend).
var blend := true
## false = PoseBlender without its overlap trail (Phase A step 2), for before/after numbers (--no-overlap).
var overlap := true
var _blender := PoseBlender.new()
var body: PackedInt32Array = []    # bone indices measured (everything but cloth)
## One entry per recorded frame: {t, state, timer, hitstop, grounded, facing, plant, pose, ang, feet, low}
var frames: Array[Dictionary] = []


func _init(r: FighterRig) -> void:
	rig = r
	for i in rig.names.size():
		if not (i in rig.cloth):
			body.append(i)


static func state_name(s: int) -> String:
	return FT.State.keys()[s]


## Record fighter `f` as the game would draw it on this frame. Call once per sim frame, in order.
func record(f: FighterSim, t: int, ctx := {}) -> void:
	var pose: Dictionary
	if blend:
		if not overlap:
			_blender.overlap = null
		pose = _blender.step(f, rig, ctx).duplicate()
	else:
		pose = RigPoses.pose_for(f, rig.id, ctx)
		rig.add_cloth_sway(pose, f)
	var xf := rig.pose_transforms(pose)
	var ang := PackedFloat32Array()
	for i in rig.names.size():
		ang.append(rad_to_deg(xf[i].get_rotation()))
	var feet := {}
	for side: String in ["near", "far"]:
		var i: int = rig.index.get(side + "_foot", -1)
		if i >= 0:
			var o := xf[i].origin
			feet[side] = Vector2(f.pos_x + o.x * rig.scale * f.facing, f.pos_y + o.y * rig.scale)
	var low := ""
	if feet.size() == 2:
		low = "near" if feet["near"].y >= feet["far"].y else "far"
	frames.append({"t": t, "state": f.state, "timer": f.state_timer, "hitstop": f.hitstop_frames,
		"grounded": f.is_grounded, "facing": f.facing, "plant": str(pose.get("plant", "feet")), "pose": pose,
		"ang": ang, "feet": feet, "low": low, "attack": f.current_attack.id if f.in_attack and f.current_attack else ""})


## Frames that move (hitstop left out), as indices into `frames`.
func _moving() -> Array[int]:
	var out: Array[int] = []
	for k in frames.size():
		if int(frames[k]["hitstop"]) <= 0:
			out.append(k)
	return out


## Per-frame angular velocity (deg/frame) of every bone between consecutive moving frames, unwrapped.
## Returns [{k (index into frames), w: PackedFloat32Array}], one per moving frame after the first.
func velocities() -> Array[Dictionary]:
	var mv := _moving()
	var out: Array[Dictionary] = []
	for j in range(1, mv.size()):
		var a: PackedFloat32Array = frames[mv[j - 1]]["ang"]
		var b: PackedFloat32Array = frames[mv[j]]["ang"]
		var w := PackedFloat32Array()
		for i in a.size():
			w.append(wrapf(b[i] - a[i], -180.0, 180.0))
		out.append({"k": mv[j], "w": w})
	return out


func _speed(w: PackedFloat32Array) -> float:
	var s := 0.0
	for i in body:
		s += absf(w[i])
	return s / maxf(1.0, body.size())


## All the numbers. Totals plus a per-state breakdown (keyed by state name).
func analyze() -> Dictionary:
	var vel := velocities()
	var speed := PackedFloat32Array()
	for v in vel:
		speed.append(_speed(v["w"]))
	var pops: Array[Dictionary] = []
	var stops: Array[int] = []                # indices into frames
	var jerk_sum := 0.0
	var jerk_n := 0
	var by_state := {}
	for j in vel.size():
		var k: int = vel[j]["k"]
		var w: PackedFloat32Array = vel[j]["w"]
		var sn := state_name(int(frames[k]["state"]))
		if not by_state.has(sn):
			by_state[sn] = {"frames": 0, "speed": 0.0, "pops": 0, "stops": 0, "jerk": 0.0, "jerk_n": 0, "slide": 0.0}
		var st: Dictionary = by_state[sn]
		st["frames"] += 1
		st["speed"] += speed[j]
		# a pop is a spike: a bone turning fast on this frame but much slower on the frames either side, so a quick
		# blended move (several fast frames in a row) is motion, not a snap
		var worst := -1
		for i in body:
			if absf(w[i]) <= POP_DEG:
				continue
			var side := 0.0
			if j > 0:
				side = maxf(side, absf(vel[j - 1]["w"][i]))
			if j + 1 < vel.size():
				side = maxf(side, absf(vel[j + 1]["w"][i]))
			if absf(w[i]) > POP_SPIKE * side and (worst < 0 or absf(w[i]) > absf(w[worst])):
				worst = i
		if worst >= 0:
			var prev: int = vel[j - 1]["k"] if j > 0 else k
			pops.append({"k": k, "t": frames[k]["t"], "bone": rig.names[worst], "deg": w[worst],
				"from": state_name(int(frames[prev]["state"])), "to": sn})
			st["pops"] += 1
		if j >= STOP_WINDOW and j + STOP_WINDOW < vel.size():
			var before := 0.0
			var after := 0.0
			for d in range(1, STOP_WINDOW + 1):
				before = maxf(before, speed[j - d])
				after = maxf(after, speed[j + d])
			var around := minf(before, after)
			if around >= STOP_MIN and speed[j] < STOP_RATIO * around and _is_local_min(speed, j):
				stops.append(k)
				st["stops"] += 1
		if j >= 2:
			var w1: PackedFloat32Array = vel[j - 1]["w"]
			var w2: PackedFloat32Array = vel[j - 2]["w"]
			for i in body:
				var jk := w[i] - 2.0 * w1[i] + w2[i]
				jerk_sum += jk * jk
				jerk_n += 1
				st["jerk"] += jk * jk
				st["jerk_n"] += 1
	# foot slide: the lower foot of a planted, grounded fighter should not travel
	var slide := 0.0
	var mv := _moving()
	for j in range(1, mv.size()):
		var a: Dictionary = frames[mv[j - 1]]
		var b: Dictionary = frames[mv[j]]
		if not (a["grounded"] and b["grounded"]) or a["plant"] != "feet" or b["plant"] != "feet":
			continue
		if a["low"] != b["low"] or a["low"] == "" or a["facing"] != b["facing"] or not (int(b["state"]) in SLIDE_STATES):
			continue
		var d := absf(b["feet"][b["low"]].x - a["feet"][a["low"]].x)
		slide += d
		by_state[state_name(int(b["state"]))]["slide"] += d
	for sn in by_state:
		var st: Dictionary = by_state[sn]
		st["speed"] = st["speed"] / maxf(1, st["frames"])
		st["jerk"] = sqrt(st["jerk"] / maxf(1, st["jerk_n"]))
		st.erase("jerk_n")
	var total_speed := 0.0
	for s in speed:
		total_speed += s
	# a turning chest (FighterRig.turns): the biggest step in one frame, hit frames left out (they snap by design)
	var turn := 0.0
	if not rig.turns.is_empty():
		for j in range(1, mv.size()):
			if int(frames[mv[j]]["state"]) != FT.State.ATTACK_ACTIVE:
				turn = maxf(turn, absf(rig._turn_cell(frames[mv[j]]["pose"]) - rig._turn_cell(frames[mv[j - 1]]["pose"]))
					* float(rig.turns["step"]))
	return {"turn": turn, "frames": vel.size(), "speed": total_speed / maxf(1, speed.size()), "speed_curve": speed,
		"vel": vel, "pops": pops, "stops": stops, "jerk": sqrt(jerk_sum / maxf(1, jerk_n)), "slide": slide,
		"by_state": by_state}


static func _is_local_min(s: PackedFloat32Array, j: int) -> bool:
	return s[j] <= s[j - 1] and s[j] <= s[j + 1]


## One line of numbers, for tables.
static func summary_line(r: Dictionary) -> String:
	return "frames %4d  speed %5.2f  pops %3d  stops %3d  jerk %6.2f  slide %6.1f px  turn %5.1f" % [
		r["frames"], r["speed"], r["pops"].size(), r["stops"].size(), r["jerk"], r["slide"], r["turn"]]


## Multi-line report: totals, per state, and every pop.
static func report(r: Dictionary) -> String:
	var lines: Array[String] = ["TOTAL       " + summary_line(r), "",
		"%-16s %6s %6s %5s %5s %7s %8s" % ["state", "frames", "speed", "pops", "stops", "jerk", "slide px"]]
	var names: Array = r["by_state"].keys()
	names.sort()
	for sn: String in names:
		var st: Dictionary = r["by_state"][sn]
		lines.append("%-16s %6d %6.2f %5d %5d %7.2f %8.1f" % [sn, st["frames"], st["speed"], st["pops"], st["stops"],
			st["jerk"], st["slide"]])
	if not r["pops"].is_empty():
		lines.append("")
		lines.append("pops (> %d deg in one frame, %dx its neighbours):" % [int(POP_DEG), int(POP_SPIKE)])
		for p: Dictionary in r["pops"].slice(0, 40):
			lines.append("  t=%4d  %-16s %7.1f deg  %s -> %s" % [p["t"], p["bone"], p["deg"], p["from"], p["to"]])
		if r["pops"].size() > 40:
			lines.append("  ... %d more" % (r["pops"].size() - 40))
	return "\n".join(lines)
