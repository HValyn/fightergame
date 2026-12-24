## A whole match: two fighters, projectiles, pushboxes, round timer, best-of-3.
## Deterministic: same inputs + same AI seed -> same match. One step() == one frame.
class_name MatchSim
extends RefCounted

enum Phase { INTRO, FIGHT, OUTRO, MATCH_OVER }

const P1_START_X := 440.0
const P2_START_X := 760.0
## The furthest the two can be apart: one camera size shows both (whoever moves away stops there).
const MAX_GAP := 400.0

var f1: FighterSim
var f2: FighterSim
var ai1: AIController = null          # set to let the CPU drive a side
var ai2: AIController = null
## Adaptive CPU (casual players should win often): with exactly one CPU side, each round's result nudges its
## skill: the human lost the round -> easier, the human won with lots of health left -> a bit harder.
## Deterministic (a function of round results only).
var adaptive_cpu := false
const ADAPT_LOSS_STEP := -0.5
const ADAPT_EASY_WIN_STEP := 0.25
const ADAPT_EASY_WIN_HEALTH := 0.7
var projectiles: Array[ProjectileSim] = []

var phase: int = Phase.INTRO
var phase_timer := FT.ROUND_INTRO_FRAMES
var frame := 0
var round_frames_left := FT.ROUND_TIME_SECONDS * FT.FPS
var current_round := 1
var p1_score := 0
var p2_score := 0
var round_winner := 0                 # 0 none/draw, 1 or 2
var match_winner := 0                 # 0 = drawn match (only meaningful once match_over)
var match_over := false
var round_end_reason := ""            # "ko" / "time" / "draw"
var timer_enabled := true
## Training (practice mode): no clock, nobody is KO'd (health stops at 1), and a fighter back in
## neutral for TRAINING_REFILL_FRAMES gets full health and a full super meter again.
var training := false
const TRAINING_REFILL_FRAMES := 60
var _neutral_frames: Array[int] = [0, 0]

var _ai_last_combo := [0, 0]
var _ai_was_blocked := [false, false]


func _init(c1: CharacterData, c2: CharacterData) -> void:
	f1 = FighterSim.new(c1, P1_START_X, 1)
	f2 = FighterSim.new(c2, P2_START_X, 2)
	f2.facing = -1


func fighters() -> Array[FighterSim]:
	return [f1, f2]


func opponent_of(f: FighterSim) -> FighterSim:
	return f2 if f == f1 else f1


## Seconds left on the round clock (for the HUD).
func time_left() -> int:
	return ceili(round_frames_left / float(FT.FPS))


## Advance one frame. i1/i2 are ignored for sides driven by an AIController.
func step(i1: InputFrame = null, i2: InputFrame = null) -> void:
	i1 = i1 if i1 else InputFrame.new()
	i2 = i2 if i2 else InputFrame.new()
	f1.clear_events()
	f2.clear_events()
	match phase:
		Phase.INTRO:
			# fighters idle in place; inputs are ignored but still advance buffers
			f1.update(f2, frame, InputFrame.new())
			f2.update(f1, frame, InputFrame.new())
			phase_timer -= 1
			if phase_timer <= 0:
				phase = Phase.FIGHT
		Phase.FIGHT:
			_step_fight(i1, i2)
		Phase.OUTRO:
			# let knockback / animations settle
			f1.update(f2, frame, InputFrame.new())
			f2.update(f1, frame, InputFrame.new())
			_step_projectiles()
			_resolve_pushboxes()
			phase_timer -= 1
			if phase_timer <= 0:
				if match_over:
					phase = Phase.MATCH_OVER
				else:
					next_round()
		Phase.MATCH_OVER:
			pass
	frame += 1


func _step_fight(i1: InputFrame, i2: InputFrame) -> void:
	var from1 := f1.pos_x
	var from2 := f2.pos_x
	for f in fighters():
		f.projectile_active = projectiles.any(func(p): return p.owner == f and p.alive)

	if ai1: i1 = ai1.think(f1, f2, frame, projectiles)
	f1.update(f2, frame, i1)
	if ai2: i2 = ai2.think(f2, f1, frame, projectiles)
	f2.update(f1, frame, i2)

	for f in fighters():
		if f.pending_projectile:
			projectiles.append(ProjectileSim.spawn(f, f.pending_projectile))
			f.pending_projectile = null

	_notify_ai(ai1, f1, 0)
	_notify_ai(ai2, f2, 1)
	_step_projectiles()
	_resolve_pushboxes()
	_hold_together(from1, from2)

	if training:
		_training_refill()
	elif timer_enabled:
		round_frames_left -= 1
	_check_round_end()


func _training_refill() -> void:
	var fs := fighters()
	for k in 2:
		var f: FighterSim = fs[k]
		f.health = maxi(1, f.health)
		var neutral := f.is_grounded and not f.in_attack and not FT.stunned(f.state) \
			and f.state != FT.State.BLOCKSTUN
		_neutral_frames[k] = _neutral_frames[k] + 1 if neutral else 0
		if _neutral_frames[k] >= TRAINING_REFILL_FRAMES:
			f.health = f.max_health
			f.super_meter = FT.MAX_SUPER_METER


