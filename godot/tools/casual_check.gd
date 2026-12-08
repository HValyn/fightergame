## How often does a casual player beat the CPU? A "casual bot" with the simple controls walks in, mashes ATTACK,
## throws a special now and then, presses SUPER when the button glows and blocks only sometimes. It plays whole
## matches against the CPU at each skill (adaptive CPU off, then on) and prints the human win rate.
##   godot --headless --path godot -s res://tools/casual_check.gd [-- --matches=30]
extends SceneTree


class CasualBot:
	var rng := RandomNumberGenerator.new()
	var me: FighterSim
	var opp: FighterSim
	var held_attack := false
	var blocking := 0

	func _init(m: FighterSim, o: FighterSim, seed_value: int) -> void:
		me = m
		opp = o
		rng.seed = seed_value

	func next() -> InputFrame:
		var f := InputFrame.new()
		var toward_right := opp.pos_x > me.pos_x
		var gap := absf(opp.pos_x - me.pos_x)
		# blocks a third of the opponent's attacks (casual players aren't great at it)
		if blocking > 0:
			blocking -= 1
			f.left = toward_right
			f.right = not toward_right
			return f
		if opp.in_attack and opp.attack_frame == 1 and rng.randf() < 0.33:
			blocking = 18
		if gap > 130.0:
			f.right = toward_right
			f.left = not toward_right
			if rng.randf() < 0.03:
				f.special = true                      # neutral special from range
		else:
			held_attack = held_attack if rng.randf() < 0.9 else not held_attack
			f.punch = held_attack or rng.randf() < 0.3
			if rng.randf() < 0.04:
				f.special = true
				if rng.randf() < 0.5:
					f.down = true
		if Main_super_ready(me) and rng.randf() < 0.1:
			f.super_btn = true
		return f

	static func Main_super_ready(f: FighterSim) -> bool:
		for sp in f.character.specials:
			if sp.is_super and f.super_meter >= sp.meter_cost:
				return true
		return false


func _init() -> void:
	var matches := 30
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--matches="):
			matches = int(a.get_slice("=", 1))
	var ids := CharacterDB.selectable_ids(false)
	print("casual bot (simple controls) vs CPU, %d matches per row, human win %%:" % matches)
	for adaptive in [false, true]:
		for skill: float in [-1.0, 0.0, 1.0, 2.0]:
			var wins := 0
			var draws := 0
			for n in matches:
				var p1: String = ids[n % ids.size()]
				var p2: String = ids[(n * 7 + 3) % ids.size()]
				var m := MatchSim.new(CharacterDB.get_character(p1), CharacterDB.get_character(p2))
				m.f1.simple_controls = true
				m.ai2 = AIController.new(m.f2.character, skill, 1000 + n)
				m.adaptive_cpu = adaptive
				var bot := CasualBot.new(m.f1, m.f2, 50 + n)
				var guard := 0
				while not m.match_over or m.phase != MatchSim.Phase.MATCH_OVER:
					m.step(bot.next())
					guard += 1
					if guard > 60 * 60 * 6:
						break
				if m.match_winner == 1: wins += 1
				elif m.match_winner == 0: draws += 1
			print("  skill %5.1f (%s)  adaptive %-5s  human wins %3d %%  draws %d" % [skill,
				AIController.new(CharacterDB.get_character(ids[0]), skill, 1).difficulty_name, str(adaptive),
				roundi(100.0 * wins / matches), draws])
	quit()
