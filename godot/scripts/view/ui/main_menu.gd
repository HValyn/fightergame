## Main menu: a big FIGHT button (pick a fighter and go), STORY next to it, everything else small underneath, with a
## line saying what each one is.
class_name MainMenu
extends UiScreen

signal chosen(item: String)

const ITEMS := {
	"FIGHT": "Pick a fighter and go.",
	"STORY": "Six heroes, one tournament, one man behind it all.",
	"2 PLAYERS": "Fight a friend on the same screen.",
	"PRACTICE": "Try your moves on a partner who doesn't fight back.",
	"STICKERS": "Everyone you fight gives you one.",
	"HOW TO PLAY": "Your first fight again, with a helping hand.",
	"OPTIONS": "CPU level, stage, sound and touch buttons.",
	"QUIT": "See you on the rooftops.",
}
const BIG := ["FIGHT", "STORY"]
var focus_item := "FIGHT"           # which button gets focus when the menu opens
var story_note := ""                # under STORY: how far the last hero got
var _hint: Label
var buttons := {}                   # item -> Button


func _ready() -> void:
	UiKit.backdrop(self, 0.55)
	var logo := UiKit.label("NOK JHOK", 84, UiKit.GOLD, "display", 12)
	logo.anchor_right = 1.0
	logo.anchor_top = 0.05
	logo.anchor_bottom = 0.05
	add_child(logo)
	var big := _row(0.29, 28)
	for item: String in BIG:
		var b := _button(item, big, Vector2(400, 150), 60 if item == "FIGHT" else 48)
		var col := Color("#e8574a") if item == "FIGHT" else Color("#2f6fb5")
		b.add_theme_stylebox_override("normal", UiKit.panel(col, Color.WHITE, 3))
		b.add_theme_stylebox_override("hover", UiKit.panel(col, Color.WHITE, 3))
		b.add_theme_font_override("font", UiKit.font("display"))
	var small := GridContainer.new()
	small.columns = 3
	small.add_theme_constant_override("h_separation", 20)
	small.add_theme_constant_override("v_separation", 16)
	small.anchor_left = 0.5
	small.anchor_right = 0.5
	small.anchor_top = 0.6
	small.anchor_bottom = 0.6
	small.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(small)
	for item: String in ITEMS:
		if item in BIG or (item == "QUIT" and OS.has_feature("mobile")):
			continue                                  # phones leave with the home/back button
		_button(item, small, Vector2(262, 62), 25)
	_hint = UiKit.label("", 22, Color.WHITE, "ui", 6)
	_hint.anchor_right = 1.0
	_hint.anchor_top = 0.91
	_hint.anchor_bottom = 0.91
	add_child(_hint)
	(buttons.get(focus_item, buttons["FIGHT"]) as Button).grab_focus.call_deferred()


func _row(top: float, gap: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", gap)
	row.anchor_left = 0.5
	row.anchor_right = 0.5
	row.anchor_top = top
	row.anchor_bottom = top
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	add_child(row)
	return row


func _button(item: String, parent: Control, min_size: Vector2, font_size: int) -> Button:
	var b := UiKit.button(item, func(): _pick(item), font_size)
	b.custom_minimum_size = min_size
	b.focus_entered.connect(func():
		click("menu_move")
		_hint.text = ITEMS[item] if item != "STORY" or story_note == "" else story_note)
	parent.add_child(b)
	buttons[item] = b
	return b


func _pick(item: String) -> void:
	click()
	chosen.emit(item)
