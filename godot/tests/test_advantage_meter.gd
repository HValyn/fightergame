## The F1 overlay's frame advantage (AdvantageMeter) must equal what FrameLab measures (known issue 2 in docs/TESTING.md).
extends TestCase

func _overlay_adv(lab: FrameLab, mv: Dictionary, block: bool) -> Variant:
	var m := lab.new_match(block)
	var meter := AdvantageMeter.new()
	var a: AttackData = mv["attack"]
	var ins: Array[InputFrame] = mv["inputs"]
	for t in FrameLab.LIMIT:
		var i1: InputFrame = ins[t] if t < ins.size() else InputFrame.new()
		var i2: InputFrame = FrameLab.guard(m.f2, a) if block else InputFrame.new()
		m.step(i1, i2)
		meter.observe(m)
		if not meter.shown[0].is_empty():
			return meter.shown[0]["adv"]
	return null

func test_overlay_matches_frame_lab() -> void:
	var checked := 0
	for cid: String in CharacterDB.ids():
		var lab := FrameLab.new(ch(cid))
		for mv: Dictionary in lab.moves:
			if (mv["attack"] as AttackData).is_throw() or (mv["attack"] as AttackData).is_projectile():
				continue
			for block: bool in [false, true]:
				var r := lab.measure(mv, block)
				if r["result"] != ("block" if block else "hit") or int(r["att_free"]) < 0 or int(r["def_free"]) < 0:
					continue
				eq(_overlay_adv(lab, mv, block), r["adv"], "%s %s %s" % [cid, mv["id"], "block" if block else "hit"])
				checked += 1
	check(checked >= 20, "compared %d cases" % checked)
