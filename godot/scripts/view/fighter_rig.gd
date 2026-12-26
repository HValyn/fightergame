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
## Version 2 of the art (docs/archive/REDO_PLAN.md) lives beside version 1. Whatever has no version 2 yet shows version 1.
const ROOT_NEW := "res://assets/rigs_v2"
const WEAPONS := "res://assets/weapons"
const WEAPONS_NEW := "res://assets/weapons_v2"
## Which art to show: "old", "new", or "both" = player 1 new against player 2 old (--art=, or the options row).
## New is the default since 2026-12-15 (the user chose it); the old rigs stay as the fallback.
const ARTS := ["old", "new", "both"]
static var art := "new"
static var root_new := ROOT_NEW        # tests point this somewhere else
const UP_BONES := ["chest", "head"]    # bones pointing up the body: "forward" is the other rotation sense
## Bones whose name contains one of these are loose cloth/hair and sway with movement (view only).
const CLOTH_WORDS := ["hem", "skirt", "panel", "kameez", "ghagra", "chadar", "shawl", "tail", "braid", "ponytail",
	"sash", "dupatta", "drape", "shalwar"]

## Far limbs are lit as if in shadow: a cool multiply instead of a plain darkening (which read as a brown glove).
const FAR_SHADE := Color(0.76, 0.78, 0.86)
## One ink line around the whole assembled fighter, so the seams between parts don't each get an edge.
const OUTLINE_COLOR := Color(0.08, 0.06, 0.07)
const OUTLINE_PX := 1.6                # world px at zoom 1
static var outline := true

static var _by_char: Dictionary = {}   # character id (moveset) -> FighterRig or null

var id := ""
var scale := 0.5                       # texture px -> world px
var names: PackedStringArray = []
var parent: PackedInt32Array = []
var rest_pos: Array[Vector2] = []
var length: PackedFloat32Array = []
var tex: Array[Texture2D] = []
var tex_size: Array[Vector2] = []      # each part's drawn size in rig px (the texture's own size, except weapons)
var offset: Array[Vector2] = []
var tint: PackedFloat32Array = []
var sense: PackedFloat32Array = []     # +1 / -1: pose degrees -> Godot rotation
var draw_order: PackedInt32Array = []
var index: Dictionary = {}             # bone name -> index
var rest_ankle_y := 0.0                # near ankle height in the rest pose (texture px, negative = above ground)
var cloth: PackedInt32Array = []       # indices of cloth bones (CLOTH_WORDS)
var rest_angle: PackedFloat32Array = [] # radians added to a bone's rotation (a held weapon lines up with the grip)
var weapon := -1                       # bone index of the held weapon, or -1
var weapon_back := 0.0                 # texture px of weapon behind the grip
## How far (texture px, along the chest) the far shoulder moves forward while the far hand grips the weapon: a
## fraction of the way from the drawn shoulder to the chest's front edge. Seen from the side, a body turned toward a
## two-handed grip shows its far shoulder near the chest's front; from the drawn (back) shoulder the far arm had to
## cross the whole torso and its forearm came out of the belly (user, 2026-12-16).
static var far_shoulder_forward := 0.6
var far_shoulder_shift := 0.0
## A free far arm hangs from here too (share of the way from the drawn shoulder to the chest's front edge): the chests
## are painted turned a little toward us, so the far shoulder shows at the front. From the near shoulder's own spot
## the arm hid behind the near one and the fighter looked one-armed (user, 2026-12-26).
const FAR_FRONT := 0.55
## The shoulders turn with the arms, in the same shares: the punching side comes forward, the other one goes back.
const TWIST_NEAR := 0.2
const TWIST_FAR := 0.5
## A chest that turns (tools/rig_art/turn_chest.py): one strip of pictures from "open toward us" to "back showing", with
## the shoulder joints of each. Empty = this fighter's chest is a single picture.
var turns := {}
var turn_tex: Texture2D = null
var turn_near := PackedFloat32Array()
var turn_far := PackedFloat32Array()
## Degrees of body turn when the arms swing fully against each other; a pose's "turn" (degrees) is added on top.
const TURN_DEG := 45.0
var depth_rest := PackedFloat32Array()  # Rig3D: each joint's depth off its parent (computed once)
var depth := PackedFloat32Array()       # Rig3D: depth of each part in the last pose_transforms() (+ = toward camera)


