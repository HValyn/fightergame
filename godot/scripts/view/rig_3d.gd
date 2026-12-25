## 3D-skeleton pilot (docs/RELEASE_PLAN.md, Phase A, 2026-12-16): the same 2D cutout parts, driven by a skeleton
## that has depth. Bones are posed in 3D, projected straight onto the side view, and each part is drawn along its
## projected bone. What that adds over the flat rig:
##   - "<bone>@twist" turns a bone about its own length: the chest opening toward the camera swings the far shoulder
##     forward and the near one back (the 2D rig had to fake this: FighterRig.far_shoulder_forward);
##   - "<bone>@swing" tilts a bone toward (+) or away from (-) the camera: the limb gets shorter on screen;
##   - depth decides whether an arm part is drawn in front of the chest or behind it (the far-arm draw-order fixes
##     in FighterRig._order_for come for free).
## Pose values are degrees, like the 2D keys, so PoseBlender and RigPoses.blend interpolate them unchanged. At rest
## (no twist, no swing) everything projects exactly where the 2D rig draws it.
## View only: nothing here is read by the sim.
##
## Godot note for Python devs: Transform3D = a 3x4 matrix (Basis = rotation/scale 3x3, origin = translation).
## Basis.x/.y/.z are its columns (the local axes in parent space), like numpy's M[:, 0] etc.
class_name Rig3D
extends RefCounted

## Pilot switch (--rig3d, or tools). Off = the 2D rig exactly as before.
static var enabled := false
## Half the shoulder width, as a fraction of the chest picture's width (a side-view chest is about as deep as the
## shoulders are wide); half the hip width, as a fraction of the pelvis picture's width.
const SHOULDER_K := 0.5
const HIP_K := 0.4
## A limb pointing at the camera still shows this fraction of its length (side-view pictures can't squash further).
const MIN_LEN := 0.55
const CORE := ["pelvis", "chest", "head"]
const DEPTH_DIR := "res://data/poses/depth"


static func set_enabled(on: bool) -> void:
	enabled = on
	RigPoses.clear_cache()


## Depth (texture px, + = toward the camera) of each bone's joint relative to its parent, cached on the rig.
static func rest_depth(rig: FighterRig) -> PackedFloat32Array:
	if rig.depth_rest.size() == rig.names.size():
		return rig.depth_rest
	var out := PackedFloat32Array()
	out.resize(rig.names.size())
	var chest: int = rig.index.get("chest", -1)
	var pelvis: int = rig.index.get("pelvis", -1)
	var s := rig.tex_size[chest].x * SHOULDER_K if chest >= 0 else 0.0
	var h := rig.tex_size[pelvis].x * HIP_K if pelvis >= 0 else 0.0
	for i in rig.names.size():
		var name := rig.names[i]
		var side := 1.0 if name.begins_with("near_") else (-1.0 if name.begins_with("far_") else 0.0)
		if side == 0.0 or rig.parent[i] < 0:
			continue
		var par := rig.names[rig.parent[i]]
		if par == "chest":
			out[i] = side * s
		elif par == "pelvis":
			out[i] = side * h
	rig.depth_rest = out
	return out


