## Simple controls (the player's scheme): ATTACK auto combo, SPECIAL + direction, SUPER button.
extends TestCase

const SIX := ["hamza", "ali", "bashir", "sana", "palwasha", "mahnaz"]

func _fight(c1: String, c2 := "ryokan", x1 := 500.0, x2 := 570.0) -> MatchSim:
	var m := MatchSim.new(ch(c1), ch(c2))
	m.f1.reset(x1); m.f2.reset(x2)
	m.f1.simple_controls = true
	m.phase = MatchSim.Phase.FIGHT
	m.step(); m.step()
	return m

## Steps `frames` frames with `held` held by P1 and returns the ids of the attacks P1 started, in order.
var max_combo := 0

func _moves_started(m: MatchSim, held: String, frames: int, p2 := "") -> Array[String]:
	var out: Array[String] = []
	max_combo = 0
	var last: AttackData = null
	for k in frames:
		m.step(I(held), I(p2))
		max_combo = maxi(max_combo, m.f1.combo_count)
		var a := m.f1.current_attack
		if a and (a != last or m.f1.attack_frame == 0):
			if a != last or out.is_empty() or out.back() != a.id:
				out.append(a.id)
		last = a
	return out

func test_holding_attack_runs_the_whole_auto_combo() -> void:
	for id: String in SIX:
		var m := _fight(id)
		var got := _moves_started(m, "punch", 150)
		var want := ch(id).auto_combo
		eq(got.slice(0, want.size()), Array(want), "(%s auto combo)" % id)
		check(max_combo >= want.size(), "%s: only %d of %d hits connected" % [id, max_combo, want.size()])
		check(m.f2.health < m.f2.max_health, "%s: combo did no damage" % id)

func test_low_auto_combo() -> void:
	for id: String in SIX:
		var m := _fight(id)
		var got := _moves_started(m, "down+punch", 120)
		var want := ch(id).auto_combo_low
		eq(got.slice(0, want.size()), Array(want), "(%s low combo)" % id)
		check(max_combo >= want.size(), "%s: only %d of %d low hits connected" % [id, max_combo, want.size()])

func test_whiffed_attacks_restart_the_combo() -> void:
	var m := _fight("hamza", "ryokan", 200.0, 1000.0)
	var got := _moves_started(m, "punch", 80)
	var firsts := [ch("hamza").auto_combo[0], ch("hamza").auto_combo_2[0]]     # the two combos take turns
	check(got.size() >= 2, "holding ATTACK should keep attacking: %s" % [got])
	for g in got:
		check(firsts.has(g), "a whiff must not advance the combo (%s)" % g)

func test_special_direction_picks_the_special() -> void:
	# facing right (P1 on the left): right = forward, left = back
	var cases := {"neutral": "special", "forward": "right+special", "down": "down+special"}
	for id: String in SIX:
		var c := ch(id)
		for dir: String in cases:
			var m := _fight(id, "ryokan", 300.0, 900.0)
			m.step(I(cases[dir]))
			var want := MoveResolver.new(c).special_for(dir)
			check(want != null, "%s has no %s special" % [id, dir])
			if want and m.f1.current_attack:
				eq(m.f1.current_attack.id, want.attack.id, "(%s %s special)" % [id, dir])
			else:
				check(false, "%s: no special came out for %s" % [id, dir])

func test_every_special_is_reachable_and_directions_unique() -> void:
	for id: String in SIX:
		var seen := {}
		for sp in ch(id).specials:
			if sp.is_super:
				continue
			check(sp.simple_dir in CharacterData.SIMPLE_DIRS, "%s %s: bad direction '%s'" % [id, sp.name, sp.simple_dir])
			check(not seen.has(sp.simple_dir), "%s: two specials on %s" % [id, sp.simple_dir])
			seen[sp.simple_dir] = true
		check(seen.has("neutral"), "%s needs a neutral special" % id)

func test_back_special_falls_back_to_neutral_when_unused() -> void:
	var c := ch("hamza")
	eq(MoveResolver.new(c).special_for("back").simple_dir, "neutral")

func test_super_needs_full_meter() -> void:
	var m := _fight("hamza", "ryokan", 300.0, 900.0)
	m.step(I("super_btn"))
	eq(m.f1.current_attack, null, "super came out without meter")
	m.step(); m.step()
	m.f1.super_meter = 100
	m.step(I("super_btn"))
	check(m.f1.current_attack != null and m.f1.current_attack.move_type == FT.MoveType.SUPER, "no super")
	eq(m.f1.super_meter, 0)

func test_special_needs_a_fresh_press() -> void:
	var m := _fight("ali", "ryokan", 300.0, 900.0)
	m.step(I("special"))
	var first := m.f1.current_attack
	check(first != null, "no special")
	for k in 120:
		m.step(I("special"))
	check(m.f1.current_attack == null, "holding SPECIAL repeated the special")

func test_classic_fighter_ignores_super_button() -> void:
	var m := _fight("hamza", "ryokan", 300.0, 900.0)
	m.f1.simple_controls = false
	m.f1.super_meter = 100
	m.step(I("super_btn"))
	eq(m.f1.current_attack, null)

