## Game shell: menus, fight loop, HUD, effects. All drawing is immediate-mode
## (_draw) so the whole presentation lives in a few readable files.
## The simulation (scripts/sim) is stepped from _physics_process at 60 Hz.
##
## Command-line (after `--`):
##   --touch               show touch controls on desktop (mouse emulates touch)
##   --autoplay            skip the menu and start a match (CPU vs CPU unless --mode=0|1)
##   --seed=N              fixed AI seed
##   --screenshot=PATH     save a PNG at frame --shot-frame=N (default 240) and quit
##   --quit-after=N        quit after N physics frames
##   --hitboxes            start with the F1 hitbox overlay on
##   --shot-after-hit=N    with --screenshot: take it N frames after the first hit instead (effects tuning)
##   --all-fighters        list every character JSON, not just the release roster (data/roster.json)
##   --full-meter          both fighters start with a full super meter (for testing supers)
##   --fps                 show the fps meter (always on in mobile debug builds; it also prints to the log)
extends Node2D

enum Screen { SELECT, FIGHT, PAUSED, RESULTS }
const MODES := ["VS CPU", "2 PLAYERS", "CPU VS CPU"]
const KO_SLOWMO_FRAMES := 40     # sim frames shown at 1/3 speed after a knockout
const ROWS := ["fighter", "opponent", "mode", "cpu", "stage"]
const ROW_LABELS := {"fighter": "FIGHTER", "opponent": "OPPONENT", "mode": "MODE", "cpu": "CPU LEVEL", "stage": "STAGE"}

var screen: int = Screen.SELECT
var font: Font
var tick := 0

# menu state
var char_ids: Array = []
var row := 0
var sel := {"fighter": 0, "opponent": 0, "mode": 0, "cpu": 0, "stage": 0}
## Adaptive CPU across matches (VS CPU): the skill the next match starts at; NAN = start at the menu's level.
## Changing CPU LEVEL in the menu starts over. Within a match MatchSim.adaptive_cpu moves it round by round.
var session_skill := NAN
var pause_idx := 0
var results_idx := 0
var _zones: Array = []          # [Rect2, Callable] rebuilt every frame for mouse/touch

# match state
var sim: MatchSim
var stages: Array[StageArt] = []
var stage: StageArt = null
var sparks: Array[Dictionary] = []
var shake := 0.0
var flash := 0.0               # full-screen white flash (KO), fades every frame
var dim := 0.0                 # background darkening while a super starts
## Hit spark size, lifetime and screen shake per tier (SoundDirector.hit_tier): light, medium, heavy.
const HIT_FX := [{"size": 26.0, "life": 9, "shake": 3.0}, {"size": 36.0, "life": 11, "shake": 6.0},
	{"size": 54.0, "life": 15, "shake": 10.0}]
var debug_overlay := false
var touch: TouchControls
var sound: SoundDirector
var adv_meter := AdvantageMeter.new()
var hype := Hype.new()           # praise words, taunt bubbles, super banner (data/hype.json)
var ghosts := {}                 # FighterSim -> afterimages [{pose, pos, facing}] behind specials and dashes
var swings := {}                 # FighterSim -> recent weapon positions [[grip, tip], ...] for the swing smear
var _super_slow := 0             # sim frames left of the super's slow motion
const SUPER_SLOWMO_FRAMES := 24
var _slowmo_skip := 0          # KO slow motion: physics frames left to hold before the next sim step
var preview: Dictionary = {}     # char id -> FighterSim used for menu previews

# command line
var args := {}

# drawing: the world (stage, fighters, sparks) is drawn by a child node whose transform is the camera; the HUD and
# menus are drawn by this node in the 1200x700 design space, centred on wider/taller screens (stretch aspect expand).
var cv: CanvasItem = self        # the canvas the draw helpers draw on (the world node while it draws)
var world: WorldView
var cam_zoom := 1.0
var cam_pos := Vector2.ZERO      # the world point at the viewport's top-left corner
const CAM_MAX_ZOOM := 2.2        # close fighters ~40 % of the screen height (the rigs are ~120 world px tall)
const CAM_SIDE_ROOM := 360.0     # world width kept around the two fighters
const CAM_HUD_ROOM := 115.0      # screen height kept free for the HUD above the highest fighter
const CAM_GROUND_ROOM := 70.0    # screen height of floor below the ground line
const FIGHTER_TOP := 235.0       # how far a drawn fighter reaches above its feet (rigs are taller than hurtboxes)
const CAM_EASE := 0.12


## The fight world: drawn behind the HUD, moved and scaled as the camera.
class WorldView extends Node2D:
	var main: Node
	func _draw() -> void:
		main.cv = self
		main._draw_world()
		main.cv = main

# fps meter: render frames per second and the slowest frame over each FPS_WINDOW seconds
const FPS_WINDOW := 5.0
var show_fps := false
var _fps_time := 0.0
var _fps_frames := 0
var _fps_worst := 0.0
var fps_text := ""


func _ready() -> void:
	GameInput.ensure_actions()
	font = ThemeDB.fallback_font
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	char_ids = CharacterDB.selectable_ids(args.has("all-fighters"))
	stages = StageArt.list()
	for id in char_ids:
		var f := FighterSim.new(CharacterDB.get_character(id), 0, 1)
		preview[id] = f

	world = WorldView.new()
	world.main = self
	world.show_behind_parent = true
	world.visible = false
	add_child(world)
	sound = SoundDirector.new()
	add_child(sound)
	sound.play_music("menu")
	var layer := CanvasLayer.new()
	add_child(layer)
	touch = TouchControls.new()
	layer.add_child(touch)
	var want_touch := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or args.has("touch")
	if args.has("touch"):
		Input.emulate_touch_from_mouse = true
	touch.set_meta("enabled", want_touch)
	touch.visible = false

	debug_overlay = args.has("hitboxes")
	show_fps = args.has("fps") or (OS.has_feature("mobile") and OS.is_debug_build())
	if args.has("autoplay"):
		sel["mode"] = int(args.get("mode", "2"))
		sel["cpu"] = 2
		start_match()


