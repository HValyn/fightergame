## Invariant fuzzing ("soak"): plays many seeded matches with random, mashing, motion-input and CPU players
## and checks after EVERY frame that the simulation is still sane. Also runs the rollback check:
## snapshot -> simulate -> restore -> re-simulate must give the same state hash.
##
## Used by tests/test_soak.gd (a short run on every push) and tools/soak.gd (long runs by hand / nightly).
## Everything is seeded, so any failure is reproduced exactly by its match seed.
class_name SoakRunner
extends RefCounted

const SOURCES := ["random", "masher", "motion", "ai", "simple"]   # simple = the player scheme (simple_controls)
const MAX_MATCH_FRAMES := 3 * (FT.ROUND_TIME_SECONDS * FT.FPS + FT.ROUND_INTRO_FRAMES + FT.ROUND_OUTRO_FRAMES) + 600
## A fighter may stay in a state it can't leave by itself (stun, attack, dash, air) at most this long.
const STUCK_FRAMES := 600
const FREE_STATES := [FT.State.IDLE, FT.State.WALK_FORWARD, FT.State.WALK_BACKWARD, FT.State.CROUCH]
const EPS := 0.01
## fighter_sim.gd clamps with an integer half width (75 px wide -> 37), pushboxes with a float one (37.5).
const EDGE_SLACK := 0.5 + EPS

var rollback_every := 0        # frames between rollback checks (0 = off)
var rollback_length := 8       # frames re-simulated per check
var max_failures := 5

# results
var failures: Array[String] = []
## Problems we know about and haven't decided how to fix yet: reported, but they don't fail the run.
var known_issues: Array[String] = []
var matches := 0
var frames := 0
var rollback_checks := 0
var round_endings := {"ko": 0, "time": 0, "draw": 0}
var wins := {}                 # "a vs b" -> [p1 wins, p2 wins]
var usec := 0


## Play `count` matches with seeds base_seed, base_seed+1, ...
func run(count: int, base_seed: int, only_chars: Array = []) -> void:
	var t0 := Time.get_ticks_usec()
	for i in count:
		if failures.size() >= max_failures:
			break
		play(base_seed + i, only_chars)
	usec += Time.get_ticks_usec() - t0


## One match, fully determined by `match_seed`. Returns false on the first broken invariant.
func play(match_seed: int, only_chars: Array = []) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = match_seed
	var ids: Array = only_chars if not only_chars.is_empty() else CharacterDB.ids()
	var c1: String = ids[rng.randi_range(0, ids.size() - 1)]
	var c2: String = ids[rng.randi_range(0, ids.size() - 1)]
	var s1: String = SOURCES[rng.randi_range(0, SOURCES.size() - 1)]
	var s2: String = SOURCES[rng.randi_range(0, SOURCES.size() - 1)]
	var m := MatchSim.new(CharacterDB.get_character(c1), CharacterDB.get_character(c2))
	var src1 := InputSource.new(s1, rng.randi(), m, 1)
	var src2 := InputSource.new(s2, rng.randi(), m, 2)
	var tag := "seed=%d %s(%s) vs %s(%s)" % [match_seed, c1, s1, c2, s2]

	var same_state := [0, 0]
	var last_state := [-1, -1]
	var next_rollback := rollback_every if rollback_every > 0 else -1
	var recording: Array = []          # [[i1, i2], ...] during a rollback window
	var snap: Dictionary = {}
	var draws := 0

	while m.phase != MatchSim.Phase.MATCH_OVER:
		if m.frame >= MAX_MATCH_FRAMES:
			return _fail(tag, m, "match did not finish within %d frames" % MAX_MATCH_FRAMES)
		if m.frame == next_rollback:
			snap = SimState.capture(m)
			recording = []
		var i1 := src1.next()
		var i2 := src2.next()
		m.step(i1, i2)
		frames += 1
		if snap.size() > 0:
			recording.append([i1, i2])
			if recording.size() == rollback_length:
				var err := _rollback(m, snap, recording)
				if err != "":
					return _fail(tag, m, err)
				snap = {}
				next_rollback = m.frame + rollback_every
		var errs := check_invariants(m)
		for k in 2:
			var f: FighterSim = m.fighters()[k]
			same_state[k] = same_state[k] + 1 if f.state == last_state[k] else 0
			last_state[k] = f.state
			if same_state[k] > STUCK_FRAMES and not (f.state in FREE_STATES) and m.phase == MatchSim.Phase.FIGHT:
				errs.append("P%d stuck in %s for %d frames" % [k + 1, FT.state_name(f.state), same_state[k]])
		if not errs.is_empty():
			return _fail(tag, m, "; ".join(errs))
		if m.phase == MatchSim.Phase.OUTRO and m.phase_timer == FT.ROUND_OUTRO_FRAMES - 1:
			round_endings[m.round_end_reason] = int(round_endings.get(m.round_end_reason, 0)) + 1
			if m.round_winner == 0:
				draws += 1

	matches += 1
	var key := "%s vs %s" % [c1, c2]
	var w: Array = wins.get(key, [0, 0])
	w[m.match_winner - 1] += 1
	wins[key] = w
	return true


