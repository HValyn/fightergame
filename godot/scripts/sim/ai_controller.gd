## CPU opponent. Produces InputFrames exactly like a human would (including
## stick motions for specials) and never touches the fighter directly.
## Port of prototype/ai_controller.py with a seedable RNG.
class_name AIController
extends RefCounted

enum Behavior { IDLE, APPROACH, RETREAT, ATTACK, BLOCK, WAIT, JUMP_IN, MIXUP, USE_SPECIAL, PARRY }

const DIFFICULTIES := {
	"BEGINNER": {"reaction_frames": 30, "decision_interval": 45, "block_chance": 0.1, "punish_chance": 0.05,
		"combo_chance": 0.0, "aggression": 0.2, "special_chance": 0.02, "jawab_chance": 0.15},
	"EASY": {"reaction_frames": 20, "decision_interval": 30, "block_chance": 0.3, "punish_chance": 0.2,
		"combo_chance": 0.1, "aggression": 0.3, "special_chance": 0.05, "jawab_chance": 0.3},
	"MEDIUM": {"reaction_frames": 12, "decision_interval": 15, "block_chance": 0.6, "punish_chance": 0.5,
		"combo_chance": 0.4, "aggression": 0.5, "special_chance": 0.15, "jawab_chance": 0.5},
	"HARD": {"reaction_frames": 5, "decision_interval": 6, "block_chance": 0.85, "punish_chance": 0.8,
		"combo_chance": 0.7, "aggression": 0.65, "special_chance": 0.3, "jawab_chance": 0.65},
	"BRUTAL": {"reaction_frames": 2, "decision_interval": 3, "block_chance": 0.95, "punish_chance": 0.95,
		"combo_chance": 0.9, "aggression": 0.7, "special_chance": 0.4, "jawab_chance": 0.8},
}
const DIFFICULTY_ORDER := ["EASY", "MEDIUM", "HARD", "BRUTAL"]
## Skill is a number: 0 = EASY, 1 = MEDIUM, 2 = HARD, 3 = BRUTAL, -1 = BEGINNER (below the menu's easiest);
## fractions blend the neighbouring levels. The adaptive CPU (MatchSim.adaptive_cpu) moves it between rounds.
const SKILL_MIN := -1.0
const SKILL_MAX := 3.0

const FAR_RANGE := 250
const MID_RANGE := 150
const CLOSE_RANGE := 90
const CHARGE_HOLD_FRAMES := 42
## Nobody near? Walk in: the least chance per decision to come closer, at every level (a fight, not a waiting game).
const COME_CLOSER := 0.85
## An enemy projectile closer than this (px, moving toward me) is a threat the CPU reacts to.
const PROJECTILE_ALERT := 260
## Jumping over a projectile needs it at least this far away, or the jump is too late.
const PROJECTILE_JUMP_MIN := 110

## Stick motions for a RIGHT-facing fighter; mirrored when facing left.
## The button is pressed on the last entry.
static var MOTION_SEQUENCES := {
	FT.Motion.NONE: [[]],
	FT.Motion.QCF: [["down"], ["down", "right"], ["right"]],
	FT.Motion.QCB: [["down"], ["down", "left"], ["left"]],
	FT.Motion.DPF: [["right"], ["down"], ["down", "right"]],
	FT.Motion.DPB: [["left"], ["down"], ["down", "left"]],
	FT.Motion.HCF: [["left"], ["down", "left"], ["down"], ["down", "right"], ["right"]],
	FT.Motion.HCB: [["right"], ["down", "right"], ["down"], ["down", "left"], ["left"]],
	FT.Motion.CHARGE_BACK: _repeat([["left"]], CHARGE_HOLD_FRAMES) + [["right"]],
	FT.Motion.CHARGE_DOWN: _repeat([["down"]], CHARGE_HOLD_FRAMES) + [["up"]],
	FT.Motion.DOUBLE_QCF: [["down"], ["down", "right"], ["right"], ["down"], ["down", "right"], ["right"]],
	FT.Motion.ZIGZAG: [["down"], ["up"]],
}

var character: CharacterData
var difficulty_name := "MEDIUM"
var cfg: Dictionary
var skill := 1.0
var rng := RandomNumberGenerator.new()

