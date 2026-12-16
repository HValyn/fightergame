## PoseBlender: the fight view's pose memory (Phase A). View-only; the sim never sees it.
extends TestCase


func _move(c: CharacterData, id: String) -> Dictionary:
	for mv: Dictionary in FrameLab.new(c, c).moves:
		if mv["id"] == id:
			return mv
	return {}


## Play `id` from neutral; returns per frame [{f state, blended pose, sim pose}] for P1.
func _play(char_id: String, id: String, frames := 60) -> Array[Dictionary]:
	var c := ch(char_id)
	var fl := FrameLab.new(c, c)
	var m := fl.new_match()
	var rig := FighterRig.for_character(char_id)
	var b := PoseBlender.new()
	var ins: Array[InputFrame] = _move(c, id)["inputs"]
	var out: Array[Dictionary] = []
	for t in frames:
		m.step(ins[t - 8] if t >= 8 and t - 8 < ins.size() else InputFrame.new(), InputFrame.new())
		var drawn := b.step(m.f1, rig).duplicate()
		var raw := RigPoses.pose_for(m.f1, rig.id)
		rig.add_cloth_sway(raw, m.f1)
		out.append({"state": m.f1.state, "hitstop": m.f1.hitstop_frames, "drawn": drawn, "raw": raw})
	return out


func test_settles_on_the_sims_pose() -> void:
	var run := _play("hamza", "hamza_lk_low")
	eq(run[5]["drawn"], run[5]["raw"], "standing still: no blend")
	eq(run[-1]["drawn"], run[-1]["raw"], "back to the sim's pose after the move")


func test_blends_into_a_crouching_move_and_hits_on_time() -> void:
	var run := _play("hamza", "hamza_lk_low")
	var first := -1
	for i in run.size():
		if run[i]["state"] == FT.State.ATTACK_STARTUP:
			first = i
			break
	check(first > 0, "the move starts")
	check(PoseBlender.max_turn(run[first]["drawn"], run[first]["raw"]) > 5.0,
		"the first startup frame is on its way, not snapped to the crouch")
	for r: Dictionary in run:
		if r["state"] == FT.State.ATTACK_ACTIVE:
			eq(r["drawn"], r["raw"], "impact frames are the sim's pose exactly (they line up with the hitbox)")


func test_hitstop_freezes_the_drawn_pose() -> void:
	var run := _play("hamza", "hamza_lp_high")
	var frozen := 0
	for i in range(1, run.size()):
		if int(run[i]["hitstop"]) > 0 and int(run[i - 1]["hitstop"]) > 0:
			eq(run[i]["drawn"], run[i - 1]["drawn"], "no movement during hitstop")
			frozen += 1
	check(frozen > 0, "the move should connect and cause hitstop")


func test_a_new_state_key_blends_and_a_snap_inside_a_state_too() -> void:
	var f := FighterSim.new(ch("hamza"), 500.0, 1)
	var rig := FighterRig.for_character("hamza")
	var b := PoseBlender.new()
	b.step(f, rig)
	f.state = FT.State.CROUCH
	var p := b.step(f, rig)
	var target := RigPoses.pose_for(f, rig.id)
	check(PoseBlender.max_turn(p, target) > 1.0, "idle -> crouch is blended")
	for i in PoseBlender.frames_into(f, {}):
		p = b.step(f, rig)
	var settled := RigPoses.pose_for(f, rig.id)
	rig.add_cloth_sway(settled, f)
	eq(p, settled, "and finishes within frames_into()")


func test_blending_smooths_a_cpu_match() -> void:
	var rig := FighterRig.for_character("hamza")
	var res := []
	for blend: bool in [false, true]:
		var lab := MotionLab.new(rig)
		lab.blend = blend
		var m := MatchSim.new(ch("hamza"), ch("bashir"))
		m.phase = MatchSim.Phase.FIGHT
		m.ai1 = AIController.new(ch("hamza"), "HARD", 4)
		m.ai2 = AIController.new(ch("bashir"), "HARD", 1004)
		for t in 600:
			m.step()
			lab.record(m.f1, t)
		res.append(lab.analyze())
	check(res[1]["jerk"] < res[0]["jerk"], "jerk %.2f -> %.2f" % [res[0]["jerk"], res[1]["jerk"]])
	check(res[1]["pops"].size() < res[0]["pops"].size(),
		"pops %d -> %d" % [res[0]["pops"].size(), res[1]["pops"].size()])
