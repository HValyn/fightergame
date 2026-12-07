## SoundDirector picks the right sounds from a real match (view only; no audio device needed).
extends TestCase


func test_round_flow_sounds() -> void:
	var m := MatchSim.new(ch("ryokan"), ch("shadow"))
	var d := SoundDirector.new()
	d.record = true
	while m.phase != MatchSim.Phase.FIGHT:
		m.step(null, null); d.observe(m)
	eq(d.played.count("round"), 1, "one round call per intro")
	eq(d.played.count("fight"), 1)
	m.f2.health = 0
	m.step(null, null); d.observe(m)
	eq(d.played.back(), "ko")
	d.free()

func test_cpu_match_makes_combat_sounds() -> void:
	var d := SoundDirector.new()
	d.record = true
	var m := MatchSim.new(ch("ryokan"), ch("shadow"))
	m.ai1 = AIController.new(m.f1.character, "hard", 11)
	m.ai2 = AIController.new(m.f2.character, "hard", 12)
	for i in 6000:
		m.step(null, null)
		d.observe(m)
	var hits := d.played.count("hit_light") + d.played.count("hit_medium") + d.played.count("hit_heavy")
	check(hits > 0, "hits heard: %s" % str(d.played.slice(0, 40)))
	check(d.played.count("whoosh_light") + d.played.count("whoosh_heavy") > 0, "attacks whoosh")
	check(d.played.has("jump") or d.played.has("dash"), "movement sounds")
	check(d.played.has("ko") or d.played.has("time_up"), "a round ended")
	d.free()

func test_frozen_sim_makes_no_new_sounds() -> void:
	# observing the same state twice (pause, KO slow motion holds) must not repeat sounds
	var m := MatchSim.new(ch("ryokan"), ch("shadow"))
	var d := SoundDirector.new()
	d.record = true
	for i in 200:
		m.step(null, null)
	d.observe(m)
	var n := d.played.size()
	m.f1.events.clear(); m.f2.events.clear()
	d.observe(m)
	eq(d.played.size(), n)
	d.free()
