## A cutout-animated fighter (docs/RIG_PLAN.md step 4), built from res://assets/rigs/<id>/rig.json
## (written by tools/rig_art/build_rig.py; format documented there).
##
## Godot note for Python devs: this does the same job as a Skeleton2D with Bone2D children, but by hand:
## each frame we walk the bone tree, multiply 2D transforms (forward kinematics) and draw each part with
## draw_texture() inside main.gd's _draw(). Real nodes would draw on top of main's HUD; this way the
## fighters stay in the same immediate-mode draw order as everything else. Pose = RigPoses.pose_for(sim).
class_name FighterRig
extends RefCounted

const ROOT := "res://assets/rigs"
const UP_BONES := ["chest", "head"]    # bones pointing up the body: "forward" is the other rotation sense
## Bones whose name contains one of these are loose cloth/hair and sway with movement (view only).
const CLOTH_WORDS := ["hem", "skirt", "panel", "kameez", "ghagra", "chadar", "shawl", "tail", "braid", "ponytail",
	"sash", "dupatta", "drape", "shalwar"]

static var _by_char: Dictionary = {}   # character id (moveset) -> FighterRig or null

var id := ""
var scale := 0.5                       # texture px -> world px
var names: PackedStringArray = []
var parent: PackedInt32Array = []
var rest_pos: Array[Vector2] = []
var length: PackedFloat32Array = []
var tex: Array[Texture2D] = []
var offset: Array[Vector2] = []
var tint: PackedFloat32Array = []
var sense: PackedFloat32Array = []     # +1 / -1: pose degrees -> Godot rotation
var draw_order: PackedInt32Array = []
var index: Dictionary = {}             # bone name -> index
var rest_ankle_y := 0.0                # near ankle height in the rest pose (texture px, negative = above ground)
var cloth: PackedInt32Array = []       # indices of cloth bones (CLOTH_WORDS)


## The rig whose rig.json names this character as its moveset, or null.
static func for_character(char_id: String) -> FighterRig:
	if _by_char.has(char_id):
		return _by_char[char_id]
	var found: FighterRig = null
	if DirAccess.dir_exists_absolute(ROOT):
		for dir in DirAccess.get_directories_at(ROOT):
			var path := "%s/%s/rig.json" % [ROOT, dir]
			if not FileAccess.file_exists(path):
				continue
			var d = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary and str(d.get("moveset", "")) == char_id:
				found = from_dict(dir, d)
				break
	_by_char[char_id] = found
	return found


static func load_id(rig_id: String) -> FighterRig:
	var path := "%s/%s/rig.json" % [ROOT, rig_id]
	if not FileAccess.file_exists(path):
		return null
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return from_dict(rig_id, d) if d is Dictionary else null


static func clear_cache() -> void:
	_by_char.clear()


static func from_dict(rig_id: String, d: Dictionary) -> FighterRig:
	var r := FighterRig.new()
	r.id = rig_id
	r.scale = float(d.get("scale", 0.5))
	var bones: Array = d.get("bones", [])
	for b: Dictionary in bones:
		var i := r.names.size()
		var name := str(b["name"])
		r.names.append(name)
		r.index[name] = i
		var par := str(b.get("parent", ""))
		r.parent.append(int(r.index.get(par, -1)))
		var p: Array = b.get("position", [0, 0])
		r.rest_pos.append(Vector2(float(p[0]), float(p[1])))
		r.length.append(float(b.get("length", 0.0)))
		var o: Array = b.get("offset", [0, 0])
		r.offset.append(Vector2(float(o[0]), float(o[1])))
		r.tint.append(float(b.get("tint", 1.0)))
		var plain := name.trim_prefix("near_").trim_prefix("far_")
		r.sense.append(1.0 if plain in UP_BONES else -1.0)
		var t: Texture2D = null
		if b.get("texture") != null:
			t = SpriteSet._tex("%s/%s/%s" % [ROOT, rig_id, str(b["texture"])])
		r.tex.append(t)
		for w: String in CLOTH_WORDS:
			if name.contains(w):
				r.cloth.append(i)
				break
	var order := range(r.names.size())
	var zs: Array = bones.map(func(b: Dictionary) -> int: return int(b.get("z", 0)))
	order.sort_custom(func(a: int, b: int) -> bool: return zs[a] < zs[b] or (zs[a] == zs[b] and a < b))
	r.draw_order = PackedInt32Array(order)
	r.rest_ankle_y = r.pose_transforms({"plant": "none"})[r.index.get("near_foot", 0)].origin.y
	return r