# ---------------------------------------------------------------------------
# flow
# ---------------------------------------------------------------------------
func start_match() -> void:
	sound.play("menu_select")
	var p1_id: String = args.get("p1", char_ids[sel["fighter"]])
	var p2_id: String
	if args.has("p2"):
		p2_id = args["p2"]
	elif sel["opponent"] == 0:
		var others := char_ids.filter(func(i): return i != p1_id)
		p2_id = others.pick_random() if not others.is_empty() else p1_id
	else:
		p2_id = char_ids[sel["opponent"] - 1]
	sim = MatchSim.new(CharacterDB.get_character(p1_id), CharacterDB.get_character(p2_id))
	var diff: String = AIController.DIFFICULTY_ORDER[sel["cpu"]]
	var seed_value := int(args.get("seed", "-1"))
	match MODES[sel["mode"]]:
		"VS CPU":
			sim.ai2 = AIController.new(sim.f2.character, diff, seed_value)
			if not is_nan(session_skill):
				sim.ai2.set_skill(session_skill)
			sim.adaptive_cpu = true
		"CPU VS CPU":
			sim.ai1 = AIController.new(sim.f1.character, diff, seed_value)
			sim.ai2 = AIController.new(sim.f2.character, diff, seed_value + 1 if seed_value >= 0 else -1)
	# humans play with the simple controls; the CPU keeps the classic inputs (same moves)
	sim.f1.simple_controls = sim.ai1 == null
	sim.f2.simple_controls = sim.ai2 == null
	if args.has("full-meter"):
		sim.f1.super_meter = FT.MAX_SUPER_METER
		sim.f2.super_meter = FT.MAX_SUPER_METER
	stage = null
	if sel["stage"] > 0 and sel["stage"] - 1 < stages.size():
		stage = stages[sel["stage"] - 1]
	elif sel["stage"] == 0 and not stages.is_empty() and args.has("autoplay"):
		stage = stages[0]
	sparks.clear()
	ghosts.clear()
	hype.reset()
	_super_slow = 0
	sound.reset()
	adv_meter.reset()
	sound.play_fight_music(stage.id if stage else "", p1_id + p2_id)
	_slowmo_skip = 0
	screen = Screen.FIGHT
	_update_camera(true)
	touch.visible = touch.get_meta("enabled") and sim.ai1 == null


static func super_ready(f: FighterSim) -> bool:
	for sp in f.character.specials:
		if sp.is_super and f.super_meter >= sp.meter_cost:
			return true
	return false


func rematch() -> void:
	start_match()


func to_select() -> void:
	sim = null
	sound.set_paused(false)
	sound.play_music("menu")
	screen = Screen.SELECT
	touch.visible = false
	touch.release_all()


# ---------------------------------------------------------------------------
# loop
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	_fps_time += delta
	_fps_frames += 1
	_fps_worst = maxf(_fps_worst, delta)
	if _fps_time >= FPS_WINDOW:
		fps_text = "%.1f fps  worst %.1f ms" % [_fps_frames / _fps_time, _fps_worst * 1000.0]
		if show_fps:
			print("FPS %s  screen=%d" % [fps_text, screen])
		_fps_time = 0.0
		_fps_frames = 0
		_fps_worst = 0.0


func _physics_process(_delta: float) -> void:
	tick += 1
	if screen == Screen.FIGHT:
		_step_fight()
	if args.has("screenshot") and tick == _shot_tick():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args["screenshot"])
		get_tree().quit()
	if args.has("quit-after") and tick >= int(args["quit-after"]):
		get_tree().quit()
	_update_camera()
	queue_redraw()
	world.visible = sim != null and screen != Screen.SELECT
	world.queue_redraw()


## Centres the 1200x700 design on the screen and moves the camera: it follows the two fighters and zooms in
## (up to CAM_MAX_ZOOM) when they're close, backs off when they're far apart or high up, never shows past
## the stage, and punches in on a knockout or a super. View only: the sim never sees any of this.
func _update_camera(snap := false) -> void:
	var vs := get_viewport_rect().size
	position = ((vs - Vector2(FT.SCREEN_W, FT.SCREEN_H)) / 2.0).floor()
	if sim == null:
		return
	var zmin := maxf(vs.x / FT.SCREEN_W, vs.y / FT.SCREEN_H)     # the stage always fills the screen
	var a := sim.f1
	var b := sim.f2
	var focus := (a.pos_x + b.pos_x) / 2.0
	var gap := absf(a.pos_x - b.pos_x)
	var top := minf(a.pos_y, b.pos_y) - FIGHTER_TOP
	var ground_screen := vs.y - CAM_GROUND_ROOM
	var z := minf(vs.x / (gap + CAM_SIDE_ROOM), maxf(CAM_MAX_ZOOM, zmin))
	z = minf(z, (ground_screen - CAM_HUD_ROOM) / maxf(FT.GROUND_Y - top, 1.0))
	# punch in: the KO (on the loser) and a super's start (on the attacker)
	if sim.phase == MatchSim.Phase.OUTRO and sim.round_end_reason == "ko" \
			and sim.phase_timer > FT.ROUND_OUTRO_FRAMES - KO_SLOWMO_FRAMES - 20 and sim.round_winner > 0:
		var loser := sim.f2 if sim.round_winner == 1 else sim.f1
		focus = lerpf(focus, loser.pos_x, 0.6)
		z *= 1.25
	else:
		for f in sim.fighters():
			if f.in_attack and f.current_attack and f.current_attack.move_type == FT.MoveType.SUPER \
					and f.state == FT.State.ATTACK_STARTUP:
				focus = lerpf(focus, f.pos_x, 0.5)
				z *= 1.15
	z = clampf(z, zmin, maxf(CAM_MAX_ZOOM * 1.25, zmin))
	var k := 1.0 if snap else CAM_EASE
	cam_zoom = lerpf(cam_zoom, z, k)
	var view := vs / cam_zoom
	var want := Vector2(focus - view.x / 2.0,
		minf(FT.GROUND_Y - ground_screen / cam_zoom, top - CAM_HUD_ROOM / cam_zoom))
	cam_pos = cam_pos.lerp(want, k)
	cam_pos.x = clampf(cam_pos.x, 0.0, FT.SCREEN_W - view.x)
	cam_pos.y = clampf(cam_pos.y, 0.0, FT.SCREEN_H - view.y)
	world.transform = Transform2D(0.0, Vector2(cam_zoom, cam_zoom), 0.0, -cam_pos * cam_zoom - position)


