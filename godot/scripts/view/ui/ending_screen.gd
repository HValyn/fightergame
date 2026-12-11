## A fighter's arcade ending: the panels of data/endings/<id>.json, one at a time. Each panel shows its own painting
## if there is one (the panel's "image"); the last panel falls back to the fighter's single ending painting
## (assets/endings/<id>.jpg, tools/ui/import_endings.py; the demo has one per fighter: the big reveal); otherwise the portrait, framed, on the
## fighter's colour. The text sits in the bottom third. Accept/tap = next panel (the text types
## out first; a press finishes it). After the last panel: THE END, then `finished`.
class_name EndingScreen
extends UiScreen

signal finished

const CHARS_PER_SEC := 45.0
const ENDINGS_DIR := "res://data/endings"
const ART_DIR := "res://assets/endings"

var char_id := ""
var panels: Array[Dictionary] = []  # {"text", "tex"}
var index := 0
var _panel_t := 0.0
var _the_end := false
var _portrait: Texture2D


func _init(sound_director: SoundDirector, fighter: String) -> void:
	super(sound_director)
	char_id = fighter
	_portrait = UiKit.portrait(fighter)
	panels = load_panels(fighter)


## The ending's panels with their pictures loaded (a texture first loaded in _draw() draws white).
static func load_panels(fighter: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var path := "%s/%s.json" % [ENDINGS_DIR, fighter]
	var d = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	var single: Texture2D = _tex("%s/%s.jpg" % [ART_DIR, fighter])
	var raw: Array = d.get("panels", []) if d is Dictionary else []
	for i in raw.size():
		var p: Dictionary = raw[i]
		var tex: Texture2D = _tex(str(p.get("image", "")))
		if tex == null and i == raw.size() - 1:
			tex = single
		out.append({"text": str(p.get("text", "")), "tex": tex})
	if out.is_empty():
		out.append({"text": "%s wins the tournament." % CharacterDB.get_character(fighter).display_name, "tex": single})
	return out


static func _tex(path: String) -> Texture2D:
	return load(path) if path != "" and ResourceLoader.exists(path) else null


func _process(delta: float) -> void:
	super(delta)
	_panel_t += delta


func _shown_chars() -> int:
	return int(_panel_t * CHARS_PER_SEC)


func advance() -> void:
	if _the_end:
		click()
		finished.emit()
		return
	var full: int = panels[index]["text"].length()
	if _shown_chars() < full:
		_panel_t = full / CHARS_PER_SEC + 0.01      # first press: show the whole line
		return
	click("menu_move")
	if index < panels.size() - 1:
		index += 1
	else:
		_the_end = true
	_panel_t = 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		advance()
		return
	super(event)


func go_back() -> void:
	advance()                                       # back can't skip the story by accident; it pages like accept


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		accept_event()
		advance()


func _draw() -> void:
	var c := CharacterDB.get_character(char_id)
	var accent := c.color("accent", UiKit.GOLD)
	draw_rect(Rect2(Vector2.ZERO, size), accent.darkened(0.7))
	var fade := minf(1.0, _panel_t / 0.5)
	if _the_end:
		draw_set_transform(design_origin)
		UiKit.text(self, "THE END", Vector2(0, 330), 110, Color(UiKit.GOLD, fade), HORIZONTAL_ALIGNMENT_CENTER, -1,
			14, UiKit.font("display"))
		UiKit.text(self, "%s, %s" % [c.display_name, c.subtitle], Vector2(0, 390), 28, Color(1, 1, 1, fade),
			HORIZONTAL_ALIGNMENT_CENTER, -1, 6)
		UiKit.text(self, "Thanks for playing the Nok Jhok demo!", Vector2(0, 470), 24, Color(1, 1, 1, 0.8 * fade),
			HORIZONTAL_ALIGNMENT_CENTER, -1, 5)
		draw_set_transform(Vector2.ZERO)
		return
	var p: Dictionary = panels[index]
	var tex: Texture2D = p["tex"]
	if tex:                                         # the painting covers the screen
		var ts := tex.get_size()
		var k := maxf(size.x / ts.x, size.y / ts.y) * (1.0 + 0.03 * minf(1.0, _panel_t / 8.0))   # slow push-in
		var dsz := ts * k
		draw_texture_rect(tex, Rect2((size - dsz) / 2.0, dsz), false, Color(1, 1, 1, fade))
	elif _portrait:                                 # no painting yet: the portrait, framed, above the text
		var sz := minf(size.y * 0.58, 420.0)
		var r := Rect2(size.x / 2.0 - sz / 2.0, size.y * 0.06, sz, sz)
		draw_rect(Rect2(r.position + Vector2(10, 12), r.size), Color(0, 0, 0, 0.45 * fade))
		draw_texture_rect(_portrait, r, false, Color(1, 1, 1, fade))
		draw_rect(r, Color(1, 1, 1, fade), false, 6.0)
	# the text band
	var band := Rect2(0, size.y * 0.68, size.x, size.y * 0.32)
	draw_rect(band, Color(0, 0, 0, 0.62))
	draw_set_transform(Vector2(design_origin.x, band.position.y))
	var text: String = p["text"]
	var shown := text.substr(0, mini(_shown_chars(), text.length()))
	var f := UiKit.font("ui")
	var lines := _wrap(shown, f, 26, 960.0)
	for i in lines.size():
		UiKit.text(self, lines[i], Vector2(120, 52 + i * 38), 26, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, -1, 4, f)
	UiKit.text(self, "%d / %d" % [index + 1, panels.size()], Vector2(120, 190), 18, UiKit.DIM,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
	if _shown_chars() >= text.length():
		UiKit.text(self, "▶", Vector2(1080, 190), 26, Color(UiKit.GOLD, 0.5 + 0.5 * absf(sin(t * 4.0))))
	draw_set_transform(Vector2.ZERO)


## Greedy word wrap to `width` pixels.
static func _wrap(s: String, f: Font, fs: int, width: float) -> Array[String]:
	var out: Array[String] = []
	var line := ""
	for w in s.split(" "):
		var trial := w if line == "" else line + " " + w
		if line != "" and f.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			out.append(line)
			line = w
		else:
			line = trial
	if line != "":
		out.append(line)
	return out
