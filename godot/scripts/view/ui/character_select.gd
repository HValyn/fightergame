## Character select. Cards along the bottom, the two fighters large above them (P1 left, P2 right).
##   FIGHT: one pick; main.gd draws a CPU opponent (p2_id is "").
##   STORY: one pick, your hero; the story (ArcadeRun.for_story) chooses the opponents. A hero with a story under way
##          goes on from there; START AGAIN begins it anew.
##   2 PLAYERS: P1 picks, then P2 picks with the same cards. PRACTICE: you pick, then pick your partner.
## Keyboard/gamepad: left/right moves, accept picks, back undoes. Touch/mouse: tap a card to see it, tap again
## (or PICK) to choose it.
class_name CharacterSelect
extends UiScreen

signal confirmed(p1_id: String, p2_id: String)
signal story_restarted(hero: String)

const P2_COLOR := Color("#5ab8ff")
const LOCK_PAUSE := 0.7              # seconds both picks stay on screen before moving on

var mode := "FIGHT"                  # FIGHT / STORY / 2 PLAYERS / PRACTICE
var story_at := {}                   # STORY: hero -> fights already won (SaveData.story_at)
var endings_seen: Array[String] = [] # STORY: heroes whose story is done (a gold tick on the card)
var char_ids: Array = []
var picks: Array[String] = []        # confirmed picks so far: [] -> [p1] -> [p1, p2]
var start_index := 0                 # card focused when the screen opens (the last fighter played)
var _cards: Array[FighterCard] = []
var _row: HBoxContainer
var _pick_btn: Button
var _again_btn: Button                # STORY: START AGAIN, only for a hero with a story under way
var _done_at := -1.0
var _faces := {}                      # id -> portrait, loaded up front (one first loaded in _draw() draws white)


func _init(sound_director: SoundDirector, ids: Array, game_mode: String) -> void:
	super(sound_director)
	char_ids = ids
	mode = game_mode
	for id: String in char_ids + ["pahar", "jalal"]:
		var tex := UiKit.portrait(id)
		if tex:
			_faces[id] = tex


func _ready() -> void:
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 12)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.anchor_right = 1.0
	_row.anchor_top = 1.0
	_row.anchor_bottom = 1.0
	_row.offset_top = -172
	_row.offset_bottom = -16
	add_child(_row)
	for id: String in char_ids:
		var c := FighterCard.new(id)
		if mode == "STORY":
			c.done = endings_seen.has(id)
			c.note = "%d / %d" % [story_at[id], Story.fights(id).size()] if story_at.has(id) else ""
		c.picked.connect(_on_card_tapped)
		c.focus_entered.connect(func(): click("menu_move"))
		_row.add_child(c)
		_cards.append(c)
	_pick_btn = UiKit.button("PICK", _confirm_focused, 26)
	_pick_btn.custom_minimum_size = Vector2(170, 52)
	_pick_btn.focus_mode = Control.FOCUS_NONE           # keyboard players press accept on the card itself
	_pick_btn.set_anchors_preset(Control.PRESET_CENTER)        # between the two fighters
	_pick_btn.offset_left = -85
	_pick_btn.offset_right = 85
	_pick_btn.offset_top = -76
	_pick_btn.offset_bottom = -24
	add_child(_pick_btn)
	_again_btn = UiKit.button("START AGAIN", _start_again, 16)
	_again_btn.custom_minimum_size = Vector2(150, 36)
	_again_btn.focus_mode = Control.FOCUS_NONE
	_again_btn.set_anchors_preset(Control.PRESET_CENTER)
	_again_btn.offset_left = -75
	_again_btn.offset_right = 75
	_again_btn.offset_top = -10
	_again_btn.offset_bottom = 34
	_again_btn.visible = false
	add_child(_again_btn)
	if not _cards.is_empty():
		_cards[clampi(start_index, 0, _cards.size() - 1)].grab_focus.call_deferred()
	if sound:
		sound.say("select_your_fighter")


func _focused_card() -> FighterCard:
	for c in _cards:
		if c.has_focus():
			return c
	return null


func _under_way(id: String) -> bool:
	return mode == "STORY" and story_at.has(id)


func _start_again() -> void:
	var c := _focused_card()
	if c == null or not _under_way(c.char_id):
		return
	story_restarted.emit(c.char_id)
	story_at.erase(c.char_id)
	c.note = ""
	_confirm(c)


func _on_card_tapped(card: FighterCard) -> void:
	if card.has_focus():
		_confirm(card)
	else:
		card.grab_focus()