var _first_hit_tick := -1

func _shot_tick() -> int:
	if args.has("shot-after-hit"):
		return _first_hit_tick + int(args["shot-after-hit"]) if _first_hit_tick >= 0 else -1
	return int(args.get("shot-frame", "240"))


func _step_fight() -> void:
	if touch.pause_pressed:
		touch.pause_pressed = false
		_pause()
		return
	touch.super_ready = super_ready(sim.f1)
	hype.tick()
	var i1 := GameInput.read(1, touch)
	var i2 := GameInput.read(2)
	# KO slow motion: for the first frames after a knockout the sim only steps every third physics frame
	# (view pacing only: the sim itself still runs frame by frame, so nothing about the result changes)
	if _slowmo_skip > 0:
		_slowmo_skip -= 1
		_tick_effects()
		return
	var was_fighting := sim.phase == MatchSim.Phase.FIGHT
	sim.step(i1, i2)
	sound.observe(sim)
	if hype.observe(sim):
		_super_slow = SUPER_SLOWMO_FRAMES
	_record_ghosts()
	_record_swings()
	for f in sim.fighters():
		if f.state == FT.State.ATTACK_STARTUP and f.current_attack and f.current_attack.move_type == FT.MoveType.SUPER:
			dim = 0.55
	adv_meter.observe(sim)
	for f in sim.fighters():
		for e in f.events:
			_spawn_effect(e, f)
	if sim.phase == MatchSim.Phase.OUTRO and sim.round_end_reason == "ko" \
			and sim.phase_timer > FT.ROUND_OUTRO_FRAMES - KO_SLOWMO_FRAMES:
		if was_fighting:
			shake = maxf(shake, 14.0)
			flash = 0.6
		_slowmo_skip = 2
	if _super_slow > 0:
		_super_slow -= 1
		_slowmo_skip = maxi(_slowmo_skip, 1)      # the super's start plays at half speed
	if sim.phase == MatchSim.Phase.MATCH_OVER:
		_adapt_session()
		screen = Screen.RESULTS
		results_idx = 0
		touch.visible = false
		touch.release_all()
	_tick_effects()


## After a VS CPU match: a lost match makes the next one easier still; a clean 2-0 win a little harder.
## Never more than one level above the level picked in the menu.
func _adapt_session() -> void:
	if sim.ai2 == null or sim.ai1 != null:
		return
	var s := sim.ai2.skill
	if sim.match_winner == 2:
		s -= 0.5
	elif sim.match_winner == 1 and sim.p2_score == 0:
		s += 0.25
	session_skill = clampf(s, AIController.SKILL_MIN, float(sel["cpu"]) + 1.0)


## Afterimages: while a fighter does a special, a super or a dash, every other frame leaves a fading copy behind.
func _record_ghosts() -> void:
	for f in sim.fighters():
		var rig := FighterRig.for_character(f.character.id)
		var sprites: SpriteSet = SpriteSet.for_character(f.character.id) if _draws_sprites(f) else null
		if rig == null and sprites == null:
			continue
		var trail: Array = ghosts.get(f, [])
		var showy := f.state == FT.State.DASH_FORWARD or f.state == FT.State.DASH_BACKWARD \
			or (f.in_attack and f.current_attack != null and f.current_attack.is_special())
		if sim.frame % 2 == 0:
			if showy:
				var g := {"pos": Vector2(f.pos_x, f.pos_y), "facing": f.facing}
				if sprites:
					g["tex"] = sprites.pick(f, tick)
				else:
					var pose := RigPoses.pose_for(f, rig.id, _pose_context(f))
					rig.add_cloth_sway(pose, f)
					g["pose"] = pose
				if g.has("pose") or g["tex"] != null:
					trail.append(g)
				if trail.size() > 4:
					trail.pop_front()
			elif not trail.is_empty():
				trail.pop_front()
		ghosts[f] = trail


## Swing smear: while a weapon fighter attacks, keep the weapon's last few positions (view only, like the ghosts).
func _record_swings() -> void:
	for f in sim.fighters():
		var rig: FighterRig = null if _draws_sprites(f) else FighterRig.for_character(f.character.id)
		var trail: Array = swings.get(f, [])
		if rig == null or rig.weapon < 0 or not f.in_attack:
			trail.clear()
		elif f.hitstop_frames <= 0:
			var ends := rig.weapon_ends(RigPoses.pose_for(f, rig.id, _pose_context(f)), Vector2(f.pos_x, f.pos_y), f.facing)
			trail.append(ends)
			if trail.size() > 5:
				trail.pop_front()
		swings[f] = trail


## The smear itself: a band swept between consecutive weapon positions, fading toward the oldest. Only drawn where
## the tip moved fast, so a held pose doesn't leave a band.
func _draw_swing(f: FighterSim) -> void:
	var trail: Array = swings.get(f, [])
	if trail.size() < 2:
		return
	var col := f.character.color("accent", Color.WHITE).lightened(0.55)
	for i in range(1, trail.size()):
		var a: Array = trail[i - 1]
		var b: Array = trail[i]
		if a[1].distance_to(b[1]) < 9.0:
			continue
		var alpha := 0.55 * float(i) / (trail.size() - 1)
		# from 40 % along the weapon to its tip: the fast part of the swing
		var a0: Vector2 = a[0].lerp(a[1], 0.4)
		var b0: Vector2 = b[0].lerp(b[1], 0.4)
		var pts := PackedVector2Array([a0, a[1], b[1], b0])
		var cols := PackedColorArray([Color(col, 0.0), Color(col, alpha), Color(Color.WHITE, alpha), Color(col, 0.0)])
		cv.draw_polygon(pts, cols)


func _tick_effects() -> void:
	for s in sparks:
		s["t"] += 1
	sparks = sparks.filter(func(s): return s["t"] < s["life"])
	shake *= 0.85
	flash = maxf(0.0, flash - 0.05)
	dim = maxf(0.0, dim - 0.04)


