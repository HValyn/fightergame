## The fight's HUD, drawn over the world in the 1200x700 design space (not zoomed): health and super bars,
## names, round pips, timer, combo counter, the round calls, hype words and the KO flash.
class_name FightHud
extends Node2D

var view: FightView
var show_fps := false
var fps_text := ""


func _text(s: String, pos: Vector2, size: int, color := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT,
		width := -1.0, outline := 0, kind := "ui") -> void:
	UiKit.text(self, s, pos, size, color, align, width, outline, UiKit.font(kind))


func _draw() -> void:
	var sim := view.sim
	if sim == null:
		return
	if view.flash > 0.0:
		draw_rect(Rect2(-view.position, get_viewport_rect().size), Color(1, 1, 1, view.flash))
	_draw_bars(sim)
	_draw_round_calls(sim)
	if view.tutorial:
		_draw_tutorial(view.tutorial, sim)
	view.hype.draw(self, UiKit.font("ui"), view.position, view.world.transform)
	if not view.touch.visible and view.running:
		_text("Arrows move  ·  A attack (hold it)  S special (+ direction)  D super  ·  Esc pause  F1 hitboxes",
			Vector2(0, FT.SCREEN_H - 12), 14, Color(1, 1, 1, 0.45), HORIZONTAL_ALIGNMENT_CENTER)
	if show_fps and fps_text != "":
		_text(fps_text, Vector2(8, FT.SCREEN_H - 8), 14, Color(1, 1, 0.6), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 3)


func _bar(rect: Rect2, frac: float, color: Color, from_right: bool) -> void:
	draw_rect(rect.grow(2), Color(0, 0, 0, 0.7))
	draw_rect(rect, Color("#3a1010"))
	var w := rect.size.x * clampf(frac, 0, 1)
	var x := rect.position.x + (rect.size.x - w if from_right else 0.0)
	draw_rect(Rect2(x, rect.position.y, w, rect.size.y), color)


func _draw_bars(sim: MatchSim) -> void:
	# a soft dark band so the HUD reads on bright painted stages (wider than the design for wide phones)
	var band := PackedVector2Array([Vector2(-400, -50), Vector2(FT.SCREEN_W + 400, -50),
		Vector2(FT.SCREEN_W + 400, 125), Vector2(-400, 125)])
	var dark := Color(0, 0, 0, 0.55)
	draw_polygon(band, PackedColorArray([dark, dark, Color(0, 0, 0, 0), Color(0, 0, 0, 0)]))
	var bar_w := 440.0
	for side: int in [0, 1]:
		var f: FighterSim = sim.f1 if side == 0 else sim.f2
		var x := 30.0 if side == 0 else FT.SCREEN_W - 30.0 - bar_w
		var frac := f.health / float(f.max_health)
		var col := Color("#3ddc84") if frac > 0.5 else (Color("#ffc23d") if frac > 0.25 else Color("#ff4d4d"))
		_bar(Rect2(x, 30, bar_w, 24), frac, col, side == 1)
		_bar(Rect2(x + (0.0 if side == 0 else bar_w - 300), 62, 300, 9), f.super_meter / float(FT.MAX_SUPER_METER),
			f.character.color("accent", Color.CYAN), side == 1)
		var align := HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		_text(f.character.display_name.to_upper(), Vector2(x, 24), 18, Color.WHITE, align, bar_w, 4)
		# round pips
		var score := sim.p1_score if side == 0 else sim.p2_score
		for i in FT.ROUNDS_TO_WIN:
			var px := x + bar_w - 20 - i * 22 if side == 0 else x + 20 + i * 22
			draw_circle(Vector2(px, 85), 7, UiKit.GOLD if i < score else Color(1, 1, 1, 0.2))
		if f.combo_count >= 2:
			var cx := 40.0 if side == 0 else FT.SCREEN_W - 240.0
			_text("%d HITS" % f.combo_count, Vector2(cx, 200), 40, UiKit.GOLD, align, 200, 6, "display")
			_text("%d DMG" % f.combo_damage, Vector2(cx, 230), 20, Color.WHITE, align, 200, 4)
	# timer
	draw_rect(Rect2(565, 22, 70, 48), Color(0, 0, 0, 0.6))
	if sim.training:                      # practice and the tutorial: no clock
		_text("--", Vector2(0, 62), 38, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1, 0, "display")
		_text("PRACTICE" if view.tutorial == null else "TUTORIAL", Vector2(0, 92), 14, UiKit.GOLD,
			HORIZONTAL_ALIGNMENT_CENTER, -1, 3)
		return
	_text(str(sim.time_left()), Vector2(0, 62), 38, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1, 0, "display")
	_text("ROUND %d" % sim.current_round, Vector2(0, 92), 14, UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER, -1, 3)


func _draw_round_calls(sim: MatchSim) -> void:
	match sim.phase:
		MatchSim.Phase.INTRO:
			var t := sim.phase_timer
			var msg := "ROUND %d" % sim.current_round if t > 20 else "FIGHT!"
			_text(msg, Vector2(0, 330), 80, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1, 12, "display")
		MatchSim.Phase.OUTRO:
			var msg := "K.O." if sim.round_end_reason == "ko" else ("DRAW" if sim.round_winner == 0 else "TIME")
			_text(msg, Vector2(0, 330), 104, Color("#ff4d4d"), HORIZONTAL_ALIGNMENT_CENTER, -1, 14, "display")
			if sim.phase_timer < 80 and sim.round_winner > 0:
				var wf := sim.f1 if sim.round_winner == 1 else sim.f2
				_text("%s WINS THE ROUND" % wf.character.display_name.to_upper(), Vector2(0, 390), 28,
					Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1, 6)


## The tutorial banner under the bars: step dots, the instruction and a hint; "NICE!" between steps.
func _draw_tutorial(tut: Tutorial, sim: MatchSim) -> void:
	if sim.phase != MatchSim.Phase.FIGHT:
		return
	var panel := Rect2(250, 146, 700, 92)          # below the touch pause button
	draw_rect(panel, Color(0.05, 0.03, 0.08, 0.78))
	draw_rect(panel, Color(UiKit.GOLD, 0.6), false, 2.0)
	var n := Tutorial.Step.DONE
	for i in n:
		var c := Vector2(600 - (n - 1) * 11 + i * 22, panel.position.y + 14)
		var done := i < tut.step
		draw_circle(c, 6.0, UiKit.GOLD if done else (Color.WHITE if i == tut.step else Color(1, 1, 1, 0.25)))
	if tut.nice > 0:
		var pop := 1.0 + 0.25 * maxf(0.0, (tut.nice - Tutorial.NICE_FRAMES + 8) / 8.0)
		_text("NICE!" if tut.step != Tutorial.Step.DONE else "YOU'RE READY!", Vector2(0, panel.position.y + 68),
			int(44 * pop), UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER, -1, 8, "display")
		return
	var lines := tut.prompt(sim)
	_text(lines[0], Vector2(0, panel.position.y + 52), 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1, 5, "display")
	_text(lines[1], Vector2(0, panel.position.y + 80), 17, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, -1, 3)
