## Cutout rig + pose selection (docs/RIG_PLAN.md steps 4-5). View-side code, but pure functions of sim state.
extends TestCase

const HitboxCheck := preload("res://tools/hitbox_check.gd")


func _rig(char_id := "bashir") -> FighterRig:
	return FighterRig.for_character(char_id)


func _active(c: String, move_idx: int) -> FighterSim:
	var f := FighterSim.new(ch(c), 500.0, 1)
	f.facing = 1
	f.current_attack = ch(c).normals[move_idx]
	f.state = FT.State.ATTACK_ACTIVE
	f.attack_frame = f.current_attack.startup
	return f


func test_each_moveset_has_a_rig_with_parents_first() -> void:
	for c: String in CharacterDB.selectable_ids():   # the release roster: every fighter in it needs a rig
		var r := _rig(c)
		check(r != null, "no rig for " + c)
		if r == null:
			continue
		eq(r.names[0], "pelvis")
		for i in range(1, r.names.size()):
			check(r.parent[i] >= 0 and r.parent[i] < i, "%s: %s parent order" % [c, r.names[i]])
		for b in ["head", "chest", "near_hand", "far_foot"]:
			check(r.tex[r.index[b]] != null, "%s: %s has no texture" % [c, b])


func test_feet_stay_on_the_ground_when_crouching_and_in_guard() -> void:
	var r := _rig()
	for name in ["guard", "crouch", "walk_2", "punch_low_active", "kick_active"]:
		var xf := r.pose_transforms(RigPoses.named(name, r.id))
		var low := maxf(xf[r.index["near_foot"]].origin.y, xf[r.index["far_foot"]].origin.y)
		check(absf(low - r.rest_ankle_y) < 0.01, "%s: ankle at %f, rest %f" % [name, low, r.rest_ankle_y])


func test_crouch_is_lower_than_guard() -> void:
	var r := _rig()
	var head: int = r.index["head"]
	check(r.pose_transforms(RigPoses.named("crouch"))[head].origin.y
		> r.pose_transforms(RigPoses.named("guard"))[head].origin.y + 30, "head should drop when crouching")


func test_knockdown_lies_on_the_ground() -> void:
	var r := _rig()
	var xf := r.pose_transforms(RigPoses.named("knockdown"))
	var head_y := xf[r.index["head"]].origin.y * r.scale
	check(head_y > -40.0, "head %f should be near the floor" % head_y)


func test_pose_is_a_pure_function_of_sim_state() -> void:
	var a := _active("ryokan", 0)
	var b := _active("ryokan", 0)
	eq(RigPoses.pose_for(a, "ali"), RigPoses.pose_for(b, "ali"))
	a.state = FT.State.WALK_FORWARD
	a.state_timer = 7
	var p1 := RigPoses.pose_for(a, "ali")
	a.hitstop_frames = 5          # hitstop doesn't advance state_timer, so the pose holds
	eq(RigPoses.pose_for(a, "ali"), p1)


func test_attack_timing_follows_frame_data() -> void:
	var f := _active("titan", 2)
	var a := f.current_attack
	eq(RigPoses.pose_for(f, "bashir")["near_upper_arm"], RigPoses.named("punch_active")["near_upper_arm"],
		"active frames hold the active pose")
	f.state = FT.State.ATTACK_RECOVERY
	f.attack_frame = a.startup + a.active + a.recovery - 1
	var end := float(RigPoses.pose_for(f, "bashir")["near_upper_arm"])
	check(absf(end - float(RigPoses.named("guard", "bashir")["near_upper_arm"])) < 0.01, "recovery ends in guard")
	f.state = FT.State.ATTACK_STARTUP
	f.attack_frame = 0
	var first := float(RigPoses.pose_for(f, "bashir")["near_upper_arm"])
	check(absf(first - float(RigPoses.named("guard", "bashir")["near_upper_arm"])) < 15.0, "startup eases out of guard")


func test_per_fighter_override_changes_only_its_rig() -> void:
	var shared: Dictionary = RigPoses.named("punch_low_active")
	var ali: Dictionary = RigPoses.named("punch_low_active", "ali")
	check(ali["near_upper_arm"] != shared["near_upper_arm"], "ali.json should override")
	eq(ali["near_thigh"], shared["near_thigh"], "untouched bones come from the shared pose")
	eq(RigPoses.named("punch_low_active", "bashir"), shared)


func test_active_limb_sits_in_the_hitbox() -> void:
	for c: String in CharacterDB.selectable_ids():   # the release roster: every fighter in it needs a rig
		for row: Dictionary in HitboxCheck.measure(c):
			check(float(row["dist"]) <= 10.0, "%s %s: striking limb %.1f px from the hitbox" % [
				c, row["move"], row["dist"]])


