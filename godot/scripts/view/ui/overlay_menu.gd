## A dimmed panel over the fight with a title, an optional subtitle and a column of buttons: the pause menu and
## the results screen. `chosen` carries the picked item's text. With `sticker` set, the opponent's present pops in
## on the right.
class_name OverlayMenu
extends UiScreen

signal chosen(item: String)

var title := ""
var subtitle := ""
var items: Array[String] = []
var column_top := 0.46               # where the buttons start (fraction of the screen height)
var sticker := ""                    # Stickers id ("" = none)
var sticker_new := false             # the first one of its kind
var _sticker_tex: Texture2D
var _canvas: Control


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
	if sticker != "":
		_sticker_tex = Stickers.texture(sticker)
		_canvas = Control.new()
		_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
		_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_canvas.draw.connect(_draw_sticker)
		add_child(_canvas)


func _process(delta: float) -> void:
	super(delta)
	if _canvas:
		_canvas.queue_redraw()


## Drops in after half a second, overshoots, then sways. The small caption says who it's from.
func _draw_sticker() -> void:
	var k := clampf((t - 0.45) / 0.35, 0.0, 1.0)
	if k <= 0.0:
		return
	var center := Vector2(1010, 430)
	var grow := 1.0 + 0.9 * pow(1.0 - k, 2.0) + 0.12 * sin(k * PI)
	var tilt := 0.12 + sin(t * 1.8) * 0.05 - (1.0 - k) * 0.8
	Stickers.draw_badge(_canvas, sticker, _sticker_tex, center, 88.0 * grow, tilt, Transform2D(0.0, design_origin))
	var from := CharacterDB.get_character(Stickers.owner_of(sticker))
	var who := from.display_name.split(" ")[0].to_upper() if from else ""
	UiKit.text(_canvas, "NEW STICKER!" if sticker_new else "STICKER", center + Vector2(-190, -112), 30, UiKit.GOLD,
		HORIZONTAL_ALIGNMENT_CENTER, 380, 8, UiKit.font("display"))
	UiKit.text(_canvas, Stickers.NAMES[sticker], center + Vector2(-190, 132), 30, Color.WHITE,
		HORIZONTAL_ALIGNMENT_CENTER, 380, 8, UiKit.font("display"))
	UiKit.text(_canvas, "from %s" % who, center + Vector2(-190, 160), 19, Color(1, 1, 1, 0.85),
		HORIZONTAL_ALIGNMENT_CENTER, 380, 5)
	_canvas.draw_set_transform(Vector2.ZERO)


func _pick(item: String) -> void:
	click()
	chosen.emit(item)
