## The adrenaline layer: Roman-Urdu praise for combos, taunt bubbles at round start and on a win, the super
## banner, PERFECT / close-call / match-KO words. Words live in data/hype.json (with English meanings for review).
## View only: it reads sim state after each step and never touches the sim. Random line choice uses its own RNG
## (cosmetic; replays may pick different taunts, which is fine).
class_name Hype
extends RefCounted

const PATH := "res://data/hype.json"
const BUBBLE_LIFE := 120
const WORD_LIFE := 55
const BANNER_LIFE := 60

var praise: Dictionary = {}
var taunts: Dictionary = {}
var popups: Array[Dictionary] = []     # {kind: word|bubble|banner, text, sub, t, life, color, size, side, fighter, delay}
var rng := RandomNumberGenerator.new()
var right_room := 8.0                  # px kept free of bubbles at the right edge (the SKIP button)
var _peak: Array[int] = [0, 0]
var _first_hit := false
var _phase := -1
var _round := 0
var _super_announced: Array[String] = ["", ""]   # "<round>:<frame>" of the super start last announced, per side
var _super_landed: Array[bool] = [false, false]


func _init() -> void:
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f:
		var d: Variant = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			praise = d.get("praise", {})
			taunts = d.get("taunts", {})
	rng.randomize()


func reset() -> void:
	popups.clear()
	_peak = [0, 0]
	_first_hit = false
	_phase = -1
	_round = 0
	_super_announced = ["", ""]
	_super_landed = [false, false]


func word(key: String) -> String:
	var w: Dictionary = praise.get(key, {})
	return str(w.get("text", key.to_upper()))


func line(char_id: String, kind: String) -> String:
	var t: Dictionary = taunts.get(char_id, taunts.get("_default", {}))
	var lines: Array = t.get(kind, [])
	if lines.is_empty():
		return ""
	var l: Dictionary = lines[rng.randi_range(0, lines.size() - 1)]
	return str(l.get("text", ""))