func _spawn_effect(e: Dictionary, victim: FighterSim) -> void:
	var pos := Vector2(e["x"], e["y"])
	match e["type"]:
		"hit":
			if _first_hit_tick < 0: _first_hit_tick = tick
			var fx: Dictionary = HIT_FX[SoundDirector.hit_tier(e)]
			pos.x -= _away_from_attacker(victim) * victim.character.width * 0.4   # the side that got hit
			var attacker := sim.f2 if victim == sim.f1 else sim.f1
			var spark_col := Color("#ffd23f")
			if attacker.current_attack and attacker.current_attack.is_special():
				spark_col = attacker.character.color("accent", spark_col).lightened(0.25)   # specials in the fighter's colour
			elif e.get("heavy", false):
				spark_col = Color("#fff1b8")
			sparks.append({"pos": pos, "t": 0, "life": fx["life"], "color": spark_col,
				"size": fx["size"], "kind": "burst", "dir": _away_from_attacker(victim)})
			sparks.append({"pos": pos + Vector2(0, -40), "t": 0, "life": 40, "color": Color.WHITE,
				"text": str(e["damage"]), "kind": "text"})
			shake = maxf(shake, fx["shake"])
		"block":
			sparks.append({"pos": pos, "t": 0, "life": 10, "color": Color("#7fc8ff"), "size": 26.0, "kind": "ring"})
			sparks.append({"pos": pos, "t": 0, "life": 8, "color": Color("#cfeaff"), "size": 22.0, "kind": "burst",
				"dir": -_away_from_attacker(victim)})
		"parry":
			# the parrier (`victim` = who received the attack) flashes a ring of her colour
			var c := victim.character.color("accent", Color.WHITE).lightened(0.3)
			sparks.append({"pos": pos, "t": 0, "life": 16, "color": c, "size": 46.0, "kind": "ring"})
			sparks.append({"pos": pos, "t": 0, "life": 22, "color": Color.WHITE, "size": 70.0, "kind": "ring"})
			sparks.append({"pos": pos, "t": 0, "life": 12, "color": c, "size": 40.0, "kind": "burst",
				"dir": -_away_from_attacker(victim)})
			shake = maxf(shake, 5.0)
			flash = maxf(flash, 0.25)
		"armor":
			sparks.append({"pos": pos, "t": 0, "life": 12, "color": victim.character.color("accent"),
				"size": 40.0, "kind": "ring"})
			shake = maxf(shake, 3.0)


## +1 if the hit pushes the victim to the right, -1 to the left.
func _away_from_attacker(victim: FighterSim) -> float:
	var other := sim.f2 if victim == sim.f1 else sim.f1
	return 1.0 if victim.pos_x >= other.pos_x else -1.0


func _notification(what: int) -> void:
	# Android back button / desktop close request
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		match screen:
			Screen.FIGHT: _pause()
			Screen.PAUSED: _resume()
			Screen.RESULTS: to_select()
			Screen.SELECT: get_tree().quit()


func _pause() -> void:
	screen = Screen.PAUSED
	sound.set_paused(true)
	sound.play("menu_back")
	pause_idx = 0
	touch.release_all()


func _resume() -> void:
	screen = Screen.FIGHT
	sound.set_paused(false)
	sound.play("menu_select")


# ---------------------------------------------------------------------------
# menu input
# ---------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_overlay"):
		debug_overlay = not debug_overlay
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var p := get_local_mouse_position()
		for z in _zones:
			if (z[0] as Rect2).has_point(p):
				(z[1] as Callable).call()
				return
		return
	var up := _pressed(event, "up")
	var down := _pressed(event, "down")
	var left := _pressed(event, "left")
	var right := _pressed(event, "right")
	var ok := event.is_action_pressed("ui_accept") or _pressed(event, "punch")
	var back := event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")
	match screen:
		Screen.SELECT:
			if up or down: sound.play("menu_move", -4.0, 0.0)
			if up: row = wrapi(row - 1, 0, ROWS.size() + 1)
			elif down: row = wrapi(row + 1, 0, ROWS.size() + 1)
			elif left and row < ROWS.size(): _change(ROWS[row], -1)
			elif right and row < ROWS.size(): _change(ROWS[row], 1)
			elif ok: start_match()
			elif back and event.is_action_pressed("pause"): get_tree().quit()
		Screen.FIGHT:
			if back: _pause()
		Screen.PAUSED:
			if up or down:
				pause_idx = 1 - pause_idx
				sound.play("menu_move", -4.0, 0.0)
			elif ok: _resume() if pause_idx == 0 else to_select()
			elif back: _resume()
		Screen.RESULTS:
			if left or right or up or down:
				results_idx = 1 - results_idx
				sound.play("menu_move", -4.0, 0.0)
			elif ok: rematch() if results_idx == 0 else to_select()
			elif back: to_select()


func _pressed(event: InputEvent, b: String) -> bool:
	return event.is_action_pressed(GameInput.action(1, b)) or event.is_action_pressed(GameInput.action(2, b))


func _option_count(r: String) -> int:
	match r:
		"fighter": return char_ids.size()
		"opponent": return char_ids.size() + 1
		"mode": return MODES.size()
		"cpu": return AIController.DIFFICULTY_ORDER.size()
		"stage": return stages.size() + 1
	return 1


func _change(r: String, d: int) -> void:
	sel[r] = wrapi(sel[r] + d, 0, _option_count(r))
	if r == "cpu":
		session_skill = NAN
	sound.play("menu_move", -4.0, 0.0)


func _option_text(r: String) -> String:
	var v: int = sel[r]
	match r:
		"fighter": return CharacterDB.get_character(char_ids[v]).display_name.to_upper()
		"opponent": return "RANDOM" if v == 0 else CharacterDB.get_character(char_ids[v - 1]).display_name.to_upper()
		"mode": return MODES[v]
		"cpu": return AIController.DIFFICULTY_ORDER[v]
		"stage": return "BASIC ARENA" if v == 0 else stages[v - 1].display_name.to_upper()
	return ""