func _notify_ai(ai: AIController, f: FighterSim, idx: int) -> void:
	if ai == null:
		return
	if f.combo_count > _ai_last_combo[idx]:
		ai.on_hit_landed(f.combo_count, f.current_attack.id if f.current_attack else "")
	_ai_last_combo[idx] = f.combo_count
	if f.attack_was_blocked and not _ai_was_blocked[idx]:
		ai.on_blocked()
	_ai_was_blocked[idx] = f.attack_was_blocked


func _step_projectiles() -> void:
	# opposing projectiles cancel each other
	for a in projectiles:
		for b in projectiles:
			if a != b and a.alive and b.alive and a.owner != b.owner and a.box().intersects(b.box()):
				a.alive = false
				b.alive = false
	for p in projectiles:
		p.step(opponent_of(p.owner))
	projectiles = projectiles.filter(func(p): return p.alive)


func _resolve_pushboxes() -> void:
	if f1.pushbox == null or f2.pushbox == null or not f1.pushbox.intersects(f2.pushbox):
		return
	var w1 := f1.character.width / 2
	var w2 := f2.character.width / 2
	var overlap: int
	if f1.x < f2.x:
		overlap = (f1.x + w1) - (f2.x - w2)
	else:
		overlap = (f2.x + w2) - (f1.x - w1)
	if overlap <= 0:
		return
	var push := overlap / 2 + 1
	if f1.x < f2.x:
		f1.pos_x -= push
		f2.pos_x += push
	else:
		f1.pos_x += push
		f2.pos_x -= push
	# keep both inside the stage; the one pinned on a wall pushes the other
	for f in fighters():
		var hw := f.character.width / 2.0
		f.pos_x = clampf(f.pos_x, hw, FT.SCREEN_W - hw)


## Keeps the gap within MAX_GAP: whoever moved apart this frame gives way, in proportion.
func _hold_together(from1: float, from2: float) -> void:
	var over := absf(f1.pos_x - f2.pos_x) - MAX_GAP
	if over <= 0.0:
		return
	var moved1 := absf(f1.pos_x - from1)
	var moved2 := absf(f2.pos_x - from2)
	var share := 0.5 if moved1 + moved2 < 0.001 else moved1 / (moved1 + moved2)
	var toward := 1.0 if f2.pos_x > f1.pos_x else -1.0
	f1.pos_x += toward * over * share
	f2.pos_x -= toward * over * (1.0 - share)
	f1._update_boxes()
	f2._update_boxes()


func _check_round_end() -> void:
	var ko1 := f1.health <= 0
	var ko2 := f2.health <= 0
	if ko1 or ko2:
		round_end_reason = "ko"
		if ko1 and ko2:
			_end_round(0)
		else:
			_end_round(2 if ko1 else 1)
	elif timer_enabled and round_frames_left <= 0:
		round_end_reason = "time"
		var r1 := f1.health / float(f1.max_health)
		var r2 := f2.health / float(f2.max_health)
		_end_round(0 if is_equal_approx(r1, r2) else (1 if r1 > r2 else 2))


## A drawn round (equal health at time-out, or a double KO) counts as a round for BOTH players, so a match
## always ends within 3 rounds. If both reach ROUNDS_TO_WIN together, the match is a draw (match_winner 0).
## Called before the next round starts (round_winner and the healths still describe the round just played).
func _adapt_cpu() -> void:
	if not adaptive_cpu or (ai1 == null) == (ai2 == null):
		return
	var ai := ai1 if ai1 else ai2
	var cpu_side := 1 if ai1 else 2
	var human := f2 if ai1 else f1
	if round_winner == cpu_side:
		ai.set_skill(ai.skill + ADAPT_LOSS_STEP)
	elif round_winner != 0 and human.health >= human.max_health * ADAPT_EASY_WIN_HEALTH:
		ai.set_skill(ai.skill + ADAPT_EASY_WIN_STEP)


func _end_round(winner: int) -> void:
	round_winner = winner
	if winner == 1: p1_score += 1
	elif winner == 2: p2_score += 1
	else:
		round_end_reason = "draw" if round_end_reason == "time" else round_end_reason
		p1_score += 1
		p2_score += 1
	if p1_score >= FT.ROUNDS_TO_WIN or p2_score >= FT.ROUNDS_TO_WIN:
		match_over = true
		match_winner = 0 if p1_score == p2_score else (1 if p1_score > p2_score else 2)
	phase = Phase.OUTRO
	phase_timer = FT.ROUND_OUTRO_FRAMES


func next_round() -> void:
	_adapt_cpu()
	current_round += 1
	f1.reset(P1_START_X, true)          # meter carries over between rounds
	f2.reset(P2_START_X, true)
	f2.facing = -1
	projectiles.clear()
	if ai1: ai1.reset()
	if ai2: ai2.reset()
	_ai_last_combo = [0, 0]
	_ai_was_blocked = [false, false]
	round_winner = 0
	round_end_reason = ""
	round_frames_left = FT.ROUND_TIME_SECONDS * FT.FPS
	phase = Phase.INTRO
	phase_timer = FT.ROUND_INTRO_FRAMES