## Call after every sim step. Returns true on the frame a super starts (FightView slows the action down).
func observe(sim: MatchSim) -> bool:
	var super_started := false
	var fs: Array[FighterSim] = [sim.f1, sim.f2]
	# round start: both fighters taunt (P2 a moment later so the bubbles don't land together)
	if sim.phase == MatchSim.Phase.INTRO and (_phase != MatchSim.Phase.INTRO or _round != sim.current_round):
		_round = sim.current_round
		_peak = [0, 0]
		_super_landed = [false, false]
		for i in 2:
			var l := line(fs[i].character.id, "intro")
			if l != "":
				popups.append({"kind": "bubble", "text": l, "t": 0, "life": BUBBLE_LIFE, "fighter": fs[i],
					"delay": 0 if i == 0 else 35, "color": fs[i].character.color("accent", Color.WHITE)})
	# round end
	if sim.phase == MatchSim.Phase.OUTRO and _phase == MatchSim.Phase.FIGHT and sim.round_winner > 0:
		var w := fs[sim.round_winner - 1]
		var match_point := sim.p1_score >= FT.ROUNDS_TO_WIN or sim.p2_score >= FT.ROUNDS_TO_WIN
		if w.health >= w.max_health:
			_word(word("perfect"), Color("#ffd23f"), 84, 0, 40, word("perfect_sub"))
		elif w.health <= w.max_health * 0.12:
			_word(word("close_call"), Color("#ff9f43"), 60, 0, 40)
		elif match_point and sim.round_end_reason == "ko":
			_word(word("match_ko"), Color("#ff4d4d"), 60, 0, 45)
		var l := line(w.character.id, "win")
		if l != "":
			popups.append({"kind": "bubble", "text": l, "t": 0, "life": BUBBLE_LIFE, "fighter": w, "delay": 50,
				"color": w.character.color("accent", Color.WHITE)})
	_phase = sim.phase

	for i in 2:
		var f := fs[i]
		var other := fs[1 - i]
		# combo praise as the hit count climbs
		if f.combo_count == 0:
			_peak[i] = 0
		elif f.combo_count > _peak[i]:
			_peak[i] = f.combo_count
			if f.combo_count >= 3:
				# most combos end on the third hit (FighterSim.APART_HITS), so that one has the most words
				var key := "combo_%d" % (mini(f.combo_count, 6) if f.combo_count > 3 else rng.randi_range(3, 6))
				_word(word(key), Color("#ffd23f").lerp(Color("#ff4d4d"),
					clampf((f.combo_count - 3) / 3.0, 0.0, 1.0)), 44 + mini(f.combo_count, 6) * 4, i + 1)
		for e in f.events:
			if e["type"] == "parry":
				_word(word("parry"), f.character.color("accent", Color("#22d3c5")).lightened(0.3), 52, i + 1)
			elif e["type"] == "jawab":
				_word(word("jawab"), f.character.color("accent", Color("#ffd23f")).lightened(0.3), 76, i + 1)
		# hits this frame land on the defender's events
		for e in other.events:
			if e["type"] != "hit":
				continue
			if not _first_hit and sim.current_round == 1:
				_first_hit = true
				_word(word("first_hit"), Color.WHITE, 34, i + 1)
			if f.current_attack and f.current_attack.move_type == FT.MoveType.SUPER and not _super_landed[i]:
				_super_landed[i] = true
				_word(word("super_hit"), f.character.color("accent", Color("#ffd23f")), 72, 0)
		# super start: the banner
		if f.current_attack and f.current_attack.move_type == FT.MoveType.SUPER and f.state == FT.State.ATTACK_STARTUP:
			var key := "%d:%d" % [sim.current_round, sim.frame - f.attack_frame]
			if _super_announced[i] != key:
				_super_announced[i] = key
				_super_landed[i] = false
				super_started = true
				popups.append({"kind": "banner", "text": f.current_attack.name.to_upper(), "t": 0, "life": BANNER_LIFE,
					"side": i + 1, "color": f.character.color("accent", Color("#ffd23f")), "delay": 0})
	return super_started


## side: 0 = centre, 1 / 2 = the player's half of the screen.
func _word(text: String, color: Color, size: int, side: int, delay := 0, sub := "") -> void:
	# a newer word on the same side replaces the old one (combo words climb, they don't stack)
	popups = popups.filter(func(p: Dictionary) -> bool: return not (p["kind"] == "word" and p["side"] == side))
	popups.append({"kind": "word", "text": text, "sub": sub, "t": 0, "life": WORD_LIFE + (30 if sub != "" else 0),
		"color": color, "size": size, "side": side, "delay": delay})


## Once per drawn frame step (60 Hz, not per sim step: words keep moving during KO slow motion).
func tick() -> void:
	for p in popups:
		if p["delay"] > 0:
			p["delay"] -= 1
		else:
			p["t"] += 1
	popups = popups.filter(func(p: Dictionary) -> bool: return p["t"] < p["life"])