## Global transform of every bone (texture px, origin = the feet point on the ground).
func pose_transforms(pose: Dictionary) -> Array[Transform2D]:
	var n := names.size()
	var xf: Array[Transform2D] = []
	xf.resize(n)
	var abs_rot := PackedFloat32Array()
	abs_rot.resize(n)
	for i in n:
		var rot := deg_to_rad(float(pose.get(names[i], 0.0))) * sense[i]
		if i == 0:
			rot += deg_to_rad(float(pose.get("root_angle", 0.0)))
		elif names[i].ends_with("_foot") and not pose.has(names[i]):
			rot = -abs_rot[parent[i]]       # keep feet level with the ground
		abs_rot[i] = rot + (abs_rot[parent[i]] if parent[i] >= 0 else 0.0)
		var local := Transform2D(rot, rest_pos[i])
		xf[i] = xf[parent[i]] * local if parent[i] >= 0 else local
	var plant: String = pose.get("plant", "feet")
	var dy := 0.0
	if plant == "feet" and index.has("near_foot") and index.has("far_foot"):
		var low := maxf(xf[index["near_foot"]].origin.y, xf[index["far_foot"]].origin.y)
		dy = rest_ankle_y - low
	elif plant == "body":
		dy = -_lowest_point(xf) - 6.0 / scale
	if dy != 0.0:
		var shift := Transform2D(0.0, Vector2(0, dy))
		for i in n:
			xf[i] = shift * xf[i]
	return xf


func _lowest_point(xf: Array[Transform2D]) -> float:
	var low := -INF
	for i in names.size():
		if tex[i] == null:
			continue
		var s := tex[i].get_size()
		for c: Vector2 in [offset[i], offset[i] + Vector2(s.x, 0), offset[i] + s, offset[i] + Vector2(0, s.y)]:
			low = maxf(low, (xf[i] * c).y)
	return low


## World position of a bone's origin (joint), for tests and effects.
func joint_world(pose: Dictionary, bone: String, at: Vector2, facing: int) -> Vector2:
	var xf := pose_transforms(pose)
	var o := xf[index[bone]].origin
	return at + Vector2(o.x * scale * facing, o.y * scale)


## ctx: match context for intro/victory/defeat poses (see RigPoses.pose_for); ctx["hide"]: bone names not to draw.
func draw(ci: CanvasItem, f: FighterSim, rx: float, ctx := {}) -> void:
	var pose := RigPoses.pose_for(f, id, ctx)
	add_cloth_sway(pose, f)
	draw_pose(ci, pose, Vector2(rx, f.pos_y), f.facing, FighterDrawer.body_tint(f, Color.WHITE), 1.0,
		ctx.get("hide", []))


## Loose cloth trails behind the movement and flutters in the air. A function of the sim state only (no springs
## with their own memory), so replays and rollback draw exactly the same thing. A pose that names a cloth bone wins.
func add_cloth_sway(pose: Dictionary, f: FighterSim) -> void:
	if cloth.is_empty():
		return
	var trail := clampf(-f.vel_x * f.facing * 3.0, -32.0, 32.0)     # moving forward -> cloth swings back
	if not f.is_grounded:
		trail += sin(f.state_timer * 0.55) * 9.0 - 8.0
	elif f.state == FT.State.IDLE or f.state == FT.State.CROUCH:
		trail += sin(f.state_timer * 0.12) * 2.0                     # a breath of movement at rest
	for i in cloth:
		if not pose.has(names[i]):
			pose[names[i]] = trail * (1.25 if names[i].contains("back") or names[i].contains("tail") else 1.0)


## Draw one part's texture centred at `at` (world px), e.g. a thrown prop. Returns false if the rig has no such part.
func draw_part(ci: CanvasItem, bone: String, at: Vector2, angle: float, facing: int, zoom := 1.0) -> bool:
	var i: int = index.get(bone, -1)
	if i < 0 or tex[i] == null:
		return false
	var s := scale * zoom
	ci.draw_set_transform(at, angle, Vector2(s * facing, s))
	ci.draw_texture(tex[i], -tex[i].get_size() / 2)
	ci.draw_set_transform(Vector2.ZERO)
	return true


## Draw any pose with the feet point at `at` (world px). `zoom` multiplies the rig's scale.
func draw_pose(ci: CanvasItem, pose: Dictionary, at: Vector2, facing: int, body := Color.WHITE,
		zoom := 1.0, hide: Array = []) -> void:
	var xf := pose_transforms(pose)
	var s := scale * zoom
	var base := Transform2D(0.0, Vector2(s * facing, s), 0.0, at)
	for i in draw_order:
		if tex[i] == null or (not hide.is_empty() and names[i] in hide):
			continue
		var m := Color(body.r * tint[i], body.g * tint[i], body.b * tint[i], body.a)
		ci.draw_set_transform_matrix(base * xf[i])
		ci.draw_texture(tex[i], offset[i], m)
	ci.draw_set_transform(Vector2.ZERO)