var behavior: int = Behavior.IDLE
var think_timer := 0
var behavior_timer := 0
var queue: Array[InputFrame] = []
var _opp_attack_frames := 0
var block_decision: Variant = null    # null = undecided for this opponent attack
var _facing_right := true
var _resolver: MoveResolver = null
var _no_motion := MotionDetector.new()
var meter := 0                        # my super meter, refreshed every think()
var _step_in := 0                     # px my basic attacks step in (FighterSim step-in: on against a player)
## The enemy projectile being dealt with, identified by the frame it was spawned (-1 = none), and what was decided
## for it (decided once per projectile, like block_decision): 0 = let it hit, 1 = block, 2 = jump over.
var _threat_spawn := -1
var _threat_plan := 0
var _jawab_plan := -1           # while reeling with JAWAB ready: -1 = undecided, 1 = use it, 0 = not this time
var _parrying := false          # a parry stance's stick motion is being entered (finish it, don't block)
## Parry (counter-fighters): the chance to answer a slow attack with the stance instead of blocking, as a share of
## block_chance; and the chance per close-range decision to stand in the stance against pressure.
const PARRY_SHARE := 0.45
const PARRY_PREEMPT := 0.15


func _init(c: CharacterData, diff: Variant = "MEDIUM", seed_value: int = -1) -> void:
	character = c
	if diff is Dictionary:
		cfg = DIFFICULTIES["MEDIUM"].duplicate()
		cfg.merge(diff, true)
		difficulty_name = "CUSTOM"
	elif diff is float or diff is int:
		set_skill(float(diff))
	else:
		difficulty_name = str(diff)
		cfg = DIFFICULTIES.get(difficulty_name, DIFFICULTIES["MEDIUM"]).duplicate()
		skill = -1.0 if difficulty_name == "BEGINNER" else float(maxi(0, DIFFICULTY_ORDER.find(difficulty_name)))
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()


func set_skill(s: float) -> void:
	skill = clampf(s, SKILL_MIN, SKILL_MAX)
	cfg = cfg_for_skill(skill)
	difficulty_name = "SKILL %.2f" % skill


## The AI settings for a skill value, blending the two neighbouring difficulty levels.
static func cfg_for_skill(s: float) -> Dictionary:
	var levels := ["BEGINNER"] + DIFFICULTY_ORDER
	var x := clampf(s, SKILL_MIN, SKILL_MAX) - SKILL_MIN       # 0 .. 4 over levels
	var i := mini(int(floor(x)), levels.size() - 2)
	var t := x - i
	var a: Dictionary = DIFFICULTIES[levels[i]]
	var b: Dictionary = DIFFICULTIES[levels[i + 1]]
	var out := {}
	for k: String in a:
		var v := lerpf(float(a[k]), float(b[k]), t)
		out[k] = int(round(v)) if a[k] is int else v
	return out


static func _repeat(item: Array, n: int) -> Array:
	var out := []
	for i in n:
		out.append(item[0])
	return out


## One frame of thinking. `me` is the fighter this AI drives; `projectiles` are the match's live projectiles.
func think(me: FighterSim, opp: FighterSim, frame: int, projectiles: Array[ProjectileSim] = []) -> InputFrame:
	meter = me.super_meter
	_facing_right = me.facing_right
	_step_in = int(FighterSim.step_in_max) if (me.simple_controls or opp.simple_controls) else 0
	if not FT.stunned(me.state):
		_jawab_plan = -1
	elif me.jawab_ready():                    # decided once per beating
		if _jawab_plan < 0:
			_jawab_plan = 1 if rng.randf() < float(cfg["jawab_chance"]) else 0
		return InputFrame.parse("punch") if _jawab_plan == 1 else InputFrame.new()
	var dodge := _handle_projectile(me, frame, projectiles)
	if dodge:
		think_timer -= 1
		behavior_timer -= 1
		return dodge
	return update_from(opp.state, opp.x, opp.pos_y, me.x, opp.current_attack, me.facing_right)


