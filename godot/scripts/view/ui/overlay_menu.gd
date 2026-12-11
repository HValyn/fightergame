## A dimmed panel over the fight with a title, an optional subtitle and a column of buttons: the pause menu and
## the results screen. `chosen` carries the picked item's text.
class_name OverlayMenu
extends UiScreen

signal chosen(item: String)

var title := ""
var subtitle := ""
var items: Array[String] = []
var column_top := 0.46               # where the buttons start (fraction of the screen height)


func _init(sound_director: SoundDirector, title_text: String, item_list: Array[String], subtitle_text := "") -> void:
	super(sound_director)
	title = title_text
	items = item_list
	subtitle = subtitle_text


func _ready() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var head := UiKit.label(title, 72, Color.WHITE, "display", 12)
	head.anchor_right = 1.0
	head.anchor_top = 0.2
	head.anchor_bottom = 0.2
	add_child(head)
	if subtitle != "":
		var sub := UiKit.label(subtitle, 34, UiKit.GOLD, "display", 8)
		sub.anchor_right = 1.0
		sub.anchor_top = 0.35
		sub.anchor_bottom = 0.35
		add_child(sub)
	var rows: Array = []
	for it in items:
		rows.append([it, func(): _pick(it)])
	var box := UiKit.button_column(self, rows, 0.5, column_top)
	wire_focus_sounds(box)
	UiKit.focus_first(box)


func _pick(item: String) -> void:
	click()
	chosen.emit(item)
