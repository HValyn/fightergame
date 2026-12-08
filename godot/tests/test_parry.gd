## Parry (Mahnaz's Tide Turn): a stance that turns a hit into nothing and answers with a counter-attack.
extends TestCase

func _fight(x1 := 500.0, x2 := 570.0, c2 := "ryokan") -> MatchSim:
	var m := MatchSim.new(ch("mahnaz"), ch(c2))
	m.f1.reset(x1); m.f2.reset(x2)
	m.f1.simple_controls = true
	m.phase = MatchSim.Phase.FIGHT
	m.step(); m.step()
	return m

## P1 starts Tide Turn, P2 starts `move` `delay` frames later; returns the match after `after` more frames.
func _parry_vs(move: String, delay := 3, after := 40, c2 := "ryokan") -> MatchSim:
	var m := _fight(500.0, 570.0, c2)
	m.step(I("special"))
	for k in delay: m.step()
	m.f2.start_attack(ch(c2).find_attack(move))
	for k in after: m.step()
	return m

func test_tide_turn_is_the_neutral_special() -> void:
	var m := _fight()
	m.step(I("special"))
	eq(m.f1.current_attack.id, "mahnaz_tide_turn")

func test_parry_takes_no_damage_and_counters() -> void:
	var m := _fight()
	m.step(I("special"))
	for k in 3: m.step()
	m.f2.start_attack(ch("ryokan").find_attack("ryokan_hp_straight"))
	var countered := false
	var parried := false
	for k in 60:
		m.step()
		for e in m.f1.events:
			if e["type"] == "parry": parried = true
		if m.f1.current_attack and m.f1.current_attack.id == "mahnaz_tide_strike":
			countered = true
	check(parried, "no parry event")
	check(countered, "no counter-attack")
	eq(m.f1.health, m.f1.max_health, "a parried hit did damage")
	check(m.f2.health < m.f2.max_health, "the counter-attack missed")

func test_parried_attacker_cannot_cancel() -> void:
	var m := _parry_vs("ryokan_lp_high", 3, 6)
	check(not m.f2.has_hit_opponent, "a parried attack counts as a hit")
	check(m.f2.current_attack == null, "the parried attack carried on")

func test_throw_beats_parry() -> void:
	var m := _fight(500.0, 560.0, "titan")
	m.step(I("special"))
	for k in 3: m.step()
	m.f2.start_attack(ch("titan").find_attack("titan_megaslam"))
	for k in 30: m.step()
	check(m.f1.health < m.f1.max_health, "a throw should beat the parry")

func test_parry_after_the_window_does_nothing() -> void:
	var tide := ch("mahnaz").find_attack("mahnaz_tide_turn")
	var m := _fight()
	m.step(I("special"))
	for k in tide.startup + tide.active + 2: m.step()      # stance over, in recovery
	m.f2.start_attack(ch("ryokan").find_attack("ryokan_lp_high"))
	for k in 20: m.step()
	check(m.f1.health < m.f1.max_health, "recovery frames must not parry")

func test_parry_destroys_a_projectile_without_countering() -> void:
	var m := _fight(300.0, 900.0)
	var fb := ch("ryokan").find_attack("ryokan_fireball")
	m.f2.start_attack(fb)
	var parried := false
	for k in 140:
		# step into the stance when the fireball is close
		var near := false
		for p in m.projectiles:
			if absf(p.pos_x - m.f1.pos_x) < 120.0: near = true
		m.step(I("special") if near and m.f1.current_attack == null else null)
		for e in m.f1.events:
			if e["type"] == "parry": parried = true
	check(parried, "the projectile was never parried")
	eq(m.f1.health, m.f1.max_health)
	eq(m.projectiles.size(), 0)

func test_parry_gives_meter() -> void:
	var m := _parry_vs("ryokan_hp_straight", 3, 20)
	check(m.f1.super_meter >= FighterSim.PARRY_METER, "no meter for a parry")

func test_parry_is_deterministic_and_rollback_safe() -> void:
	var a := _parry_vs("ryokan_hk_straight", 4, 10)
	var snap := SimState.capture(a)
	var before := SimState.digest(a)
	for k in 30: a.step()
	var after1 := SimState.digest(a)
	SimState.restore(a, snap)
	eq(SimState.digest(a), before)
	for k in 30: a.step()
	eq(SimState.digest(a), after1)