## The rig whose rig.json names this character as its moveset, holding the character's weapon, or null.
## `side` (1 or 2) only matters when art is "both".
static func for_character(char_id: String, side := 1) -> FighterRig:
	var fresh := art == "new" or (art == "both" and side == 1)
	var key := char_id + ("/new" if fresh else "")
	if _by_char.has(key):
		return _by_char[key]
	var found: FighterRig = null
	for root: String in ([root_new, ROOT] if fresh else [ROOT]):
		if found != null or not DirAccess.dir_exists_absolute(root):
			continue
		for dir in DirAccess.get_directories_at(root):
			var path := "%s/%s/rig.json" % [root, dir]
			if not FileAccess.file_exists(path):
				continue
			var d = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary and str(d.get("moveset", "")) == char_id:
				found = from_dict(dir, d, load_weapon(weapon_of(char_id), fresh), root)
				break
	_by_char[key] = found
	return found


## `weapon_id`: hold this instead of the character's own weapon ("none" = bare hands).
static func load_id(rig_id: String, weapon_id := "", fresh := false) -> FighterRig:
	var root := root_new if fresh else ROOT
	var path := "%s/%s/rig.json" % [root, rig_id]
	if not FileAccess.file_exists(path):
		return null
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (d is Dictionary):
		return null
	var held := weapon_id if weapon_id != "" else weapon_of(str(d.get("moveset", "")))
	return from_dict(rig_id, d, load_weapon(held, fresh), root)


static func has_new_art() -> bool:
	return DirAccess.dir_exists_absolute(root_new) and not DirAccess.get_directories_at(root_new).is_empty()


## The old (version 1) rigs are in the repo but not in exported builds (export_presets.cfg, 2026-12-15).
static func has_old_art() -> bool:
	return DirAccess.dir_exists_absolute(ROOT) and not DirAccess.get_directories_at(ROOT).is_empty()


static func weapon_of(char_id: String) -> String:
	return CharacterDB.get_character(char_id).weapon if char_id in CharacterDB.ids() else ""


## A weapon's spec (written by tools/rig_art/weapon.py, format documented there) plus its "texture" path, or {}.
static func load_weapon(weapon_id: String, fresh := false) -> Dictionary:
	for dir: String in ([WEAPONS_NEW, WEAPONS] if fresh else [WEAPONS]):
		var path := "%s/%s.json" % [dir, weapon_id]
		if FileAccess.file_exists(path):
			var d = JSON.parse_string(FileAccess.get_file_as_string(path))
			if d is Dictionary:
				d["texture"] = "%s/%s.png" % [dir, weapon_id]
				return d
	return {}


static func clear_cache() -> void:
	_by_char.clear()


static func from_dict(rig_id: String, d: Dictionary, held := {}, root := ROOT) -> FighterRig:
	var r := FighterRig.new()
	r.id = rig_id
	r.scale = float(d.get("scale", 0.5))
	var bones: Array = d.get("bones", []).duplicate()
	if not held.is_empty():
		bones.append(_weapon_bone(held, bones, r.scale))
	RigPoses.set_hold(rig_id, held.get("hold", {}))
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
		r.rest_angle.append(deg_to_rad(float(b.get("rest_angle", 0.0))))
		if b.get("weapon", false):
			r.weapon = i
			r.weapon_back = float(b.get("back", 0.0))
		var plain := name.trim_prefix("near_").trim_prefix("far_")
		r.sense.append(1.0 if plain in UP_BONES else -1.0)
		var t: Texture2D = null
		if b.get("texture") != null:
			var file := str(b["texture"])
			t = FighterRig.load_tex(file if file.begins_with("res://") else "%s/%s/%s" % [root, rig_id, file])
		r.tex.append(t)
		r.tex_size.append(t.get_size() * float(b.get("tex_scale", 1.0)) if t else Vector2.ZERO)
		if b.has("turns"):
			r._load_turns(b["turns"], "%s/%s" % [root, rig_id])
		for w: String in CLOTH_WORDS:
			if name.contains(w):
				r.cloth.append(i)
				break
	var order := range(r.names.size())
	var zs: Array = bones.map(func(b: Dictionary) -> int: return int(b.get("z", 0)))
	order.sort_custom(func(a: int, b: int) -> bool: return zs[a] < zs[b] or (zs[a] == zs[b] and a < b))
	r.draw_order = PackedInt32Array(order)
	if root == root_new:
		r._fit(float(d.get("height", 0.0)) / r.scale)
	r.rest_ankle_y = r.pose_transforms({"plant": "none"})[r.index.get("near_foot", 0)].origin.y
	r.far_shoulder_shift = r._chest_front_gap() * far_shoulder_forward
	return r


