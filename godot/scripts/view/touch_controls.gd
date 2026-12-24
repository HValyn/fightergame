## On-screen controls for phones/tablets: a floating 8-way stick on the left
## half and three buttons on the right: ATTACK (big), SPECIAL, SUPER (glows when the meter is full).
## Multi-touch aware.
class_name TouchControls
extends Control

const STICK_RADIUS := 90.0
const STICK_DEAD := 0.35
const STICK_MARGIN := 14.0              # the stick's ring always stays this far inside the screen

var _stick_finger := -1
var _stick_origin := Vector2(170, 540)
var _stick_pos := Vector2.ZERO          # offset from origin, clamped to radius
var _held := {}                          # button -> finger index
var pause_pressed := false               # read & cleared by main.gd
var super_ready := false                 # set by main.gd every frame: the SUPER button glows
var _pulse := 0.0
## Options > TOUCH BUTTONS: the three buttons grow or shrink around the bottom-right corner.
var button_scale := 1.0

# keys are InputFrame fields: punch = ATTACK, special = SPECIAL, super_btn = SUPER
var buttons := {
	"punch": {"pos": Vector2(1075, 590), "r": 72.0, "label": "ATTACK", "color": Color("#e8574a")},
	"special": {"pos": Vector2(925, 625), "r": 54.0, "label": "SPECIAL", "color": Color("#e8c84a")},
	"super_btn": {"pos": Vector2(1090, 430), "r": 50.0, "label": "SUPER", "color": Color("#9b5de5")},
}
const PAUSE_RECT := Rect2(575, 104, 50, 36)    # in the 1200x700 design, centred like the HUD


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	if visible and super_ready:
		_pulse += delta * 7.0
		queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var pos := _to_local(event.position)
		if event.pressed:
			if _pause_rect().has_point(pos):
				pause_pressed = true
				return
			var b := _button_at(pos)
			if b != "":
				_held[b] = event.index
			elif pos.x < _size().x / 2.0 and _stick_finger == -1:
				_stick_finger = event.index
				_stick_origin = _clamp_stick(pos)
				_stick_pos = (pos - _stick_origin).limit_length(STICK_RADIUS)
		else:
			_release(event.index)
		queue_redraw()
	elif event is InputEventScreenDrag:
		var pos := _to_local(event.position)
		if event.index == _stick_finger:
			_stick_pos = (pos - _stick_origin).limit_length(STICK_RADIUS)
		else:
			# sliding a finger across buttons (common on phones)
			var b := _button_at(pos)
			for k in _held.keys():
				if _held[k] == event.index and k != b:
					_held.erase(k)
			if b != "":
				_held[b] = event.index
		queue_redraw()


## The stick floats to where the thumb lands, but its ring is kept fully on screen.
func _clamp_stick(pos: Vector2) -> Vector2:
	var r := STICK_RADIUS + STICK_MARGIN
	var sz := _size()
	return Vector2(clampf(pos.x, r, sz.x / 2.0 - r), clampf(pos.y, r + 120.0, sz.y - r))


## Screen size in design units (wider than 1200 on wide phones: stretch aspect "expand").
func _size() -> Vector2:
	return get_viewport_rect().size


## Buttons are laid out for 1200x700 and pinned to the bottom-right corner of the real screen.
func btn_pos(b: String) -> Vector2:
	var corner := Vector2(FT.SCREEN_W, FT.SCREEN_H)
	var p: Vector2 = corner + (buttons[b]["pos"] - corner) * button_scale
	return p + _size() - corner


func btn_r(b: String) -> float:
	return float(buttons[b]["r"]) * button_scale


## Where the stick rests until a thumb lands (the first fight's hand points here).
func stick_home() -> Vector2:
	return _stick_origin


func _pause_rect() -> Rect2:
	var r := PAUSE_RECT
	r.position += (_size() - Vector2(FT.SCREEN_W, FT.SCREEN_H)) / 2.0
	return r


func _to_local(screen_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * screen_pos


func _release(index: int) -> void:
	if index == _stick_finger:
		_stick_finger = -1
		_stick_pos = Vector2.ZERO
	for k in _held.keys():
		if _held[k] == index:
			_held.erase(k)


func _button_at(pos: Vector2) -> String:
	for b in buttons:
		if pos.distance_to(btn_pos(b)) <= btn_r(b) * 1.15:
			return b
	return ""


func release_all() -> void:
	_held.clear()
	_stick_finger = -1
	_stick_pos = Vector2.ZERO


func apply_to(f: InputFrame) -> void:
	if not visible:
		return
	var v := _stick_pos / STICK_RADIUS
	if v.length() >= STICK_DEAD:
		var ang := v.angle()                  # 8-way: 45 degree sectors
		var sector := wrapi(int(round(ang / (PI / 4))), 0, 8)
		match sector:
			0: f.right = true
			1: f.right = true; f.down = true
			2: f.down = true
			3: f.left = true; f.down = true
			4: f.left = true
			5: f.left = true; f.up = true
			6: f.up = true
			7: f.right = true; f.up = true
	for b in _held:
		f.set(b, true)


func _draw() -> void:
	var font := ThemeDB.fallback_font
	# stick
	var base := Color(1, 1, 1, 0.12)
	draw_circle(_stick_origin, STICK_RADIUS, base)
	draw_arc(_stick_origin, STICK_RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.3), 2.0)
	draw_circle(_stick_origin + _stick_pos, 38, Color(1, 1, 1, 0.35))
	# buttons
	for b in buttons:
		var spec: Dictionary = buttons[b]
		var r := btn_r(b)
		var c: Color = spec["color"]
		c.a = 0.75 if _held.has(b) else 0.35
		var ring := Color(1, 1, 1, 0.5)
		if b == "super_btn":
			if super_ready:
				var glow := 0.5 + 0.5 * sin(_pulse)
				c.a = 0.6 + 0.35 * glow
				ring = Color(1, 0.9, 0.4, 0.7 + 0.3 * glow)
				draw_circle(btn_pos(b), r + 6.0 + 8.0 * glow, Color(1, 0.85, 0.3, 0.25 * glow))
			else:
				c.a = 0.18
				ring = Color(1, 1, 1, 0.25)
		draw_circle(btn_pos(b), r, c)
		draw_arc(btn_pos(b), r, 0, TAU, 40, ring, 2.0)
		var fs := int(round((20.0 if float(spec["r"]) > 60.0 else 16.0) * button_scale))
		draw_string_outline(font, btn_pos(b) + Vector2(-r, fs * 0.35), spec["label"], HORIZONTAL_ALIGNMENT_CENTER,
			r * 2.0, fs, 4, Color(0, 0, 0, 0.6))
		draw_string(font, btn_pos(b) + Vector2(-r, fs * 0.35), spec["label"], HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs)
	# pause
	var pr := _pause_rect()
	draw_rect(pr, Color(0, 0, 0, 0.35))
	draw_rect(Rect2(pr.position + Vector2(16, 8), Vector2(6, 20)), Color.WHITE)
	draw_rect(Rect2(pr.position + Vector2(28, 8), Vector2(6, 20)), Color.WHITE)
