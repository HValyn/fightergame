## The pointing hand of the first fight (Tutorial): it taps the button to press or slides on the stick, right where
## the player's own thumb goes, with one or two words. On a keyboard or gamepad it presses a drawn key instead.
class_name GuideHand
extends Control

const HAND := "res://assets/ui/hand.svg"
const SIZE := 120.0
const TIP := Vector2(0.36, 0.1)       # the fingertip inside the picture
const WORDS := {Tutorial.Hint.ATTACK: "TAP TAP TAP!", Tutorial.Hint.SPECIAL: "SPECIAL MOVE!",
	Tutorial.Hint.BLOCK: "PULL BACK TO BLOCK", Tutorial.Hint.SUPER: "FINISH WITH A SUPER!"}
const BUTTON := {Tutorial.Hint.ATTACK: "punch", Tutorial.Hint.SPECIAL: "special", Tutorial.Hint.SUPER: "super_btn"}
const KEYS := {"punch": "A", "special": "S", "super_btn": "D"}
const PAD_KEYS := {"punch": "X", "special": "B", "super_btn": "Y"}

var fight: FightView
var touch: TouchControls
var _tex: Texture2D
var _t := 0.0


func _init(view: FightView, controls: TouchControls) -> void:
	fight = view
	touch = controls
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_tex = load(HAND) if ResourceLoader.exists(HAND) else null


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var tut := fight.tutorial
	if tut == null or not fight.running or fight.sim == null or fight.sim.phase != MatchSim.Phase.FIGHT:
		return
	var h := tut.current()
	if h == Tutorial.Hint.NONE:
		return
	var a := clampf(tut.shown / 12.0, 0.0, 1.0)
	var walk := tut.too_far and h != Tutorial.Hint.BLOCK and h != Tutorial.Hint.SPECIAL
	if walk or h == Tutorial.Hint.BLOCK:
		_slide(tut.toward if walk else -tut.toward, "WALK UP TO THEM" if walk else WORDS[h], a)
	else:
		_tap(BUTTON[h], WORDS[h], a)


## The hand drags the stick `dir` (+1 = right) over and over.
func _slide(dir: int, words: String, a: float) -> void:
	var k := fmod(_t, 1.3) / 1.3
	var pull := smoothstep(0.1, 0.55, k)
	var fade := a * (1.0 - smoothstep(0.85, 1.0, k))
	if touch.visible:
		var from := touch.stick_home()
		var tip := from + Vector2(dir * TouchControls.STICK_RADIUS * pull, 0)
		_arrow(from + Vector2(0, -118), dir, a)
		draw_circle(tip, 40.0, Color(UiKit.GOLD, 0.5 * fade))
		_hand(tip, fade)
		_label(words, from + Vector2(0, -160), a)
	else:
		var c := _key_home()
		_key(c, "→" if dir > 0 else "←", a, k < 0.7)
		_hand(c + Vector2(10, 14.0 if k < 0.7 else 0.0), a)
		_label(words, c + Vector2(0, -66), a)


## The hand taps a button.
func _tap(button: String, words: String, a: float) -> void:
	var k := fmod(_t, 0.5) / 0.5
	var down := k < 0.45
	if touch.visible:
		var c := touch.btn_pos(button)
		var r := touch.btn_r(button)
		draw_arc(c, r + 8.0 + 26.0 * k, 0, TAU, 40, Color(UiKit.GOLD, a * (1.0 - k)), 7.0)
		_hand(c + Vector2(4, 6) + (Vector2.ZERO if down else Vector2(14, 16)), a)
		_label(words, c + Vector2(0, -r - 26), a)
	else:
		var c := _key_home()
		var keys := PAD_KEYS if not Input.get_connected_joypads().is_empty() else KEYS
		_key(c, keys[button], a, down)
		_hand(c + Vector2(10, 14.0 if down else 0.0), a)
		_label(words, c + Vector2(0, -66), a)


func _hand(tip: Vector2, a: float) -> void:
	if _tex:
		draw_texture_rect(_tex, Rect2(tip - TIP * SIZE, Vector2(SIZE, SIZE)), false, Color(1, 1, 1, a))


func _arrow(c: Vector2, dir: int, a: float) -> void:
	for i in 3:
		var x := c.x + dir * (-34.0 + i * 34.0)
		var glow := 0.35 + 0.65 * maxf(0.0, sin(_t * 7.0 - i * 0.9))
		draw_polyline(PackedVector2Array([Vector2(x - dir * 10, c.y - 16), Vector2(x + dir * 8, c.y),
			Vector2(x - dir * 10, c.y + 16)]), Color(UiKit.GOLD, a * glow), 8.0)


func _key_home() -> Vector2:
	return Vector2(size.x * 0.5, size.y - 90.0)


func _key(c: Vector2, letter: String, a: float, down: bool) -> void:
	var r := Rect2(c - Vector2(38, 34) + Vector2(0, 6.0 if down else 0.0), Vector2(76, 68))
	draw_rect(Rect2(c - Vector2(38, 26), Vector2(76, 72)), Color(0, 0, 0, 0.6 * a))
	draw_rect(r, Color(UiKit.GOLD if down else Color.WHITE, a))
	UiKit.text(self, letter, Vector2(r.position.x, r.position.y + 50), 44, Color(UiKit.INK, a),
		HORIZONTAL_ALIGNMENT_CENTER, 76, 0, UiKit.font("ui"))


## A line of words centred on `at`, moved in where it would run off the screen.
func _label(words: String, at: Vector2, a: float) -> void:
	var f := UiKit.font("display")
	var fs := 38
	var w := f.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x := clampf(at.x - w / 2.0, 26.0, size.x - w - 26.0)
	draw_string_outline(f, Vector2(x, at.y), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 12, Color(0, 0, 0, 0.85 * a))
	draw_string(f, Vector2(x, at.y), words, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, a))