func _load_turns(d: Dictionary, dir: String) -> void:
	turn_tex = FighterRig.load_tex("%s/%s" % [dir, d["texture"]])
	if turn_tex == null:
		return
	turns = d
	turn_near = PackedFloat32Array(d["near"])
	turn_far = PackedFloat32Array(d["far"])


## Body proportions, as shares of standing height. The parts sheets draw the arms 20-30 % shorter than a real body's and
## the heads big; shorter parts are stretched to these (never by more than FIT_MAX), longer ones stay as drawn. The leg
## keeps its length, split evenly between thigh and shin at most. View only.
const FIT := {"upper_arm": 0.168, "forearm": 0.132, "hand": 0.1, "thigh": 0.225}
const FIT_MAX := 1.24
const HEAD_FIT := 0.94

func _fit(tall: float) -> void:
	if tall <= 0.0 or not index.has("near_shin"):
		return
	var legs := length[index["near_thigh"]] + length[index["near_shin"]]
	for side: String in ["near_", "far_"]:
		var ks := {}
		for part: String in FIT:
			ks[part] = clampf(float(FIT[part]) * tall / length[index[side + part]], 1.0, FIT_MAX)
		ks["thigh"] = clampf(minf(float(FIT["thigh"]) * tall, legs * 0.5) / length[index[side + "thigh"]], 1.0, FIT_MAX)
		ks["shin"] = (legs - length[index[side + "thigh"]] * ks["thigh"]) / length[index[side + "shin"]]
		for part: String in ks:
			var k: float = ks[part]
			var wide := k if part == "hand" else lerpf(1.0, k, 0.35)
			_stretch(index[side + part], Vector2(wide, k))
	_stretch(index["head"], Vector2(HEAD_FIT, HEAD_FIT))


func _stretch(i: int, k: Vector2) -> void:
	tex_size[i] *= k
	offset[i] *= k
	length[i] *= k.y
	for c in names.size():
		if parent[c] == i:
			rest_pos[c] *= k


## Texture px from the far shoulder's drawn position to the chest picture's front edge at that height (0 if unknown).
func _chest_front_gap() -> float:
	var c: int = index.get("chest", -1)
	var ua: int = index.get("far_upper_arm", -1)
	if c < 0 or ua < 0 or parent[ua] != c or tex[c] == null:
		return 0.0
	var img := tex[c].get_image()
	if img == null:
		return 0.0
	if img.is_compressed():
		img.decompress()
	var k := float(img.get_width()) / maxf(1.0, tex_size[c].x)
	var row := int((rest_pos[ua].y - offset[c].y) * k)
	var front := -1
	for y in range(maxi(0, row - 5), mini(img.get_height(), row + 6)):
		for x in range(img.get_width() - 1, front, -1):
			if img.get_pixel(x, y).a > 0.15:
				front = x
				break
	if front < 0:
		return 0.0
	return maxf(0.0, front / k + offset[c].x - rest_pos[ua].x)


## A held weapon as one more bone on the near hand, in this rig's units (rigs and weapons can differ in resolution).
static func _weapon_bone(w: Dictionary, bones: Array, rig_scale: float) -> Dictionary:
	var hand_len := 0.0
	for b: Dictionary in bones:
		if str(b["name"]) == "near_hand":
			hand_len = float(b.get("length", 0.0))
	var k := 1.0 / (float(w["px"]) * rig_scale)          # weapon texture px -> rig texture px
	var grip: Array = w["grip"]
	return {"name": str(w["id"]), "parent": "near_hand", "weapon": true, "z": 24, "texture": str(w["texture"]),
		"position": [0.0, hand_len * float(w.get("along_hand", 0.5))],
		"offset": [-float(grip[0]) * k, -float(grip[1]) * k], "tex_scale": k,
		"length": float(w["front"]) / rig_scale, "back": float(w["back"]) / rig_scale,
		"rest_angle": float(w.get("rest_angle", 0.0))}


