## Shared look for the menus and the HUD: fonts, colours, the Godot Theme the menu Controls use, and a few
## builders so every screen is made the same way (screens are built in code, like the rest of the view).
class_name UiKit
extends RefCounted

const GOLD := Color("#ffd23f")
const INK := Color("#14152a")
const DIM := Color(1, 1, 1, 0.55)
const TITLE_ART := "res://assets/ui/title.jpg"
## Painted select-screen portraits (1024x1024, from Gemini); a fighter without one shows its animated rig.
const PORTRAIT_DIR := "res://assets/portraits"

static var _fonts := {}
static var _theme: Theme


## "display" = Noto Sans Condensed Black (logo, headings), "ui" = Noto Sans Bold, "urdu" = Noto Nastaliq Urdu.
static func font(kind := "ui") -> Font:
	if not _fonts.has(kind):
		var file: String = {"display": "NotoSans-CondensedBlack.ttf", "ui": "NotoSans-Bold.ttf",
			"urdu": "NotoNastaliqUrdu-Bold.ttf"}[kind]
		var f: Font = load("res://assets/fonts/" + file) if ResourceLoader.exists("res://assets/fonts/" + file) else null
		_fonts[kind] = f if f else ThemeDB.fallback_font
	return _fonts[kind]


## Draws a string with an optional dark outline. HORIZONTAL_ALIGNMENT_CENTER with width < 0 centres on the
## 1200-wide design.
static func text(ci: CanvasItem, s: String, pos: Vector2, size: int, color := Color.WHITE,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, outline := 0, f: Font = null) -> void:
	if f == null:
		f = font("ui")
	if align == HORIZONTAL_ALIGNMENT_CENTER and width < 0:
		width = float(FT.SCREEN_W)
		pos.x = 0.0
	if outline > 0:
		ci.draw_string_outline(f, pos, s, align, width, size, outline, Color(0, 0, 0, 0.85 * color.a))
	ci.draw_string(f, pos, s, align, width, size, color)


## Drops the cached fonts and theme (main.gd calls it on exit so Godot doesn't report them as leaked).
static func release() -> void:
	_fonts.clear()
	_theme = null


static func portrait(char_id: String) -> Texture2D:
	for ext in ["png", "jpg"]:
		var path := "%s/%s.%s" % [PORTRAIT_DIR, char_id, ext]
		if ResourceLoader.exists(path):
			return load(path)
	return null


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font = font("ui")
	t.default_font_size = 24
	var normal := _box(Color(0.08, 0.08, 0.14, 0.78), Color(1, 1, 1, 0.35), 2)
	var focus := _box(GOLD, Color.WHITE, 3)
	var pressed := _box(GOLD.darkened(0.2), Color.WHITE, 3)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", normal)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("focus", "Button", focus)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", normal)
	for c in ["font_color", "font_hover_color"]:
		t.set_color(c, "Button", Color.WHITE)
	for c in ["font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, "Button", INK)
	t.set_color("font_color", "Label", Color.WHITE)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.85))
	t.set_constant("outline_size", "Label", 6)
	_theme = t
	return t


## A button background in any colour (the menu's big buttons).
static func panel(bg: Color, border: Color, w: int) -> StyleBoxFlat:
	return _box(bg, border, w)


static func _box(bg: Color, border: Color, w: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(w)
	s.set_corner_radius_all(10)
	s.skew = Vector2(-0.12, 0)            # a slight forward lean: fighting-game buttons
	s.content_margin_left = 24
	s.content_margin_right = 24
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s


static func label(s: String, size: int, color := Color.WHITE, kind := "ui", outline := 6) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


static func button(s: String, on_press: Callable, size := 30) -> Button:
	var b := Button.new()
	b.text = s
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size = Vector2(380, 64)
	b.pressed.connect(on_press)
	return b


## SKIP, pinned to the top right corner. Never takes keyboard focus, so A / Enter can't press it by accident.
static func skip_button(on_press: Callable) -> Button:
	var b := button("SKIP  ▶▶", on_press, 20)
	b.theme = theme()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(140, 48)
	b.anchor_left = 1.0
	b.anchor_right = 1.0
	b.offset_left = -164
	b.offset_right = -24
	b.offset_top = 22
	b.offset_bottom = 70
	return b


## The title painting, covering the whole screen; `shade` darkens it for menus drawn on top.
static func backdrop(parent: Control, shade := 0.0) -> void:
	if ResourceLoader.exists(TITLE_ART):
		var tr := TextureRect.new()
		tr.texture = load(TITLE_ART)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(tr)
	else:
		shade = maxf(shade, 1.0)
	if shade > 0.0:
		var cr := ColorRect.new()
		cr.color = Color(INK, shade)
		cr.set_anchors_preset(Control.PRESET_FULL_RECT)
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(cr)


## A vertical column of buttons, centred at the given anchor; the first one takes keyboard focus.
static func button_column(parent: Control, items: Array, center_x := 0.5, top := 0.42) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.anchor_left = center_x
	box.anchor_right = center_x
	box.anchor_top = top
	box.anchor_bottom = top
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_END
	for it: Array in items:
		box.add_child(button(it[0], it[1]))
	parent.add_child(box)
	return box


static func focus_first(box: Control) -> void:
	for c in box.get_children():
		if c is Button:
			(c as Button).grab_focus.call_deferred()
			return
