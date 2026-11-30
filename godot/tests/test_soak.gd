## Short invariant soak + rollback check on every test run (the long one is tools/soak.gd).
extends TestCase

func test_soak_invariants_and_rollback() -> void:
	var r := SoakRunner.new()
	r.rollback_every = 90
	r.run(12, 1000)
	for f in r.failures:
		check(false, f)
	eq(r.matches + r.known_issues.size(), 12)
	check(r.rollback_checks > 0, "no rollback checks ran")

func test_snapshot_restore_round_trip() -> void:
	var m := MatchSim.new(ch("ryokan"), ch("titan"))
	m.ai1 = AIController.new(ch("ryokan"), "HARD", 5)
	m.ai2 = AIController.new(ch("titan"), "HARD", 6)
	for k in 400: m.step()
	var before := SimState.digest(m)
	var snap := SimState.capture(m)
	for k in 200: m.step()
	check(SimState.digest(m) != before, "state did not change in 200 frames")
	SimState.restore(m, snap)
	eq(SimState.digest(m), before)

func test_invariants_catch_a_broken_state() -> void:
	var m := MatchSim.new(ch("ryokan"), ch("shadow"))
	check(SoakRunner.check_invariants(m).is_empty(), "fresh match should be valid")
	m.f1.health = -5
	m.f2.pos_y = FT.GROUND_Y + 40
	eq(SoakRunner.check_invariants(m).size(), 2)
