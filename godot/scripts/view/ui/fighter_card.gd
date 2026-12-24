## One fighter's card on the select screen: the painted portrait if there is one (assets/portraits/<id>.png),
## otherwise the fighter's rig, idling, cropped to head and shoulders. Focusable; click/tap = `picked`.
class_name FighterCard
extends Control

signal picked(card: FighterCard)

var char_id := ""
var character: CharacterData
var portrait: Texture2D
var rig: FighterRig
var cursor_color := UiKit.GOLD      # P1 gold, P2 blue (set by the select screen)
var taken := false                  # P1's pick while P2 chooses
var note := ""                      # story progress, top right ("3 / 7")
var done := false                   # story finished: a gold star
var _t := 0


func _init(id: String) -> void:
	char_id = id
	character = CharacterDB.get_character(id)
	portrait = UiKit.portrait(id)
	rig = FighterRig.for_character(id)
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	custom_minimum_size = Vector2(150, 150)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _process(_delta: float) -> void:
	_t += 1
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
			or (event is InputEventScreenTouch and event.pressed):
		accept_event()
		picked.emit(self)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var accent := character.color("accent", UiKit.GOLD)
	var focused := has_focus()
	draw_rect(r, Color(accent.darkened(0.55), 0.92))
	draw_rect(Rect2(0, 0, size.x, size.y * 0.5), Color(accent, 0.18))
	if portrait:
		draw_texture_rect(portrait, r, false)
	elif rig:
		# head and shoulders: scale the rig so its upper body fills the card, feet below the bottom edge
		var s := size.y * 1.9 / maxf(1.0, rig.height_px())
		var feet := Vector2(size.x * 0.5, size.y * 0.07 + rig.height_px() * s)     # head just below the top
		rig.draw_pose(self, RigPoses.loop("idle", _t if focused else 0, rig.id), feet, 1, Color.WHITE, s)
	else:
		UiKit.text(self, "?", Vector2(0, size.y * 0.65), 80, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, size.x, 0,
			UiKit.font("display"))
	# name strip
	draw_rect(Rect2(0, size.y - 30, size.x, 30), Color(0, 0, 0, 0.7))
	var label := character.display_name.to_upper()
	var fs := 18
	while fs > 11 and UiKit.font("ui").get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 8:
		fs -= 1                                         # long names (BASHIR PEHLWAN) shrink to fit
	UiKit.text(self, label, Vector2(0, size.y - 9), fs,
		Color.WHITE if focused else Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, size.x)
	if note != "":
		draw_rect(Rect2(size.x - 62, 6, 56, 26), Color(0, 0, 0, 0.75))
		UiKit.text(self, note, Vector2(size.x - 62, 26), 17, UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER, 56, 3)
	if done:
		var star := PackedVector2Array()
		for i in 10:
			star.append(Vector2(22, 24) + Vector2.UP.rotated(i * TAU / 10.0) * (17.0 if i % 2 == 0 else 7.5))
		draw_colored_polygon(star, UiKit.GOLD)
		star.append(star[0])
		draw_polyline(star, Color(0, 0, 0, 0.8), 2.0)
	if taken:
		draw_rect(r, Color(UiKit.GOLD, 0.25))
		UiKit.text(self, "P1", Vector2(8, 26), 22, UiKit.GOLD, HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	if focused:
		draw_rect(r.grow(-2), cursor_color, false, 5.0)
	else:
		draw_rect(r, Color(1, 1, 1, 0.25), false, 1.0)
