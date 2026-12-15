## How often does a casual player beat the CPU? A "casual bot" with the simple controls walks in, mashes ATTACK,
## throws a special now and then, presses SUPER when the button glows and blocks only sometimes. It plays whole
## matches against the CPU at each skill (adaptive CPU off, then on) and prints the human win rate.
## It also prints how many of the bot's basic attacks (normals started from neutral) touched the opponent at all.
##   godot --headless --path godot -s res://tools/casual_check.gd [-- --matches=30 --step-in=30]
## --step-in=N tries another step-in distance (FighterSim.STEP_IN_MAX); 0 = no step-in.
## --vs=jalal,pahar plays only against these CPU fighters (story mode's champion and boss).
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
	var vs: PackedStringArray = []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--matches="):
			matches = int(a.get_slice("=", 1))
		elif a == "--step-always":
			FighterSim.step_in_only_reaching = false
		elif a.begins_with("--vs="):
			vs = a.get_slice("=", 1).split(",")
		elif a.begins_with("--step-in="):
			FighterSim.step_in_max = float(a.get_slice("=", 1))
	var ids := CharacterDB.selectable_ids(false)
	var opps: Array = ids if vs.is_empty() else Array(vs)
	print("casual bot (simple controls) vs CPU, %d matches per row, step-in %d px, human win %%:" % [matches,
		int(FighterSim.step_in_max)])
	var basics := 0
	var missed := 0
	for adaptive in [false, true]:
		for skill: float in [-1.0, 0.0, 1.0, 2.0]:
			var wins := 0
			var draws := 0
			for n in matches:
				var p1: String = ids[n % ids.size()]
				var p2: String = opps[(n * 7 + 3) % opps.size()]
				var m := MatchSim.new(CharacterDB.get_character(p1), CharacterDB.get_character(p2))
				m.f1.simple_controls = true
				m.ai2 = AIController.new(m.f2.character, skill, 1000 + n)
				m.adaptive_cpu = adaptive
				var bot := CasualBot.new(m.f1, m.f2, 50 + n)
				var guard := 0
				var tracked: AttackData = null
				var touched := false
				while not m.match_over or m.phase != MatchSim.Phase.MATCH_OVER:
					m.step(bot.next())
					# basic-attack bookkeeping: a normal started from neutral, did it touch (hit/block/armor)?
					if tracked != null and m.f1.current_attack != tracked:
						basics += 1
						if not touched: missed += 1
						tracked = null
					if tracked == null and m.f1.current_attack != null and m.f1.chain_used.size() == 1 \
							and m.f1.current_attack.move_type == FT.MoveType.NORMAL and m.f1.is_grounded:
						tracked = m.f1.current_attack
						touched = false
					if tracked != null and m.f1.has_hit_opponent:
						touched = true
					guard += 1
					if guard > 60 * 60 * 6:
						break
				if m.match_winner == 1: wins += 1
				elif m.match_winner == 0: draws += 1
			print("  skill %5.1f (%s)  adaptive %-5s  human wins %3d %%  draws %d" % [skill,
				AIController.new(CharacterDB.get_character(ids[0]), skill, 1).difficulty_name, str(adaptive),
				roundi(100.0 * wins / matches), draws])
	print("basic attacks that missed: %d of %d (%d %%)" % [missed, basics, roundi(100.0 * missed / maxi(1, basics))])
	quit()
