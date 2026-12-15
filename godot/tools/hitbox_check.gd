## How well the rig's active attack poses line up with the sim's hitboxes (docs/RIG_PLAN.md step 5: "the active
## pose's limb should sit inside the hitbox").
##   godot --headless --path godot -s res://tools/hitbox_check.gd [-- --art=new] [--chars=bashir,sana]
## Prints, per rigged character and move, the striking limb's tip and its distance (world px) from the hitbox.
extends SceneTree


static func limb_tip(rig: FighterRig, pose: Dictionary, button: String, at: Vector2, facing: int) -> Vector2:
	var xf := rig.pose_transforms(pose)
	var bone := "near_foot" if button == "kick" else "near_hand"
	var i: int = rig.index[bone]
	# hand: its bone points down the fingers; foot: use the far edge of the foot texture (toes face +x)
	var local := Vector2(0, rig.length[i])
	if button == "kick" and rig.tex[i]:
		var s := rig.tex_size[i]       # drawn size (a weapon texture is scaled to the rig)
		local = rig.offset[i] + Vector2(s.x, s.y * 0.6)
	var p := xf[i] * local
	return at + Vector2(p.x * rig.scale * facing, p.y * rig.scale)


## Points down the middle of a part's texture (world px), from one end to the other.
static func prop_points(rig: FighterRig, pose: Dictionary, part: String, at: Vector2, facing: int) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if not rig.index.has(part):
		return out
	var i: int = rig.index[part]
	if i == rig.weapon:
		# a held weapon: grip to tip, exactly as the view places it (the swing smear uses the same ends)
		var ends := rig.weapon_ends(pose, at, facing)
		for k in 9:
			out.append(ends[0].lerp(ends[1], k / 8.0))
		return out
	if rig.tex[i] == null:
		return out
	var xf := rig.pose_transforms(pose)
	var s := rig.tex_size[i]       # drawn size (a weapon texture is scaled to the rig)
	for k in 9:
		var local := rig.offset[i] + Vector2(s.x * 0.5, s.y * k / 8.0)
		var p := xf[i] * local
		out.append(at + Vector2(p.x * rig.scale * facing, p.y * rig.scale))
	return out


static func distance_to_rect(p: Vector2, r: Rect2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dy := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return Vector2(dx, dy).length()


static func measure(char_id: String) -> Array:
	var rig := FighterRig.for_character(char_id)
	var rows := []
	if rig == null:
		return rows
	var c := CharacterDB.get_character(char_id)
	for a: AttackData in c.normals:
		var f := FighterSim.new(c, 500.0, 1)
		f.facing = 1
		f.current_attack = a
		f.state = FT.State.ATTACK_ACTIVE
		f.attack_frame = a.startup
		var hb := f.calculate_attack_hitbox()
		var pose := RigPoses.pose_for(f, rig.id)
		var at := Vector2(f.pos_x, f.pos_y)
		var tip := limb_tip(rig, pose, a.button, at, 1)
		var dist := distance_to_rect(tip, hb.to_rect())
		# a held prop that does the hitting (data/poses/<rig>.json "props": {"strike": {"punch": "<part>"}}):
		# the nearest point along the prop's length counts
		var strike: Dictionary = RigPoses.library(rig.id)["props"].get("strike", {})
		var past := -INF      # how far the prop reaches beyond the hitbox's front edge (< 0: it stops short of it)
		var prop := str(strike.get("attack:" + a.id, strike.get(a.button, "")))
		if prop != "":
			for q in prop_points(rig, pose, prop, at, 1):
				past = maxf(past, q.x - hb.to_rect().end.x)
				var d := distance_to_rect(q, hb.to_rect())
				if d < dist:
					dist = d
					tip = q
		rows.append({"char": char_id, "rig": rig.id, "move": a.id, "rect": hb.to_rect(), "tip": tip, "dist": dist,
			"past": past if prop != "" else 0.0, "prop": prop != ""})
	return rows


func _init() -> void:
	var only: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--art="):
			FighterRig.art = a.get_slice("=", 1)
		elif a.begins_with("--chars="):
			only = a.get_slice("=", 1).split(",")
	for cid in CharacterDB.ids():
		if not only.is_empty() and not only.has(cid):
			continue
		for r: Dictionary in measure(cid):
			print("%-7s %-8s %-20s tip %-14s box %-30s off by %5.1f%s" % [r["char"], r["rig"], r["move"],
				str(r["tip"].round()), str(r["rect"]), r["dist"],
				("   prop's far end %+.0f from the box's front" % r["past"]) if r["prop"] else ""])
	quit()
