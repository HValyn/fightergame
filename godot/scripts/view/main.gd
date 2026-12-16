## Game shell: which screen is up, and the flow between them.
##   TITLE -> MENU -> SELECT -> VS -> FIGHT (-> PAUSED -> MOVES / options) -> RESULTS -> rematch / SELECT / MENU
##   STORY:   SELECT -> intro DIALOGUE -> LADDER -> DIALOGUE -> VS -> FIGHT -> win: after DIALOGUE, LADDER (next) ...
##            -> ENDING (-> epilogue DIALOGUE once all six are done) -> MENU; loss: CONTINUE (free, no dialogue)
##                 -> OPTIONS
## Settings and seen endings persist in SaveData (user://save.json).
## The fight itself is FightView (scripts/view/fight/); the menus are Control screens (scripts/view/ui/).
## The simulation (scripts/sim) is stepped by FightView at 60 Hz.
##
## Command-line (after `--`):
##   --touch               show touch controls on desktop (mouse emulates touch)
##   --autoplay            skip the menus and start a match (CPU vs CPU unless --mode=0|1|3)
##   --screen=NAME         open on title|menu|select|options|vs instead (screenshots of the menus)
##   --p1=ID --p2=ID       fighters for --autoplay / --screen=vs
##   --seed=N              fixed AI seed
##   --stage=ID            stage (default lahore_rooftop, or the one saved in the options)
##   --art=old|new|both    fighter art version (both = player 1 new, player 2 old)
##   --rig3d               the 3D-skeleton pilot (scripts/view/rig_3d.gd) instead of the flat rig
##   --save=PATH           save file to use instead of user://save.json
##   --screen=ladder|ending|moves  also: --p1's story ladder, --p1's ending, the pause move list (versus)
##   --screen=story|epilogue  --p1's story scene before --fight=N (0 = the intro), or the epilogue
##   --screenshot=PATH     save a PNG at frame --shot-frame=N (default 240) and quit
##   --quit-after=N        quit after N physics frames
##   --hitboxes            start with the F1 hitbox overlay on
##   --shot-after-hit=N    with --screenshot: take it N frames after the first hit instead (effects tuning)
##   --all-fighters        list every character JSON, not just the release roster (data/roster.json)
##   --full-meter          both fighters start with a full super meter (for testing supers)
##   --fps                 show the fps meter (always on in mobile debug builds; it also prints to the log)
extends Node2D

enum Screen { TITLE, MENU, OPTIONS, SELECT, LADDER, VS, FIGHT, PAUSED, MOVES, PAUSE_OPTIONS, RESULTS, ENDING, DIALOGUE }
## sel["mode"] values. STORY = VS CPU with an ArcadeRun (the hero's story: 7 fights with dialogue, then the ending).
const MODES := ["VS CPU", "2 PLAYERS", "CPU VS CPU", "PRACTICE"]
const MENU_MODES := {"STORY": 0, "VERSUS": 1, "PRACTICE": 3}
const DEFAULT_STAGE := "lahore_rooftop"
const MENU_OPTIONS: Array[String] = ["cpu", "stage", "music", "effects", "announcer", "touch"]
const PAUSE_OPTIONS: Array[String] = ["music", "effects", "announcer", "touch"]

const TUTORIAL_FIGHTER := "hamza"
const TUTORIAL_PARTNER := "bashir"   # big and slow: an easy target to learn on
var in_tutorial := false
var screen: int = Screen.TITLE
var tick := 0

## What the next match is made of. Kept as indexes so tools (move_shot.gd) can set them directly.
##   fighter / opponent: index into char_ids (opponent -1 = random); mode: MODES; cpu: DIFFICULTY_ORDER;
##   stage: 0 = the procedural arena, i + 1 = stages[i].
var char_ids: Array = []
var sel := {"fighter": 0, "opponent": -1, "mode": 0, "cpu": 2, "stage": 0}
## Adaptive CPU across matches (VS CPU): the skill the next match starts at; NAN = start at the options' level.
## Changing CPU LEVEL starts over. Within a match MatchSim.adaptive_cpu moves it round by round.
var session_skill := NAN
var stages: Array[StageArt] = []
var save: SaveData
var arcade: ArcadeRun = null          # the arcade run in progress, if any

