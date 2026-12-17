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


func test_every_attack_frame_has_a_whole_pose() -> void:
	# step 3 put a "plant" from blend() into a curve whose other keys had none: the curve wrote null and the rig
	# stopped drawing for the rest of the recovery. Every frame of every move must give a drawable pose.
	for id: String in CharacterDB.selectable_ids():
		var c := CharacterDB.get_character(id)
		var rig := FighterRig.for_character(id)
		var f := FighterSim.new(c, 500.0, 1)
		var moves: Array[AttackData] = []
		moves.append_array(c.normals)
		for sp: CharacterData.SpecialMove in c.specials:
			moves.append(sp.attack)
		for a: AttackData in moves:
			f.current_attack = a
			for af in a.startup + a.active + a.recovery:
				f.attack_frame = af
				f.state = FT.State.ATTACK_STARTUP if af < a.startup else (
					FT.State.ATTACK_ACTIVE if af < a.startup + a.active else FT.State.ATTACK_RECOVERY)
				var p := RigPoses.pose_for(f, rig.id)
				var bad := ""
				for k in p:
					if p[k] == null:
						bad = k
				check(bad == "" and p.get("plant", "feet") is String, "%s %s frame %d: %s is missing" % [id, a.id, af, bad])
				if bad != "":
					return


func test_the_strike_accelerates_into_the_hit() -> void:
	# step 3: the last startup frames speed up toward the hit pose, so the hit frame is no longer a lone jump
	var lab := MotionLab.new(FighterRig.for_character("hamza"))
	var c := CharacterDB.get_character("hamza")
	var fl := FrameLab.new(c, c)
	for mv: Dictionary in fl.moves:
		if mv["id"] != "hamza_hp_straight":
			continue
		var m := fl.new_match()
		m.f1.simple_controls = false
		var ins: Array[InputFrame] = mv["inputs"]
		for t in 50:
			m.step(ins[t - 8] if t >= 8 and t - 8 < ins.size() else InputFrame.new(), InputFrame.new())
			lab.record(m.f1, t)
	var r := lab.analyze()
	eq(r["pops"].size(), 0, "no snap into or out of the hit")
	check(float(r["jerk"]) < 6.0, "jerk %.1f (10.3 before step 3)" % float(r["jerk"]))


# --- Phase A step 2: overlap (PoseOverlap) --------------------------------------------------------------------

func test_overlap_trails_and_settles() -> void:
	var rig := FighterRig.for_character("hamza")
	var o := PoseOverlap.new()
	var a := RigPoses.named("guard", rig.id)
	var b := a.duplicate()
	b["near_upper_arm"] = float(a["near_upper_arm"]) + 40.0     # the upper arm swings, the forearm should lag
	o.apply(a, rig)
	var p := o.apply(b, rig)
	check(absf(float(p["near_forearm"]) - float(b["near_forearm"])) > 3.0, "the forearm trails the swing")
	check(absf(float(p["near_forearm"]) - float(b["near_forearm"])) <= float(PoseOverlap.LAG["near_forearm"][1]) + 0.01,
		"but never more than its limit")
	eq(p["near_upper_arm"], b["near_upper_arm"], "the bone that leads isn't touched")
	for i in 30:
		p = o.apply(b, rig)
	eq(p, b, "held still, it settles on exactly the target pose")


func test_overlap_ignores_turns_of_the_whole_body() -> void:
	# a spin (Sana's Tornado Kick) turns the chest; the arms go with it rather than trailing (they used to trail
	# and then snap back on the hit frame)
	var rig := FighterRig.for_character("sana")
	var o := PoseOverlap.new()
	var a := RigPoses.named("guard", rig.id)
	var b := a.duplicate()
	b["chest"] = float(a.get("chest", 0.0)) + 30.0
	o.apply(a, rig)
	var p := o.apply(b, rig)
	for bone: String in ["near_forearm", "near_hand", "far_forearm", "far_hand"]:
		if b.has(bone):
			check(absf(float(p[bone]) - float(b[bone])) < 0.01, "%s turns with the chest" % bone)


func test_overlap_mix_zero_is_the_pose_itself() -> void:
	var rig := FighterRig.for_character("pahar")
	var o := PoseOverlap.new()
	var a := RigPoses.named("guard", rig.id)
	var b := RigPoses.named("punch_active", rig.id)
	o.apply(a, rig)
	eq(o.apply(b, rig, 0.0), b, "mix 0 (impact frames) draws the target exactly")


func test_impact_frames_are_exact_for_every_move_of_every_fighter() -> void:
	# the overlap fades out over the strike frames: every hit frame must still be the sim's pose (the hitbox
	# check measures that pose)
	for id: String in CharacterDB.selectable_ids():
		var c := CharacterDB.get_character(id)
		var fl := FrameLab.new(c, c)
		var rig := FighterRig.for_character(id)
		for mv: Dictionary in fl.moves:
			var m := fl.new_match()
			m.f1.simple_controls = false
			var b := PoseBlender.new()
			var ins: Array[InputFrame] = mv["inputs"]
			var trailed := false
			for t in 70:
				m.step(ins[t - 8] if t >= 8 and t - 8 < ins.size() else InputFrame.new(), InputFrame.new())
				var drawn := b.step(m.f1, rig)
				if m.f1.state == FT.State.ATTACK_ACTIVE and m.f1.hitstop_frames <= 0:
					var raw := RigPoses.pose_for(m.f1, rig.id)
					rig.add_cloth_sway(raw, m.f1)
					if drawn != raw:
						check(false, "%s %s: hit frame %d isn't the sim's pose" % [id, mv["id"], t])
						return
				if m.f1.state == FT.State.ATTACK_STARTUP and b.overlap and drawn != b._base:
					trailed = true
			if mv["id"].ends_with("_hp_straight") or mv["id"].ends_with("_hp_high"):
				check(trailed, "%s %s: something trails in the wind-up" % [id, mv["id"]])


func test_overlap_smooths_a_cpu_match() -> void:
	var rig := FighterRig.for_character("hamza")
	var res := []
	for ov: bool in [false, true]:
		var lab := MotionLab.new(rig)
		lab.overlap = ov
		var m := MatchSim.new(ch("hamza"), ch("bashir"))
		m.phase = MatchSim.Phase.FIGHT
		m.ai1 = AIController.new(ch("hamza"), "HARD", 4)
		m.ai2 = AIController.new(ch("bashir"), "HARD", 1004)
		for t in 600:
			m.step()
			lab.record(m.f1, t)
		res.append(lab.analyze())
	check(res[1]["stops"].size() < res[0]["stops"].size(),
		"dead stops %d -> %d" % [res[0]["stops"].size(), res[1]["stops"].size()])
	check(res[1]["jerk"] <= res[0]["jerk"], "jerk %.2f -> %.2f" % [res[0]["jerk"], res[1]["jerk"]])