## Snapshot was taken before `recording` was played. Restore it, replay the same inputs, compare.
func _rollback(m: MatchSim, snap: Dictionary, recording: Array) -> String:
	rollback_checks += 1
	var expected := SimState.digest(m)
	var after := SimState.capture(m)
	SimState.restore(m, snap)
	for io: Array in recording:
		m.step(io[0], io[1])
	var got := SimState.digest(m)
	if got != expected:
		SimState.restore(m, after)
		return "rollback mismatch: re-simulating %d frames from a snapshot gave a different state" % recording.size()
	return ""


## Every rule that must hold after every frame. Returns the broken ones.
static func check_invariants(m: MatchSim) -> Array[String]:
	var errs: Array[String] = []
	for k in 2:
		var f: FighterSim = m.fighters()[k]
		var p := "P%d %s: " % [k + 1, FT.state_name(f.state)]
		var hw := f.character.width / 2.0
		if f.health < 0 or f.health > f.max_health:
			errs.append(p + "health %d outside [0, %d]" % [f.health, f.max_health])
		if f.super_meter < 0 or f.super_meter > FT.MAX_SUPER_METER:
			errs.append(p + "meter %d outside [0, %d]" % [f.super_meter, FT.MAX_SUPER_METER])
		if f.pos_x < hw - EDGE_SLACK or f.pos_x > FT.SCREEN_W - hw + EDGE_SLACK:
			errs.append(p + "x=%.2f outside the stage" % f.pos_x)
		if f.pos_y > FT.GROUND_Y + EPS:
			errs.append(p + "y=%.2f below the floor" % f.pos_y)
		if not is_finite(f.pos_x) or not is_finite(f.pos_y) or not is_finite(f.vel_x) or not is_finite(f.vel_y):
			errs.append(p + "non-finite position/velocity")
		# hitstun_frames is left out on purpose: it runs below 0 while a juggled fighter falls (hitstun lasts until
		# landing). Getting stuck there is caught by the stuck-state check instead.
		# blockstun_frames may read -1: a move with blockstun 0 (Shadow Port) still puts the blocker in
		# BLOCKSTUN for one frame, and the counter is decremented once more as it leaves.
		for counter: String in ["hitstop_frames", "blockstun_frames", "knockdown_timer", "dash_timer"]:
			if int(f.get(counter)) < (-1 if counter == "blockstun_frames" else 0):
				errs.append(p + "%s = %d" % [counter, int(f.get(counter))])
		if f.in_attack:
			if f.current_attack == null:
				errs.append(p + "attack state without a current attack")
			elif f.attack_frame > f.current_attack.total_frames():
				errs.append(p + "%s at attack_frame %d > %d total" % [f.current_attack.id, f.attack_frame, f.current_attack.total_frames()])
	var owned := [0, 0]
	for pr: ProjectileSim in m.projectiles:
		if pr.alive:
			owned[pr.owner.player_id - 1] += 1
	if owned[0] > 1 or owned[1] > 1:
		errs.append("more than one projectile per player: %s" % str(owned))
	if m.round_frames_left < 0:
		errs.append("round timer negative: %d" % m.round_frames_left)
	if m.p1_score > FT.ROUNDS_TO_WIN or m.p2_score > FT.ROUNDS_TO_WIN:
		errs.append("score %d-%d past the match end" % [m.p1_score, m.p2_score])
	return errs


func _fail(tag: String, m: MatchSim, msg: String) -> bool:
	failures.append("%s frame=%d round=%d: %s\n    repro: godot --headless --path godot -s res://tools/soak.gd -- --seed=%s --matches=1"
		% [tag, m.frame, m.current_round, msg, tag.get_slice(" ", 0).trim_prefix("seed=")])
	return false