var sim: MatchSim:                    # the match on screen (tools read main.sim)
	get: return fight.sim if fight else null
var fight: FightView
var sound: SoundDirector
var touch: TouchControls
var ui_layer: CanvasLayer
var current: UiScreen                 # the menu screen shown, if any
var args := {}
var _first_hit_tick := -1

# fps meter: render frames per second and the slowest frame over each FPS_WINDOW seconds
const FPS_WINDOW := 5.0
var _fps_time := 0.0
var _fps_frames := 0
var _fps_worst := 0.0


func _ready() -> void:
	GameInput.ensure_actions()
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.get("art", "") in FighterRig.ARTS:
		FighterRig.art = args["art"]
	if args.has("rig3d"):
		Rig3D.set_enabled(true)
	char_ids = CharacterDB.selectable_ids(args.has("all-fighters"))
	stages = StageArt.list()
	save = SaveData.load_from(args.get("save", SaveData.PATH))
	sel["cpu"] = save.cpu
	# default: the stage named by --stage=<id>, else the saved one, else Lahore, else the first painted one
	# (0 = procedural arena)
	var want_stage: String = args.get("stage", save.stage if save.stage != "" else DEFAULT_STAGE)
	sel["stage"] = 0 if stages.is_empty() or want_stage == "arena" else 1
	for i in stages.size():
		if stages[i].id == want_stage:
			sel["stage"] = i + 1

	sound = SoundDirector.new()
	add_child(sound)                  # creates the Music / SFX / Voice buses
	save.apply_volumes()
	var touch_layer := CanvasLayer.new()
	touch_layer.layer = 1
	add_child(touch_layer)
	touch = TouchControls.new()
	touch_layer.add_child(touch)
	var want_touch := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available() or args.has("touch")
	if args.has("touch"):
		Input.emulate_touch_from_mouse = true
	touch.set_meta("enabled", want_touch)
	touch.button_scale = save.touch_scale()
	touch.visible = false
	fight = FightView.new(sound, touch)
	add_child(fight)
	fight.pause_requested.connect(_pause)
	fight.match_over.connect(_on_match_over)
	fight.first_hit.connect(func(): _first_hit_tick = tick)
	fight.tutorial_done.connect(_on_tutorial_done)
	fight.debug_overlay = args.has("hitboxes")
	fight.hud.show_fps = args.has("fps") or (OS.has_feature("mobile") and OS.is_debug_build())
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 2
	add_child(ui_layer)

	if args.has("autoplay"):
		sel["mode"] = int(args.get("mode", "2"))
		start_match()
		return
	sound.play_menu_music()
	match str(args.get("screen", "title")):
		"menu": to_menu()
		"select": to_select()
		"options": _show_options()
		"vs": _show_vs(_p1_id(), _p2_id())
		"ladder":
			arcade = ArcadeRun.for_story(_p1_id(), sel["cpu"])
			arcade.fight = clampi(int(args.get("fight", "1")) - 1, 0, arcade.fights() - 1)
			_show_ladder()
		"story":                                       # --fight=N (1-based, 0 = the intro) for screenshots
			arcade = ArcadeRun.for_story(_p1_id(), sel["cpu"])
			var n := int(args.get("fight", "0"))
			arcade.fight = clampi(n - 1, 0, arcade.fights() - 1)
			_show_dialogue(Story.intro(_p1_id()) if n <= 0 else Story.before(_p1_id(), arcade.fight), _after_ladder)
		"epilogue": _show_dialogue(Story.epilogue(), to_menu, "lahore_rooftop")
		"ending":
			_show_ending(_p1_id())
			var es := current as EndingScreen
			if es and args.has("panel"):                # --panel=N (1-based, -1 = last) for screenshots
				var n := int(args["panel"])
				es.index = clampi(n - 1 if n > 0 else es.panels.size() - 1, 0, es.panels.size() - 1)
		"tutorial": start_tutorial()
		"moves":
			sel["mode"] = MENU_MODES["VERSUS"]
			start_match()
			_pause()
			_show_move_list()
		_: to_title()


# ---------------------------------------------------------------------------
# flow
# ---------------------------------------------------------------------------
func _set_screen(s: int, node: UiScreen) -> void:
	if current:
		current.queue_free()
	current = node
	screen = s
	if node:
		ui_layer.add_child(node)
		node.back.connect(_on_back)


