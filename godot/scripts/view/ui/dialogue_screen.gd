## Story dialogue (Story, data/story/story.json): one line at a time in a text box, the hero's portrait on the
## left, whoever else speaks on the right; the speaker is lit, the other dimmed. Scene lines (stage directions) are
## shown in italics with no speaker. Accept or a tap shows the whole line, then the next; SKIP or back
## skips the rest.
class_name DialogueScreen
extends UiScreen

signal finished

const CHARS_PER_SEC := 55.0          # the typewriter
const SKIPPABLE_AFTER := 0.25

var lines: Array = []                # [{"who", "text"}]
var hero := ""                       # left side
var stage_tex: Texture2D = null      # backdrop (the next fight's stage), optional
var index := 0
var _line_t := 0.0                   # seconds since this line appeared
var _right := ""                     # who stands on the right (the last non-hero speaker)
var _tex: Dictionary = {}            # id -> portrait, loaded up front (a texture first loaded in _draw() draws white)
var _done := false


func _init(sound_director: SoundDirector, hero_id: String, dialogue: Array, backdrop: Texture2D = null) -> void:
	super(sound_director)
	hero = hero_id
	lines = dialogue
	stage_tex = backdrop
	for l: Dictionary in lines:
		for id in str(l.get("who", "")).split("+"):
			if not _tex.has(id):
				_tex[id] = UiKit.portrait(id)
	if not _tex.has(hero):
		_tex[hero] = UiKit.portrait(hero)
	_right = _first_other(0)


func _ready() -> void:
	if lines.is_empty():
		_finish.call_deferred()
		return
	add_child(UiKit.skip_button(_skip))


func _skip() -> void:
	click("menu_back")
	_finish()


func _first_other(from: int) -> String:
	for i in range(from, lines.size()):
		var who := str(lines[i].get("who", ""))
		if who != hero and who != "scene" and who != "tv" and not who.split("+").has(hero):
			return who.split("+")[0]
	return ""


func _process(delta: float) -> void:
	super(delta)
	_line_t += delta


func _current() -> Dictionary:
	return lines[index] if index < lines.size() else {}


func _typed_all() -> bool:
	return _line_t * CHARS_PER_SEC >= str(_current().get("text", "")).length()


func _advance() -> void:
	if t < SKIPPABLE_AFTER or _done:
		return
	if not _typed_all():
		_line_t = 1000.0
		return
	index += 1
	_line_t = 0.0
	click("menu_move")
	if index >= lines.size():
		_finish()
		return
	var who := str(_current().get("who", ""))
	if who != hero and who != "scene" and who != "tv" and not who.split("+").has(hero):
		_right = who.split("+")[0]


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_advance()
		return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_skip()                         # back skips the scene, it never leaves the story


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		accept_event()
		_advance()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if stage_tex:
		draw_texture_rect(stage_tex, Rect2(0, 0, w, h), false, Color(0.38, 0.38, 0.42))
	else:
		draw_rect(Rect2(0, 0, w, h), UiKit.INK)
	draw_set_transform(design_origin)
	var cur := _current()
	var who := str(cur.get("who", ""))
	var speakers := who.split("+")
	# portraits: hero left, the other right (mirrored, so they face each other)
	for side: int in [0, 1]:
		var id := hero if side == 0 else _right
		var tex: Texture2D = _tex.get(id)
		if id == "" or tex == null:
			continue
		var lit := speakers.has(id)
		var sz := 380.0
		var cx := 250.0 if side == 0 else FT.SCREEN_W - 250.0
		var rise := 10.0 if lit else 0.0
		var r := Rect2(cx - sz / 2.0, 32 - rise, sz, sz)
		if side == 1:
			draw_set_transform(design_origin + Vector2(2.0 * cx, 0), 0, Vector2(-1, 1))
		draw_rect(Rect2(r.position + Vector2(10, 12), r.size), Color(0, 0, 0, 0.45))
		draw_texture_rect(tex, r, false, Color.WHITE if lit else Color(0.4, 0.4, 0.45))
		draw_rect(r, Color.WHITE if lit else Color(1, 1, 1, 0.35), false, 5.0 if lit else 2.0)
		draw_set_transform(design_origin)
	# the text box
	var box := Rect2(60, 455, FT.SCREEN_W - 120, 200)
	draw_rect(box, Color(0.04, 0.05, 0.1, 0.9))
	draw_rect(box, UiKit.GOLD, false, 3.0)
	var text := str(cur.get("text", ""))
	var shown := text.substr(0, int(_line_t * CHARS_PER_SEC))
	var f := UiKit.font("ui")
	if who == "scene":
		draw_multiline_string(f, box.position + Vector2(30, 70), shown, HORIZONTAL_ALIGNMENT_CENTER,
			box.size.x - 60, 28, 4, Color(1, 1, 1, 0.75))
	else:
		var name := Story.speaker_name(who)
		var col := UiKit.GOLD
		if speakers.size() == 1 and who != "tv":
			var c := CharacterDB.get_character(who)
			if c:
				col = c.color("accent", UiKit.GOLD).lightened(0.25)
		# the name tag sits on the speaker's side of the box
		var on_right := speakers.has(_right) and not speakers.has(hero)
		var align := HORIZONTAL_ALIGNMENT_RIGHT if on_right else HORIZONTAL_ALIGNMENT_LEFT
		var tag_pos := Vector2(box.position.x if on_right else box.position.x + 24, box.position.y + 2)
		f = UiKit.font("display")
		draw_string_outline(f, tag_pos, name, align, box.size.x - 24, 40, 10, Color(0, 0, 0, 0.9))
		draw_string(f, tag_pos, name, align, box.size.x - 24, 40, col)
		draw_multiline_string(UiKit.font("ui"), box.position + Vector2(30, 66), shown, HORIZONTAL_ALIGNMENT_LEFT,
			box.size.x - 60, 32, 4, Color.WHITE)
	if _typed_all() and int(t * 2.5) % 2 == 0:
		UiKit.text(self, "▶", box.end - Vector2(40, 18), 24, UiKit.GOLD)
	UiKit.text(self, "%d / %d" % [mini(index + 1, lines.size()), lines.size()], Vector2(box.position.x + 24, box.end.y - 14),
		16, UiKit.DIM)
	draw_set_transform(Vector2.ZERO)