# ---------------------------------------------------------------------------
# drawing
# ---------------------------------------------------------------------------
func _draw() -> void:
	_zones.clear()
	match screen:
		Screen.SELECT:
			_draw_select()
		Screen.FIGHT, Screen.PAUSED, Screen.RESULTS:
			_draw_fight()
			if screen == Screen.PAUSED:
				_draw_menu_overlay("PAUSED", ["RESUME", "CHARACTER SELECT"], pause_idx,
					[_resume, to_select])
			elif screen == Screen.RESULTS:
				var w := sim.match_winner
				var title := "DRAW"
				if w > 0:
					var wf := sim.f1 if w == 1 else sim.f2
					title = "%s WINS" % wf.character.display_name.to_upper()
				_draw_menu_overlay(title, ["REMATCH", "CHARACTER SELECT"], results_idx, [rematch, to_select],
					"%d - %d" % [sim.p1_score, sim.p2_score])


func _text(s: String, pos: Vector2, size: int, color := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT,
		width := -1.0, outline := 0) -> void:
	if align == HORIZONTAL_ALIGNMENT_CENTER and width < 0:
		width = float(FT.SCREEN_W)   # centre on the screen
		pos.x = 0.0
	if outline > 0:
		cv.draw_string_outline(font, pos, s, align, width, size, outline, Color(0, 0, 0, 0.85))
	cv.draw_string(font, pos, s, align, width, size, color)


func _draw_background() -> void:
	if stage and not stage.layers.is_empty():
		for t in stage.layers:
			cv.draw_texture_rect(t, Rect2(0, 0, FT.SCREEN_W, FT.SCREEN_H), false)
		return
	# procedural "basic arena" (used when no generated stage is selected)
	var top := Color("#1b1d2e")
	var bot := Color("#3a2f4f")
	for i in 14:
		var y := i * FT.GROUND_Y / 14.0
		cv.draw_rect(Rect2(0, y, FT.SCREEN_W, FT.GROUND_Y / 14.0 + 1), top.lerp(bot, i / 13.0))
	for x in range(0, FT.SCREEN_W, 80):
		cv.draw_line(Vector2(x, 0), Vector2(x, FT.GROUND_Y), Color(1, 1, 1, 0.04), 1.0)
	cv.draw_rect(Rect2(0, FT.GROUND_Y, FT.SCREEN_W, FT.SCREEN_H - FT.GROUND_Y), Color("#5b4636"))
	for i in 8:
		cv.draw_line(Vector2(600, FT.GROUND_Y), Vector2(-600 + i * 343, FT.SCREEN_H), Color(0, 0, 0, 0.15), 2.0)
	cv.draw_line(Vector2(0, FT.GROUND_Y), Vector2(FT.SCREEN_W, FT.GROUND_Y), Color("#c8b48c"), 3.0)


func _draw_fighter(f: FighterSim, rx: float) -> void:
	# art fallback order: cutout rig -> generated sprites -> procedural placeholder
	var sprites := SpriteSet.for_character(f.character.id)
	var rig: FighterRig = null if _draws_sprites(f) else FighterRig.for_character(f.character.id)
	if rig:
		cv.draw_set_transform(Vector2(rx, FT.GROUND_Y + 2), 0, Vector2(1, 0.25))
		cv.draw_circle(Vector2.ZERO, f.character.width * 0.7, Color(0, 0, 0, 0.35))
		cv.draw_set_transform(Vector2.ZERO)
		var ctx := _pose_context(f)
		var props: Dictionary = RigPoses.library(rig.id)["props"]
		if f.projectile_active and props.has("projectile"):
			ctx["hide"] = [props["projectile"]]          # it's in the air, not on the hip
		rig.draw(cv, f, rx, ctx)
		return
	var tex: Texture2D = sprites.pick(f, tick) if sprites else null
	if tex == null:
		FighterDrawer.draw(cv, f, tick, rx)
		return
	# shadow
	cv.draw_set_transform(Vector2(rx, FT.GROUND_Y + 2), 0, Vector2(1, 0.25))
	cv.draw_circle(Vector2.ZERO, f.character.width * 0.7, Color(0, 0, 0, 0.35))
	var tint := FighterDrawer.body_tint(f, Color.WHITE)
	cv.draw_set_transform(Vector2(rx, f.pos_y), 0, Vector2(sprites.scale * f.facing, sprites.scale))
	cv.draw_texture(tex, -sprites.anchor * tex.get_size(), tint)
	cv.draw_set_transform(Vector2.ZERO)


## True if this fighter is drawn from its sprite set instead of the cutout rig. A manifest with "prefer_over_rig"
## (Phase 2R pilot) skips the rig; --sprites=1|2|both forces sprites on that side, --sprites=none forces the rig
## everywhere (side-by-side comparisons).
func _draws_sprites(f: FighterSim) -> bool:
	var sprites := SpriteSet.for_character(f.character.id)
	if sprites == null:
		return false
	if not args.has("sprites"):
		return sprites.prefer_over_rig
	return args["sprites"] in ["1" if f == sim.f1 else "2", "both"]


func _draw_ghosts(f: FighterSim) -> void:
	var trail: Array = ghosts.get(f, [])
	if trail.is_empty():
		return
	var col := f.character.color("accent", Color.WHITE).lightened(0.3)
	for i in trail.size():
		var g: Dictionary = trail[i]
		var c := Color(col, 0.10 + 0.07 * i)
		if g.has("tex"):        # sprite frame (Phase 2R)
			var sprites := SpriteSet.for_character(f.character.id)
			var tex: Texture2D = g["tex"]
			cv.draw_set_transform(g["pos"], 0, Vector2(sprites.scale * g["facing"], sprites.scale))
			cv.draw_texture(tex, -sprites.anchor * tex.get_size(), c)
			cv.draw_set_transform(Vector2.ZERO)
		else:
			FighterRig.for_character(f.character.id).draw_pose(cv, g["pose"], g["pos"], g["facing"], c)


## Round intro / result for the rig's intro, victory and defeat poses.
func _pose_context(f: FighterSim) -> Dictionary:
	match sim.phase:
		MatchSim.Phase.INTRO:
			return {"intro": FT.ROUND_INTRO_FRAMES - sim.phase_timer}
		MatchSim.Phase.OUTRO, MatchSim.Phase.MATCH_OVER:
			if sim.round_winner == 0:
				return {}
			var me := 1 if f == sim.f1 else 2
			return {"result": "win" if sim.round_winner == me else "lose", "t": tick}
	return {}


