## "Everybody gets a turn" (docs/GAME_RULES.md): JAWAB, the safe get-up, knocked apart, fighters who stay together,
## the low ceiling, and the ATTACK combos that take turns.
extends TestCase

const SIX := ["hamza", "ali", "bashir", "sana", "palwasha", "mahnaz"]

func _fight(c1: String, c2: String, x1 := 500.0, x2 := 570.0) -> MatchSim:
	var m := MatchSim.new(ch(c1), ch(c2))
	m.f1.reset(x1)
	m.f2.reset(x2)
	m.f1.simple_controls = true
	m.f2.simple_controls = true
	m.phase = MatchSim.Phase.FIGHT
	m.step()
	m.step()
	return m

## P1 holds ATTACK until P2 reels. False if that never happens.
func _hit(m: MatchSim) -> bool:
	for k in 90:
		if FT.stunned(m.f2.state):
			return true
		m.step(I("punch"), I())
	return FT.stunned(m.f2.state)

func test_jawab_fills_with_lost_health() -> void:
	var m := _fight("hamza", "ali")
	check(not m.f2.jawab_ready(), "a round starts without an answer")
	var before := m.f2.health
	check(_hit(m), "the first hit should land")
	var lost := before - m.f2.health
	check(absf(m.f2.jawab - lost / (m.f2.max_health * FighterSim.JAWAB_HEALTH)) < 0.01, "%s after losing %d" % [m.f2.jawab, lost])

func test_jawab_breaks_out_and_throws_the_attacker_back() -> void:
	var m := _fight("bashir", "ali")
	m.f2.jawab = 1.0
	check(_hit(m), "the first hit should land")
	var mine := m.f2.health
	var theirs := m.f1.health
	for k in 12:
		m.step(I(), I("punch"))
		if m.f2.jawab < 1.0:
			break
	eq(m.f2.jawab, 0.0, "the answer is used up")
	eq(m.f1.state, FT.State.KNOCKDOWN, "the attacker falls")
	eq(m.f1.health, theirs - int(m.f1.max_health * FighterSim.JAWAB_DAMAGE))
	check(not FT.stunned(m.f2.state), "and I'm free")
	var gap := absf(m.f1.pos_x - m.f2.pos_x)
	for k in 30:
		m.step()
	check(absf(m.f1.pos_x - m.f2.pos_x) > gap + 40.0, "thrown away, not just down")
	eq(m.f2.health, mine)

func test_jawab_needs_a_full_bar_and_a_press_and_never_kills() -> void:
	var m := _fight("bashir", "ali")
	m.f2.jawab = 0.5
	check(_hit(m))
	m.step(I(), I("punch"))
	check(FT.stunned(m.f2.state), "half a bar is not enough")
	m = _fight("bashir", "ali")
	m.f2.jawab = 1.0
	check(_hit(m))
	for k in 5:
		m.step()
	check(m.f2.jawab_ready(), "nothing happens without a press")
	m = _fight("bashir", "ali")
	m.f2.jawab = 1.0
	m.f1.health = 1
	check(_hit(m))
	for k in 12:
		m.step(I(), I("punch"))
	eq(m.f1.health, 1, "an answer never ends the round")

func test_no_hit_while_down_or_getting_up() -> void:
	var m := _fight("bashir", "sana")
	var jab := ch("bashir").normals[0]
	m.f2.receive_attack(ch("bashir").find_attack("bashir_hk_low"), 500.0, 1, 1.0)
	eq(m.f2.state, FT.State.KNOCKDOWN)
	var was_down := false
	for k in 200:
		m.f1.pos_x = m.f2.pos_x - 60.0
		m.step()
		if m.f2.state == FT.State.KNOCKDOWN and m.f2.is_grounded and m.f2.state_timer > FighterSim.FLOOR_FRAMES + 2:
			was_down = true
			check(m.f2.evades(jab), "lying down is safe")
		elif was_down:
			break
	check(was_down, "Sana should have been on the ground")
	check(m.f2.safe_frames > 0 and m.f2.evades(jab), "getting up is safe")
	for k in FighterSim.SAFE_FRAMES + 1:
		m.step()
	check(not m.f2.evades(jab), "but not for long")

