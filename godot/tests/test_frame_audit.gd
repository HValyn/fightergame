## Frame-data audit hard checks (the full report with combos is tools/frame_audit.gd, run by CI).
## Moves are measured in the real simulation by tools/frame_lab.gd.
extends TestCase

func test_every_move_is_reachable_by_some_input() -> void:
	for id: String in CharacterDB.ids():
		var lab := FrameLab.new(ch(id))
		for u in lab.unreachable:
			check(false, "%s: %s" % [id, u])

func test_measured_startup_matches_json() -> void:
	for id: String in CharacterDB.ids():
		var lab := FrameLab.new(ch(id))
		for mv in lab.moves:
			var a: AttackData = mv["attack"]
			var r := lab.measure(mv, false)
			eq(int(r["startup"]), a.startup, "%s %s" % [id, a.id])

func test_lab_measures_a_known_move() -> void:
	# Ryokan's jab: hits, and recovers before the dummy on hit (as measured on 2026-11-30).
	var lab := FrameLab.new(ch("ryokan"))
	var jab: Dictionary = lab.moves.filter(func(m: Dictionary) -> bool: return m["id"] == "ryokan_lp_high")[0]
	var r := lab.measure(jab, false)
	eq(r["result"], "hit")
	check(int(r["adv"]) > 0, "jab should be plus on hit, got %d" % int(r["adv"]))
	var b := lab.measure(jab, true)
	eq(b["result"], "block")

func test_combo_search_finds_a_known_combo() -> void:
	var res := FrameLab.new(ch("ryokan")).combos(false)
	var found := false
	for cb: Dictionary in res["combos"]:
		if cb["moves"] == ["ryokan_hp_straight", "ryokan_uppercut"]: found = true
	check(found, "Strong Straight > Rising Uppercut (special cancel) should combo")
