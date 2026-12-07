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
	check(absf(end - float(RigPoses.named("guard")["near_upper_arm"])) < 0.01, "recovery ends in guard")
	f.state = FT.State.ATTACK_STARTUP
	f.attack_frame = 0
	var first := float(RigPoses.pose_for(f, "bashir")["near_upper_arm"])
	check(absf(first - float(RigPoses.named("guard")["near_upper_arm"])) < 15.0, "startup eases out of guard")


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