func summary() -> String:
	var secs := usec / 1_000_000.0
	var lines: Array[String] = []
	lines.append("soak: %d matches, %d frames, %d rollback checks, %d failures" % [matches, frames, rollback_checks, failures.size()])
	if not known_issues.is_empty():
		lines.append("known issue (not a failure): %d matches stuck in repeated drawn rounds, e.g. %s" % [known_issues.size(), known_issues[0]])
	lines.append("rounds ended by KO %d, time %d, draw %d" % [int(round_endings.get("ko", 0)), int(round_endings.get("time", 0)), int(round_endings.get("draw", 0))])
	if secs > 0:
		lines.append("speed: %.0f sim frames/s (%.3f ms per frame, both fighters)" % [frames / secs, secs * 1000.0 / maxi(frames, 1)])
	return "\n".join(lines)


## Deterministic fake player. "ai" hands the side to an AIController (MatchSim then ignores our input).
class InputSource:
	var kind := ""
	var rng := RandomNumberGenerator.new()
	var m: MatchSim
	var side := 1
	var held := InputFrame.new()
	var queue: Array[InputFrame] = []
	var mash_button := "punch"
	var dir := "neutral"

	func _init(k: String, seed_value: int, match_sim: MatchSim, s: int) -> void:
		kind = k
		rng.seed = seed_value
		m = match_sim
		side = s
		mash_button = ["punch", "kick", "special"][rng.randi_range(0, 2)]
		if kind == "ai":
			var diff: String = AIController.DIFFICULTY_ORDER[rng.randi_range(0, 3)]
			var me: FighterSim = m.f1 if side == 1 else m.f2
			var ai := AIController.new(me.character, diff, rng.randi())
			if side == 1: m.ai1 = ai
			else: m.ai2 = ai
		elif kind == "simple":
			(m.f1 if side == 1 else m.f2).simple_controls = true

	func next() -> InputFrame:
		match kind:
			"random": return _random()
			"masher": return _masher()
			"motion": return _motion()
			"simple": return _simple()
		return null

	func _dir_frame(d: String) -> InputFrame:
		var f := InputFrame.new()
		for part: String in ["up", "down", "left", "right"]:
			if d.contains(part):
				f.set(part, true)
		return f

	func _random() -> InputFrame:
		if rng.randf() < 0.15:
			dir = ["neutral", "left", "right", "up", "down", "upleft", "upright", "downleft", "downright"][rng.randi_range(0, 8)]
		var f := _dir_frame(dir)
		for b: String in ["punch", "kick", "special", "heavy"]:
			# keep a held button down for a bit, otherwise press now and then
			f.set(b, rng.randf() < (0.6 if held.get(b) else 0.08))
		held = f
		return f

	## A casual player: holds or mashes ATTACK, SPECIAL with a direction now and then, SUPER when it feels like it.
	func _simple() -> InputFrame:
		if rng.randf() < 0.12:
			dir = ["neutral", "left", "right", "up", "down", "downleft", "downright"][rng.randi_range(0, 6)]
		var f := _dir_frame(dir)
		f.punch = rng.randf() < (0.85 if held.punch else 0.25)
		f.special = not held.special and rng.randf() < 0.04
		f.super_btn = not held.super_btn and rng.randf() < 0.02
		held = f
		return f

	func _masher() -> InputFrame:
		if rng.randf() < 0.1:
			dir = ["neutral", "left", "right", "down", "downright", "downleft"][rng.randi_range(0, 5)]
		var f := _dir_frame(dir)
		f.set(mash_button, not held.get(mash_button))
		if rng.randf() < 0.05:
			f.heavy = true
		held = f
		return f

	func _motion() -> InputFrame:
		if queue.is_empty():
			var me: FighterSim = m.f1 if side == 1 else m.f2
			var gap := rng.randi_range(0, 20)
			for k in gap:
				queue.append(InputFrame.new())
			var motions := AIController.MOTION_SEQUENCES.keys()
			var mo: int = motions[rng.randi_range(0, motions.size() - 1)]
			var button: String = ["punch", "kick", "special"][rng.randi_range(0, 2)]
			queue.append_array(AIController.build_motion_inputs(mo, button, me.facing_right))
		return queue.pop_front()