## A PNG as a texture: the imported resource, or the raw file when it hasn't been imported yet (tool runs).
static func load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img:
			return ImageTexture.create_from_image(img)
	return null


## Standing height in world px at zoom 1 (feet to the top of the head), for fitting the rig in a box.
func height_px() -> float:
	var xf := pose_transforms({"plant": "feet"})
	var top := 0.0
	for i in names.size():
		if tex[i] == null or i == weapon:
			continue
		var s := tex_size[i]
		for c: Vector2 in [offset[i], offset[i] + Vector2(s.x, 0), offset[i] + s, offset[i] + Vector2(0, s.y)]:
			top = minf(top, (xf[i] * c).y)
	return -top * scale


## Global transform of every bone (texture px, origin = the feet point on the ground).
func pose_transforms(pose: Dictionary) -> Array[Transform2D]:
	if Rig3D.enabled:
		return _finish(Rig3D.transforms(self, pose), pose)
	var n := names.size()
	var xf: Array[Transform2D] = []
	xf.resize(n)
	var abs_rot := PackedFloat32Array()
	abs_rot.resize(n)
	var aim := weapon >= 0 and pose.has("pole_aim")
	var hand_i := parent[weapon] if weapon >= 0 else -1
	for i in n:
		var rot := deg_to_rad(float(pose.get(names[i], 0.0))) * sense[i] + rest_angle[i]
		if i == 0:
			rot += deg_to_rad(float(pose.get("root_angle", 0.0)))
		elif names[i].ends_with("_foot") and not pose.has(names[i]):
			rot = -abs_rot[parent[i]]       # keep feet level with the ground
		elif aim and i == hand_i:
			# the weapon's direction is posed directly ("pole_aim": degrees above horizontal-forward); the hand
			# turns with it so the grip stays as drawn
			rot = aim_rotation(float(pose["pole_aim"])) - rest_angle[weapon] - abs_rot[parent[i]]
		abs_rot[i] = rot + (abs_rot[parent[i]] if parent[i] >= 0 else 0.0)
		var at := rest_pos[i]
		at.x += shoulder_shift(pose, i)
		var local := Transform2D(rot, at)
		xf[i] = xf[parent[i]] * local if parent[i] >= 0 else local
	return _finish(xf, pose)


## How far (texture px, along the chest) bone `i` moves from its drawn joint in this pose: only shoulders do.
func shoulder_shift(pose: Dictionary, i: int) -> float:
	var far := names[i] == "far_upper_arm"
	if not far and names[i] != "near_upper_arm":
		return 0.0
	if weapon >= 0 and pose.has("far_grip") and (far or turns.is_empty()):
		# the far arm is reached by IK: a shoulder that swings with the turn made its elbow jerk 40 % more (Hamza)
		return far_shoulder_shift if far else 0.0
	if not turns.is_empty():
		var at := _turn_cell(pose)
		var xs := turn_far if far else turn_near
		return lerpf(xs[int(at)], xs[mini(int(at) + 1, xs.size() - 1)], at - int(at)) - rest_pos[i].x
	var turn := _arm_turn(pose)
	return far_shoulder_shift / far_shoulder_forward * ((FAR_FRONT - TWIST_FAR * turn) if far else TWIST_NEAR * turn)


## How far the arms turn the shoulders: 0 = as painted, 1 = near side forward, -1 = far side forward.
## With both hands on a weapon the far arm isn't posed (it's reached by IK), so the near arm alone decides.
static func _arm_turn(pose: Dictionary) -> float:
	if pose.has("far_grip"):
		return clampf(sin(deg_to_rad(float(pose.get("near_upper_arm", 0.0)))) * 0.6 - 0.65, -1.0, 1.0)
	var swing := sin(deg_to_rad(float(pose.get("near_upper_arm", 0.0)))) - sin(deg_to_rad(float(pose.get("far_upper_arm", 0.0))))
	return clampf(swing * 0.6 - 0.5, -1.0, 1.0)