## React to the nearest enemy projectile flying at me: block it, jump over it toward the thrower, or (on a failed
## roll) let it hit, like a human who missed it. Returns null when there's nothing to do.
func _handle_projectile(me: FighterSim, frame: int, projectiles: Array[ProjectileSim]) -> InputFrame:
	var threat: ProjectileSim = null
	var gap := 1 << 30
	for p in projectiles:
		if not p.alive or p.owner == me or p.vel_x == 0.0:
			continue
		var dx := me.pos_x - p.pos_x
		if signf(dx) != signf(p.vel_x):
			continue    # already past me / flying away
		var d := absi(int(dx)) - me.character.width / 2
		if d < gap:
			gap = d
			threat = p
	if threat == null or gap > PROJECTILE_ALERT:
		_threat_spawn = -1
		return null
	var spawn := frame - threat.age
	if spawn != _threat_spawn:
		_threat_spawn = spawn
		# React only after the usual human delay: a projectile spawned close is harder to deal with.
		var frames_to_hit := gap / maxf(1.0, absf(threat.vel_x))
		var r := rng.randf()
		var block_p := float(cfg["block_chance"])
		if frames_to_hit < float(cfg["reaction_frames"]):
			block_p *= 0.5
		var from_front := (threat.pos_x > me.pos_x) == me.facing_right
		if from_front and gap >= PROJECTILE_JUMP_MIN and r < float(cfg["aggression"]) * 0.45:
			_threat_plan = 2
		elif r < block_p:
			_threat_plan = 1
		else:
			_threat_plan = 0
		if _threat_plan == 2:
			queue.clear()
			behavior = Behavior.IDLE
			# A fighter with a hopping special (Sana's Tornado Kick) hops over it and attacks in one move.
			var hops: Array[CharacterData.SpecialMove] = []
			for sp in character.specials:
				if sp.meter_cost <= 0 and sp.attack.has("airborne") and sp.attack.damage > 0:
					hops.append(sp)
			if not hops.is_empty() and rng.randf() < 0.6:
				return _special_input(hops[rng.randi_range(0, hops.size() - 1)], me.facing_right)
			var fwd := "right" if me.facing_right else "left"
			if float(cfg["combo_chance"]) > 0.3:
				queue.append(InputFrame.parse("kick"))    # jump-in kick on the way down
			return InputFrame.parse("up+" + fwd)
	if _threat_plan == 1 and me.is_grounded:
		var inp := InputFrame.new()
		# hold away from the ball by position: one coming back off the wall behind me is blocked holding forward
		if threat.pos_x > me.pos_x: inp.left = true
		else: inp.right = true
		behavior = Behavior.BLOCK
		return inp
	return null


## Same as think() but from raw values (handy for tests).
func update_from(opp_state: int, opp_x: int, opp_y: float, self_x: int,
		opp_attack: AttackData, facing_right: bool) -> InputFrame:
	think_timer -= 1
	behavior_timer -= 1
	var distance := absi(self_x - opp_x)
	var opp_jumping := opp_y < FT.GROUND_Y - 5
	var opp_crouching := opp_state == FT.State.CROUCH

	# 1. React to the opponent's attack (after a human-like delay)
	if opp_state == FT.State.ATTACK_STARTUP or opp_state == FT.State.ATTACK_ACTIVE:
		_opp_attack_frames += 1
		if _opp_attack_frames >= int(cfg["reaction_frames"]):
			return _handle_opponent_attack(opp_attack, facing_right)
	else:
		_opp_attack_frames = 0
		block_decision = null

	# 2. Punish recovery
	if opp_state == FT.State.ATTACK_RECOVERY:
		return _handle_punish(distance, facing_right)

	# 3. Queued inputs (motions, combos)
	if not queue.is_empty():
		return queue.pop_front()

	# 4. Anti-air
	if opp_jumping and distance < MID_RANGE and rng.randf() < 0.6:
		return _make_anti_air(facing_right)

	# 5. Decide
	if think_timer <= 0:
		_decide(distance, opp_jumping, opp_crouching)
		think_timer = int(cfg["decision_interval"]) + rng.randi_range(0, 5)

	return _execute(distance, facing_right)


func _handle_opponent_attack(a: AttackData, facing_right: bool) -> InputFrame:
	var inp := InputFrame.new()
	if _parrying and not queue.is_empty():
		return queue.pop_front()
	_parrying = false
	if a == null:
		return inp
	# Decide ONCE per opponent attack (re-rolling every frame made the guard flicker)
	if block_decision == null:
		block_decision = rng.randf() < float(cfg["block_chance"])
		# a counter-fighter parries instead, if the stance can be up before the attack lands
		var parry := _parry_special()
		if parry and block_decision and not a.is_throw() and rng.randf() < PARRY_SHARE:
			var lead := build_motion_inputs(parry.motion, parry.button, facing_right).size() + parry.attack.startup
			if a.startup - _opp_attack_frames >= lead:
				block_decision = false
				_parrying = true
				return _special_input(parry, facing_right)
	if not block_decision:
		return inp
	if facing_right: inp.left = true
	else: inp.right = true
	if a.height == FT.Height.LOW:
		inp.down = true
	behavior = Behavior.BLOCK
	return inp


func _handle_punish(distance: int, facing_right: bool) -> InputFrame:
	if distance > maxi(CLOSE_RANGE, _punch_reach()) or rng.randf() > float(cfg["punish_chance"]):
		return InputFrame.new()
	var sup := _affordable_super()
	if sup and rng.randf() < float(cfg["special_chance"]) * 2.0:
		return _special_input(sup, facing_right)    # a whiffed/blocked move is the best time to spend meter
	if rng.randf() < float(cfg["special_chance"]) and not character.specials.is_empty():
		var sp: CharacterData.SpecialMove = character.specials[rng.randi_range(0, character.specials.size() - 1)]
		if sp.meter_cost <= 0 and not sp.attack.has("parry"):
			return _special_input(sp, facing_right)
	return InputFrame.parse("punch")