func _draw_projectiles() -> void:
	for p in sim.projectiles:
		# a rig prop thrown as the projectile (data/poses/<rig>.json "props": {"projectile": part, "tether": bool})
		var rig := FighterRig.for_character(p.owner.character.id)
		if rig:
			var props: Dictionary = RigPoses.library(rig.id)["props"]
			if props.has("wave"):    # a breaking wave rolling along the ground ("wave": {"color", "height"})
				_draw_wave(p, props["wave"])
				continue
			if props.has("ball"):    # a small ball with a motion trail ("ball": {"radius", "color"})
				var spec: Dictionary = props["ball"]
				var rad := float(spec.get("radius", 7))
				var col := Color(str(spec.get("color", "#141414")))
				for k in range(4, 0, -1):
					var back := Vector2(p.pos_x - p.vel_x * k * 0.9, p.pos_y)
					cv.draw_circle(back, rad * (1.0 - k * 0.15), Color(1, 1, 1, 0.10 * (5 - k)))
				cv.draw_circle(Vector2(p.pos_x, p.pos_y), rad + 1.5, Color(1, 1, 1, 0.85))
				cv.draw_circle(Vector2(p.pos_x, p.pos_y), rad, col)
				cv.draw_circle(Vector2(p.pos_x - rad * 0.35, p.pos_y - rad * 0.35), rad * 0.3, Color(1, 1, 1, 0.5))
				continue
			if props.has("projectile"):
				var at := Vector2(p.pos_x, p.pos_y)
				if props.get("tether", false):
					var o := p.owner
					var hand := rig.joint_world(RigPoses.pose_for(o, rig.id), "near_hand", Vector2(o.pos_x, o.pos_y), o.facing)
					var ends := rig.weapon_ends(RigPoses.pose_for(o, rig.id), Vector2(o.pos_x, o.pos_y), o.facing)
					if not ends.is_empty():
						hand = ends[1]                # the kite string runs from the pole's tip
					var sag := Vector2(0, minf(40.0, absf(at.x - hand.x) * 0.08))
					cv.draw_polyline(PackedVector2Array([hand, (hand + at) / 2 + sag, at]), Color(1, 1, 1, 0.75), 1.5, true)
				if rig.draw_part(cv, str(props["projectile"]), at, p.age * 0.45, int(signf(p.vel_x)), 1.6):
					continue
		var sprites := SpriteSet.for_character(p.owner.character.id)
		var tex: Texture2D = null
		if sprites:
			tex = sprites.pick_named("projectile:" + p.attack.id, p.age)
			if tex == sprites.pick_named("idle", p.age):
				tex = sprites.pick_named("projectile", p.age)
				if tex == sprites.pick_named("idle", p.age):
					tex = null
		if tex:
			var dir := signf(p.vel_x)
			cv.draw_set_transform(Vector2(p.pos_x, p.pos_y), 0, Vector2(sprites.scale * dir, sprites.scale))
			cv.draw_texture(tex, -tex.get_size() / 2)
			cv.draw_set_transform(Vector2.ZERO)
		else:
			var c := p.owner.character.color("accent", Color.CYAN)
			var pulse := 1.0 + sin(p.age * 0.5) * 0.15
			cv.draw_circle(Vector2(p.pos_x, p.pos_y), 24 * pulse, Color(c, 0.35))
			cv.draw_circle(Vector2(p.pos_x, p.pos_y), 15 * pulse, c)
			cv.draw_circle(Vector2(p.pos_x, p.pos_y), 7, Color.WHITE)


## Crashing Wave: a curling crest, foam on its lip and spray behind, in the fighter's sea colour.
func _draw_wave(p: ProjectileSim, spec: Dictionary) -> void:
	var col := Color(str(spec.get("color", "#22d3c5")))
	var h := float(spec.get("height", 64))
	var dir := signf(p.vel_x) if p.vel_x != 0.0 else 1.0
	var base := Vector2(p.pos_x, FT.GROUND_Y)
	var surge := 1.0 + 0.08 * sin(p.age * 0.6)
	var pts := PackedVector2Array()
	for i in 13:                                  # back slope up to the crest, then the curl down the front
		var u := i / 12.0
		var x := lerpf(-70.0, 22.0, u)
		var y := -h * surge * pow(sin(u * PI * 0.62), 1.4)
		pts.append(base + Vector2(x * dir, y))
	pts.append(base + Vector2(34.0 * dir, -h * 0.55 * surge))
	pts.append(base + Vector2(26.0 * dir, -h * 0.25))
	pts.append(base + Vector2(14.0 * dir, 0))
	cv.draw_colored_polygon(pts, Color(col, 0.82))
	cv.draw_polyline(pts, col.lightened(0.45), 3.0, true)
	for k in 6:                                   # foam on the lip
		var u := (k + 0.5) / 6.0
		var at := base + Vector2(lerpf(-10.0, 30.0, u) * dir, -h * surge * (0.95 - 0.5 * u * u))
		cv.draw_circle(at, 5.0 - k * 0.5, Color(1, 1, 1, 0.85))
	for k in 5:                                   # spray thrown up behind
		var ph := fmod(p.age * 0.13 + k * 0.37, 1.0)
		cv.draw_circle(base + Vector2((-40.0 - 50.0 * ph) * dir, -h * (0.3 + 0.7 * ph)), 3.5 * (1.0 - ph),
			Color(col.lightened(0.5), 0.8 * (1.0 - ph)))


func _draw_fight() -> void:
	if flash > 0.0:
		cv.draw_rect(Rect2(-position, get_viewport_rect().size), Color(1, 1, 1, flash))
	_draw_hud()
	hype.draw(self, world.transform)
	if show_fps and fps_text != "":
		_text(fps_text, Vector2(8, FT.SCREEN_H - 8), 14, Color(1, 1, 0.6), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 3)