func to_title() -> void:
	_leave_fight()
	var ts := TitleScreen.new(sound)
	_set_screen(Screen.TITLE, ts)
	ts.start.connect(_on_title_start)
	sound.say("nok_jhok")             # the title shout, once the clip exists (silently skipped until then)


## First launch: the tutorial before the menu (once; leaving it any way counts as done).
func _on_title_start() -> void:
	if save.tutorial_done:
		to_menu()
	else:
		start_tutorial()


func to_menu(focus := "STORY") -> void:
	_leave_fight()
	var mm := MainMenu.new(sound)
	mm.focus_item = focus
	_set_screen(Screen.MENU, mm)
	mm.chosen.connect(_on_menu)


func _on_menu(item: String) -> void:
	match item:
		"OPTIONS": _show_options()
		"TUTORIAL": start_tutorial()
		"QUIT": get_tree().quit()
		_:
			sel["mode"] = MENU_MODES[item]
			to_select()


func _show_options() -> void:
	_set_screen(Screen.OPTIONS, OptionsScreen.new(sound, _menu_options(), option_text, change_option))


func to_select() -> void:
	_leave_fight()
	arcade = null
	var cs := CharacterSelect.new(sound, char_ids, _menu_mode())
	cs.start_index = sel["fighter"]
	_set_screen(Screen.SELECT, cs)
	cs.confirmed.connect(_on_picked)


func _on_picked(p1: String, p2: String) -> void:
	sel["fighter"] = char_ids.find(p1)
	if _menu_mode() == "STORY":
		if Story.has_story(p1):
			arcade = ArcadeRun.for_story(p1, sel["cpu"])
			_show_dialogue(Story.intro(p1), _show_ladder)
		else:                                 # a fighter without a story (--all-fighters): the plain ladder
			arcade = ArcadeRun.new(p1, char_ids, _stage_ids(), sel["cpu"], int(args.get("seed", "-1")))
			_show_ladder()
		return
	sel["opponent"] = char_ids.find(p2)
	_show_vs(p1, p2)


func _show_ladder() -> void:
	var ls := LadderScreen.new(sound, arcade)
	_set_screen(Screen.LADDER, ls)
	ls.finished.connect(_after_ladder)


## Story: the lines before the fight (not again on a retry), then the VS screen.
func _after_ladder() -> void:
	if arcade.story and arcade.continues == 0:
		_show_dialogue(Story.before(arcade.fighter, arcade.fight), func(): _show_vs(arcade.fighter, arcade.opponent()))
	else:
		_show_vs(arcade.fighter, arcade.opponent())


## A story scene over the next fight's stage; `then` runs when it's over (or skipped).
func _show_dialogue(lines: Array, then: Callable, stage_id := "") -> void:
	_leave_fight()
	var st := _stage()
	for s: StageArt in stages:
		if s.id == stage_id:
			st = s
	var bg: Texture2D = st.layers[0] if st and not st.layers.is_empty() else null
	var ds := DialogueScreen.new(sound, arcade.fighter if arcade else _p1_id(), lines, bg)
	_set_screen(Screen.DIALOGUE, ds)
	ds.finished.connect(then, CONNECT_ONE_SHOT)


func _show_vs(p1: String, p2: String) -> void:
	var st := _stage()
	var vs := VsScreen.new(sound, p1, p2, st.display_name if st else "")
	_set_screen(Screen.VS, vs)
	vs.finished.connect(start_match)


func _show_ending(fighter: String) -> void:
	_leave_fight()
	var es := EndingScreen.new(sound, fighter)
	_set_screen(Screen.ENDING, es)
	es.finished.connect(_on_ending_done.bind(fighter))


func _on_ending_done(fighter: String) -> void:
	var story := arcade != null and arcade.story
	save.see_ending(fighter)
	arcade = null
	# every hero's story done: the epilogue, once
	if story and not save.epilogue_seen and Story.heroes().all(func(h): return save.endings_seen.has(h)):
		save.epilogue_seen = true
		save.save()
		_show_dialogue(Story.epilogue(), to_menu, "lahore_rooftop")
		return
	save.save()
	to_menu()


