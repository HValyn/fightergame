## Arcade ladder between fights: the five opponents as a row of portraits, the beaten ones crossed out, the next
## one raised and lit. Moves on by itself after a moment; accept or a tap skips.
class_name LadderScreen
extends UiScreen

signal finished

const LENGTH := 2.6
const SKIPPABLE_AFTER := 0.4

var run: ArcadeRun
var _tex: Array[Texture2D] = []      # loaded up front (a texture first loaded in _draw() draws white)
var _done := false
var _canvas: Control


func _init(sound_director: SoundDirector, arcade: ArcadeRun) -> void:
	super(sound_director)
	run = arcade
	for id in run.opponents:
		_tex.append(UiKit.portrait(id))


func _ready() -> void:
	UiKit.backdrop(self, 0.72)
	# children draw over their parent's _draw(), so the ladder goes on a canvas above the backdrop
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_ladder)
	add_child(_canvas)


func _process(delta: float) -> void:
	super(delta)
	if _canvas:
		_canvas.queue_redraw()
	if t >= LENGTH:
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") and t > SKIPPABLE_AFTER:
		get_viewport().set_input_as_handled()
		_finish()
		return
	super(event)


func _gui_input(event: InputEvent) -> void:
	if ((event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed)) \
			and t > SKIPPABLE_AFTER:
		accept_event()
		_finish()


func _draw_ladder() -> void:
	var ci := _canvas
	ci.draw_set_transform(design_origin)
	var head := "FINAL FIGHT" if run.is_last() else "FIGHT %d OF %d" % [run.fight + 1, run.fights()]
	if run.story and run.fight == run.fights() - 2:
		head = "THE CHAMPION"
	UiKit.text(ci, head, Vector2(0, 92), 64, UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER, -1, 12, UiKit.font("display"))
	if run.continues > 0:
		UiKit.text(ci, "TRY AGAIN!  The CPU goes a little easier.", Vector2(0, 132), 22, Color.WHITE,
			HORIZONTAL_ALIGNMENT_CENTER, -1, 5)
	var n := run.fights()
	var gap := 22.0
	var card := minf(170.0, (FT.SCREEN_W - 80.0 - gap * (n - 1)) / n)
	var x0 := (FT.SCREEN_W - (n * card + (n - 1) * gap)) / 2.0
	for i in n:
		var r := Rect2(x0 + i * (card + gap), 250, card, card)
		var current := i == run.fight
		if current:
			var lift := 24.0 * minf(1.0, t / 0.3)
			r = r.grow(14)
			r.position.y -= lift
		var c := CharacterDB.get_character(run.opponents[i])
		ci.draw_rect(Rect2(r.position + Vector2(6, 8), r.size), Color(0, 0, 0, 0.45))
		if _tex[i]:
			ci.draw_texture_rect(_tex[i], r, false, Color.WHITE if i >= run.fight else Color(0.45, 0.45, 0.45))
		else:
			ci.draw_rect(r, c.color("accent", UiKit.GOLD).darkened(0.4))
		var pulse := 0.6 + 0.4 * absf(sin(t * 4.0))
		ci.draw_rect(r, Color(UiKit.GOLD, pulse) if current else Color(1, 1, 1, 0.5), false, 6.0 if current else 2.0)
		if i < run.fight and run.story:         # story: the heroes are friends, so a gold tick
			ci.draw_polyline(PackedVector2Array([r.position + Vector2(r.size.x * 0.22, r.size.y * 0.55),
				r.position + Vector2(r.size.x * 0.42, r.size.y * 0.75), r.position + Vector2(r.size.x * 0.8, r.size.y * 0.25)]),
				UiKit.GOLD, 12.0)
		elif i < run.fight:                     # beaten: a red cross
			ci.draw_line(r.position + Vector2(20, 20), r.end - Vector2(20, 20), Color("#ff4d4d"), 10.0)
			ci.draw_line(Vector2(r.end.x - 20, r.position.y + 20), Vector2(r.position.x + 20, r.end.y - 20),
				Color("#ff4d4d"), 10.0)
		UiKit.text(ci, c.display_name.to_upper(), Vector2(r.position.x - 20, r.end.y + 34), 22 if current else 18,
			Color.WHITE if i >= run.fight else UiKit.DIM, HORIZONTAL_ALIGNMENT_CENTER, r.size.x + 40, 5)
	var you := CharacterDB.get_character(run.fighter)
	UiKit.text(ci, "%s  vs  %s" % [you.display_name.to_upper(), CharacterDB.get_character(run.opponent()).display_name.to_upper()],
		Vector2(0, 560), 30, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1, 6, UiKit.font("display"))
	ci.draw_set_transform(Vector2.ZERO)