func test_the_third_hit_knocks_apart() -> void:
	for id: String in SIX:
		for route in 2:
			var m := _fight(id, "hamza")
			m.f1.next_route = route
			var best := 0
			var far := 0.0
			for k in 100:
				m.step(I("punch"))
				best = maxi(best, m.f1.combo_count)
				if best >= FighterSim.APART_HITS:
					break
			for k in 40:
				m.step()
				best = maxi(best, m.f1.combo_count)
				far = maxf(far, absf(m.f1.pos_x - m.f2.pos_x))
			check(best <= FighterSim.APART_HITS, "%s route %d: %d hits in a row" % [id, route, best])
			if best == FighterSim.APART_HITS:
				check(far > 130.0, "%s route %d: only %.0f px apart" % [id, route, far])

func test_fighters_stay_on_one_screen_and_under_the_ceiling() -> void:
	var m := _fight("sana", "bashir", 300.0, 700.0)
	for k in 200:
		m.step(I("left"), I("right"))
	check(absf(m.f1.pos_x - m.f2.pos_x) <= MatchSim.MAX_GAP + 0.5, "%.0f px apart" % absf(m.f1.pos_x - m.f2.pos_x))
	var top := FT.GROUND_Y
	for k in 60:
		m.step(I("up"), I())
		top = minf(top, m.f1.pos_y)
	check(top >= FT.GROUND_Y - FT.CEILING, "jumped above the ceiling")
	check(top < FT.GROUND_Y - 80.0, "but it is still a jump (%.0f px)" % (FT.GROUND_Y - top))

## Holding ATTACK shows two different combos, and every normal is on some button.
func test_attack_combos_take_turns() -> void:
	for id: String in SIX:
		var c := ch(id)
		var m := _fight(id, "pahar")
		var seen := {}
		for k in 600:
			m.f2.health = m.f2.max_health
			m.f2.jawab = 0.0
			if not m.f1.in_attack and not FT.stunned(m.f2.state):
				m.f1.pos_x = 500.0               # knocked apart: walk in again
				m.f2.pos_x = 575.0
			m.step(I("punch") if m.f1.in_attack or not FT.stunned(m.f2.state) else I(), I())
			if m.f1.current_attack:
				seen[m.f1.current_attack.id] = true
		for move: String in c.auto_combo + c.auto_combo_2:
			check(seen.has(move), "%s: holding ATTACK never showed %s" % [id, move])
		var reach := {c.dash_attack: true}
		for low: bool in [false, true]:
			for route in 2:
				for move: String in c.combo_route(low, route):
					reach[move] = true
		var air: AttackData = m.f1.resolver.resolve(I("punch"), MotionDetector.new(), {"simple": true, "grounded": false})
		reach[air.id] = true
		for n in c.normals:
			check(reach.has(n.id), "%s: no button does %s" % [id, n.id])

func test_from_further_away_the_combo_that_reaches_goes_first() -> void:
	var m := _fight("hamza", "sana", 500.0, 630.0)
	m.f1.next_route = 1                      # Snap Kick's turn, too short from here
	m.step(I("punch"))
	eq(m.f1.current_attack.id, "hamza_lp_high")

func test_dash_attack() -> void:
	for id: String in SIX:
		var m := _fight(id, "hamza", 500.0, 700.0)
		for s: String in ["right", "", "right", "right", "right", "right"]:
			m.step(I(s))
		eq(m.f1.state, FT.State.DASH_FORWARD, id)
		m.step(I("right+punch"))
		check(m.f1.current_attack != null and m.f1.current_attack.id == ch(id).dash_attack, "%s: ATTACK in a dash" % id)
		var full := m.f2.health
		for k in 40:
			m.step()
		check(m.f2.health < full, "%s: the dash attack missed from 200 px" % id)

func test_the_camera_is_one_size() -> void:
	var fight := FightView.fight_zoom(Vector2(1200, 700))
	check(fight > 1.5, "close to the fighters (%.2f)" % fight)
	eq(FightView.fight_zoom(Vector2(1555, 700)) >= fight, true, "never smaller on a long phone")