func _on_back() -> void:
	match screen:
		Screen.TITLE: get_tree().quit()
		Screen.MENU: to_title()
		Screen.OPTIONS: to_menu("OPTIONS")
		Screen.SELECT, Screen.VS, Screen.LADDER, Screen.DIALOGUE: to_menu(_menu_mode())
		Screen.PAUSED: _resume()
		Screen.MOVES, Screen.PAUSE_OPTIONS: _show_pause_menu()
		Screen.RESULTS: to_menu(_menu_mode()) if arcade or fight.tutorial else to_select()
		Screen.ENDING: to_menu()


## The main-menu item for the current mode (STORY for CPU VS CPU, which the menu doesn't offer).
func _menu_mode() -> String:
	for k: String in MENU_MODES:
		if MENU_MODES[k] == sel["mode"]:
			return k
	return "STORY"


func _p1_id() -> String:
	return args.get("p1", char_ids[clampi(sel["fighter"], 0, char_ids.size() - 1)])


func _p2_id() -> String:
	if args.has("p2"):
		return args["p2"]
	if sel["opponent"] >= 0 and sel["opponent"] < char_ids.size():
		return char_ids[sel["opponent"]]
	var p1 := _p1_id()
	var others := char_ids.filter(func(i): return i != p1)
	return others.pick_random() if not others.is_empty() else p1


## The stage of the next match: the arcade run's, else the one picked in the options.
func _stage() -> StageArt:
	if arcade:
		for st in stages:
			if st.id == arcade.stage():
				return st
		return null
	if sel["stage"] > 0 and sel["stage"] - 1 < stages.size():
		return stages[sel["stage"] - 1]
	return null


func _stage_ids() -> Array[String]:
	var out: Array[String] = []
	for st in stages:
		out.append(st.id)
	return out


## Builds the match from `sel` and starts it (also called directly by --autoplay and tools/move_shot.gd).
func start_match() -> void:
	_set_screen(Screen.FIGHT, null)
	sound.play("menu_select")
	var p1_id := arcade.fighter if arcade else _p1_id()
	var p2_id := arcade.opponent() if arcade else _p2_id()
	var m := MatchSim.new(CharacterDB.get_character(p1_id), CharacterDB.get_character(p2_id))
	var diff: String = AIController.DIFFICULTY_ORDER[sel["cpu"]]
	var seed_value := int(args.get("seed", "-1"))
	match MODES[sel["mode"]]:
		"VS CPU":
			m.ai2 = AIController.new(m.f2.character, diff, seed_value)
			if arcade:
				m.ai2.set_skill(arcade.skill())
			elif not is_nan(session_skill):
				m.ai2.set_skill(session_skill)
			m.adaptive_cpu = true
		"CPU VS CPU":
			m.ai1 = AIController.new(m.f1.character, diff, seed_value)
			m.ai2 = AIController.new(m.f2.character, diff, seed_value + 1 if seed_value >= 0 else -1)
	# humans play with the simple controls; the CPU keeps the classic inputs (same moves)
	m.f1.simple_controls = m.ai1 == null
	m.f2.simple_controls = m.ai2 == null
	fight.p2_idle = MODES[sel["mode"]] == "PRACTICE"   # the practice partner stands still
	m.training = fight.p2_idle                         # ...with no clock, no KO, health and meter refills
	if args.has("full-meter"):
		m.f1.super_meter = FT.MAX_SUPER_METER
		m.f2.super_meter = FT.MAX_SUPER_METER
	var st := _stage()
	fight.begin(m, st)
	sound.play_fight_music(st.id if st else "", p1_id + p2_id)
	touch.visible = touch.get_meta("enabled") and m.ai1 == null


## The tutorial: Hamza and a sparring partner in a training fight; Tutorial (via FightView) runs the steps.
func start_tutorial() -> void:
	_leave_fight()
	arcade = null
	in_tutorial = true
	_set_screen(Screen.FIGHT, null)
	sound.play("menu_select")
	var m := MatchSim.new(CharacterDB.get_character(TUTORIAL_FIGHTER), CharacterDB.get_character(TUTORIAL_PARTNER))
	m.training = true
	m.f1.simple_controls = true
	fight.p2_idle = false
	var st := _stage()
	fight.begin(m, st)
	fight.tutorial = Tutorial.new(touch.get_meta("enabled"))
	sound.play_fight_music(st.id if st else "", TUTORIAL_FIGHTER)
	touch.visible = touch.get_meta("enabled")


