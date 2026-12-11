## The pause menu's move list (MoveList.rows) over the paused fight. With two players, left/right (or the tabs)
## switch between P1's and P2's fighter. Back returns to the pause menu.
class_name MoveListScreen
extends UiScreen

const NOTE_X := 760.0
var fighters: Array[CharacterData] = []
var side := 0


func _init(sound_director: SoundDirector, chars: Array[CharacterData]) -> void:
	super(sound_director)
	fighters = chars


func _unhandled_input(event: InputEvent) -> void:
	if fighters.size() > 1 and (event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right")):
		get_viewport().set_input_as_handled()
		side = 1 - side
		click("menu_move")
		return
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		go_back()
		return
	super(event)


func _gui_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		accept_event()
		var p: Vector2 = event.position - design_origin
		if fighters.size() > 1 and p.y < 110:          # a tab
			side = 0 if p.x < FT.SCREEN_W / 2.0 else 1
			click("menu_move")
		else:
			go_back()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.03, 0.07, 0.86))
	draw_set_transform(design_origin)
	var c := fighters[side]
	var accent := c.color("accent", UiKit.GOLD)
	if fighters.size() > 1:
		for i in 2:
			var tab := Rect2(150 + i * 470, 22, 430, 52)
			draw_rect(tab, Color(fighters[i].color("accent", UiKit.GOLD), 0.85 if i == side else 0.2))
			UiKit.text(self, "P%d  %s" % [i + 1, fighters[i].display_name.to_upper()], tab.position + Vector2(0, 36), 24,
				Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, tab.size.x, 4)
	else:
		UiKit.text(self, c.display_name.to_upper(), Vector2(0, 66), 48, accent.lightened(0.3),
			HORIZONTAL_ALIGNMENT_CENTER, -1, 10, UiKit.font("display"))
	var y := 120.0
	for row: Array in MoveList.rows(c):
		if row[0] == "":
			y += 10
			UiKit.text(self, row[1], Vector2(110, y + 18), 18, UiKit.GOLD, HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
			draw_line(Vector2(110, y + 26), Vector2(1090, y + 26), Color(UiKit.GOLD, 0.35), 1.0)
			y += 32
			continue
		UiKit.text(self, row[0], Vector2(110, y + 18), 18, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
		UiKit.text(self, row[1], Vector2(330, y + 18), 18, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, -1, 3)
		if row[2] != "":
			var name_w := UiKit.font("ui").get_string_size(row[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
			if 330.0 + name_w > NOTE_X - 16.0:      # a long combo: its note goes on a line of its own below
				y += 22
				UiKit.text(self, row[2], Vector2(330, y + 16), 14, UiKit.DIM, HORIZONTAL_ALIGNMENT_LEFT, -1, 2)
			else:
				UiKit.text(self, row[2], Vector2(NOTE_X, y + 18), 14, UiKit.DIM, HORIZONTAL_ALIGNMENT_LEFT, -1, 2)
		y += 26
	var hint := "←/→ switch player  ·  any button: back" if fighters.size() > 1 else "any button: back"
	UiKit.text(self, hint, Vector2(0, FT.SCREEN_H - 14), 16, UiKit.DIM, HORIZONTAL_ALIGNMENT_CENTER, -1, 3)
	draw_set_transform(Vector2.ZERO)
