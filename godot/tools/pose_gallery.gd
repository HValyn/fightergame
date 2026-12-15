## Render every pose of the shared library for one rig into a PNG, for checking poses by eye.
##   godot --path godot -s res://tools/pose_gallery.gd -- --rig=bashir --out=/abs/path.png [--zoom=2]
##   [--weapon=pole (any fighter can hold any weapon; none = bare hands)] [--art=old] (default: the new art)
##   [--poses=guard,jab_active] [--cols=6]   (cells grow with zoom, so --zoom=6 gives close-ups)
## Needs a display (not --headless). Poses come from res://data/poses/poses.json.
extends SceneTree

var rig: FighterRig
var canvas: Node2D
var vp: SubViewport
var frames := 0
var out := ""
var zoom := 2.0
var cols := 6
var cell := Vector2(300, 400)


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	rig = FighterRig.load_id(str(args.get("rig", "bashir")), str(args.get("weapon", "")), args.get("art", "new") != "old")
	out = str(args.get("out", "user://pose_gallery.png"))
	zoom = float(args.get("zoom", "2"))
	if rig == null:
		printerr("no rig ", args.get("rig"))
		quit(1)
		return
	var names: Array = RigPoses.library(rig.id)["poses"].keys()
	if args.has("poses"):
		names = Array(str(args["poses"]).split(","))
	cols = int(args.get("cols", str(cols)))
	FighterRig.outline = not args.has("no-outline")
	cell *= maxf(1.0, zoom / 2.0)
	var rows := ceili(names.size() / float(cols))
	# draw off-screen: the window itself is clamped to the project's size
	vp = SubViewport.new()
	vp.size = Vector2i(int(cell.x * cols), int(cell.y * rows))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.transparent_bg = false
	root.add_child(vp)
	canvas = Node2D.new()
	canvas.draw.connect(_draw_all.bind(names))
	vp.add_child(canvas)


func _draw_all(names: Array) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, Vector2(vp.size)), Color("#5a5a60"))
	var font := ThemeDB.fallback_font
	for i in names.size():
		var origin := Vector2((i % cols) * cell.x, (i / cols) * cell.y)
		var feet := origin + Vector2(cell.x * 0.45, cell.y - 40)
		canvas.draw_line(Vector2(origin.x + 10, feet.y), Vector2(origin.x + cell.x - 10, feet.y), Color(1, 1, 1, 0.3), 2)
		rig.draw_pose(canvas, RigPoses.named(str(names[i]), rig.id), feet, 1, Color.WHITE, zoom)
		canvas.draw_set_transform(Vector2.ZERO)
		canvas.draw_string(font, origin + Vector2(8, 22), str(names[i]), HORIZONTAL_ALIGNMENT_LEFT, -1, 18)


func _process(_delta: float) -> bool:
	frames += 1
	if frames == 3:
		vp.get_texture().get_image().save_png(out)
		print("saved ", out)
		return true
	return false
