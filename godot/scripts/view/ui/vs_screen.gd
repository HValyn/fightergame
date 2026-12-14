## VS splash between select and fight: both fighters slide in from their sides, "VS" slams down, the announcer
## calls "<P1> ... versus ... <P2>". About three seconds; accept or a tap skips it once the names are in.
class_name VsScreen
extends UiScreen

signal finished

const LENGTH := 3.2                  # seconds before the fight starts by itself
const SKIPPABLE_AFTER := 0.6
## Announcer timing (seconds): first name, "versus", second name.
const CALLS := [[0.25, "p1"], [1.05, "versus"], [1.65, "p2"]]

var ids: Array[String] = []
var portraits: Array[Texture2D] = []   # loaded up front: a texture first loaded inside _draw() draws white
var stage_name := ""
var _called := 0
var _done := false


func _init(sound_director: SoundDirector, p1_id: String, p2_id: String, stage_label := "") -> void:
	super(sound_director)
	ids = [p1_id, p2_id]
	portraits = [UiKit.portrait(p1_id), UiKit.portrait(p2_id)]
	stage_name = stage_label


func _process(delta: float) -> void:
	super(delta)
	while _called < CALLS.size() and t >= CALLS[_called][0]:
		var what: String = CALLS[_called][1]
		if sound:
			if what == "versus":
				sound.say("versus")
			else:
				sound.say_name(ids[0] if what == "p1" else ids[1])
		_called += 1
	if t >= LENGTH:
		_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept") and t > SKIPPABLE_AFTER:
		get_viewport().set_input_as_handled()
		_finish()
		return
	super(event)


func _gui_input(event: InputEvent) -> void:
	if ((event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed)) \
			and t > SKIPPABLE_AFTER:
		accept_event()
		_finish()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var slide := 1.0 - pow(1.0 - clampf(t / 0.45, 0.0, 1.0), 3.0)       # ease-out over the first 0.45 s
	for side: int in [0, 1]:
		var c := CharacterDB.get_character(ids[side])
		var col := c.color("accent", UiKit.GOLD)
		var off := (1.0 - slide) * w * 0.6 * (-1.0 if side == 0 else 1.0)
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(w * 0.5 + 70, 0), Vector2(w * 0.5 - 70, h), Vector2(0, h)]) \
			if side == 0 else PackedVector2Array([Vector2(w * 0.5 + 70, 0), Vector2(w, 0), Vector2(w, h),
				Vector2(w * 0.5 - 70, h)])
		for i in pts.size():
			pts[i].x += off
		draw_colored_polygon(pts, col.darkened(0.45))
		# speed lines
		for k in 7:
			var y := fmod(k * 97.0 + t * 300.0 * (1 if side == 0 else -1), h)
			if y < 0:
				y += h
			var x0 := (0.0 if side == 0 else w * 0.5) + off
			draw_line(Vector2(x0, y), Vector2(x0 + w * 0.5, y - 60), Color(1, 1, 1, 0.06), 10.0)
	draw_line(Vector2(w * 0.5 + 70, 0), Vector2(w * 0.5 - 70, h), Color.WHITE, 6.0)

	draw_set_transform(design_origin)
	for side: int in [0, 1]:
		var c := CharacterDB.get_character(ids[side])
		var off := (1.0 - slide) * 700.0 * (-1.0 if side == 0 else 1.0)
		var cx := 290.0 + off if side == 0 else FT.SCREEN_W - 290.0 + off
		var feet := Vector2(cx, 520)
		var portrait := portraits[side]
		var rig := FighterRig.for_character(ids[side], side + 1)
		if portrait:
			var sz := 440.0
			var r := Rect2(cx - sz / 2.0, 70, sz, sz)
			if side == 1:
				draw_set_transform(design_origin + Vector2(2.0 * cx, 0), 0, Vector2(-1, 1))   # mirrored: faces left
				r.position.x = cx - sz / 2.0
			draw_rect(Rect2(r.position + Vector2(10, 12), r.size), Color(0, 0, 0, 0.45))     # drop shadow
			draw_texture_rect(portrait, r, false)
			draw_rect(r, Color.WHITE, false, 6.0)
			draw_set_transform(design_origin)
		elif rig:
			var s := 400.0 / maxf(1.0, rig.height_px())
			rig.draw_pose(self, RigPoses.loop("idle", int(t * 60.0), rig.id), design_origin + feet, 1 if side == 0 else -1,
				Color.WHITE, s)
			draw_set_transform(design_origin)           # draw_pose leaves the canvas transform reset
		var name_x := cx - 280.0
		UiKit.text(self, c.display_name.to_upper(), Vector2(name_x, 600), 64, Color.WHITE,
			HORIZONTAL_ALIGNMENT_CENTER, 560, 12, UiKit.font("display"))
		UiKit.text(self, c.subtitle, Vector2(name_x, 640), 24, Color(1, 1, 1, 0.85),
			HORIZONTAL_ALIGNMENT_CENTER, 560, 5)
	# "VS" slams in after the fighters
	var k := clampf((t - 0.85) / 0.18, 0.0, 1.0)
	if k > 0.0:
		var size_vs := int(lerpf(320.0, 150.0, k))
		var shake_px := (1.0 - clampf((t - 1.03) / 0.3, 0.0, 1.0)) * 8.0 if t > 1.03 else 0.0
		var jitter := Vector2(sin(t * 90.0), cos(t * 77.0)) * shake_px
		UiKit.text(self, "VS", Vector2(0, 360 + size_vs * 0.33) + jitter, size_vs, Color(UiKit.GOLD, k),
			HORIZONTAL_ALIGNMENT_CENTER, -1, 16, UiKit.font("display"))
	if stage_name != "":
		UiKit.text(self, stage_name.to_upper(), Vector2(0, 44), 22, Color(1, 1, 1, 0.8 * slide),
			HORIZONTAL_ALIGNMENT_CENTER, -1, 5)
	draw_set_transform(Vector2.ZERO)
