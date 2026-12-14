## Options: rows that cycle through values with left/right (or a click/tap on the row). The values live in
## main.gd (`sel` and the save file); this screen only shows them and asks main to change them. Opened from the
## main menu (over the title painting) or from the pause menu (over the paused fight).
class_name OptionsScreen
extends UiScreen

const LABELS := {"cpu": "CPU LEVEL", "stage": "STAGE", "music": "MUSIC", "effects": "EFFECTS",
	"announcer": "ANNOUNCER", "touch": "TOUCH BUTTONS",
	"art": "FIGHTER ART"}

var rows: Array[String] = []          # keys main.gd's option_text()/change_option() know
var get_text: Callable                # (key) -> String
var change: Callable                  # (key, delta) -> void
var over_fight := false
var _buttons := {}


func _init(sound_director: SoundDirector, row_keys: Array[String], text_fn: Callable, change_fn: Callable,
		on_fight := false) -> void:
	super(sound_director)
	rows = row_keys
	get_text = text_fn
	change = change_fn
	over_fight = on_fight


func _ready() -> void:
	if over_fight:
		var shade := ColorRect.new()
		shade.color = Color(0, 0, 0, 0.7)
		shade.set_anchors_preset(Control.PRESET_FULL_RECT)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(shade)
	else:
		UiKit.backdrop(self, 0.7)
	var head := UiKit.label("OPTIONS", 56, UiKit.GOLD, "display", 10)
	head.anchor_right = 1.0
	head.anchor_top = 0.06
	head.anchor_bottom = 0.06
	add_child(head)
	var items: Array = []
	for k: String in rows:
		items.append(["", func(): _change(k, 1)])
	items.append(["BACK", go_back])
	var box := UiKit.button_column(self, items, 0.5, 0.2)
	box.add_theme_constant_override("separation", 10)
	for i in rows.size():
		var b := box.get_child(i) as Button
		b.custom_minimum_size = Vector2(620, 56)
		b.add_theme_font_size_override("font_size", 24)
		var key: String = rows[i]
		_buttons[key] = b
		b.gui_input.connect(func(e: InputEvent): _row_input(key, e))
	(box.get_child(rows.size()) as Button).custom_minimum_size = Vector2(620, 56)
	wire_focus_sounds(box)
	UiKit.focus_first(box)
	_refresh()
	var hint := UiKit.label("←/→ or tap to change  ·  saved automatically", 18, UiKit.DIM, "ui", 4)
	hint.anchor_right = 1.0
	hint.anchor_top = 0.94
	hint.anchor_bottom = 0.94
	add_child(hint)


func _row_input(key: String, e: InputEvent) -> void:
	if e.is_action_pressed("ui_left"):
		_change(key, -1)
		accept_event()
	elif e.is_action_pressed("ui_right"):
		_change(key, 1)
		accept_event()


func _change(key: String, d: int) -> void:
	change.call(key, d)
	click("menu_move")
	_refresh()


func _refresh() -> void:
	for key: String in _buttons:
		(_buttons[key] as Button).text = "%s    ◀  %s  ▶" % [LABELS.get(key, key.to_upper()), get_text.call(key)]
