## Godot-only mechanics the prototype declared but never ran:
## projectiles, armor, invincibility, teleport, supers/meter.
extends TestCase

func _fight(c1 := "ryokan", c2 := "ryokan", x1 := 300.0, x2 := 700.0) -> MatchSim:
	var m := MatchSim.new(ch(c1), ch(c2))
	m.f1.reset(x1); m.f2.reset(x2)
	m.phase = MatchSim.Phase.FIGHT
	m.step(); m.step()
	return m

func _qcf() -> Array:
	return [I("down"), I("down+right"), I("right"), I("right+punch")]

func test_fireball_spawns_travels_and_hits() -> void:
	var m := _fight()
	for inp in _qcf(): m.step(inp)
	for k in 20: m.step()
	eq(m.projectiles.size(), 1)
	var before := m.f2.health
	for k in 80: m.step()
	check(m.f2.health < before, "fireball never hit")
	eq(m.projectiles.size(), 0)

func test_fireball_can_be_blocked() -> void:
	var m := _fight()
	for inp in _qcf(): m.step(inp, I("right"))
	for k in 170: m.step(null, I("right"))
	eq(m.f2.health, m.f2.max_health - ch("ryokan").find_special("Fireball").attack.chip)

func test_only_one_fireball_at_a_time() -> void:
	var m := _fight("ryokan", "ryokan", 100, 1100)
	for inp in _qcf(): m.step(inp)
	for k in 40: m.step()
	for inp in _qcf(): m.step(inp)
	check(m.f1.current_attack == null or m.f1.current_attack.name != "Fireball", "second fireball came out")
	eq(m.projectiles.size(), 1)

func test_opposing_fireballs_cancel() -> void:
	var m := _fight("ryokan", "ryokan", 200, 1000)
	var mirrored := [I("down"), I("down+left"), I("left"), I("left+punch")]
	for k in 4: m.step(_qcf()[k], mirrored[k])
	for k in 120: m.step()
	eq(m.f1.health, m.f1.max_health)
	eq(m.f2.health, m.f2.max_health)

func test_uppercut_is_invincible_on_startup() -> void:
	var s := sim().step(null, null, 2)
	s.f2.start_attack(ch("ryokan").find_attack("ryokan_uppercut"))
	s.f1.start_attack(ch("ryokan").find_attack("ryokan_lp_high"))
	s.step(null, null, 4)
	eq(s.f2.health, s.f2.max_health)

func test_titan_armor_absorbs_one_hit() -> void:
	var s := sim("ryokan", "titan", 500, 560).step(null, null, 2)
	s.f2.start_attack(ch("titan").find_attack("titan_hp_straight"))
	s.f1.start_attack(ch("ryokan").find_attack("ryokan_lp_high"))
	s.step(null, null, 6)
	check(s.f2.health < s.f2.max_health, "armor should still take damage")
	check(s.f2.in_attack, "armored move was interrupted")

func test_throw_beats_armor_and_block() -> void:
	var s := sim("shadow", "titan", 500, 560).step(null, I("right"), 2)
	s.f1.start_attack(ch("shadow").find_attack("shadow_grab"))
	s.step(null, I("right"), 20)
	check(s.f2.health < s.f2.max_health - 2, "throw was blocked")

func test_shadow_port_teleports_behind() -> void:
	var s := sim("shadow", "ryokan", 300, 700).step(null, null, 2)
	s.f1.start_attack(ch("shadow").find_attack("shadow_teleport"))
	s.step(null, null, 30)
	check(s.f1.pos_x > s.f2.pos_x, "did not end up behind")

func test_back_dash_has_invincible_frames() -> void:
	var s := sim().step(null, null, 2)
	s.f2.facing = -1
	s.f2._start_dash(false)
	check(s.f2.evades(ch("ryokan").find_attack("ryokan_lp_high")))

