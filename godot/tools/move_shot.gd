## Screenshot a scripted moment in the real game scene (effects, poses, props), for checking by eye.
##
##   godot --path godot -s res://tools/move_shot.gd -- --p1=hamza --p2=ryokan --inputs="30:qcf+punch" \
##       --frames=60,70,80 --out=/abs/prefix
##
## --inputs: comma-separated "<frame>:<input or motion>" for P1. Motions (qcf, qcb, dpf, dpb, hcf, hcb, double_qcf)
## are expanded like the CPU enters them, the button on the last frame; anything else is an InputFrame spec
## ("punch", "down+kick", "right"). P2 stands still unless --p2-cpu=HARD. Frames count from the start of FIGHT
## (the round intro is skipped). --p1-meter=100 starts P1 with meter (supers). Writes <out>_<frame>.png for every --frames entry, then quits.
## Needs a display (not --headless).
extends SceneTree

class Scripted:
	extends AIController
	var plan := {}          # sim frame -> InputFrame
	var start := 0
	func _init(c: CharacterData) -> void:
		super(c, "MEDIUM", 1)
	func think(_me: FighterSim, _opp: FighterSim, frame: int, _projectiles: Array[ProjectileSim] = []) -> InputFrame:
		return plan.get(frame - start, InputFrame.new())


var main: Node
var args := {}
var shots: Array[int] = []
var scripted: Scripted
var fight_start := -1


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	for s in str(args.get("frames", "60")).split(","):
		shots.append(int(s))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var ids: Array = CharacterDB.ids()
	main.char_ids = ids
	main.sel["fighter"] = ids.find(args.get("p1", "hamza"))
	main.sel["opponent"] = ids.find(args.get("p2", "ryokan")) + 1
	main.sel["mode"] = 1                       # 2 PLAYERS: no CPU on either side
	main.start_match()
	var sim: MatchSim = main.sim
	scripted = Scripted.new(sim.f1.character)
	for part in str(args.get("inputs", "")).split(",", false):
		var fv := part.split(":", true, 1)
		var at := int(fv[0])
		var spec := fv[1]
		if FT.MOTION_NAMES.has(spec.split("+")[0]):
			var button := spec.split("+")[1] if spec.contains("+") else "punch"
			var seq := AIController.build_motion_inputs(FT.MOTION_NAMES[spec.split("+")[0]], button, true)
			for i in seq.size():
				scripted.plan[at + i] = seq[i]
		else:
			scripted.plan[at] = InputFrame.parse(spec)
	sim.ai1 = scripted
	sim.f1.simple_controls = false        # the script enters classic stick motions (the game gives humans simple controls)
	sim.f1.super_meter = int(args.get("p1-meter", "0"))
	if args.has("p2-cpu"):
		sim.ai2 = AIController.new(sim.f2.character, args["p2-cpu"], 2)


func _process(_delta: float) -> bool:
	var sim: MatchSim = main.sim
	if sim == null:
		return false
	if fight_start < 0:
		if sim.phase == MatchSim.Phase.FIGHT:
			fight_start = sim.frame
			scripted.start = sim.frame
		return false
	var t := sim.frame - fight_start
	# a render frame can cover two sim steps, so take every shot whose frame has passed (named by its request)
	for want: int in shots.duplicate():
		if t >= want:
			shots.erase(want)
			pending += 1
			_capture(want)
	return shots.is_empty() and pending == 0


var pending := 0

func _capture(t: int) -> void:
	await RenderingServer.frame_post_draw
	var path := "%s_%d.png" % [args.get("out", "/tmp/move_shot"), t]
	root.get_viewport().get_texture().get_image().save_png(path)
	print("saved ", path)
	pending -= 1