func test_any_fighter_can_hold_any_weapon() -> void:
	for id: String in ["hamza", "bashir", "ali", "sana", "palwasha", "mahnaz"]:
		for w: String in ["pole", "squash_racquet"]:
			var r := FighterRig.load_id(id, w)
			check(r.weapon >= 0 and r.names[r.weapon] == w, "%s should hold %s" % [id, w])
			check(r.tex[r.weapon] != null, "%s has no texture" % w)
			var ends := r.weapon_ends(RigPoses.named("guard", id), Vector2(500, 550), 1)
			var size := float(FighterRig.load_weapon(w)["front"])
			check(absf(ends[0].distance_to(ends[1]) - size) < size * 0.2, "%s in %s's hand has the wrong size" % [w, id])
		eq(FighterRig.load_id(id, "none").weapon, -1, "bare hands")
	_reload_rigs()


func test_fighters_hold_their_own_weapon() -> void:
	_reload_rigs()
	for pair: Array in [["hamza", "pole"], ["palwasha", "squash_racquet"], ["ali", ""]]:
		var r := _rig(pair[0])
		eq(r.names[r.weapon] if r.weapon >= 0 else "", pair[1], pair[0])


func test_new_art_falls_back_to_old_until_it_exists() -> void:
	var was := FighterRig.root_new
	FighterRig.root_new = "res://assets/no_such_folder"
	check(not FighterRig.has_new_art(), "nothing there")
	FighterRig.art = "new"
	_reload_rigs()
	check(_rig("ali") != null and _rig("ali").tex[0] != null, "falls back to the old art")
	# the old rigs stand in for new ones: "both" gives player 1 the new art and player 2 the old
	FighterRig.root_new = FighterRig.ROOT
	check(FighterRig.has_new_art(), "there now")
	FighterRig.art = "both"
	_reload_rigs()
	check(FighterRig.for_character("ali", 1) != FighterRig.for_character("ali", 2), "two versions at once")
	FighterRig.root_new = was
	FighterRig.art = "new"
	_reload_rigs()


## load_id() with another weapon changes how that rig id's poses hold it: go back to the fighters' own.
func _reload_rigs() -> void:
	FighterRig.clear_cache()
	for c: String in CharacterDB.selectable_ids():
		FighterRig.for_character(c)


func test_rig3d_without_depth_draws_the_flat_rig() -> void:
	# the 3D-skeleton pilot (scripts/view/rig_3d.gd) must be a drop-in: no twist/swing = the same picture
	for id: String in ["hamza", "pahar", "sana"]:
		var rig := FighterRig.for_character(id)
		for pname: String in ["guard", "crouch", "kick_low_active", "super_active"]:
			var pose: Dictionary = RigPoses.named(pname, rig.id).duplicate()
			pose.erase("far_grip")             # the flat rig moves its far shoulder for the grip
			Rig3D.enabled = false
			var a := rig.pose_transforms(pose)
			Rig3D.enabled = true
			var b := rig.pose_transforms(pose)
			Rig3D.enabled = false
			for i in a.size():
				var tip := Vector2(0, rig.length[i])
				check((a[i].origin - b[i].origin).length() < 0.01 and (a[i] * tip - b[i] * tip).length() < 0.01,
					"%s %s %s" % [id, pname, rig.names[i]])


## Two arms, not one: in the guard the far shoulder shows in front of the near one and the hands are apart (2026-12-26).
func test_guard_shows_both_arms() -> void:
	for id: String in ["hamza", "ali", "bashir", "sana", "palwasha", "mahnaz"]:
		var rig := FighterRig.load_id(id, "", true)
		var xf := rig.pose_transforms(RigPoses.named("guard", id))
		var ahead := (xf[rig.index["far_upper_arm"]].origin.x - xf[rig.index["near_upper_arm"]].origin.x) * rig.scale
		var apart := xf[rig.index["far_hand"]].origin.distance_to(xf[rig.index["near_hand"]].origin) * rig.scale
		check(ahead > 5.0, "%s: far shoulder only %.1f px ahead" % [id, ahead])
		check(apart > 8.0, "%s: hands only %.1f px apart" % [id, apart])


func test_turning_chests() -> void:
	# tools/rig_art/turn_chest.py: the guard opens the chest toward us, a straight strike turns it away
	for pair: Array in [["ali", "gyaku_active"], ["bashir", "swing_active"], ["palwasha", "drive_active"],
			["hamza", "thrust_active"], ["sana", "drive_active"], ["mahnaz", "oar_chop_active"]]:
		var id: String = pair[0]
		var r := FighterRig.load_id(id, "", true)
		check(not r.turns.is_empty(), id + "'s chest turns")
		if r.turns.is_empty():
			continue
		eq(r.turn_near.size(), int(r.turns["count"]), id)
		eq(r.turn_far.size(), int(r.turns["count"]), id)
		eq(r.turn_tex.get_width(), int(r.turns["count"]) * int(r.turns["cell"][0]), id)
		var turned := (r._turn_cell(RigPoses.named(pair[1], id)) - r._turn_cell(RigPoses.named("guard", id))) * float(r.turns["step"])
		check(turned >= 20.0, "%s turns %f degrees from guard to %s" % [id, turned, pair[1]])
		for i in range(1, r.turn_near.size()):
			check(r.turn_near[i] > r.turn_near[i - 1] and r.turn_far[i] < r.turn_far[i - 1],
				"%s: shoulders turn one way, cell %d" % [id, i])