func _parry_special() -> CharacterData.SpecialMove:
	for sp in character.specials:
		if sp.meter_cost <= 0 and sp.attack.has("parry"):
			return sp
	return null


## Anti-air with an invincible reversal if I have one (the uppercut), else a fast launcher, else a jumping punch.
const ANTI_AIR_MAX_STARTUP := 8
func _make_anti_air(facing_right: bool) -> InputFrame:
	for prop: String in ["invincible_startup", "launcher"]:
		for sp in character.specials:
			# a slow launcher (Bashir's Akhara Pound) comes out after the jump has landed: not an anti-air
			if sp.meter_cost <= 0 and sp.attack.has(prop) and not sp.attack.is_projectile() \
					and sp.attack.startup <= ANTI_AIR_MAX_STARTUP:
				return _special_input(sp, facing_right)
	return InputFrame.parse("up+punch")


func _decide(distance: int, _opp_jumping: bool, _opp_crouching: bool) -> void:
	var agg := float(cfg["aggression"])
	var r := rng.randf()
	if distance > FAR_RANGE:
		behavior = Behavior.APPROACH if r < maxf(agg, COME_CLOSER) else Behavior.WAIT
	elif distance > MID_RANGE:
		if r < agg * 0.3: behavior = Behavior.USE_SPECIAL
		elif r < agg * 0.5: behavior = Behavior.JUMP_IN
		elif r < maxf(agg * 0.8, COME_CLOSER): behavior = Behavior.APPROACH
		elif r < 0.9: behavior = Behavior.WAIT
		else: behavior = Behavior.RETREAT
	elif distance > CLOSE_RANGE:
		if r < agg * 0.4: behavior = Behavior.ATTACK
		elif r < agg * 0.6: behavior = Behavior.USE_SPECIAL
		elif r < agg * 0.8: behavior = Behavior.MIXUP
		else: behavior = Behavior.WAIT
	else:
		if _parry_special() and rng.randf() < PARRY_PREEMPT * float(cfg["block_chance"]):
			behavior = Behavior.PARRY             # stand in the stance against close pressure
			behavior_timer = 15
			return
		if r < agg * 0.5: behavior = Behavior.ATTACK
		elif r < 0.65: behavior = Behavior.RETREAT
		elif r < 0.8: behavior = Behavior.MIXUP
		else: behavior = Behavior.USE_SPECIAL
	behavior_timer = 15 + rng.randi_range(0, 15)


func _execute(distance: int, facing_right: bool) -> InputFrame:
	if behavior_timer <= 0:
		behavior = Behavior.IDLE
	var fwd := "right" if facing_right else "left"
	var back := "left" if facing_right else "right"
	match behavior:
		Behavior.APPROACH:
			return InputFrame.parse(fwd)
		Behavior.RETREAT:
			return InputFrame.parse(back)
		Behavior.JUMP_IN:
			if float(cfg["combo_chance"]) > 0.3:
				queue.append(InputFrame.parse("punch" if rng.randf() < 0.5 else "kick"))
			behavior = Behavior.IDLE
			return InputFrame.parse("up+" + fwd)
		Behavior.ATTACK:
			return _attack_input(distance)
		Behavior.PARRY:
			behavior = Behavior.IDLE
			return _special_input(_parry_special(), facing_right)
		Behavior.MIXUP:
			var inp := _attack_input(distance)
			if rng.randf() < float(cfg["combo_chance"]):
				queue.append(InputFrame.parse("kick"))
			return inp
		Behavior.USE_SPECIAL:
			behavior = Behavior.IDLE
			return _try_special(distance, facing_right)
	return InputFrame.new()


func _attack_input(distance: int) -> InputFrame:
	behavior = Behavior.IDLE
	if distance <= maxi(CLOSE_RANGE, _punch_reach()):
		return InputFrame.parse("down+punch" if rng.randf() < 0.4 else "punch")
	if distance <= MID_RANGE:
		return InputFrame.parse("kick+heavy" if rng.randf() < 0.3 else "kick")
	return InputFrame.parse("kick")


## How far (centre to centre, px) my plain punch reaches, step-in included: a weapon fighter pokes from mid range.
func _punch_reach() -> int:
	for a: AttackData in character.normals:
		if a.button == "punch" and a.height == FT.Height.MID and not a.heavy:
			return character.width / 2 - 5 + a.hitbox_w + a.hitbox_x + _step_in
	return 0