func _confirm_focused() -> void:
	var c := _focused_card()
	if c:
		_confirm(c)


func _unhandled_input(event: InputEvent) -> void:
	if _done_at >= 0.0:
		return
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_confirm_focused()
		return
	super(event)


func _confirm(card: FighterCard) -> void:
	if _done_at >= 0.0:
		return
	click()
	picks.append(card.char_id)
	if sound:
		sound.say_name(card.char_id)
	if picks.size() == 1:
		if mode == "STORY" or mode == "FIGHT":
			picks.append("")                            # main.gd / the story picks the opponent
			_finish()
		else:
			card.taken = true
			for c in _cards:
				c.cursor_color = P2_COLOR
	else:
		_finish()


func _finish() -> void:
	_set_cards_enabled(false)
	_done_at = t + LOCK_PAUSE


func _set_cards_enabled(on: bool) -> void:
	_pick_btn.visible = on
	for c in _cards:
		c.focus_mode = Control.FOCUS_ALL if on else Control.FOCUS_NONE
		c.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE


func go_back() -> void:
	if _done_at >= 0.0:
		return
	if picks.is_empty():
		super()
		return
	click("menu_back")                                  # undo P1's pick
	var undone: String = picks.pop_back()
	for c in _cards:
		c.taken = false
		c.cursor_color = UiKit.GOLD
		if c.char_id == undone:
			c.grab_focus()


func _process(delta: float) -> void:
	super(delta)
	var focused := _focused_card()
	var going_on := focused != null and _under_way(focused.char_id)
	_again_btn.visible = _pick_btn.visible and going_on
	_pick_btn.text = "GO ON" if going_on else "PICK"
	if _done_at >= 0.0 and t >= _done_at:
		_done_at = INF
		confirmed.emit(picks[0], picks[1])


## The fighter shown on side 0 (P1) or 1 (P2): a confirmed pick or the card under the cursor.
func _shown(side: int) -> String:
	if picks.size() > side:
		return picks[side]
	if picks.size() == side:
		var c := _focused_card()
		return c.char_id if c else ""
	return ""


func _header() -> String:
	if picks.size() >= 2:
		return "GET READY!"
	if picks.size() == 1:
		return "PLAYER 2: PICK YOUR FIGHTER" if mode == "2 PLAYERS" else "PICK YOUR PRACTICE PARTNER"
	return "PLAYER 1: PICK YOUR FIGHTER" if mode == "2 PLAYERS" else "PICK YOUR FIGHTER"


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), UiKit.INK)
	# the two halves tinted in the shown fighters' colours, split by a slanted line
	var mid := size.x * 0.5
	for side: int in [0, 1]:
		var id := _shown(side)
		if id == "":
			continue
		var col := CharacterDB.get_character(id).color("accent", UiKit.GOLD)
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(mid + 40, 0), Vector2(mid - 40, size.y), Vector2(0, size.y)]) \
			if side == 0 else PackedVector2Array([Vector2(mid + 40, 0), Vector2(size.x, 0), Vector2(size.x, size.y),
				Vector2(mid - 40, size.y)])
		draw_colored_polygon(pts, Color(col.darkened(0.6), 0.9))
	draw_line(Vector2(mid + 40, 0), Vector2(mid - 40, size.y), Color(1, 1, 1, 0.25), 3.0)
	draw_set_transform(design_origin)
	UiKit.text(self, _header(), Vector2(0, 52), 36, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1, 8,
		UiKit.font("display"))
	for side: int in [0, 1]:
		_draw_fighter(side)
	if _pick_btn.visible and not _again_btn.visible:
		var tip := "or tap the card again" if DisplayServer.is_touchscreen_available() else "←/→ choose · A / Enter pick · Esc back"
		UiKit.text(self, tip, Vector2(0, 350), 15, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_CENTER, -1, 3)
	draw_set_transform(Vector2.ZERO)


