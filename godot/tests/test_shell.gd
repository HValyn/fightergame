## The game shell (main.gd + the menu screens): title -> menu -> select -> VS -> fight -> pause/results, and what
## each menu mode sets up. Drives the real scene through its methods and signals (no rendering needed).
extends TestCase


func _main() -> Node:
	var m: Node = load("res://scenes/main.tscn").instantiate()
	tree.root.add_child(m)
	return m


func test_title_to_fight() -> void:
	var m := _main()
	eq(m.screen, m.Screen.TITLE, "opens on the title screen")
	check(m.current is TitleScreen)
	(m.current as TitleScreen).start.emit()
	eq(m.screen, m.Screen.MENU)
	(m.current as MainMenu).chosen.emit("ARCADE")
	eq(m.screen, m.Screen.SELECT)
	var cs := m.current as CharacterSelect
	eq(cs.mode, "ARCADE")
	eq(cs.char_ids.size(), 6, "the release six on the cards")
	cs.confirmed.emit("hamza", "mahnaz")
	eq(m.screen, m.Screen.VS)
	(m.current as VsScreen).finished.emit()
	eq(m.screen, m.Screen.FIGHT)
	check(m.current == null, "no menu over the fight")
	var sim: MatchSim = m.sim
	check(sim != null, "a match is running")
	eq(sim.f1.character.id, "hamza")
	eq(sim.f2.character.id, "mahnaz")
	check(sim.ai1 == null and sim.ai2 != null, "arcade: human vs CPU")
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


func test_arcade_cpu_draws_someone_else() -> void:
	var cs := CharacterSelect.new(null, ["hamza", "ali", "bashir"], "ARCADE")
	tree.root.add_child(cs)
	var got: Array = []
	cs.confirmed.connect(func(a: String, b: String): got.append_array([a, b]))
	cs._confirm(cs._cards[0])
	for i in 10:
		cs._process(0.2)
	eq(got.size(), 2, "the CPU's pick locks and the screen moves on")
	if got.size() == 2:
		eq(got[0], "hamza")
		check(got[1] != "hamza", "the CPU picks a different fighter")
	cs.free()


func test_every_release_fighter_has_a_portrait() -> void:
	for id: String in CharacterDB.selectable_ids():
		check(UiKit.portrait(id) != null, "%s has no assets/portraits/%s.jpg (tools/ui/import_portraits.py)" % [id, id])
