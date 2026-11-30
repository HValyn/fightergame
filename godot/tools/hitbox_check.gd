## How well the rig's active attack poses line up with the sim's hitboxes (docs/RIG_PLAN.md step 5: "the active
## pose's limb should sit inside the hitbox").
##   godot --headless --path godot -s res://tools/hitbox_check.gd
## Prints, per rigged character and move, the striking limb's tip and its distance (world px) from the hitbox.
extends SceneTree


static func limb_tip(rig: FighterRig, pose: Dictionary, button: String, at: Vector2, facing: int) -> Vector2:
	var xf := rig.pose_transforms(pose)
	var bone := "near_foot" if button == "kick" else "near_hand"
	var i: int = rig.index[bone]
	# hand: its bone points down the fingers; foot: use the far edge of the foot texture (toes face +x)
	var local := Vector2(0, rig.length[i])
	if button == "kick" and rig.tex[i]:
		var s := rig.tex[i].get_size()
		local = rig.offset[i] + Vector2(s.x, s.y * 0.6)
	var p := xf[i] * local
	return at + Vector2(p.x * rig.scale * facing, p.y * rig.scale)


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
		var tip := limb_tip(rig, RigPoses.pose_for(f, rig.id), a.button, Vector2(f.pos_x, f.pos_y), 1)
		rows.append({"char": char_id, "rig": rig.id, "move": a.id, "rect": hb.to_rect(), "tip": tip,
			"dist": distance_to_rect(tip, hb.to_rect())})
	return rows


func _init() -> void:
	for cid in CharacterDB.ids():
		for r: Dictionary in measure(cid):
			print("%-7s %-8s %-20s tip %-14s box %-30s off by %5.1f" % [r["char"], r["rig"], r["move"],
				str(r["tip"].round()), str(r["rect"]), r["dist"]])
	quit()
