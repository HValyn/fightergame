## SoundDirector picks the right sounds from a real match (view only; no audio device needed).
extends TestCase


func test_round_flow_sounds() -> void:
	var m := MatchSim.new(ch("ryokan"), ch("shadow"))
	var d := SoundDirector.new()
	d.record = true
	while m.phase != MatchSim.Phase.FIGHT:
		m.step(null, null); d.observe(m)
	eq(d.played.count("round_1"), 1, "one round call per intro")
	eq(d.played.count("fight"), 1)
	m.f2.health = 0
	m.step(null, null); d.observe(m)
	eq(d.played.back(), "bo_kata", "KO shout in round 1")
	check(d.played.has("ko"), "KO sound effect")
	d.free()


func test_announcer_lines() -> void:
	var m := MatchSim.new(ch("ryokan"), ch("shadow"))
	eq(SoundDirector.round_line(m), "round_1")
	m.current_round = 3
	eq(SoundDirector.round_line(m), "final_round")
	m.round_winner = 1
	check(SoundDirector.is_perfect(m), "untouched winner = perfect")
	m.f1.health -= 1
	check(not SoundDirector.is_perfect(m), "a scratch spoils it")
	# two humans: the winner's name; one human vs CPU: "you_win" only when the human wins
	m.match_winner = 2
	eq(SoundDirector.winner_line(m), "shadow")
	m.ai1 = AIController.new(m.f1.character, "MEDIUM", 7)
	eq(SoundDirector.winner_line(m), "you_win")
	m.match_winner = 1
	eq(SoundDirector.winner_line(m), "", "no gloating when the CPU wins")
	m.match_winner = 0
	eq(SoundDirector.winner_line(m), "", "drawn match")
	# KO shout: the long take when the KO wins the match
	m.p1_score = 1
	eq(SoundDirector.ko_line(m), "bo_kata")
	m.p1_score = FT.ROUNDS_TO_WIN
	eq(SoundDirector.ko_line(m), "bo_kata_long")

func test_cpu_match_makes_combat_sounds() -> void:
	var d := SoundDirector.new()
	d.record = true
	for s: int in [11, 21, 31]:     # a few matches: one pair of CPUs may not jump or dash before the match ends
		var m := MatchSim.new(ch("ryokan"), ch("shadow"))
		m.ai1 = AIController.new(m.f1.character, "hard", s)
		m.ai2 = AIController.new(m.f2.character, "hard", s + 1)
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
