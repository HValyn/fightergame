## Motion lab from the command line (numbers in tools/motion_lab.gd).
##
##   godot --headless --path godot -s res://tools/motion_lab_run.gd -- --p1=hamza --move=<move id>   one move
##   ... -- --p1=hamza --all-moves                     a table: every move of the fighter, one line each
##   ... -- --p1=hamza --walk                          walk forward, stand, walk back (foot slide)
##   ... -- --p1=hamza --cpu --seed=4 --frames=900     CPU vs CPU (HARD), everything that happens in a fight
## Options: --p2=<id> (default: the same fighter), --art=old, --rig3d (the 3D-skeleton pilot), --level=HARD, --no-blend (the sim's own poses, without
## the fight view's PoseBlender: the "before" numbers), --no-overlap (PoseBlender without the step-2 trail).
## Pictures (needs a display, so leave out --headless and add --disable-vsync before --):
##   --out=/abs/prefix  writes <prefix>_strip.png (every frame side by side, an onion-skin cell, and the speed curve
##   with state bands, red ticks = pops, orange ticks = dead stops) and <prefix>.txt (the report).
##   --from=N --to=M picks the frames for the strip (default: all, at most 48), --zoom=1.2, --cols=12.
extends SceneTree

var args := {}
var lab: MotionLab
var vp: SubViewport
var canvas: Node2D
var frames_drawn := 0
var strip: Array[int] = []          # indices into lab.frames
var result := {}
var cols := 12
var zoom := 1.2
var cell := Vector2(150, 210)
var fit := 1.0                      # rig zoom that makes a standing fighter fill ~70 % of a cell
const CURVE_H := 240.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.get("art", "new") == "old":
		FighterRig.art = "old"
	if args.has("rig3d"):
		Rig3D.set_enabled(true)
	var p1 := str(args.get("p1", "hamza"))
	var c1 := CharacterDB.get_character(p1)
	var c2 := CharacterDB.get_character(str(args.get("p2", p1)))
	if c1 == null or c2 == null:
		printerr("unknown fighter")
		quit(1)
		return
	var rig := FighterRig.for_character(c1.id, 1)
	if rig == null:
		printerr("no rig for ", c1.id)
		quit(1)
		return
	if args.has("all-moves"):
		_all_moves(c1, c2, rig)
		quit(0)
		return
	lab = MotionLab.new(rig)
	lab.blend = not args.has("no-blend")
	lab.overlap = not args.has("no-overlap")
	if args.has("move"):
		if not _run_move(lab, c1, c2, str(args["move"])):
			quit(1)
			return
	elif args.has("walk"):
		_run_walk(lab, c1, c2)
	else:
		_run_cpu(lab, c1, c2)
	result = lab.analyze()
	var text := MotionLab.report(result)
	print(text)
	if not args.has("out"):
		quit(0)
		return
	var f := FileAccess.open(str(args["out"]) + ".txt", FileAccess.WRITE)
	f.store_string(text + "\n")
	f.close()
	_start_drawing()


# ---------------------------------------------------------------------------
# scenarios
# ---------------------------------------------------------------------------
static func _find_move(fl: FrameLab, id: String) -> Dictionary:
	for mv: Dictionary in fl.moves:
		if mv["id"] == id:
			return mv
	return {}


## Neutral, the move, its recovery, and a little neutral after. Returns false for an unknown move.
static func _run_move(l: MotionLab, c1: CharacterData, c2: CharacterData, id: String) -> bool:
	var fl := FrameLab.new(c1, c2)
	var mv := _find_move(fl, id)
	if mv.is_empty():
		printerr("no move %s; moves: %s" % [id, ", ".join(fl.moves.map(func(m: Dictionary) -> String: return m["id"]))])
		return false
	var m := fl.new_match()
	m.f1.simple_controls = false
	var ins: Array[InputFrame] = mv["inputs"]
	const LEAD := 8
	var free_for := 0
	for t in 240:
		var i1: InputFrame = ins[t - LEAD] if t >= LEAD and t - LEAD < ins.size() else InputFrame.new()
		m.step(i1, InputFrame.new())
		l.record(m.f1, t)
		var started := t >= LEAD + ins.size()
		free_for = free_for + 1 if started and FrameLab.is_free(m.f1) and m.f1.is_grounded else 0
		if free_for >= 12:
			break
	return true