func _on_tutorial_done() -> void:
	_finish_tutorial()
	touch.visible = false
	touch.release_all()
	var om := OverlayMenu.new(sound, "YOU'RE READY!", ["PLAY STORY", "MAIN MENU"],
		"Play the tutorial again any time from the main menu.")
	_set_screen(Screen.RESULTS, om)
	om.chosen.connect(_on_overlay_item)


func _finish_tutorial() -> void:
	if in_tutorial and not save.tutorial_done:
		save.tutorial_done = true
		save.save()
	in_tutorial = false


func _leave_fight() -> void:
	_finish_tutorial()
	if fight.sim != null:
		fight.end()
		sound.set_paused(false)
		sound.play_menu_music()
	touch.visible = false
	touch.release_all()


func _pause() -> void:
	if screen != Screen.FIGHT:
		return
	fight.running = false
	sound.set_paused(true)
	sound.play("menu_back")
	touch.visible = false
	touch.release_all()
	_show_pause_menu()


func _show_pause_menu() -> void:
	var items: Array[String] = ["RESUME", "MOVE LIST", "OPTIONS", "MAIN MENU"]
	if in_tutorial:
		items = ["RESUME", "OPTIONS", "SKIP TUTORIAL"]
	elif not arcade:
		items.insert(3, "CHARACTER SELECT")
	var om := OverlayMenu.new(sound, "PAUSED", items)
	om.column_top = 0.33
	_set_screen(Screen.PAUSED, om)
	om.chosen.connect(_on_overlay_item)


func _show_move_list() -> void:
	var chars: Array[CharacterData] = []
	if sim.ai1 == null:
		chars.append(sim.f1.character)
	if sim.ai2 == null and not fight.p2_idle:
		chars.append(sim.f2.character)
	if chars.is_empty():
		chars.append(sim.f1.character)
	_set_screen(Screen.MOVES, MoveListScreen.new(sound, chars))


func _resume() -> void:
	_set_screen(Screen.FIGHT, null)
	fight.running = true
	sound.set_paused(false)
	sound.play("menu_select")
	touch.visible = touch.get_meta("enabled") and sim.ai1 == null


func _on_match_over() -> void:
	_adapt_session()
	touch.visible = false
	touch.release_all()
	var w := sim.match_winner
	var title := "DRAW"
	if w > 0:
		var wf := sim.f1 if w == 1 else sim.f2
		title = "%s WINS" % wf.character.display_name.to_upper()
	var score := "%d - %d" % [sim.p1_score, sim.p2_score]
	var items: Array[String] = ["REMATCH", "CHARACTER SELECT", "MAIN MENU"]
	if arcade:
		if w == 1:
			if arcade.is_last():
				items = ["SEE YOUR ENDING"]
			else:
				items = ["NEXT FIGHT", "MAIN MENU"]
		else:
			title = "DRAW" if w == 0 else "YOU LOST"
			score = "Continue? It's free, and the CPU goes easier."
			items = ["CONTINUE", "MAIN MENU"]
	var om := OverlayMenu.new(sound, title, items, score)
	_set_screen(Screen.RESULTS, om)
	om.chosen.connect(_on_overlay_item)


## Pause menu and results screen buttons.
func _on_overlay_item(item: String) -> void:
	match item:
		"RESUME": _resume()
		"MOVE LIST": _show_move_list()
		"OPTIONS":
			_set_screen(Screen.PAUSE_OPTIONS, OptionsScreen.new(sound, PAUSE_OPTIONS, option_text, change_option, true))
		"REMATCH": start_match()
		"NEXT FIGHT":
			if arcade.story:
				_show_dialogue(Story.after(arcade.fighter, arcade.fight), func():
					arcade.win()
					_show_ladder())
			else:
				arcade.win()
				_show_ladder()
		"SEE YOUR ENDING":
			if arcade.story:
				_show_dialogue(Story.after(arcade.fighter, arcade.fight), func(): _show_ending(arcade.fighter))
			else:
				_show_ending(arcade.fighter)
		"CONTINUE":
			arcade.continue_run()
			_show_ladder()
		"CHARACTER SELECT": to_select()
		"MAIN MENU", "SKIP TUTORIAL": to_menu()
		"PLAY STORY":
			sel["mode"] = MENU_MODES["STORY"]
			to_select()


