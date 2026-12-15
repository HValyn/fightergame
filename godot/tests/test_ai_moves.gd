## The CPU uses each release fighter's specials (and super, once it has the meter) in real matches.
extends TestCase

func _moves_used(cid: String, opp: String, seeds: Array) -> Dictionary:
	var used := {}
	for sd: int in seeds:
		var m := MatchSim.new(ch(cid), ch(opp))
		m.ai1 = AIController.new(m.f1.character, "HARD", sd)
		m.ai2 = AIController.new(m.f2.character, "HARD", sd + 100)
		for i in 12000:
			m.step(null, null)
			if m.f1.current_attack and m.f1.state == FT.State.ATTACK_STARTUP:
				used[m.f1.current_attack.id] = true
			if m.phase == MatchSim.Phase.MATCH_OVER:
				break
	return used

func test_cpu_uses_specials_and_super() -> void:
	for cid: String in CharacterDB.selectable_ids():
		var c := ch(cid)
		var used := _moves_used(cid, "ryokan" if cid != "ryokan" else "titan", [1, 2, 3, 4])
		var specials_used := 0
		for sp in c.specials:
			if used.has(sp.attack.id):
				specials_used += 1
			elif sp.is_super:
				check(false, "%s never used the super %s" % [cid, sp.attack.id])
		check(specials_used >= mini(2, c.specials.size()), "%s used only %d specials: %s" % [cid, specials_used, str(used.keys())])

func test_cpu_counter_fighter_parries() -> void:
	var parries := 0
	var counters := 0
	# 8 matches: most parries are of Ryokan's fireballs (no counter); since the oar keeps him out, melee parries
	# (which start the counter) are rarer, about one in four matches
	for sd: int in range(1, 9):
		var m := MatchSim.new(ch("mahnaz"), ch("ryokan"))
		m.ai1 = AIController.new(m.f1.character, "HARD", sd)
		m.ai2 = AIController.new(m.f2.character, "HARD", sd + 100)
		for i in 12000:
			m.step(null, null)
			for e in m.f1.events:
				if e["type"] == "parry": parries += 1
			if m.f1.current_attack and m.f1.current_attack.id == "mahnaz_tide_strike" and m.f1.attack_frame == 1:
				counters += 1
			if m.phase == MatchSim.Phase.MATCH_OVER:
				break
	check(parries >= 2, "CPU Mahnaz parried only %d times in 8 matches" % parries)
	check(counters >= 1, "CPU Mahnaz never countered")
