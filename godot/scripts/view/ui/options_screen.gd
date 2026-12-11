## Options: rows that cycle through values with left/right (or a click/tap on the row). The values live in
## main.gd (`sel`); this screen only shows them and asks main to change them. Volumes and the save file come in
## session D3.
class_name OptionsScreen
extends UiScreen

## Row keys, in order, as main.gd's option_text()/change_option() know them.
const ROWS := ["cpu", "stage"]
const LABELS := {"cpu": "CPU LEVEL", "stage": "STAGE"}

var get_text: Callable                # (key) -> String
var change: Callable                  # (key, delta) -> void
var _buttons := {}


func _init(sound_director: SoundDirector, text_fn: Callable, change_fn: Callable) -> void:
	super(sound_director)
	get_text = text_fn
	change = change_fn


func _ready() -> void:
	UiKit.backdrop(self, 0.7)
	var head := UiKit.label("OPTIONS", 60, UiKit.GOLD, "display", 10)
	head.anchor_right = 1.0
	head.anchor_top = 0.08
	head.anchor_bottom = 0.08
	add_child(head)
	var items: Array = []
	for k: String in ROWS:
		items.append(["", func(): _change(k, 1)])
	items.append(["BACK", go_back])
	var box := UiKit.button_column(self, items, 0.5, 0.32)
	for i in ROWS.size():
		var b := box.get_child(i) as Button
		b.custom_minimum_size = Vector2(560, 64)
		var key: String = ROWS[i]
		_buttons[key] = b
		b.gui_input.connect(func(e: InputEvent): _row_input(key, e))
	wire_focus_sounds(box)
	UiKit.focus_first(box)
	_refresh()
	var hint := UiKit.label("←/→ or tap to change", 20, UiKit.DIM, "ui", 4)
	hint.anchor_right = 1.0
	hint.anchor_top = 0.9
	hint.anchor_bottom = 0.9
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
		(_buttons[key] as Button).text = "%s    ◀  %s  ▶" % [LABELS[key], get_text.call(key)]
