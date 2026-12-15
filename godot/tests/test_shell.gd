## The game shell (main.gd + the menu screens): title -> menu -> select -> VS -> fight -> pause/results, and what
## each menu mode sets up. Drives the real scene through its methods and signals (no rendering needed).
extends TestCase


const TEST_SAVE := "user://test_save.json"


## The real game scene, writing its save file somewhere harmless.
func _main() -> Node:
	var m: Node = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(m)
	m.save.path = TEST_SAVE
	m.save.tutorial_done = true       # the machine's own save may say either; tests that want it set it
	return m


func test_title_to_fight() -> void:
	var m := _main()
	eq(m.screen, m.Screen.TITLE, "opens on the title screen")
	check(m.current is TitleScreen)
	(m.current as TitleScreen).start.emit()
	eq(m.screen, m.Screen.MENU)
	(m.current as MainMenu).chosen.emit("STORY")
	eq(m.screen, m.Screen.SELECT)
	var cs := m.current as CharacterSelect
	eq(cs.mode, "STORY")
	eq(cs.char_ids.size(), 6, "the release six on the cards")
	cs.confirmed.emit("hamza", "")
	eq(m.screen, m.Screen.DIALOGUE, "story: the hero's intro first")
	check(m.arcade != null and m.arcade.fighter == "hamza" and m.arcade.story)
	(m.current as DialogueScreen).finished.emit()
	eq(m.screen, m.Screen.LADDER, "then the ladder")
	(m.current as LadderScreen).finished.emit()
	eq(m.screen, m.Screen.DIALOGUE, "then the lines before the fight")
	(m.current as DialogueScreen).finished.emit()
	eq(m.screen, m.Screen.VS)
	(m.current as VsScreen).finished.emit()
	eq(m.screen, m.Screen.FIGHT)
	check(m.current == null, "no menu over the fight")
	var sim: MatchSim = m.sim
	check(sim != null, "a match is running")
	eq(sim.f1.character.id, "hamza")
	eq(sim.f2.character.id, m.arcade.opponents[0], "the ladder's first opponent")
	eq(sim.f2.character.id, "bashir", "Hamza's story opens against Bashir")
	check(sim.ai1 == null and sim.ai2 != null, "story: human vs CPU")
	check(sim.f1.simple_controls, "the human plays with simple controls")
	check(sim.adaptive_cpu)
	check(m.fight.running and m.fight.visible)
	m.free()


func test_pause_and_resume() -> void:
	var m := _main()
	m.sel["mode"] = 0
	m.start_match()
	m._pause()
	eq(m.screen, m.Screen.PAUSED)
	check(not m.fight.running, "the sim stops while paused")
	(m.current as OverlayMenu).chosen.emit("RESUME")
	eq(m.screen, m.Screen.FIGHT)
	check(m.fight.running)
	m._pause()
	(m.current as OverlayMenu).chosen.emit("MOVE LIST")
	eq(m.screen, m.Screen.MOVES)
	m.current.back.emit()
	eq(m.screen, m.Screen.PAUSED, "back from the move list = the pause menu")
	(m.current as OverlayMenu).chosen.emit("OPTIONS")
	eq(m.screen, m.Screen.PAUSE_OPTIONS)
	check(not m.fight.running, "still paused under the options")
	m.current.back.emit()
	eq(m.screen, m.Screen.PAUSED)
	m._pause()
	(m.current as OverlayMenu).chosen.emit("MAIN MENU")
	eq(m.screen, m.Screen.MENU)
	check(m.sim == null, "leaving the fight drops the match")
	check(not m.fight.visible)
	m.free()


func test_results_rematch() -> void:
	var m := _main()
	m.start_match()
	m._on_match_over()
	eq(m.screen, m.Screen.RESULTS)
	var first: MatchSim = m.sim
	(m.current as OverlayMenu).chosen.emit("REMATCH")
	eq(m.screen, m.Screen.FIGHT)
	check(m.sim != first, "a rematch is a new match")
	m.free()


func test_modes() -> void:
	var m := _main()
	m.sel["mode"] = m.MENU_MODES["VERSUS"]
	m.start_match()
	check(m.sim.ai1 == null and m.sim.ai2 == null, "versus: two humans")
	check(m.sim.f2.simple_controls)
	check(not m.fight.p2_idle)
	m.sel["mode"] = m.MENU_MODES["PRACTICE"]
	m.start_match()
	check(m.sim.ai2 == null, "practice: no CPU")
	check(m.fight.p2_idle, "practice: the partner gets no input")
	m.free()


func test_back_goes_up_a_level() -> void:
	var m := _main()
	m.to_select()
	m.current.back.emit()
	eq(m.screen, m.Screen.MENU)
	m.current.back.emit()
	eq(m.screen, m.Screen.TITLE)
	m._show_options()
	m.current.back.emit()
	eq(m.screen, m.Screen.MENU)
	m.free()