## Bone transforms projected onto the side view (texture px), and rig.depth (per part, + = nearer the camera).
## The caller (FighterRig.pose_transforms) then does the two-hand grip and the ground plant as for the 2D rig.
static func transforms(rig: FighterRig, pose: Dictionary) -> Array[Transform2D]:
	var n := rig.names.size()
	var d0 := rest_depth(rig)
	var g: Array[Transform3D] = []
	g.resize(n)
	var tw := PackedFloat32Array()
	tw.resize(n)
	for i in n:
		var name := rig.names[i]
		var theta := deg_to_rad(float(pose.get(name, 0.0))) * rig.sense[i] + rig.rest_angle[i]
		if i == 0:
			theta += deg_to_rad(float(pose.get("root_angle", 0.0)))
		var swing := deg_to_rad(float(pose.get(name + "@swing", 0.0)))
		tw[i] = -deg_to_rad(float(pose.get(name + "@twist", 0.0)))           # + opens toward the camera
		var at := Vector3(rig.rest_pos[i].x, rig.rest_pos[i].y, d0[i])
		var par := rig.parent[i]
		if par >= 0 and tw[par] == 0.0 and not pose.has("far_grip"):
			at.x += rig.shoulder_shift(pose, i)
		if par >= 0 and tw[par] != 0.0:
			# the parent's twist carries this joint round a vertical line through the parent's near-side joint
			# (near shoulder on the chest, near hip on the pelvis): a side-view picture can't turn, so its drawn
			# near side stays and the hidden far side swings. Only the joint moves: limbs keep their posed
			# directions, which were drawn for the side view (turning them with the chest pulled the hands back).
			var p := _near_pivot(rig, par, d0)
			at = p + Basis(Vector3(0, 1, 0), tw[par]) * (at - p)
		var bend := Basis(Vector3(0, 0, 1), theta) * Basis(Vector3(1, 0, 0), swing)
		var local := Transform3D(bend, at)
		g[i] = g[par] * local if par >= 0 else local
	var xf: Array[Transform2D] = []
	xf.resize(n)
	rig.depth.resize(n)
	var hand_i := rig.parent[rig.weapon] if rig.weapon >= 0 else -1
	for i in n:
		var o := Vector2(g[i].origin.x, g[i].origin.y)
		var y3 := g[i].basis.y
		var dir := Vector2(y3.x, y3.y)
		var shown := dir.length()
		var rot := atan2(-dir.x, dir.y) if shown > 0.0001 else 0.0
		var sy := 1.0
		if not (rig.names[i] in CORE) and i != rig.weapon and i != hand_i:
			sy = clampf(shown, MIN_LEN, 1.0)
		if rig.names[i].ends_with("_foot") and not pose.has(rig.names[i]):
			rot = 0.0                                   # feet stay level with the ground
		xf[i] = Transform2D(rot, Vector2(1.0, sy), 0.0, o)
		rig.depth[i] = (g[i] * Vector3(0, rig.length[i] * 0.5, 0)).z
	if rig.weapon >= 0 and pose.has("pole_aim"):
		# the weapon is aimed on screen ("pole_aim", degrees above forward); the hand turns with it
		var hand_rot := FighterRig.aim_rotation(float(pose["pole_aim"])) - rig.rest_angle[rig.weapon]
		xf[hand_i] = Transform2D(hand_rot, xf[hand_i].origin)
	if rig.weapon >= 0:
		xf[rig.weapon] = xf[hand_i] * Transform2D(rig.rest_angle[rig.weapon], rig.rest_pos[rig.weapon])
		rig.depth[rig.weapon] = rig.depth[hand_i] - 0.5        # under the hand that holds it
	return xf


## The point a bone twists about, in its own frame: its near-side child joint (near shoulder / near hip), else 0.
static func _near_pivot(rig: FighterRig, i: int, d0: PackedFloat32Array) -> Vector3:
	for c in rig.names.size():
		if rig.parent[c] == i and rig.names[c].begins_with("near_") and d0[c] > 0.0:
			return Vector3(rig.rest_pos[c].x, 0.0, d0[c])
	return Vector3.ZERO


## After the two-hand grip moved the far arm in 2D: its depth runs from the far shoulder to the weapon.
static func far_grip_depth(rig: FighterRig) -> void:
	var ua: int = rig.index.get("far_upper_arm", -1)
	var fa: int = rig.index.get("far_forearm", -1)
	var hd: int = rig.index.get("far_hand", -1)
	if ua < 0 or fa < 0 or hd < 0 or rig.weapon < 0:
		return
	var hand := rig.depth[rig.weapon] + 0.25                    # over the weapon, under the near hand
	var shoulder := rig.depth[ua]
	rig.depth[hd] = hand
	rig.depth[fa] = lerpf(shoulder, hand, 0.6)
	rig.depth[ua] = lerpf(shoulder, hand, 0.2)


## Draw order: the 2D rig's layering, except that each arm part (and the weapon) goes in front of the body or
## behind it by its depth compared with the chest's.
static func order(rig: FighterRig) -> PackedInt32Array:
	var chest: int = rig.index.get("chest", -1)
	if chest < 0 or rig.depth.size() != rig.names.size():
		return rig.draw_order
	var cd := rig.depth[chest]
	var rank := {}
	for k in rig.draw_order.size():
		rank[rig.draw_order[k]] = k
	var front: Array[int] = []
	var back: Array[int] = []
	for i in rig.names.size():
		if _is_arm(rig, i):
			(front if rig.depth[i] > cd else back).append(i)
	var by_depth := func(a: int, b: int) -> bool:
		var da := snappedf(rig.depth[a], 4.0)
		var db := snappedf(rig.depth[b], 4.0)
		return da < db or (da == db and rank[a] < rank[b])
	front.sort_custom(by_depth)
	back.sort_custom(by_depth)
	var out := PackedInt32Array()
	var pelvis: int = rig.index.get("pelvis", -1)
	for i in rig.draw_order:
		if _is_arm(rig, i):
			continue
		if i == pelvis:
			out.append_array(PackedInt32Array(back))
		out.append(i)
	out.append_array(PackedInt32Array(front))
	return out


static func _is_arm(rig: FighterRig, i: int) -> bool:
	if i == rig.weapon:
		return true
	var n := rig.names[i]
	return (n.begins_with("near_") or n.begins_with("far_")) and (n.ends_with("upper_arm") or n.ends_with("forearm")
		or n.ends_with("_hand"))
