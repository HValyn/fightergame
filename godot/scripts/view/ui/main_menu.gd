## Main menu: Story, Versus, Practice, Options (and Quit on desktop), with a line saying what each one is.
class_name MainMenu
extends UiScreen

signal chosen(item: String)

const ITEMS := {
	"STORY": "Six heroes, one tournament, one man behind it all.",
	"VERSUS": "Two players on one keyboard or gamepads.",
	"PRACTICE": "Try your moves on a partner who doesn't fight back.",
	"TUTORIAL": "Learn the controls in a minute.",
	"OPTIONS": "CPU level, stage, sound and touch buttons.",
	"QUIT": "See you on the rooftops.",
}
var _hint: Label
var _box: VBoxContainer
var focus_item := "STORY"           # which button gets focus when the menu opens


func _ready() -> void:
	UiKit.backdrop(self, 0.55)
	var logo := UiKit.label("NOK JHOK", 64, UiKit.GOLD, "display", 10)
	logo.anchor_right = 1.0
	logo.anchor_top = 0.05
	logo.anchor_bottom = 0.05
	add_child(logo)
	var items: Array = []
	for k: String in ITEMS:
		if k == "QUIT" and OS.has_feature("mobile"):
			continue                                  # phones leave with the home/back button
		items.append([k, func(): _pick(k)])
	_box = UiKit.button_column(self, items, 0.5, 0.24)
	for b in _box.get_children():
		var btn := b as Button
		btn.focus_entered.connect(func(): _hint.text = ITEMS[btn.text])
		if btn.text == focus_item:
			btn.grab_focus.call_deferred()
	wire_focus_sounds(_box)
	_hint = UiKit.label("", 22, Color.WHITE, "ui", 6)
	_hint.anchor_right = 1.0
	_hint.anchor_top = 0.9
	_hint.anchor_bottom = 0.9
	add_child(_hint)


func _pick(item: String) -> void:
	click()
	chosen.emit(item)