func test_options_change_values() -> void:
	var m := _main()
	var before: int = m.sel["cpu"]
	m.session_skill = 1.5
	m.change_option("cpu", 1)
	eq(m.sel["cpu"], (before + 1) % AIController.DIFFICULTY_ORDER.size())
	check(is_nan(m.session_skill), "a new CPU level drops the adaptive skill")
	eq(m.option_text("stage"), "BASIC ARENA" if m.sel["stage"] == 0 else m.stages[m.sel["stage"] - 1].display_name.to_upper())
	var start_text: String = m.option_text("stage")
	var n: int = m.stages.size() + 1
	for i in n:
		m.change_option("stage", 1)
	eq(m.option_text("stage"), start_text, "cycling through every stage comes back round")
	m.free()


func test_versus_select_takes_two_picks_and_back_undoes() -> void:
	var cs := CharacterSelect.new(null, ["hamza", "ali", "bashir"], "VERSUS")
	tree.root.add_child(cs)
	var got: Array = []
	cs.confirmed.connect(func(a: String, b: String): got.append_array([a, b]))
	cs._confirm(cs._cards[1])
	eq(cs.picks, ["ali"] as Array[String])
	check(cs._cards[1].taken, "P1's card is marked while P2 picks")
	eq(cs._header(), "PLAYER 2: PICK YOUR FIGHTER")
	cs.go_back()
	check(cs.picks.is_empty(), "back undoes P1's pick")
	check(not cs._cards[1].taken)
	cs._confirm(cs._cards[0])
	cs._confirm(cs._cards[2])
	eq(cs.picks, ["hamza", "bashir"] as Array[String])
	cs._process(CharacterSelect.LOCK_PAUSE + 0.1)
	eq(got, ["hamza", "bashir"], "both picks go out after the short pause")
	cs.free()


func test_story_select_is_one_pick() -> void:
	var cs := CharacterSelect.new(null, ["hamza", "ali", "bashir"], "STORY")
	tree.root.add_child(cs)
	var got: Array = []
	cs.confirmed.connect(func(a: String, b: String): got.append_array([a, b]))
	cs._confirm(cs._cards[0])
	cs._process(CharacterSelect.LOCK_PAUSE + 0.1)
	eq(got, ["hamza", ""], "story: only your hero; the story picks the opponents")
	cs.free()


func test_story_run_through_to_the_ending() -> void:
	var m := _main()
	m.sel["mode"] = m.MENU_MODES["STORY"]
	m.to_select()
	(m.current as CharacterSelect).confirmed.emit("sana", "")
	var run: ArcadeRun = m.arcade
	eq(run.opponents, ["mahnaz", "bashir", "hamza", "ali", "palwasha", "pahar", "jalal"] as Array[String],
		"the five heroes in round-robin order, then the champion and the boss")
	(m.current as DialogueScreen).finished.emit()       # the intro
	for i in run.fights():
		(m.current as LadderScreen).finished.emit()
		eq(m.screen, m.Screen.DIALOGUE, "lines before fight %d" % (i + 1))
		(m.current as DialogueScreen).finished.emit()
		(m.current as VsScreen).finished.emit()
		eq(m.sim.f2.character.id, run.opponents[i])
		if i == 1:                                   # lose once: continue retries the same fight
			m.sim.match_winner = 2
			m._on_match_over()
			eq(m.screen, m.Screen.RESULTS)
			(m.current as OverlayMenu).chosen.emit("CONTINUE")
			eq(run.fight, 1, "a continue stays on the same fight")
			(m.current as LadderScreen).finished.emit()
			eq(m.screen, m.Screen.VS, "a retry skips the dialogue")
			(m.current as VsScreen).finished.emit()
		m.sim.match_winner = 1
		m._on_match_over()
		var om := m.current as OverlayMenu
		if i < run.fights() - 1:
			check(om.items.has("NEXT FIGHT"))
			om.chosen.emit("NEXT FIGHT")
			eq(m.screen, m.Screen.DIALOGUE, "lines after the fight")
			(m.current as DialogueScreen).finished.emit()
			eq(m.screen, m.Screen.LADDER)
		else:
			eq(om.items, ["SEE YOUR ENDING"] as Array[String])
			om.chosen.emit("SEE YOUR ENDING")
			(m.current as DialogueScreen).finished.emit()
	eq(m.screen, m.Screen.ENDING)
	eq(run.total_continues, 1)
	var es := m.current as EndingScreen
	es.finished.emit()
	eq(m.screen, m.Screen.MENU, "after the ending: back to the menu")
	check(m.save.endings_seen.has("sana"), "the ending is remembered")
	check(m.arcade == null)
	m.free()
	DirAccess.remove_absolute(TEST_SAVE)