## A super I have the meter for, or null.
func _affordable_super() -> CharacterData.SpecialMove:
	for sp in character.specials:
		if sp.is_super and sp.meter_cost <= meter:
			return sp
	return null


func _try_special(distance: int, facing_right: bool) -> InputFrame:
	var sup := _affordable_super()
	if sup and distance < MID_RANGE and rng.randf() < float(cfg["special_chance"]) * 0.5:
		return _special_input(sup, facing_right)
	var specials := character.specials.filter(func(s): return s.meter_cost <= 0 and not s.attack.has("parry"))
	if specials.is_empty() or rng.randf() > float(cfg["special_chance"]):
		return _attack_input(distance)
	var pool := specials
	if distance > MID_RANGE:
		var proj := specials.filter(func(s): return s.attack.is_projectile())
		if proj.is_empty():                   # no projectile: a charging move closes the gap
			proj = specials.filter(func(s): return s.attack.has("lunge"))
		if not proj.is_empty(): pool = proj
	elif distance < CLOSE_RANGE:
		var grabs := specials.filter(func(s): return s.attack.is_throw())
		if not grabs.is_empty(): pool = grabs
	return _special_input(pool[rng.randi_range(0, pool.size() - 1)], facing_right)


## Perform a special like a human: queue the motion, button on the last frame.
func _special_input(sp: CharacterData.SpecialMove, facing_right: bool) -> InputFrame:
	var frames := build_motion_inputs(sp.motion, sp.button, facing_right)
	var rest: Array[InputFrame] = []
	rest.assign(frames.slice(1))
	rest.append_array(queue)
	queue = rest
	return frames[0]


static func build_motion_inputs(motion: int, button: String, facing_right: bool) -> Array[InputFrame]:
	var seq: Array = MOTION_SEQUENCES.get(motion, [[]])
	var out: Array[InputFrame] = []
	for i in seq.size():
		var inp := InputFrame.new()
		for d in seq[i]:
			var dd: String = d
			if not facing_right:
				dd = {"left": "right", "right": "left"}.get(dd, dd)
			inp.set(dd, true)
		if i == seq.size() - 1:
			inp.set(button, true)
		out.append(inp)
	return out


## A hit landed with `move_id`: maybe (combo_chance) follow it up. On the character's auto-combo routes the CPU
## presses one of the routes' next moves, the same combo a player gets from ATTACK; otherwise a random button.
func on_hit_landed(combo_count: int, move_id := "") -> void:
	if combo_count <= 0 or rng.randf() >= float(cfg["combo_chance"]):
		return
	var follow_ups: Array[String] = []
	for route: Array[String] in [character.auto_combo, character.auto_combo_low, character.auto_combo_2, character.auto_combo_low_2]:
		var i := route.find(move_id)
		if i >= 0 and i + 1 < route.size() and not follow_ups.has(route[i + 1]):
			follow_ups.append(route[i + 1])
	if not follow_ups.is_empty():
		var inputs := _inputs_for(follow_ups[rng.randi_range(0, follow_ups.size() - 1)])
		if not inputs.is_empty():
			queue.clear()
			queue.append(InputFrame.new())        # release first: a cancel needs a fresh press
			queue.append_array(inputs)
			return
	queue.append(InputFrame.parse("punch" if rng.randf() < 0.5 else "kick"))


## The classic inputs that perform move `id` (a special's motion, or the button + direction of a normal).
func _inputs_for(id: String) -> Array[InputFrame]:
	for sp in character.specials:
		if sp.attack.id == id:
			return build_motion_inputs(sp.motion, sp.button, _facing_right)
	if _resolver == null:
		_resolver = MoveResolver.new(character)
	var ctx := {"facing_right": true, "grounded": true}
	for pre: String in ["", "down+", "up+", "right+"]:
		for btn: String in ["punch", "kick", "punch+heavy", "kick+heavy"]:
			var inp := InputFrame.parse(pre + btn)
			var hit := _resolver.resolve(inp, _no_motion, ctx)
			if hit and hit.id == id:
				if not _facing_right and inp.right:
					inp.right = false
					inp.left = true
				return [inp]
	return []


func on_blocked() -> void:
	queue.clear()
	behavior = Behavior.RETREAT
	behavior_timer = 15


func reset() -> void:
	behavior = Behavior.IDLE
	think_timer = 0
	behavior_timer = 0
	queue.clear()
	_opp_attack_frames = 0
	block_decision = null
	_threat_spawn = -1
	_threat_plan = 0
