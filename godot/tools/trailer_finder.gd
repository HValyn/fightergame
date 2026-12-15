## Finds good moments for the trailer (scripts/make_trailer.sh): plays CPU vs CPU exactly like the game's
## --autoplay does (same AI seeds, optional --full-meter) and prints, per match, the busiest window of hits and the
## first super that lands. Frames are sim steps from the start of the match (the game steps once per physics tick).
##
##   godot --headless --path godot -s res://tools/trailer_finder.gd -- --pairs=hamza:bashir,ali:sana --seeds=0-9
##     [--level=HARD] [--full-meter] [--window=240] [--limit=3600]
extends SceneTree


func _initialize() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var level: String = args.get("level", "HARD")
	var window := int(args.get("window", "240"))
	var limit := int(args.get("limit", "3600"))
	var seed_range := str(args.get("seeds", "0-9")).split("-")
	for pair in str(args.get("pairs", "hamza:bashir")).split(","):
		var ids := pair.split(":")
		for sd in range(int(seed_range[0]), int(seed_range[-1]) + 1):
			_play(ids[0], ids[1], level, sd, args.has("full-meter"), window, limit)
	quit()


func _play(p1: String, p2: String, level: String, sd: int, full: bool, window: int, limit: int) -> void:
	var m := MatchSim.new(CharacterDB.get_character(p1), CharacterDB.get_character(p2))
	m.ai1 = AIController.new(m.f1.character, level, sd)
	m.ai2 = AIController.new(m.f2.character, level, sd + 1)
	if full:
		m.f1.super_meter = FT.MAX_SUPER_METER
		m.f2.super_meter = FT.MAX_SUPER_METER
	var hits: Array[int] = []
	var super_at := -1
	var super_by := ""
	for i in limit:
		m.step(null, null)
		for k in 2:
			var me: FighterSim = m.fighters()[k]
			var opp: FighterSim = m.fighters()[1 - k]
			for e in opp.events:
				if e["type"] != "hit":
					continue
				hits.append(i)
				if super_at < 0 and me.current_attack and me.current_attack.move_type == FT.MoveType.SUPER:
					super_at = i
					super_by = me.character.id
		if m.phase == MatchSim.Phase.MATCH_OVER:
			break
	var best := 0
	var best_at := 0
	var j := 0
	for i in hits.size():
		while hits[i] - hits[j] > window:
			j += 1
		if i - j + 1 > best:
			best = i - j + 1
			best_at = hits[j]
	print("%s:%s seed=%d busiest=%d hits from %d  super=%s@%d" % [p1, p2, sd, best, best_at, super_by, super_at])