## Stage, fighters, projectiles, sparks and the debug overlay, in world coordinates (drawn by `world`).
func _draw_world() -> void:
	var off := Vector2(randf_range(-shake, shake), randf_range(-shake, shake)) if shake > 0.5 else Vector2.ZERO
	cv.draw_set_transform(off)
	_draw_background()
	if dim > 0.0:
		cv.draw_rect(Rect2(-50, -50, 1300, 800), Color(0.05, 0.0, 0.1, dim))
	# draw the attacker on top
	var order: Array[FighterSim] = [sim.f1, sim.f2]
	if sim.f1.in_attack and not sim.f2.in_attack:
		order = [sim.f2, sim.f1]
	for f in order:
		_draw_ghosts(f)
		cv.draw_set_transform(off)
		_draw_swing(f)
	for f in order:
		_draw_fighter(f, f.pos_x + f.shake_x)
		cv.draw_set_transform(off)
	_draw_projectiles()
	for s in sparks:
		var k: float = s["t"] / float(s["life"])
		match s["kind"]:
			"burst":
				# streaks fly mostly away from the attacker (the hit's direction), longest straight along it
				var dir: float = s.get("dir", 1.0)
				var size: float = s["size"]
				for i in 9:
					var spread := (i - 4) / 4.0                      # -1 .. 1
					var ang: float = spread * 1.1 + (0.0 if dir > 0 else PI)
					var reach: float = size * (0.5 + 1.2 * k) * (1.0 - 0.45 * absf(spread))
					var from: Vector2 = s["pos"] + Vector2.from_angle(ang) * size * k * 0.4
					cv.draw_line(from, s["pos"] + Vector2.from_angle(ang) * reach, Color(s["color"], 1.0 - k),
						maxf(1.5, 5.0 * (1.0 - k)))
				# a few short streaks backwards so it reads as an impact, not a jet
				for i in 3:
					var ang2: float = (i - 1) * 0.6 + (PI if dir > 0 else 0.0)
					cv.draw_line(s["pos"], s["pos"] + Vector2.from_angle(ang2) * size * 0.45 * (1.0 - k),
						Color(s["color"], 0.8 * (1.0 - k)), 3.0)
				cv.draw_circle(s["pos"], size * 0.28 * (1.0 - k), Color(1, 1, 1, 0.85 * (1.0 - k)))
			"ring":
				cv.draw_arc(s["pos"], s["size"] * (0.4 + k), 0, TAU, 24, Color(s["color"], 1.0 - k), 5.0)
			"text":
				_text(s["text"], s["pos"] + Vector2(-30, -k * 40), 26, Color(s["color"], 1.0 - k),
					HORIZONTAL_ALIGNMENT_CENTER, 60, 4)
	if debug_overlay:
		_draw_debug()
	cv.draw_set_transform(Vector2.ZERO)


func _draw_debug() -> void:
	for f in sim.fighters():
		for hb in f.hurtboxes:
			cv.draw_rect(hb.to_rect(), Color(0.2, 0.5, 1, 0.8), false, 1.5)
		if f.pushbox:
			cv.draw_rect(f.pushbox.to_rect(), Color(0.2, 1, 0.3, 0.5), false, 1.0)
		if f.active_hitbox:
			cv.draw_rect(f.active_hitbox.to_rect(), Color(1, 0.2, 0.2, 0.45))
		var label := FT.state_name(f.state)
		if f.current_attack:
			label += " %s f%d" % [f.current_attack.id, f.attack_frame]
		_text(label, Vector2(f.pos_x - 100, f.pos_y + 40), 14, Color.YELLOW, HORIZONTAL_ALIGNMENT_CENTER, 200, 3)
		var shown: Dictionary = adv_meter.shown[0 if f == sim.f1 else 1]
		if not shown.is_empty():   # measured, not the JSON formula (AdvantageMeter)
			var adv: int = shown["adv"]
			_text("%+d on %s" % [adv, shown["kind"]], Vector2(f.pos_x - 80, f.pos_y - f.current_height - 70), 20,
				Color.GREEN if adv >= 0 else Color.RED, HORIZONTAL_ALIGNMENT_CENTER, 160, 3)
	for p in sim.projectiles:
		cv.draw_rect(p.box().to_rect(), Color(1, 0.2, 0.2, 0.45))


func _draw_bar(rect: Rect2, frac: float, color: Color, from_right: bool) -> void:
	cv.draw_rect(rect.grow(2), Color(0, 0, 0, 0.7))
	cv.draw_rect(rect, Color("#3a1010"))
	var w := rect.size.x * clampf(frac, 0, 1)
	var x := rect.position.x + (rect.size.x - w if from_right else 0.0)
	cv.draw_rect(Rect2(x, rect.position.y, w, rect.size.y), color)