func test_simple_controls_are_deterministic() -> void:
	var runs: Array[String] = []
	for r in 2:
		var m := _fight("palwasha", "bashir")
		m.ai2 = AIController.new(m.f2.character, "hard", 7)
		var script := ["punch", "punch", "down+punch", "special", "right+special", "down+special", "left", "super_btn"]
		for k in 900:
			m.step(I(script[(k / 23) % script.size()]))
		runs.append(SimState.digest(m))
	eq(runs[0], runs[1])

func test_double_tap_forward_dashes() -> void:
	var m := _fight("ali", "ryokan", 300.0, 900.0)
	for inp: String in ["right", "", "right"]:
		m.step(I(inp))
	eq(m.f1.state, FT.State.DASH_FORWARD)

func test_double_tap_back_dashes() -> void:
	var m := _fight("ali", "ryokan", 300.0, 900.0)
	for inp: String in ["left", "", "left"]:
		m.step(I(inp))
	eq(m.f1.state, FT.State.DASH_BACKWARD)

func test_slow_taps_only_walk() -> void:
	var m := _fight("ali", "ryokan", 300.0, 900.0)
	m.step(I("right"))
	for k in 20: m.step()
	m.step(I("right"))
	eq(m.f1.state, FT.State.WALK_FORWARD)

func test_holding_forward_walks() -> void:
	var m := _fight("ali", "ryokan", 300.0, 900.0)
	for k in 30: m.step(I("right"))
	eq(m.f1.state, FT.State.WALK_FORWARD)

func test_hamza_air_dash_by_double_tap() -> void:
	var m := _fight("hamza", "ryokan", 300.0, 900.0)
	m.step(I("up"))
	for k in 6: m.step()
	for inp: String in ["right", "", "right"]:
		m.step(I(inp))
	check(m.f1.air_dash_used, "no air dash")

## Step-in (FighterSim.STEP_IN_MAX): a basic attack that falls just short steps in and connects.
func _tap_attack_at(id: String, extra_gap: float, p1_simple := true) -> MatchSim:
	var a := ch(id).find_attack(ch(id).auto_combo[0])
	var reach := ch(id).width / 2.0 - 5.0 + a.hitbox_x + a.hitbox_w
	var body := ch("ryokan").width / 2.0 - 5.0
	var m := _fight(id, "ryokan", 400.0, 400.0 + reach + body + extra_gap)
	m.f1.simple_controls = p1_simple
	m.step(I("punch"))
	for k in 40:
		m.step()
	return m

func test_short_basic_attack_steps_in_and_hits() -> void:
	for id: String in SIX:
		var m := _tap_attack_at(id, 15.0)
		check(m.f2.health < m.f2.max_health, "%s: a jab 15 px short should step in and hit" % id)

func test_step_in_only_when_it_reaches() -> void:
	for id: String in SIX:
		var m := _tap_attack_at(id, FighterSim.STEP_IN_MAX + 20.0)
		eq(m.f1.pos_x, 400.0, "%s: out of step-in range the attack stays put" % id)
		eq(m.f2.health, m.f2.max_health)

func test_no_step_in_between_cpus() -> void:
	# classic controls on both sides (CPU vs CPU, the balance table): no step-in
	var m := _tap_attack_at("hamza", 15.0, false)
	eq(m.f1.pos_x, 400.0)
	eq(m.f2.health, m.f2.max_health)


# --- two people on one phone ---------------------------------------------------
func _finger(t: TouchControls, index: int, pos: Vector2, down := true) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = down
	t._input(e)

func test_a_shared_phone_keeps_the_players_apart() -> void:
	var a := TouchControls.new()
	var b := TouchControls.new()
	for t: TouchControls in [a, b]:
		tree.root.add_child(t)
	a.side = 1
	b.side = 2
	# P1 pushes the stick right with one finger while P2 attacks and P1 uses SPECIAL: three fingers at once
	var fingers := [a.stick_home(), b.btn_pos("punch"), a.btn_pos("special")]
	for i in fingers.size():
		var at: Vector2 = fingers[i]
		for t: TouchControls in [a, b]:
			_finger(t, i, at)
	var slide := InputEventScreenDrag.new()
	slide.index = 0
	slide.position = a.stick_home() + Vector2(55, 0)
	for t: TouchControls in [a, b]:
		t._input(slide)
	var i1 := InputFrame.new()
	var i2 := InputFrame.new()
	a.apply_to(i1)
	b.apply_to(i2)
	check(i1.right and i1.special and not i1.punch, "P1: stick right + SPECIAL")
	check(i2.punch and not i2.right and not i2.special, "P2: only ATTACK")
	for t: TouchControls in [a, b]:
		_finger(t, 1, fingers[1], false)
	i2 = InputFrame.new()
	b.apply_to(i2)
	check(not i2.has_attack(), "P2 let go")
	i1 = InputFrame.new()
	a.apply_to(i1)
	check(i1.right and i1.special, "P1 still holds on")
	for t: TouchControls in [a, b]:
		t.queue_free()