## Draws on `ci` in HUD space. `origin` is where the design's top-left sits on the screen (it is centred on
## wider screens); `world_xf` maps world coordinates to HUD coordinates (the camera).
func draw(ci: CanvasItem, font: Font, origin: Vector2, world_xf: Transform2D) -> void:
	for p in popups:
		if p["delay"] > 0:
			continue
		var t: int = p["t"]
		var life: int = p["life"]
		var k := t / float(life)
		var fade := clampf((life - t) / 12.0, 0.0, 1.0)
		match p["kind"]:
			"word":
				var pop := 1.0 + 0.6 * maxf(0.0, 1.0 - t / 6.0)          # slams in big, settles
				var size := int(p["size"] * pop)
				var x := 0.0
				var w := float(FT.SCREEN_W)
				if p["side"] == 1:
					x = 20.0; w = 520.0
				elif p["side"] == 2:
					x = FT.SCREEN_W - 540.0; w = 520.0
				var y := 300.0 if p["side"] == 0 else 290.0 - k * 20.0
				var col: Color = p["color"]
				ci.draw_string_outline(font, Vector2(x, y), p["text"], HORIZONTAL_ALIGNMENT_CENTER, w, size, 10,
					Color(0, 0, 0, 0.85 * fade))
				ci.draw_string(font, Vector2(x, y), p["text"], HORIZONTAL_ALIGNMENT_CENTER, w, size, Color(col, fade))
				if p["sub"] != "":
					ci.draw_string_outline(font, Vector2(x, y + 44), p["sub"], HORIZONTAL_ALIGNMENT_CENTER, w, 28, 6,
						Color(0, 0, 0, 0.85 * fade))
					ci.draw_string(font, Vector2(x, y + 44), p["sub"], HORIZONTAL_ALIGNMENT_CENTER, w, 28,
						Color(1, 1, 1, fade))
			"banner":
				# a slanted band that sweeps in from the attacker's side, the super's name on it
				var dir := -1.0 if p["side"] == 1 else 1.0
				var slide := (1.0 - minf(1.0, t / 8.0)) * 900.0 * dir
				var y0 := 370.0
				var col: Color = p["color"]
				var band := PackedVector2Array([Vector2(-400 + slide, y0 + 30), Vector2(1600 + slide, y0 - 30),
					Vector2(1600 + slide, y0 + 60), Vector2(-400 + slide, y0 + 120)])
				ci.draw_colored_polygon(band, Color(0, 0, 0, 0.7 * fade))
				ci.draw_polyline(PackedVector2Array([band[0], band[1]]), Color(col, fade), 4.0)
				ci.draw_polyline(PackedVector2Array([band[3], band[2]]), Color(col, fade), 4.0)
				ci.draw_string_outline(font, Vector2(slide, y0 + 62), p["text"], HORIZONTAL_ALIGNMENT_CENTER,
					FT.SCREEN_W, 54, 10, Color(0, 0, 0, fade))
				ci.draw_string(font, Vector2(slide, y0 + 62), p["text"], HORIZONTAL_ALIGNMENT_CENTER, FT.SCREEN_W, 54,
					Color(col.lightened(0.35), fade))
			"bubble":
				var f: FighterSim = p["fighter"]
				var low := 52.0 if f.player_id == 2 else 0.0       # the two never cover each other
				var hair: float = (world_xf * Vector2(f.pos_x, f.pos_y - 130.0)).y
				if 150.0 + low + 54.0 > hair:
					low = 0.0                                      # ... nor anybody's face (on a shared phone)
				var head := world_xf * Vector2(f.pos_x, f.pos_y - 250.0)
				var size := 20
				var tw := font.get_string_size(p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
				var bw := tw + 28.0
				var rect := Rect2(head.x - bw / 2.0, head.y - 54.0 - k * 6.0, bw, 40.0)
				rect.position.x = clampf(rect.position.x, -origin.x + 8.0,
					ci.get_viewport_rect().size.x - origin.x - bw - right_room)
				rect.position.y = maxf(rect.position.y, clampf(hair - 58.0, 84.0, 150.0)) + low
				var a := minf(1.0, t / 5.0) * fade
				var tip := Vector2(clampf(head.x, rect.position.x + 16.0, rect.end.x - 16.0), rect.end.y)
				ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(-10, 0), tip + Vector2(10, 0),
					tip + Vector2(0, 14)]), Color(1, 1, 1, 0.92 * a))
				ci.draw_rect(rect, Color(1, 1, 1, 0.92 * a))
				ci.draw_rect(rect, Color(p["color"], a), false, 3.0)
				ci.draw_string(font, rect.position + Vector2(14, 27), p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size,
					Color(0.08, 0.08, 0.1, a))