## Walk toward the opponent, stand, walk back (they start far apart).
static func _run_walk(l: MotionLab, c1: CharacterData, c2: CharacterData) -> void:
	var m := MatchSim.new(c1, c2)
	m.phase = MatchSim.Phase.FIGHT
	m.timer_enabled = false
	m.f1.simple_controls = false
	for t in 200:
		var i1 := InputFrame.new()
		if t < 80:
			i1.right = true
		elif t >= 110 and t < 190:
			i1.left = true
		m.step(i1, InputFrame.new())
		l.record(m.f1, t)


## CPU vs CPU from the start of FIGHT: everything a match throws at the rig (state changes, hits, jumps).
func _run_cpu(l: MotionLab, c1: CharacterData, c2: CharacterData) -> void:
	var seed_value := int(args.get("seed", "4"))
	var level := str(args.get("level", "HARD"))
	var m := MatchSim.new(c1, c2)
	m.phase = MatchSim.Phase.FIGHT
	m.ai1 = AIController.new(c1, level, seed_value)
	m.ai2 = AIController.new(c2, level, seed_value + 1000)
	for t in int(args.get("frames", "900")):
		if m.phase != MatchSim.Phase.FIGHT:
			break
		m.step()
		l.record(m.f1, t)


# ---------------------------------------------------------------------------
func _all_moves(c1: CharacterData, c2: CharacterData, rig: FighterRig) -> void:
	var fl := FrameLab.new(c1, c2)
	print("%-22s %s" % ["move", "numbers"])
	var tot := {"pops": 0, "stops": 0}
	for mv: Dictionary in fl.moves:
		var l := MotionLab.new(rig)
		l.blend = not args.has("no-blend")
		l.overlap = not args.has("no-overlap")
		_run_move(l, c1, c2, mv["id"])
		var r := l.analyze()
		tot["pops"] += r["pops"].size()
		tot["stops"] += r["stops"].size()
		print("%-22s %s" % [mv["id"], MotionLab.summary_line(r)])
	print("ALL MOVES: pops %d, dead stops %d" % [tot["pops"], tot["stops"]])


# ---------------------------------------------------------------------------
# pictures
# ---------------------------------------------------------------------------
func _start_drawing() -> void:
	zoom = float(args.get("zoom", "1.2"))
	cols = int(args.get("cols", "12"))
	cell *= zoom / 1.2
	var lo := int(args.get("from", "0"))
	var hi := int(args.get("to", "100000"))
	for k in lab.frames.size():
		var t: int = lab.frames[k]["t"]
		if t >= lo and t <= hi:
			strip.append(k)
	if strip.size() > 48:
		strip = strip.slice(0, 48)
	fit = cell.y * 0.62 / maxf(1.0, lab.rig.height_px())
	var n := strip.size() + 1                 # + the onion-skin cell
	var rows := ceili(n / float(cols))
	vp = SubViewport.new()
	vp.size = Vector2i(int(cell.x * cols), int(cell.y * rows + CURVE_H + 30))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	canvas = Node2D.new()
	canvas.draw.connect(_draw_all)
	vp.add_child(canvas)


func _feet_at(c: int) -> Vector2:
	return Vector2((c % cols) * cell.x + cell.x * 0.38, (c / cols) * cell.y + cell.y - 16)