# --- wall-bounce projectiles (Palwasha's squash ball) ---------------------------------------------
func _ball(spec: Dictionary) -> AttackData:
	var d := {"id": "test_ball", "damage": 8, "chip": 1, "startup": 10, "active": 1, "recovery": 20, "hitstun": 18,
		"blockstun": 12, "knockback_x": 6.0, "properties": ["projectile"], "projectile": spec}
	return AttackData.from_dict(d)

func test_ball_bounces_off_the_far_wall_and_hits_from_behind() -> void:
	# The ball starts past P2 (P1 at 300, P2 at 700, ball at 900 flying right), so only the return can hit.
	var m := _fight("ryokan", "ryokan", 300, 700)
	var p := ProjectileSim.spawn(m.f1, _ball({"speed": 10.0, "lifetime": 200, "bounces": 1}))
	p.pos_x = 900.0
	m.projectiles.append(p)
	var before := m.f2.health
	for k in 80: m.step()
	eq(p.bounce_count, 1, "one bounce")
	check(m.f2.health < before, "the returning ball hit P2")
	check(m.f2.vel_x < 0.0 or m.f2.pos_x < 700.0, "knocked away from the ball, toward P1")

func test_returning_ball_is_blocked_holding_toward_the_thrower() -> void:
	var m := _fight("ryokan", "ryokan", 300, 700)
	var p := ProjectileSim.spawn(m.f1, _ball({"speed": 10.0, "lifetime": 200, "bounces": 1}))
	p.pos_x = 900.0
	m.projectiles.append(p)
	for k in 150: m.step(null, I("left"))   # P2 faces left; holding left = toward P1 = away from the ball
	eq(m.f2.health, m.f2.max_health - 1, "blocked: only chip")

func test_back_shot_flies_behind_bounces_and_passes_the_thrower() -> void:
	var m := _fight("ryokan", "ryokan", 200, 700)
	var p := ProjectileSim.spawn(m.f1, _ball({"speed": 10.0, "lifetime": 200, "bounces": 1, "back": true}))
	check(p.vel_x < 0.0 and p.pos_x < m.f1.pos_x, "spawns behind, flying away from the opponent")
	m.projectiles.append(p)
	var before := m.f2.health
	for k in 120: m.step()
	eq(m.f1.health, m.f1.max_health, "the thrower is never hit by her own ball")
	check(m.f2.health < before, "the ball came back off the wall and hit P2")

func test_ball_without_bounces_leaves_the_screen() -> void:
	var m := _fight("ryokan", "ryokan", 300, 700)
	var p := ProjectileSim.spawn(m.f1, _ball({"speed": 10.0, "lifetime": 300}))
	p.pos_x = 900.0
	m.projectiles.append(p)
	for k in 60: m.step()
	eq(m.projectiles.size(), 0)
	eq(m.f2.health, m.f2.max_health)

func test_bouncing_ball_is_deterministic_under_rollback() -> void:
	var m := _fight("ryokan", "ryokan", 300, 700)
	var p := ProjectileSim.spawn(m.f1, _ball({"speed": 10.0, "lifetime": 200, "bounces": 2}))
	p.pos_x = 900.0
	m.projectiles.append(p)
	for k in 25: m.step()
	var snap := SimState.capture(m)
	for k in 40: m.step()
	var a := SimState.digest(m)
	SimState.restore(m, snap)
	for k in 40: m.step()
	eq(SimState.digest(m), a)

func test_walking_forward_never_blocks_melee_or_a_ball_from_the_front() -> void:
	var s := sim().step(null, null, 2)
	s.f1.start_attack(ch("ryokan").find_attack("ryokan_lp_high"))
	s.step(null, I("left"), 6)          # P2 faces left: left = forward
	check(s.f2.health < s.f2.max_health, "a jab hit the fighter walking forward")
	var m := _fight("ryokan", "ryokan", 300, 700)
	m.projectiles.append(ProjectileSim.spawn(m.f1, _ball({"speed": 10.0, "lifetime": 200})))
	for k in 60: m.step(null, I("left"))
	check(m.f2.health < m.f2.max_health - 1, "a ball from the front hit the fighter walking forward")
