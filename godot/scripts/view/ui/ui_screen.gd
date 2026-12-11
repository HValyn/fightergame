## Base for every menu screen: a full-screen Control with the shared theme. Back (Esc, Backspace, gamepad B via
## ui_cancel, Android back through main.gd) emits `back`. Screens are built in code in _init/_ready, so there
## are no .tscn files to keep in step (see docs/GODOT_FOR_PYTHON_DEVS.md, "Menus").
class_name UiScreen
extends Control

signal back

## The design is 1200x700; on wider/taller screens content is centred and backgrounds stretch to the edges.
var design_origin := Vector2.ZERO
var t := 0.0                          # seconds since the screen opened (animations)
var sound: SoundDirector


func _init(sound_director: SoundDirector = null) -> void:
	sound = sound_director
	theme = UiKit.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _process(delta: float) -> void:
	t += delta
	design_origin = ((size - Vector2(FT.SCREEN_W, FT.SCREEN_H)) / 2.0).floor()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		go_back()


## Android back button and Esc. Screens with inner steps (character select) override it.
func go_back() -> void:
	click("menu_back")
	back.emit()


func click(sfx := "menu_select") -> void:
	if sound:
		sound.play(sfx, -4.0 if sfx == "menu_move" else 0.0, 0.0)


## Plays the menu-move click whenever focus moves between this screen's buttons.
func wire_focus_sounds(box: Control) -> void:
	for c in box.get_children():
		if c is Control and (c as Control).focus_mode != Control.FOCUS_NONE:
			(c as Control).focus_entered.connect(func(): click("menu_move"))