## Which picture of the strip this pose shows (a fraction: the shoulders move smoothly between pictures).
func _turn_cell(pose: Dictionary) -> float:
	var deg := _arm_turn(pose) * TURN_DEG + float(pose.get("turn", 0.0))
	return clampf((deg - float(turns["from"])) / float(turns["step"]), 0.0, float(turns["count"]) - 1.0)


func _draw_bone(ci: CanvasItem, i: int, cell: int, color: Color) -> void:
	if cell >= 0 and names[i] == "chest":
		var s := Vector2(float(turns["cell"][0]), float(turns["cell"][1]))
		var at := Vector2(float(turns["offset"][0]), float(turns["offset"][1]))
		ci.draw_texture_rect_region(turn_tex, Rect2(at, s), Rect2(Vector2(s.x * cell, 0), s), color)
	else:
		ci.draw_texture_rect(tex[i], Rect2(offset[i], tex_size[i]), false, color)


## The parts of pose_transforms() shared by the 2D rig and Rig3D: the two-hand grip, then the ground plant.
func _finish(xf: Array[Transform2D], pose: Dictionary) -> Array[Transform2D]:
	var n := names.size()
	if weapon >= 0 and pose.has("far_grip"):
		_far_hand_on_weapon(xf, float(pose["far_grip"]) * 0.5 / scale)       # half world px -> rig px
		if Rig3D.enabled:
			Rig3D.far_grip_depth(self)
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


## Godot rotation that points a bone's +y axis at `deg` above horizontal-forward.
static func aim_rotation(deg: float) -> float:
	var a := deg_to_rad(deg)
	return atan2(-cos(a), -sin(a))


## Two-bone IK: put the far hand's grip on the weapon, `along` rig px from the near grip (+ = toward the tip).
## The far hand is turned to lie along the weapon; the elbow bends downward. Out of reach = the arm stretches toward it.
func _far_hand_on_weapon(xf: Array[Transform2D], along: float) -> void:
	var ua: int = index.get("far_upper_arm", -1)
	var fa: int = index.get("far_forearm", -1)
	var hd: int = index.get("far_hand", -1)
	if ua < 0 or fa < 0 or hd < 0:
		return
	var grip := rest_pos[weapon]           # the far hand holds it the way the near hand does
	var wt := xf[weapon]
	var target := wt * Vector2(0, along)
	var hand_rot := wt.get_rotation() - rest_angle[weapon]
	var wrist := target - grip.rotated(hand_rot)
	var shoulder := xf[ua].origin
	var l1 := length[ua]
	var l2 := length[fa]
	var to := wrist - shoulder
	var dist := clampf(to.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.01)
	var dir := to.normalized()
	# law of cosines: angle at the shoulder between the target line and the upper arm
	var cos_a := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var a := acos(cos_a)
	var e1 := shoulder + dir.rotated(a) * l1
	var e2 := shoulder + dir.rotated(-a) * l1
	var elbow := e1 if e1.y > e2.y else e2
	var reach := shoulder + dir * dist
	xf[ua] = Transform2D(_bone_rot(elbow - shoulder), shoulder)
	xf[fa] = Transform2D(_bone_rot(reach - elbow), elbow)
	xf[hd] = Transform2D(hand_rot, reach)


static func _bone_rot(v: Vector2) -> float:
	return atan2(-v.x, v.y)


func _lowest_point(xf: Array[Transform2D]) -> float:
	var low := -INF
	for i in names.size():
		if tex[i] == null:
			continue
		var s := tex_size[i]
		for c: Vector2 in [offset[i], offset[i] + Vector2(s.x, 0), offset[i] + s, offset[i] + Vector2(0, s.y)]:
			low = maxf(low, (xf[i] * c).y)
	return low


## World position of a bone's origin (joint), for tests and effects.
func joint_world(pose: Dictionary, bone: String, at: Vector2, facing: int) -> Vector2:
	var xf := pose_transforms(pose)
	var o := xf[index[bone]].origin
	return at + Vector2(o.x * scale * facing, o.y * scale)