func _draw_all() -> void:
	var font := ThemeDB.fallback_font
	canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(vp.size)), Color("#4a4a50"))
	var pops := {}
	for p: Dictionary in result["pops"]:
		pops[p["k"]] = true
	var stops := {}
	for k: int in result["stops"]:
		stops[k] = true
	for c in strip.size():
		var fr: Dictionary = lab.frames[strip[c]]
		var o := Vector2((c % cols) * cell.x, (c / cols) * cell.y)
		if pops.has(strip[c]):
			canvas.draw_rect(Rect2(o, cell), Color(0.6, 0.15, 0.15))
		elif stops.has(strip[c]):
			canvas.draw_rect(Rect2(o, cell), Color(0.6, 0.4, 0.1))
		var feet := _feet_at(c)
		canvas.draw_line(Vector2(o.x + 4, feet.y), Vector2(o.x + cell.x - 4, feet.y), Color(1, 1, 1, 0.25), 1)
		lab.rig.draw_pose(canvas, fr["pose"], feet, 1, Color.WHITE, fit)
		canvas.draw_set_transform(Vector2.ZERO)
		var label := "%d %s%s" % [fr["t"], MotionLab.state_name(int(fr["state"])).left(9),
			" hs" if int(fr["hitstop"]) > 0 else ""]
		canvas.draw_string(font, o + Vector2(4, 14), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	# onion skin: every strip frame over each other, oldest faintest
	var oc := strip.size()
	var of := _feet_at(oc)
	for c in strip.size():
		var a := 0.08 + 0.5 * c / maxf(1, strip.size() - 1)
		lab.rig.draw_pose(canvas, lab.frames[strip[c]]["pose"], of, 1, Color(1, 1, 1, a), fit)
	canvas.draw_set_transform(Vector2.ZERO)
	canvas.draw_string(font, Vector2((oc % cols) * cell.x + 4, (oc / cols) * cell.y + 14), "onion skin",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	_draw_curve(font, pops, stops)


## Body speed (deg/frame) over the whole recording, with state bands; the strip's frames are marked.
func _draw_curve(font: Font, pops: Dictionary, stops: Dictionary) -> void:
	var top := vp.size.y - CURVE_H - 10
	var w := float(vp.size.x) - 60
	var x0 := 50.0
	var vel: Array = result["vel"]
	var speed: PackedFloat32Array = result["speed_curve"]
	if speed.is_empty():
		return
	var hi := 1.0
	for s in speed:
		hi = maxf(hi, s)
	var n := speed.size()
	var colors := [Color("#555"), Color("#3a5a8a"), Color("#3a5a8a"), Color("#6a4a8a"), Color("#555"),
		Color("#8a7a2a"), Color("#a03030"), Color("#5a7a3a"), Color("#8a3a6a"), Color("#3a7a7a"), Color("#6a2a2a"),
		Color("#2a6a9a"), Color("#2a6a9a")]
	for j in n:
		var k: int = vel[j]["k"]
		var x := x0 + w * j / n
		canvas.draw_rect(Rect2(x, top, w / n + 0.5, CURVE_H), colors[int(lab.frames[k]["state"]) % colors.size()])
		if k in strip:
			canvas.draw_rect(Rect2(x, top + CURVE_H - 4, w / n + 0.5, 4), Color(1, 1, 1, 0.6))
	var pts := PackedVector2Array()
	for j in n:
		pts.append(Vector2(x0 + w * (j + 0.5) / n, top + CURVE_H - CURVE_H * 0.92 * speed[j] / hi))
	canvas.draw_polyline(pts, Color.WHITE, 1.5)
	for j in n:
		var k: int = vel[j]["k"]
		if pops.has(k):
			canvas.draw_line(Vector2(pts[j].x, top), Vector2(pts[j].x, top + 14), Color.RED, 2)
		if stops.has(k):
			canvas.draw_line(Vector2(pts[j].x, top + CURVE_H - 18), Vector2(pts[j].x, top + CURVE_H), Color.ORANGE, 2)
	canvas.draw_string(font, Vector2(4, top + 12), "%.0f" % hi, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	canvas.draw_string(font, Vector2(4, top + CURVE_H), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	canvas.draw_string(font, Vector2(x0, top - 4), "body speed deg/frame  |  " + MotionLab.summary_line(result),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 12)


func _process(_delta: float) -> bool:
	if vp == null:
		return false
	frames_drawn += 1
	if frames_drawn == 3:
		var path := str(args["out"]) + "_strip.png"
		vp.get_texture().get_image().save_png(path)
		print("saved ", path)
		return true
	return false
