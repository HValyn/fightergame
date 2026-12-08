## Quick balance table: CPU vs CPU win rates for every pair of fighters (docs/RELEASE_PLAN.md phase 5 grows this).
##
##   godot --headless --path godot -s res://tools/balance.gd -- [--chars=hamza,ali,...] [--seeds=10] [--level=HARD]
##   scripts/balance.sh [same args]   # one process per row fighter, all cores; merges the tables
##
## --first-seed=N starts the seeds at N (so seed ranges can run in parallel). --rows=a,b plays only the matches where those fighters are P1 and, with --raw, prints the counts as one JSON line
## (BALANCE_RAW {...}) for scripts/balance.sh to merge.
##
## Default fighters: the release roster. Each pair plays --seeds matches on each side. Prints a Markdown table of
## the row fighter's win % against the column fighter, plus average match length and supers used.
## Caveat: this measures the generic CPU's playstyle, not true balance; it finds outliers.
extends SceneTree


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var ids: Array = CharacterDB.selectable_ids()
	if args.has("chars"):
		ids = Array(str(args["chars"]).split(","))
	if args.has("list"):
		print("BALANCE_IDS " + ",".join(PackedStringArray(ids)))
		quit()
		return
	if args.has("merge"):
		_merge(ids, str(args["merge"]))
		quit()
		return
	var rows: Array = ids
	if args.has("rows"):
		rows = Array(str(args["rows"]).split(","))
	var seeds := int(args.get("seeds", "10"))
	var first_seed := int(args.get("first-seed", "0"))
	var level: String = args.get("level", "HARD")
	var wins := {}
	var games := {}
	var supers := {}
	var frames_total := 0
	var matches := 0
	for a: String in ids:
		supers[a] = 0
	for a: String in rows:
		for b: String in ids:
			if a == b:
				continue
			for sd in range(first_seed, first_seed + seeds):
				var m := MatchSim.new(CharacterDB.get_character(a), CharacterDB.get_character(b))
				m.ai1 = AIController.new(m.f1.character, level, sd * 2 + 1)
				m.ai2 = AIController.new(m.f2.character, level, sd * 2 + 2)
				var was_super := [false, false]
				for i in 20000:
					m.step(null, null)
					var fs := m.fighters()
					for k in 2:
						var f: FighterSim = fs[k]
						var is_super := f.current_attack != null and f.current_attack.move_type == FT.MoveType.SUPER
						if is_super and not was_super[k]:
							supers[a if k == 0 else b] += 1
						was_super[k] = is_super
					if m.phase == MatchSim.Phase.MATCH_OVER:
						frames_total += i
						break
				matches += 1
				for pair: Array in [[a, b, 1], [b, a, 2]]:
					var key := "%s|%s" % [pair[0], pair[1]]
					games[key] = int(games.get(key, 0)) + 1
					if m.match_winner == int(pair[2]):
						wins[key] = int(wins.get(key, 0)) + 1
	if args.has("raw"):
		print("BALANCE_RAW " + JSON.stringify({"wins": wins, "games": games, "supers": supers,
			"frames": frames_total, "matches": matches}))
		quit()
		return
	print_table(ids, wins, games, supers, frames_total, matches)
	quit()


static func print_table(ids: Array, wins: Dictionary, games: Dictionary, supers: Dictionary, frames_total: int,
		matches: int) -> void:
	var out := PackedStringArray()
	out.append("| vs | " + " | ".join(ids) + " | overall |")
	out.append("|---" .repeat(ids.size() + 2) + "|")
	for a: String in ids:
		var row := PackedStringArray([a])
		var w := 0
		var g := 0
		for b: String in ids:
			if a == b:
				row.append("—")
				continue
			var key := "%s|%s" % [a, b]
			row.append("%d%%" % roundi(100.0 * int(wins.get(key, 0)) / maxi(1, int(games.get(key, 0)))))
			w += int(wins.get(key, 0))
			g += int(games.get(key, 0))
		row.append("**%d%%**" % roundi(100.0 * w / maxi(1, g)))
		out.append("| " + " | ".join(row) + " |")
	print("\n".join(out))
	print("\n%d matches, average %.1f s; supers used: %s" % [matches, frames_total / float(maxi(1, matches)) / 60.0, str(supers)])


## Adds up the BALANCE_RAW lines in `path` (one per process) and prints the table.
static func _merge(ids: Array, path: String) -> void:
	var wins := {}
	var games := {}
	var supers := {}
	var frames := 0
	var matches := 0
	for line in FileAccess.get_file_as_string(path).split("\n", false):
		var d: Dictionary = JSON.parse_string(line.trim_prefix("BALANCE_RAW "))
		for pair: Array in [[wins, d["wins"]], [games, d["games"]], [supers, d["supers"]]]:
			var into: Dictionary = pair[0]
			var src: Dictionary = pair[1]
			for k: String in src:
				into[k] = int(into.get(k, 0)) + int(src[k])
		frames += int(d["frames"])
		matches += int(d["matches"])
	print_table(ids, wins, games, supers, frames, matches)