func _draw_hud() -> void:
	var bar_w := 440.0
	for side in [0, 1]:
		var f: FighterSim = sim.f1 if side == 0 else sim.f2
		var x := 30.0 if side == 0 else FT.SCREEN_W - 30.0 - bar_w
		var frac := f.health / float(f.max_health)
		var col := Color("#3ddc84") if frac > 0.5 else (Color("#ffc23d") if frac > 0.25 else Color("#ff4d4d"))
		_draw_bar(Rect2(x, 30, bar_w, 24), frac, col, side == 1)
		_draw_bar(Rect2(x + (0.0 if side == 0 else bar_w - 300), 62, 300, 9), f.super_meter / float(FT.MAX_SUPER_METER),
			f.character.color("accent", Color.CYAN), side == 1)
		var name := f.character.display_name.to_upper()
		var align := HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		_text(name, Vector2(x, 24), 18, Color.WHITE, align, bar_w, 4)
		# round pips
		var score := sim.p1_score if side == 0 else sim.p2_score
		for i in FT.ROUNDS_TO_WIN:
			var px := x + bar_w - 20 - i * 22 if side == 0 else x + 20 + i * 22
			cv.draw_circle(Vector2(px, 85), 7, Color("#ffd23f") if i < score else Color(1, 1, 1, 0.2))
		if f.combo_count >= 2:
			var cx := 40.0 if side == 0 else FT.SCREEN_W - 240.0
			_text("%d HITS" % f.combo_count, Vector2(cx, 200), 40, Color("#ffd23f"), align, 200, 6)
			_text("%d DMG" % f.combo_damage, Vector2(cx, 230), 20, Color.WHITE, align, 200, 4)
	# timer
	cv.draw_rect(Rect2(565, 22, 70, 48), Color(0, 0, 0, 0.6))
	_text(str(sim.time_left()), Vector2(0, 60), 38, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)
	_text("ROUND %d" % sim.current_round, Vector2(0, 92), 14, Color("#ffd23f"), HORIZONTAL_ALIGNMENT_CENTER, -1, 3)

	match sim.phase:
		MatchSim.Phase.INTRO:
			var t := sim.phase_timer
			var msg := "ROUND %d" % sim.current_round if t > 20 else "FIGHT!"
			_text(msg, Vector2(0, 330), 72, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
		MatchSim.Phase.OUTRO:
			var msg := "K.O." if sim.round_end_reason == "ko" else ("DRAW" if sim.round_winner == 0 else "TIME")
			_text(msg, Vector2(0, 330), 96, Color("#ff4d4d"), HORIZONTAL_ALIGNMENT_CENTER, -1, 12)
			if sim.phase_timer < 80 and sim.round_winner > 0:
				var wf := sim.f1 if sim.round_winner == 1 else sim.f2
				_text("%s WINS THE ROUND" % wf.character.display_name.to_upper(), Vector2(0, 390), 28,
					Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1, 6)

	if not touch.visible and screen == Screen.FIGHT:
		_text("Arrows move  ·  A attack (hold it)  S special (+ direction)  D super  ·  Esc pause  F1 hitboxes",
			Vector2(0, FT.SCREEN_H - 12), 14, Color(1, 1, 1, 0.45), HORIZONTAL_ALIGNMENT_CENTER)


func _button(rect: Rect2, label: String, focused: bool, action: Callable, size := 26) -> void:
	cv.draw_rect(rect, Color("#ffd23f") if focused else Color(1, 1, 1, 0.1))
	cv.draw_rect(rect, Color(1, 1, 1, 0.6), false, 2.0)
	_text(label, Vector2(rect.position.x, rect.position.y + rect.size.y / 2 + size * 0.35), size,
		Color.BLACK if focused else Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, rect.size.x)
	_zones.append([rect, action])


func _draw_menu_overlay(title: String, items: Array, idx: int, actions: Array, subtitle := "") -> void:
	cv.draw_rect(Rect2(-position, get_viewport_rect().size), Color(0, 0, 0, 0.6))
	_text(title, Vector2(0, 230), 64, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, -1, 10)
	if subtitle != "":
		_text(subtitle, Vector2(0, 285), 32, Color("#ffd23f"), HORIZONTAL_ALIGNMENT_CENTER, -1, 6)
	for i in items.size():
		_button(Rect2(400, 330 + i * 80, 400, 60), items[i], i == idx, actions[i])


func _draw_select() -> void:
	var bg_top := Color("#14152a")
	cv.draw_rect(Rect2(-position, get_viewport_rect().size), bg_top)
	for i in 28:
		cv.draw_line(Vector2(i * 80 - 720 + (tick % 80), -position.y), Vector2(i * 80 - 320 + (tick % 80), FT.SCREEN_H + position.y),
			Color(1, 1, 1, 0.03), 18.0)
	_text("FIGHTERGAME", Vector2(0, 62), 52, Color("#ffd23f"), HORIZONTAL_ALIGNMENT_CENTER, -1, 8)

	# character cards
	var n := char_ids.size()
	var card_w := 250.0
	var gap := 30.0
	var x0 := (FT.SCREEN_W - (n * card_w + (n - 1) * gap)) / 2.0
	for i in n:
		var id: String = char_ids[i]
		var c := CharacterDB.get_character(id)
		var r := Rect2(x0 + i * (card_w + gap), 90, card_w, 290)
		var chosen: bool = i == sel["fighter"]
		cv.draw_rect(r, Color(1, 1, 1, 0.12) if chosen else Color(1, 1, 1, 0.04))
		cv.draw_rect(r, c.color("accent") if chosen else Color(1, 1, 1, 0.2), false, 4.0 if chosen else 1.0)
		var sprites := SpriteSet.for_character(id)
		var f: FighterSim = preview[id]
		if sprites and sprites.portrait:
			cv.draw_texture_rect(sprites.portrait, Rect2(r.position + Vector2(25, 10), Vector2(200, 200)), false)
		elif sprites and sprites.pick_named("idle", tick):
			var t := sprites.pick_named("idle", tick)
			var feet := Vector2(r.position.x + card_w / 2, r.position.y + 215)
			cv.draw_set_transform(feet, 0, Vector2(sprites.scale, sprites.scale))
			cv.draw_texture(t, -sprites.anchor * t.get_size())
			cv.draw_set_transform(Vector2.ZERO)
		else:
			f.pos_y = r.position.y + 215
			f.facing = 1
			f.state = FT.State.IDLE
			FighterDrawer.draw(cv, f, tick, r.position.x + card_w / 2, f.pos_y)
		_text(c.display_name.to_upper(), Vector2(r.position.x, r.position.y + 250), 26,
			c.color("accent"), HORIZONTAL_ALIGNMENT_CENTER, card_w, 5)
		_text(c.subtitle, Vector2(r.position.x, r.position.y + 276), 15, Color(1, 1, 1, 0.7),
			HORIZONTAL_ALIGNMENT_CENTER, card_w)
		var idx := i
		_zones.append([r, func(): sel["fighter"] = idx; row = 0])

	# option rows
	for i in ROWS.size():
		var key: String = ROWS[i]
		var y := 400.0 + i * 44
		var focused := row == i
		var dim: bool = key == "cpu" and MODES[sel["mode"]] == "2 PLAYERS"
		var col := Color("#ffd23f") if focused else (Color(1, 1, 1, 0.35) if dim else Color.WHITE)
		_text(ROW_LABELS[key], Vector2(300, y + 28), 20, col)
		var lr := Rect2(560, y + 4, 40, 34)
		var rr := Rect2(860, y + 4, 40, 34)
		_text("<", lr.position + Vector2(12, 26), 24, col)
		_text(">", rr.position + Vector2(12, 26), 24, col)
		_text(_option_text(key), Vector2(600, y + 28), 20, col, HORIZONTAL_ALIGNMENT_CENTER, 260)
		if focused:
			cv.draw_rect(Rect2(290, y, 620, 42), Color(1, 1, 1, 0.06))
		var k := key
		var ii := i
		_zones.append([lr, func(): row = ii; _change(k, -1)])
		_zones.append([rr, func(): row = ii; _change(k, 1)])
		_zones.append([Rect2(290, y, 270, 42), func(): row = ii])
	_button(Rect2(450, 625, 300, 58), "FIGHT!", row == ROWS.size(), start_match, 30)
