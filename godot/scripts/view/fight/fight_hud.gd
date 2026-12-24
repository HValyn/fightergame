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
	view.hype.right_room = 176.0 if view.tutorial else 8.0
	view.hype.draw(self, UiKit.font("ui"), view.position, view.world.transform)
	if not view.touch.visible and view.running and view.tutorial == null:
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
		_jawab_badge(f, Vector2(x + 318.0 if side == 0 else x + bar_w - 318.0, 80.0))
		# round pips
		var score := sim.p1_score if side == 0 else sim.p2_score
		for i in FT.ROUNDS_TO_WIN if view.tutorial == null else 0:
			var px := x + bar_w - 20 - i * 22 if side == 0 else x + 20 + i * 22
			draw_circle(Vector2(px, 85), 7, UiKit.GOLD if i < score else Color(1, 1, 1, 0.2))
		if f.combo_count >= 2:
			var cx := 40.0 if side == 0 else FT.SCREEN_W - 240.0
			_text("%d HITS" % f.combo_count, Vector2(cx, 200), 40, UiKit.GOLD, align, 200, 6, "display")
			_text("%d DMG" % f.combo_damage, Vector2(cx, 230), 20, Color.WHITE, align, 200, 4)
	if view.tutorial:                     # the first fight: one round, no clock
		return
	# timer
	draw_rect(Rect2(565, 22, 70, 48), Color(0, 0, 0, 0.6))
	if sim.training:                      # practice: no clock
		_text("--", Vector2(0, 62), 38, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1, 0, "display")
		_text("PRACTICE", Vector2(0, 92), 14, UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER, -1, 3)
		return
	_text(str(sim.time_left()), Vector2(0, 62), 38, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1, 0, "display")
	_text("ROUND %d" % sim.current_round, Vector2(0, 92), 14, UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER, -1, 3)


## JAWAB (FighterSim): the badge fills with the health lost and shines when a beating can be answered.
func _jawab_badge(f: FighterSim, c: Vector2) -> void:
	if f.jawab <= 0.0:
		return
	var col := f.character.color("accent", Color.CYAN).lightened(0.2)
	var ready := f.jawab_ready()
	var pulse := 0.5 + 0.5 * sin(view.tick * 0.25)
	if ready:
		draw_circle(c, 17.0 + 5.0 * pulse, Color(col, 0.35))
	draw_circle(c, 13.0, Color(0, 0, 0, 0.7))
	draw_arc(c, 10.0, -PI / 2.0, -PI / 2.0 + TAU * f.jawab, 28, col if not ready else Color.WHITE, 5.0)
	if ready:
		draw_colored_polygon(PackedVector2Array([c + Vector2(2, -9), c + Vector2(-5, 1), c + Vector2(-1, 1),
			c + Vector2(-2, 9), c + Vector2(5, -1), c + Vector2(1, -1)]), UiKit.GOLD)      # a lightning bolt


func _draw_round_calls(sim: MatchSim) -> void:
	match sim.phase:
		MatchSim.Phase.INTRO:
			var t := sim.phase_timer
			var msg := "ROUND %d" % sim.current_round if view.tutorial == null else "READY?"
			if t <= 20:
				msg = "FIGHT!"
			_text(msg, Vector2(0, 330), 80, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1, 12, "display")
		MatchSim.Phase.OUTRO:
			var msg := "K.O." if sim.round_end_reason == "ko" else ("DRAW" if sim.round_winner == 0 else "TIME")
			_text(msg, Vector2(0, 330), 104, Color("#ff4d4d"), HORIZONTAL_ALIGNMENT_CENTER, -1, 14, "display")
			if sim.phase_timer < 80 and sim.round_winner > 0:
				var wf := sim.f1 if sim.round_winner == 1 else sim.f2
				_text("%s WINS THE ROUND" % wf.character.display_name.to_upper(), Vector2(0, 390), 28,
					Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1, 6)