## ctx: match context for intro/victory/defeat poses (see RigPoses.pose_for); ctx["hide"]: bone names not to draw.
## `pose`: draw this one (the fight view passes PoseBlender's) instead of the sim's own.
func draw(ci: CanvasItem, f: FighterSim, rx: float, ctx := {}, pose := {}) -> void:
	if pose.is_empty():
		pose = RigPoses.pose_for(f, id, ctx)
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


## World positions [grip, tip] of the held weapon in this pose, or [] without one.
func weapon_ends(pose: Dictionary, at: Vector2, facing: int) -> Array[Vector2]:
	if weapon < 0:
		return []
	var xf := pose_transforms(pose)
	var out: Array[Vector2] = []
	for local: Vector2 in [Vector2(0, -weapon_back * 0.3), Vector2(0, length[weapon])]:
		var p := xf[weapon] * local
		out.append(at + Vector2(p.x * scale * facing, p.y * scale))
	return out


## Draw one part's texture centred at `at` (world px), e.g. a thrown prop. Returns false if the rig has no such part.
func draw_part(ci: CanvasItem, bone: String, at: Vector2, angle: float, facing: int, zoom := 1.0) -> bool:
	var i: int = index.get(bone, -1)
	if i < 0 or tex[i] == null:
		return false
	var s := scale * zoom
	ci.draw_set_transform(at, angle, Vector2(s * facing, s))
	ci.draw_texture_rect(tex[i], Rect2(-tex_size[i] / 2, tex_size[i]), false)
	ci.draw_set_transform(Vector2.ZERO)
	return true


## Draw any pose with the feet point at `at` (world px). `zoom` multiplies the rig's scale.
func draw_pose(ci: CanvasItem, pose: Dictionary, at: Vector2, facing: int, body := Color.WHITE,
		zoom := 1.0, hide: Array = []) -> void:
	var xf := pose_transforms(pose)
	var s := scale * zoom
	var base := Transform2D(0.0, Vector2(s * facing, s), 0.0, at)
	var order := _order_for(pose)
	var cell := -1 if turns.is_empty() else roundi(_turn_cell(pose))
	if outline:
		# the silhouette in ink, nudged in 8 directions under the parts (modulate black keeps each part's alpha)
		var ink := Color(OUTLINE_COLOR, OUTLINE_COLOR.a * body.a)
		var r := OUTLINE_PX * zoom
		for k in 8:
			var nudge := Vector2.from_angle(k * PI / 4.0) * r
			var b2 := Transform2D(0.0, Vector2(s * facing, s), 0.0, at + nudge)
			for i in order:
				if tex[i] == null or (not hide.is_empty() and names[i] in hide):
					continue
				ci.draw_set_transform_matrix(b2 * xf[i])
				_draw_bone(ci, i, cell, ink)
	for i in order:
		if tex[i] == null or (not hide.is_empty() and names[i] in hide):
			continue
		var shade := Color.WHITE if tint[i] >= 1.0 else Color.WHITE.lerp(FAR_SHADE, clampf((1.0 - tint[i]) / 0.3, 0.0, 1.0))
		var m := Color(body.r * shade.r, body.g * shade.g, body.b * shade.b, body.a)
		ci.draw_set_transform_matrix(base * xf[i])
		_draw_bone(ci, i, cell, m)
	ci.draw_set_transform(Vector2.ZERO)


## Draw order for this pose: a far hand holding the weapon comes round in front, over the weapon, and brings its
## forearm across the front of the body with it (under the weapon). With the forearm left behind the chest the
## hand floated on the weapon with no arm: "one arm and two hands" (user's report, 2026-12-16).
func _order_for(pose: Dictionary) -> PackedInt32Array:
	if Rig3D.enabled:
		return Rig3D.order(self)           # by depth (call right after pose_transforms of the same pose)
	if weapon < 0 or not pose.has("far_grip") or not index.has("far_hand"):
		return draw_order
	var fh: int = index["far_hand"]
	var ff: int = index.get("far_forearm", -1)
	var out := PackedInt32Array()
	for i in draw_order:
		if i == weapon and ff >= 0:
			out.append(ff)
		if i != fh and i != ff:
			out.append(i)
		if i == weapon:
			out.append(fh)
	return out