func test_epilogue_after_the_last_story() -> void:
	var m := _main()
	m.save.endings_seen.assign(["hamza", "ali", "bashir", "palwasha", "mahnaz"])
	m.save.epilogue_seen = false
	m.arcade = ArcadeRun.for_story("sana", 1)
	m._on_ending_done("sana")
	eq(m.screen, m.Screen.DIALOGUE, "all six done: the epilogue")
	check(m.save.epilogue_seen)
	(m.current as DialogueScreen).finished.emit()
	eq(m.screen, m.Screen.MENU)
	m.arcade = ArcadeRun.for_story("hamza", 1)
	m._on_ending_done("hamza")
	eq(m.screen, m.Screen.MENU, "only once")
	m.free()
	DirAccess.remove_absolute(TEST_SAVE)


func test_story_data_is_complete() -> void:
	var heroes := Story.heroes()
	eq(heroes.size(), 6)
	for h in heroes:
		var fights := Story.fights(h)
		eq(fights.size(), 7, "%s: five heroes, the champion, the boss" % h)
		check(not Story.intro(h).is_empty(), "%s has an intro" % h)
		for i in fights.size():
			var o: String = fights[i]["opponent"]
			check(o != h, "%s never fights themself" % h)
			check(CharacterDB.get_character(o) != null, "%s exists" % o)
			check(not Story.before(h, i).is_empty() and not Story.after(h, i).is_empty(),
				"%s fight %d has lines before and after" % [h, i + 1])
			check(ResourceLoader.exists("res://assets/stages/%s/manifest.json" % fights[i]["stage"]),
				"stage %s exists" % fights[i]["stage"])
			for l: Dictionary in Story.before(h, i) + Story.after(h, i):
				for who in str(l["who"]).split("+"):
					check(who in ["scene", "tv"] or CharacterDB.get_character(who) != null, "speaker %s" % who)
		eq(fights.slice(0, 5).map(func(f): return f["opponent"]).filter(func(x): return x in heroes).size(), 5,
			"%s meets all five other heroes" % h)
	eq(Story.data()["meetings"].size(), 15, "15 meetings, each in two stories")


func test_arcade_run_gets_harder_and_continues_easier() -> void:
	var run := ArcadeRun.new("hamza", ["hamza", "ali", "bashir", "sana", "palwasha", "mahnaz"], ["a", "b", "c"], 1, 7)
	eq(run.opponents.size(), 5)
	eq(run.opponents.duplicate().filter(func(x): return x == "hamza").size(), 0)
	var seen := {}
	for o in run.opponents:
		seen[o] = true
	eq(seen.size(), 5, "five different opponents")
	var s0 := run.skill()
	run.win()
	check(run.skill() > s0, "each fight starts the CPU a bit tougher")
	var s1 := run.skill()
	run.continue_run()
	check(run.skill() < s1, "a continue makes it easier")
	for i in 3:
		run.win()
	check(run.is_last())
	check(run.win(), "winning the last fight ends the run")
	check(run.skill() <= 2.0, "never more than one level above the chosen one")
	var again := ArcadeRun.new("hamza", ["hamza", "ali", "bashir", "sana", "palwasha", "mahnaz"], ["a", "b", "c"], 1, 7)
	eq(again.opponents, run.opponents, "same seed, same ladder")


func test_move_list_matches_the_character() -> void:
	for id: String in CharacterDB.selectable_ids():
		var c := CharacterDB.get_character(id)
		var rows := MoveList.rows(c)
		var text := ""
		for r: Array in rows:
			text += " | ".join(r) + "\n"
		for sp in c.specials:
			check(text.contains(sp.name), "%s: %s is in the move list" % [id, sp.name])
		check(not rows[1][1].is_empty(), "%s: the ATTACK combo has names" % id)
	var h := MoveList.rows(CharacterDB.get_character("hamza"))
	eq(h[1][1].split("  ›  ").size(), 3, "Hamza's auto combo has three steps")


func test_save_round_trip() -> void:
	var s := SaveData.new()
	s.path = TEST_SAVE
	s.music = 3
	s.effects = 0
	s.touch_size = 2
	s.cpu = 3
	s.stage = "karachi_street"
	s.see_ending("ali")
	s.see_ending("ali")
	s.save()
	var back := SaveData.load_from(TEST_SAVE)
	eq(back.music, 3)
	eq(back.effects, 0)
	eq(back.touch_size, 2)
	eq(back.cpu, 3)
	eq(back.stage, "karachi_street")
	eq(back.endings_seen, ["ali"] as Array[String], "seen once, stored once")
	DirAccess.remove_absolute(TEST_SAVE)
	var fresh := SaveData.load_from("user://does_not_exist.json")
	eq(fresh.music, 8, "no file: defaults")


