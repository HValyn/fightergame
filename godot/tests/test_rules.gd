## Rules added 2026-11-30 after the soak / frame-data audit found draw loops and corner infinites.
extends TestCase

func _fight(m: MatchSim) -> void:
	var n := 0
	while m.phase != MatchSim.Phase.FIGHT and n < 1000:
		m.step(); n += 1

func _time_out(m: MatchSim) -> void:
	_fight(m)
	m.round_frames_left = 1
	m.step()

func _finish_outro(m: MatchSim) -> void:
	var n := 0
	while m.phase == MatchSim.Phase.OUTRO and n < 1000:
		m.step(); n += 1

# --- draws -------------------------------------------------------------------
func test_two_drawn_rounds_end_the_match_as_a_draw() -> void:
	var m := MatchSim.new(ch("ryokan"), ch("shadow"))
	_time_out(m)                      # full health both: drawn round
	eq(m.round_end_reason, "draw")
	eq([m.p1_score, m.p2_score], [1, 1])
	_finish_outro(m)
	_time_out(m)
	_finish_outro(m)
	check(m.match_over, "match should be over after two drawn rounds")
	eq(m.match_winner, 0)
	eq(m.phase, MatchSim.Phase.MATCH_OVER)

func test_draw_then_win_wins_the_match() -> void:
	var m := MatchSim.new(ch("ryokan"), ch("shadow"))
	_time_out(m)
	_finish_outro(m)
	_fight(m)
	m.f2.health = 0
	m.step()
	_finish_outro(m)
	eq(m.match_winner, 1)
	eq([m.p1_score, m.p2_score], [2, 1])
	eq(m.phase, MatchSim.Phase.MATCH_OVER)

func test_double_ko_counts_for_both() -> void:
	var m := MatchSim.new(ch("ryokan"), ch("shadow"))
	_fight(m)
	m.f1.health = 0
	m.f2.health = 0
	m.step()
	eq(m.round_winner, 0)
	eq([m.p1_score, m.p2_score], [1, 1])

# --- chains ------------------------------------------------------------------
func test_chain_cannot_reuse_a_move() -> void:
	var s := sim().step(null, null, 2)
	var lp := ch("ryokan").find_attack("ryokan_lp_high")
	var lk := ch("ryokan").find_attack("ryokan_lk_straight")
	var lk_low := ch("ryokan").find_attack("ryokan_lk_low")
	s.f1.chain_used = ["ryokan_lp_high", "ryokan_lk_straight"]
	check(not s.f1._cancel_allowed(lk, lp), "jab was already used in this chain")
	check(s.f1._cancel_allowed(lk, lk_low), "a move not used yet may still chain")

func test_jab_kick_jab_chain_stops_at_two_hits() -> void:
	# punch > kick chains (as before), but mashing punch afterwards can't chain back into the jab
	var s := sim().step(null, null, 2)
	var seq := [I("punch")]
	for k in 5: seq.append(I())
	seq.append(I("kick"))
	for k in 12:
		seq.append(I("punch") if k % 2 == 0 else I())
	var best := 0
	for inp: InputFrame in seq:
		s.step(inp)
		best = maxi(best, s.f1.combo_count)
	eq(best, 2)

func test_new_attack_from_neutral_starts_a_new_chain() -> void:
	var s := sim().step(null, null, 2)
	s.f1.chain_used = ["ryokan_lp_high", "ryokan_lk_straight"]
	s.f1.start_attack(ch("ryokan").find_attack("ryokan_lp_low"))
	eq(s.f1.chain_used, ["ryokan_lp_low"] as Array[String])

# --- throws ------------------------------------------------------------------
func test_throw_whiffs_on_a_stunned_opponent() -> void:
	for st in [FT.State.HITSTUN, FT.State.BLOCKSTUN]:
		var s := sim("shadow", "ryokan", 500, 560).step(null, null, 2)
		s.f2._set_state(st)
		s.f2.hitstun_frames = 40
		s.f2.blockstun_frames = 40
		s.f1.start_attack(ch("shadow").find_attack("shadow_grab"))
		s.step(null, null, 12)
		eq(s.f2.health, s.f2.max_health, "grabbed a fighter in %s" % FT.state_name(st))

# --- corner pushback ---------------------------------------------------------
func _attacker_drift(defender_x: float) -> float:
	var s := sim("ryokan", "ryokan", defender_x - 65, defender_x).step(null, null, 2)
	s.f2.facing = -1
	var x0 := s.f1.pos_x
	s.f1.start_attack(ch("ryokan").find_attack("ryokan_hp_straight"))
	s.step(null, null, 40)
	check(s.f2.health < s.f2.max_health, "the straight should hit")
	return s.f1.pos_x - x0

func test_attacker_is_pushed_back_off_a_cornered_defender() -> void:
	check(_attacker_drift(FT.SCREEN_W - 31) < -5.0, "no pushback in the corner")

func test_no_attacker_pushback_midscreen() -> void:
	eq(_attacker_drift(600), 0.0)
