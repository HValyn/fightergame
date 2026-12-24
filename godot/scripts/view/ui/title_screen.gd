## Title screen: the Lahore sunset painting, the logo, "press any key" / "tap to start".
class_name TitleScreen
extends UiScreen

signal start

const URDU_TITLE := "نوک جھوک"
var _prompt: Label
var _logo: Control


func _ready() -> void:
	UiKit.backdrop(self)
	# a soft dark band behind the logo so it reads on the bright sky
	var band := ColorRect.new()
	band.color = Color(UiKit.INK, 0.35)
	band.anchor_right = 1.0
	band.anchor_top = 0.12
	band.anchor_bottom = 0.52
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(band)

	_logo = VBoxContainer.new()
	_logo.anchor_right = 1.0
	_logo.anchor_top = 0.12
	_logo.anchor_bottom = 0.52
	_logo.alignment = BoxContainer.ALIGNMENT_CENTER
	_logo.add_theme_constant_override("separation", -18)
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_logo)
	var urdu := UiKit.label(URDU_TITLE, 52, Color.WHITE, "urdu", 8)
	var name := UiKit.label("NOK JHOK", 150, UiKit.GOLD, "display", 18)
	var sub := UiKit.label("ROOFTOP FIGHTERS", 40, Color.WHITE, "display", 10)
	for l in [urdu, name, sub]:
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_logo.add_child(l)

	_prompt = UiKit.label(_prompt_text(), 30, Color.WHITE, "ui", 8)
	_prompt.anchor_right = 1.0
	_prompt.anchor_top = 0.84
	_prompt.anchor_bottom = 0.84
	add_child(_prompt)

	var foot := UiKit.label("Version %s  ·  free  ·  no ads" % ProjectSettings.get_setting("application/config/version", "?"), 18, Color(1, 1, 1, 0.85), "ui", 5)
	foot.anchor_right = 1.0
	foot.anchor_top = 1.0
	foot.anchor_bottom = 1.0
	foot.offset_top = -34
	add_child(foot)


static func _prompt_text() -> String:
	var touch := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	return "TAP TO START" if touch else "PRESS ANY KEY"


func _process(delta: float) -> void:
	super(delta)
	_prompt.modulate.a = 0.55 + 0.45 * absf(sin(t * 2.6))
	_logo.position.y = sin(t * 1.3) * 4.0          # a gentle float, like a kite


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		go_back()
		return
	var pressed: bool = (event is InputEventKey and event.pressed and not event.echo) \
		or (event is InputEventJoypadButton and event.pressed) \
		or (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed)
	if pressed and t > 0.3:
		get_viewport().set_input_as_handled()
		click()
		start.emit()


func _gui_input(event: InputEvent) -> void:
	# a click/tap on the screen reaches the Control before _unhandled_input
	if (event is InputEventMouseButton and event.pressed) and t > 0.3:
		accept_event()
		click()
		start.emit()