func test_options_are_saved() -> void:
	var m := _main()
	var v: int = m.save.music
	m.change_option("music", -1)
	eq(m.save.music, maxi(0, v - 1))
	eq(SaveData.load_from(TEST_SAVE).music, m.save.music, "written to disk at once")
	m.change_option("touch", 1)
	check(is_equal_approx(m.touch.button_scale, m.save.touch_scale()), "touch size applies at once")
	m.free()
	DirAccess.remove_absolute(TEST_SAVE)


func test_endings_have_text() -> void:
	for id: String in CharacterDB.selectable_ids():
		var panels := EndingScreen.load_panels(id)
		check(panels.size() >= 3, "%s: an ending with at least 3 panels" % id)
		for p in panels:
			check(str(p["text"]).length() > 20, "%s: every panel has a line of text" % id)


func test_every_release_fighter_has_a_portrait() -> void:
	for id: String in CharacterDB.selectable_ids():
		check(UiKit.portrait(id) != null, "%s has no assets/portraits/%s.jpg (tools/ui/import_portraits.py)" % [id, id])


func test_first_launch_runs_the_tutorial() -> void:
	var m := _main()
	m.save.tutorial_done = false
	(m.current as TitleScreen).start.emit()
	eq(m.screen, m.Screen.FIGHT, "first launch: straight into the tutorial")
	check(m.fight.tutorial != null and m.sim.training, "a training fight with the tutorial")
	m._pause()
	var om := m.current as OverlayMenu
	check(om.items.has("SKIP TUTORIAL"), "the pause menu can skip it: %s" % str(om.items))
	om.chosen.emit("SKIP TUTORIAL")
	eq(m.screen, m.Screen.MENU)
	check(m.save.tutorial_done, "leaving the tutorial counts as done")
	check(m.fight.tutorial == null, "the tutorial is cleared with the fight")
	(m.current as MainMenu).chosen.emit("TUTORIAL")
	eq(m.screen, m.Screen.FIGHT, "the menu replays it")
	m.fight.tutorial_done.emit()
	eq(m.screen, m.Screen.RESULTS)
	(m.current as OverlayMenu).chosen.emit("PLAY STORY")
	eq(m.screen, m.Screen.SELECT)
	eq((m.current as CharacterSelect).mode, "STORY")
	m.queue_free()


## Plays the tutorial with scripted presses, the way a player would, and checks every step can be finished.
func test_tutorial_steps_can_all_be_done() -> void:
	var m := MatchSim.new(ch("hamza"), ch("bashir"))
	m.training = true
	m.f1.simple_controls = true
	var tut := Tutorial.new()
	var frames := 0
	while not tut.finished() and frames < 60 * 90:
		var i := InputFrame.new()
		var tap := frames % 2 == 0
		match tut.step:
			Tutorial.Step.WALK: i.right = true
			Tutorial.Step.ATTACK:
				i.punch = true
				i.right = absf(m.f1.pos_x - m.f2.pos_x) > 110.0     # step in if knocked out of range
			Tutorial.Step.SPECIAL: i.special = tap
			Tutorial.Step.SPECIAL_DIR:
				i.special = tap
				i.down = true
			Tutorial.Step.BLOCK:
				i.left = m.f1.pos_x < m.f2.pos_x
				i.right = not i.left
			Tutorial.Step.SUPER: i.super_btn = tap
		m.step(i, tut.partner_input(m))
		tut.observe(m)
		frames += 1
	check(tut.finished(), "stuck at step %d after %d frames" % [tut.step, frames])
	check(frames < 60 * 60, "a scripted player takes %.1f s; a new player needs a minute or so" % (frames / 60.0))
	check(m.f1.health > 0 and m.f2.health > 0 and m.phase == MatchSim.Phase.FIGHT, "training: nobody is KO'd")


func test_training_never_ends_and_refills() -> void:
	var m := MatchSim.new(ch("hamza"), ch("bashir"))
	m.training = true
	for i in FT.ROUND_INTRO_FRAMES + 5:
		m.step(InputFrame.new(), InputFrame.new())
	m.f2.health = 3
	m.f1.super_meter = 0
	for i in 60 * 120:                 # two minutes: no clock
		m.step(InputFrame.new(), InputFrame.new())
	eq(m.phase, MatchSim.Phase.FIGHT, "no time-out")
	eq(m.f2.health, m.f2.max_health, "health refills in neutral")
	eq(m.f1.super_meter, FT.MAX_SUPER_METER, "the meter refills too")
	m.f2.health = 0
	m.step(InputFrame.new(), InputFrame.new())
	eq(m.phase, MatchSim.Phase.FIGHT, "no KO")
	check(m.f2.health >= 1)
