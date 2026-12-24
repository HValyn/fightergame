## The adrenaline layer (view): words load, every release fighter has taunts, the right popups appear.
extends TestCase

func _fight(c1 := "hamza", c2 := "ali") -> MatchSim:
	var m := MatchSim.new(ch(c1), ch(c2))
	m.f1.reset(500.0); m.f2.reset(570.0)
	m.phase = MatchSim.Phase.FIGHT
	m.step(); m.step()
	return m

func _kinds(h: Hype, kind: String) -> Array:
	return h.popups.filter(func(p: Dictionary) -> bool: return p["kind"] == kind)

func test_every_roster_fighter_has_taunts() -> void:
	var h := Hype.new()
	for id: String in CharacterDB.selectable_ids(false):
		check(h.taunts.has(id), "%s has no taunts in data/hype.json" % id)
		for kind: String in ["intro", "win"]:
			check(h.line(id, kind) != "", "%s: no %s line" % [id, kind])

func test_words_have_text_and_meaning() -> void:
	var h := Hype.new()
	for key: String in ["combo_3", "combo_4", "combo_5", "combo_6", "first_hit", "super_hit", "perfect", "close_call", "match_ko"]:
		var w: Dictionary = h.praise.get(key, {})
		check(str(w.get("text", "")) != "", "%s has no text" % key)
		check(str(w.get("means", "")) != "", "%s has no English meaning for reviewers" % key)

func test_round_intro_makes_two_bubbles() -> void:
	var h := Hype.new()
	var m := MatchSim.new(ch("hamza"), ch("ali"))
	h.observe(m)
	eq(_kinds(h, "bubble").size(), 2)

func test_super_start_announced_once() -> void:
	var h := Hype.new()
	var m := _fight()
	h.observe(m)
	m.f1.super_meter = 100
	m.f1.simple_controls = true
	m.step(I("super_btn"))
	check(h.observe(m), "super start not reported")
	eq(_kinds(h, "banner").size(), 1)
	m.step()
	check(not h.observe(m), "super reported twice")
	eq(_kinds(h, "banner").size(), 1)

func test_combo_praise_at_three_hits() -> void:
	var h := Hype.new()
	var m := _fight("ali", "ryokan")
	m.f1.simple_controls = true
	h.observe(m)
	var words: Array[String] = []
	for k in 120:
		m.step(I("punch"))
		h.observe(m)
		for p in _kinds(h, "word"):
			if not words.has(p["text"]):
				words.append(p["text"])
	check(range(3, 7).any(func(n: int) -> bool: return words.has(h.word("combo_%d" % n))), "no praise for a 3-hit combo: %s" % [words])
	check(words.has(h.word("first_hit")), "no first-hit word")