## After a VS CPU match: a lost match makes the next one easier still; a clean 2-0 win a little harder.
## Never more than one level above the level picked in the options.
func _adapt_session() -> void:
	if sim.ai2 == null or sim.ai1 != null:
		return
	var s := sim.ai2.skill
	if sim.match_winner == 2:
		s -= 0.5
	elif sim.match_winner == 1 and sim.p2_score == 0:
		s += 0.25
	session_skill = clampf(s, AIController.SKILL_MIN, float(sel["cpu"]) + 1.0)


# ---------------------------------------------------------------------------
# options (shown by OptionsScreen)
# ---------------------------------------------------------------------------
## The art row is for comparing the redrawn fighters with the old ones: only where both exist (not in the
## exported builds, which leave the old art out).
func _menu_options() -> Array[String]:
	var keys := MENU_OPTIONS.duplicate()
	if FighterRig.has_new_art() and FighterRig.has_old_art():
		keys.append("art")
	return keys


func option_text(key: String) -> String:
	match key:
		"art": return {"old": "OLD", "new": "NEW", "both": "P1 NEW, P2 OLD"}[FighterRig.art]
		"cpu": return AIController.DIFFICULTY_ORDER[sel["cpu"]]
		"stage": return "BASIC ARENA" if sel["stage"] == 0 else stages[sel["stage"] - 1].display_name.to_upper()
		"music", "effects", "announcer":
			var v: int = save.get(key)
			return "OFF" if v == 0 else "%d / %d" % [v, SaveData.VOLUME_STEPS]
		"touch": return SaveData.TOUCH_SIZES[save.touch_size]
	return ""


## Changes an option and saves it straight away.
func change_option(key: String, d: int) -> void:
	match key:
		"art":                          # a test switch: not saved
			FighterRig.art = FighterRig.ARTS[wrapi(FighterRig.ARTS.find(FighterRig.art) + d, 0, FighterRig.ARTS.size())]
		"cpu":
			sel["cpu"] = wrapi(sel["cpu"] + d, 0, AIController.DIFFICULTY_ORDER.size())
			save.cpu = sel["cpu"]
			session_skill = NAN
		"stage":
			sel["stage"] = wrapi(sel["stage"] + d, 0, stages.size() + 1)
			save.stage = "arena" if sel["stage"] == 0 else stages[sel["stage"] - 1].id
		"music", "effects", "announcer":
			save.set(key, clampi(int(save.get(key)) + d, 0, SaveData.VOLUME_STEPS))
			save.apply_volumes()
		"touch":
			save.touch_size = wrapi(save.touch_size + d, 0, SaveData.TOUCH_SIZES.size())
			touch.button_scale = save.touch_scale()
	save.save()


# ---------------------------------------------------------------------------
# loop and input
# ---------------------------------------------------------------------------
func _process(delta: float) -> void:
	_fps_time += delta
	_fps_frames += 1
	_fps_worst = maxf(_fps_worst, delta)
	if _fps_time >= FPS_WINDOW:
		fight.hud.fps_text = "%.1f fps  worst %.1f ms" % [_fps_frames / _fps_time, _fps_worst * 1000.0]
		if fight.hud.show_fps:
			print("FPS %s  screen=%d" % [fight.hud.fps_text, screen])
		_fps_time = 0.0
		_fps_frames = 0
		_fps_worst = 0.0


func _physics_process(_delta: float) -> void:
	tick += 1
	if args.has("screenshot") and tick == _shot_tick():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args["screenshot"])
		get_tree().quit()
	if args.has("quit-after") and tick >= int(args["quit-after"]):
		get_tree().quit()


func _shot_tick() -> int:
	if args.has("shot-after-hit"):
		return _first_hit_tick + int(args["shot-after-hit"]) if _first_hit_tick >= 0 else -1
	return int(args.get("shot-frame", "240"))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_overlay"):
		fight.debug_overlay = not fight.debug_overlay
		return
	if screen == Screen.FIGHT and (event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		_pause()


func _exit_tree() -> void:
	if current:
		current.free()
		current = null
	UiKit.release()


func _notification(what: int) -> void:
	# Android back button
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if screen == Screen.FIGHT:
			_pause()
		elif current:
			current.go_back()