func _draw_fighter(side: int) -> void:
	var id := _shown(side)
	var cx := 300.0 if side == 0 else FT.SCREEN_W - 300.0
	var feet_y := 410.0
	if id == "":
		if side == 1 and mode in ["STORY", "FIGHT"]:
			_draw_opponents(cx, feet_y)
			return
		var waiting := "?" if side == 1 else ""
		UiKit.text(self, waiting, Vector2(cx - 150, feet_y - 80), 160, Color(1, 1, 1, 0.25),
			HORIZONTAL_ALIGNMENT_CENTER, 300, 0, UiKit.font("display"))
		var who := "PLAYER 2" if mode == "2 PLAYERS" else "PARTNER"
		UiKit.text(self, who, Vector2(cx - 150, feet_y + 40), 26, Color(1, 1, 1, 0.4), HORIZONTAL_ALIGNMENT_CENTER, 300)
		return
	var c := CharacterDB.get_character(id)
	var locked := picks.size() > side
	var rig := FighterRig.for_character(id, side + 1)
	draw_set_transform(design_origin + Vector2(cx, feet_y + 4), 0, Vector2(1, 0.22))
	draw_circle(Vector2.ZERO, 70, Color(0, 0, 0, 0.4))
	draw_set_transform(design_origin)
	if rig:
		var s := 290.0 / maxf(1.0, rig.height_px())
		var pose_name := "idle"
		var facing := 1 if side == 0 else -1
		rig.draw_pose(self, RigPoses.loop(pose_name, int(t * 60.0), rig.id), design_origin + Vector2(cx, feet_y), facing,
			Color.WHITE, s)
		draw_set_transform(design_origin)               # draw_pose leaves the canvas transform reset
	var accent := c.color("accent", UiKit.GOLD)
	UiKit.text(self, c.display_name.to_upper(), Vector2(cx - 260, feet_y + 52), 46,
		accent.lightened(0.3) if locked else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 520, 10, UiKit.font("display"))
	UiKit.text(self, c.subtitle, Vector2(cx - 260, feet_y + 82), 20, Color(1, 1, 1, 0.8),
		HORIZONTAL_ALIGNMENT_CENTER, 520, 4)
	var tag := ("P2" if mode == "2 PLAYERS" else "PARTNER") if side == 1 else ("P1" if mode == "2 PLAYERS" else "YOU")
	UiKit.text(self, tag, Vector2(cx - 260, 110), 24, P2_COLOR if side == 1 else UiKit.GOLD,
		HORIZONTAL_ALIGNMENT_CENTER, 520, 5)


## The right half in the one-pick modes. STORY: the hero's seven fights, ticked off as they're won. FIGHT: the
## faces roll like a slot machine (the opponent is a surprise).
func _draw_opponents(cx: float, feet_y: float) -> void:
	var hero := _shown(0)
	if hero == "":
		return
	if mode == "STORY":
		if not Story.has_story(hero):
			return
		var won := int(story_at.get(hero, 0))
		var list := Story.fights(hero)
		UiKit.text(self, "THE STORY SO FAR" if won > 0 else "YOUR STORY", Vector2(cx - 260, 110), 24, P2_COLOR,
			HORIZONTAL_ALIGNMENT_CENTER, 520, 5)
		for i in list.size():
			var pos := Vector2(cx + ((i % 4) - 1.5) * 112.0, 200.0) if i < 4 else Vector2(cx + (i - 5) * 112.0, 330.0)
			_draw_face(str(list[i]["opponent"]), pos, 98.0, Color(0.45, 0.45, 0.45) if i < won else Color.WHITE,
				UiKit.GOLD if i == won else Color(1, 1, 1, 0.5))
			if i < won:
				draw_polyline(PackedVector2Array([pos + Vector2(-26, 4), pos + Vector2(-8, 24), pos + Vector2(28, -24)]),
					UiKit.GOLD, 10.0)
		UiKit.text(self, "FIGHT %d OF %d" % [mini(won + 1, list.size()), list.size()], Vector2(cx - 260, feet_y + 52), 40,
			Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 520, 8, UiKit.font("display"))
		return
	var others := char_ids.filter(func(i: String) -> bool: return i != hero)
	if others.is_empty():
		return
	var id: String = others[int(t * 5.0) % others.size()]
	_draw_face(id, Vector2(cx, 270), 230.0, Color(0.72, 0.72, 0.78), Color.WHITE)
	UiKit.text(self, "?", Vector2(cx - 150, 330), 170, Color(1, 1, 1, 0.92), HORIZONTAL_ALIGNMENT_CENTER, 300, 18,
		UiKit.font("display"))
	UiKit.text(self, "WHO WILL IT BE?", Vector2(cx - 260, feet_y + 52), 34, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER,
		520, 8, UiKit.font("display"))


func _draw_face(id: String, center: Vector2, sz: float, tint: Color, border: Color) -> void:
	var r := Rect2(center - Vector2(sz, sz) / 2.0, Vector2(sz, sz))
	if not _faces.has(id):
		return
	draw_texture_rect(_faces[id], r, false, tint)
	draw_rect(r, border, false, 5.0 if border == UiKit.GOLD else 2.0)
