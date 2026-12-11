## Where does each fighter's damage come from? Plays CPU vs CPU matches (like balance.gd) and credits every hit
## and armoured hit to the attacker's move at that moment (a hit with no melee attack out = their projectile).
## Prints, per fighter, the share of all damage dealt by each move, hits landed, damage per match and how often
## each move was blocked. Use it before retuning (CLAUDE.md: find out which moves deal the damage first).
##
##   godot --headless --path godot -s res://tools/damage_report.gd -- [--rows=ali] [--seeds=6] [--level=HARD]
##
## --rows limits the fighters reported (each plays everyone, on both sides); --vs=a,b limits the opponents. --raw prints one JSON line
## (DAMAGE_RAW) so several processes can run in parallel; --merge=FILE adds those lines up and prints the report.
extends SceneTree


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if args.has("merge"):
		var total := {}
		for line in FileAccess.get_file_as_string(str(args["merge"])).split("\n", false):
			if line.begins_with("DAMAGE_RAW "):
				_add(total, JSON.parse_string(line.trim_prefix("DAMAGE_RAW ")))
		_print(total)
		quit()
		return
	var ids: Array = CharacterDB.selectable_ids()
	var rows: Array = Array(str(args["rows"]).split(",")) if args.has("rows") else ids
	var opponents: Array = Array(str(args["vs"]).split(",")) if args.has("vs") else ids
	var seeds := int(args.get("seeds", "6"))
	var level: String = args.get("level", "HARD")
	var stats := {}          # fighter -> {"moves": {move -> [damage, hits, blocked]}, "matches": n, "dealt": n}
	for a: String in rows:
		for b: String in opponents:
			if a == b:
				continue
			for sd in seeds:
				for side in 2:                    # a as P1, then as P2
					var p1 := a if side == 0 else b
					var p2 := b if side == 0 else a
					_play(p1, p2, level, sd * 7 + side, stats, a)
	if args.has("raw"):
		print("DAMAGE_RAW " + JSON.stringify(stats))
	else:
		_print(stats)
	quit()


## One match; only `who`'s damage is recorded.
func _play(p1: String, p2: String, level: String, seed_value: int, stats: Dictionary, who: String) -> void:
	var m := MatchSim.new(CharacterDB.get_character(p1), CharacterDB.get_character(p2))
	m.ai1 = AIController.new(m.f1.character, level, seed_value * 2 + 1)
	m.ai2 = AIController.new(m.f2.character, level, seed_value * 2 + 2)
	var me_idx := 0 if p1 == who else 1
	if not stats.has(who):
		stats[who] = {"moves": {}, "matches": 0, "dealt": 0}
	var st: Dictionary = stats[who]
	st["matches"] += 1
	for i in 20000:
		m.step(null, null)
		var me: FighterSim = m.fighters()[me_idx]
		var opp: FighterSim = m.fighters()[1 - me_idx]
		for e in opp.events:
			var t: String = e["type"]
			if t != "hit" and t != "armor" and t != "block":
				continue
			var move := me.current_attack.id if me.current_attack else "(projectile)"
			var row: Array = st["moves"].get(move, [0, 0, 0])
			if t == "block":
				row[2] += 1
			else:
				row[0] += int(e.get("damage", 0))
				row[1] += 1
				st["dealt"] += int(e.get("damage", 0))
			st["moves"][move] = row
		if m.phase == MatchSim.Phase.MATCH_OVER:
			break


static func _add(total: Dictionary, part: Dictionary) -> void:
	for who: String in part:
		var p: Dictionary = part[who]
		if not total.has(who):
			total[who] = {"moves": {}, "matches": 0, "dealt": 0}
		var t: Dictionary = total[who]
		t["matches"] += int(p["matches"])
		t["dealt"] += int(p["dealt"])
		for mv: String in p["moves"]:
			var r: Array = t["moves"].get(mv, [0, 0, 0])
			var q: Array = p["moves"][mv]
			for k in 3:
				r[k] = int(r[k]) + int(q[k])
			t["moves"][mv] = r


static func _print(stats: Dictionary) -> void:
	for who: String in stats:
		var st: Dictionary = stats[who]
		var dealt: int = maxi(1, int(st["dealt"]))
		var n: int = maxi(1, int(st["matches"]))
		print("\n## %s: %d damage per match (%d matches)" % [who, roundi(float(dealt) / n), n])
		print("| move | share | damage/match | hits/match | blocked/match |")
		print("|---|---|---|---|---|")
		var moves: Array = st["moves"].keys()
		moves.sort_custom(func(x, y): return int(st["moves"][x][0]) > int(st["moves"][y][0]))
		for mv: String in moves:
			var r: Array = st["moves"][mv]
			print("| %s | %d%% | %.1f | %.1f | %.1f |" % [mv, roundi(100.0 * int(r[0]) / dealt), float(r[0]) / n,
				float(r[1]) / n, float(r[2]) / n])
