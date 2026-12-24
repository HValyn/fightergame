## The sticker album (main menu > STICKERS): a column per fighter with the stickers they give, the story's last two
## at the end. Empty places show as dashed rings, so you can see who still has something for you.
class_name AlbumScreen
extends UiScreen

const COLUMN := 158.0
const RADIUS := 50.0

var owned: Dictionary = {}
var _tex: Dictionary = {}             # loaded up front (a texture first loaded in _draw() draws white)
var _faces: Dictionary = {}
var _canvas: Control


func _init(sound_director: SoundDirector, stickers: Dictionary) -> void:
	super(sound_director)
	owned = stickers
	for id in Stickers.all():
		_tex[id] = Stickers.texture(id)
	for who: String in Stickers.SETS:
		_faces[who] = UiKit.portrait(who)


func _ready() -> void:
	UiKit.backdrop(self, 0.78)
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_album)
	add_child(_canvas)
	var b := UiKit.button("BACK", go_back, 24)
	b.custom_minimum_size = Vector2(170, 52)
	b.anchor_left = 0.5
	b.anchor_right = 0.5
	b.anchor_top = 1.0
	b.anchor_bottom = 1.0
	b.offset_left = -85
	b.offset_right = 85
	b.offset_top = -68
	b.offset_bottom = -16
	add_child(b)
	b.grab_focus.call_deferred()


func _process(delta: float) -> void:
	super(delta)
	_canvas.queue_redraw()


func have() -> int:
	return Stickers.all().filter(func(id: String) -> bool: return int(owned.get(id, 0)) > 0).size()


func _draw_album() -> void:
	var ci := _canvas
	ci.draw_set_transform(design_origin)
	UiKit.text(ci, "STICKERS  %d / %d" % [have(), Stickers.all().size()], Vector2(0, 62), 48, UiKit.GOLD,
		HORIZONTAL_ALIGNMENT_CENTER, -1, 10, UiKit.font("display"))
	UiKit.text(ci, "Everyone you fight gives you one, win or lose.", Vector2(0, 94), 19, Color(1, 1, 1, 0.85),
		HORIZONTAL_ALIGNMENT_CENTER, -1, 4)
	var heroes: Array = Stickers.SETS.keys().slice(0, 6)
	var x0 := (FT.SCREEN_W - COLUMN * 7) / 2.0 + COLUMN / 2.0
	for i in heroes.size():
		var who: String = heroes[i]
		var x := x0 + i * COLUMN
		_face(ci, who, Vector2(x, 164), 84.0)
		for k in 3:
			_place(ci, _set_of(who)[k], Vector2(x, 288 + k * 122), i * 3 + k)
	for k in 2:                                          # the champion and the boss share the last column
		var who: String = ["pahar", "jalal"][k]
		var y := 164.0 + k * 244.0
		_face(ci, who, Vector2(x0 + 6 * COLUMN, y), 84.0)
		_place(ci, _set_of(who)[0], Vector2(x0 + 6 * COLUMN, y + 124.0), 18 + k)
	ci.draw_set_transform(Vector2.ZERO)


static func _set_of(who: String) -> Array:
	return Stickers.SETS[who]


func _face(ci: CanvasItem, who: String, center: Vector2, sz: float) -> void:
	var r := Rect2(center - Vector2(sz, sz) / 2.0, Vector2(sz, sz))
	var full := _set_of(who).all(func(id: String) -> bool: return int(owned.get(id, 0)) > 0)
	var tex: Texture2D = _faces[who]
	if tex:
		ci.draw_texture_rect(tex, r, false)
	ci.draw_rect(r, UiKit.GOLD if full else Color(1, 1, 1, 0.6), false, 5.0 if full else 2.0)
	var c := CharacterDB.get_character(who)
	UiKit.text(ci, (c.display_name if who == "jalal" else c.display_name.split(" ")[0]).to_upper(), Vector2(center.x - 75, r.end.y + 17), 15, Color.WHITE,
		HORIZONTAL_ALIGNMENT_CENTER, 150, 4)


func _place(ci: CanvasItem, id: String, center: Vector2, n: int) -> void:
	var count := int(owned.get(id, 0))
	if count == 0:
		Stickers.draw_empty(ci, center, RADIUS - 4.0)
		return
	var wobble := sin(t * 1.6 + n * 1.3) * 0.05 + (0.09 if n % 2 == 0 else -0.09)
	Stickers.draw_badge(ci, id, _tex[id], center, RADIUS, wobble, Transform2D(0.0, design_origin))
	if count > 1:
		UiKit.text(ci, "×%d" % count, center + Vector2(20, 48), 20, UiKit.GOLD, HORIZONTAL_ALIGNMENT_LEFT, -1, 6)
