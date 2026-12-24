## One fighter: state machine, physics, boxes, hit/block resolution.
## Pure logic port of prototype/fighter.py (plus projectiles, armor,
## invincibility and teleport, which the prototype declared but never ran).
## Call update() exactly once per 60 FPS frame.
class_name FighterSim
extends RefCounted

## Speed (px/frame) of a move with the `lunge` property (Bashir's Kushti Charge) during startup and active.
const LUNGE_SPEED := 8.0
## Step-in (players only, `simple_controls`): a basic attack (a normal started from neutral, on the ground) that would
## fall short by at most STEP_IN_MAX px slides forward during its startup to close the gap, unless the opponent is reeling
## (stepping after the knockback made jab infinites). Casual players attack from too far: a masher missed 96 % of its
## basic attacks before this, 34 % after. The CPU spaces its attacks itself; giving it step-in too reshuffled the whole
## balance table (it helps short-range fighters most).
const STEP_IN_MAX := 30.0
## The later hits of an ATTACK combo follow the reeling opponent (px at most, px per frame at least): without it the second hit
## missed whenever the first one landed from a bit further away. Safe, since APART_HITS ends every combo.
## A dash attack keeps running the same way.
const FOLLOW_MAX := 90.0
const FOLLOW_SPEED := 9.0
const DASH_FOLLOW_MAX := 110.0
## Tools only (casual_check --step-in=N measures other values; 0 turns it off). Never changed by the game.
static var step_in_max := STEP_IN_MAX
static var step_in_only_reaching := true
const STEP_IN_MARGIN := 6.0           # aim this far inside the opponent's body, not at its edge
const COYOTE_TIME_FRAMES := 3
const AIR_CONTROL := 0.6              # x walk speed when steering in the air
## A diagonal jump travels at least this fast (px/frame), so a slow walker (Bashir) can still jump over someone.
const MIN_JUMP_SPEED := 5.0
## Parry (Mahnaz): a stance move with the "parry" property. A melee or projectile hit that lands while the stance is
## active does nothing; a melee attacker is left reeling for PARRIED_STUN frames and the stance's `counter` move
## starts at once. Throws beat it (they are unblockable).
const PARRY_HITSTOP := 12
const PARRIED_STUN := 24
const PARRY_METER := 8
const TELEPORT_BEHIND_GAP := 70.0
const AIRBORNE_HOP_VY := -7.0
const AIRBORNE_HOP_VX := 4.0
## Corner pushback: when the defender has its back to the wall, the attacker slides back instead.
const CORNER_RANGE := 40.0            # defender this close to the wall counts as cornered
const CORNER_PUSHBACK := 1.5          # x the move's knockback_x, initial attacker speed
const PUSHBACK_DECAY := 0.85
## Everybody gets a turn (2026-12-24). Three rules against one long beating:
## JAWAB ("answer"): every JAWAB_HEALTH share of health lost fills it; then any attack press while reeling breaks out
## and knocks the attacker down and away for JAWAB_DAMAGE of their health (never the KO). Mashing finds it.
const JAWAB_HEALTH := 0.25
const JAWAB_DAMAGE := 0.06
const JAWAB_REACH := 260.0            # centre to centre: a further attacker (a projectile) isn't thrown
const JAWAB_FREEZE := 6
const JAWAB_STUN := 22
const JAWAB_KNOCKBACK := Vector2(11.0, -5.0)
## Getting up: no hit lands on a fighter lying on the ground, nor for SAFE_FRAMES after (over once they attack).
const SAFE_FRAMES := 30
const FLOOR_FRAMES := 3               # frames into a knockdown before the ground protects
## Knocked apart: the APART_HITS-th hit of a combo sends the victim flying, so both walk in again.
const APART_HITS := 3
const APART_KNOCKBACK := Vector2(13.0, -7.0)
const APART_STUN := 26
## The pushbox is this share of the body's height, so the low jumps (FT.CEILING) still go over everybody.
const PUSHBOX_HEIGHT := 0.75

var character: CharacterData
var player_id := 1

# position / physics
var pos_x := 0.0
var pos_y := FT.GROUND_Y
var vel_x := 0.0
var vel_y := 0.0
var shake_x := 0.0

# state
var state: int = FT.State.IDLE
var facing := 1                       # +1 right, -1 left
var state_timer := 0

var max_health := 100
var health := 100
var super_meter := 0

# attack
var current_attack: AttackData = null
var attack_frame := 0
var has_hit_opponent := false
var can_cancel_attack := false
var attack_was_blocked := false
var attack_started_airborne := false
var armor_hits_remaining := 0
var projectile_spawned := false
var projectile_active := false        # set by MatchSim: do I own a live projectile?
var pending_projectile: AttackData = null   # MatchSim collects this after update()
var attack_route := 0                 # which ATTACK combo is running (CharacterData.combo_route) ...
var next_route := 0                   # ... and which one the next combo from neutral takes
var opponent_gap := 0.0               # px between my centre and the edge of the opponent's body, this frame
var chain_used: Array[String] = []    # moves used in the current chain: a chain can't reuse one
var step_in_left := 0.0               # px of step-in still to travel (see STEP_IN_MAX)
var step_in_speed := 0.0
var follow_left := 0.0                # px this attack may still follow the opponent (see FOLLOW_MAX)

# stun
var hitstop_frames := 0
var hitstun_frames := 0
var blockstun_frames := 0
var hitstun_direction := 0
var hurt_height: int = FT.Height.MID   # what the last hit on me was (the view picks the reaction)
var hurt_heavy := false
var knockdown_timer := 0

# guard. block_direction = SCREEN direction held away (-1 left, +1 right, 0 none)
var is_blocking := false
var block_direction := 0
var block_crouching := false

# comeback (JAWAB, safe get-up)
var jawab := 0.0                      # 0..1, ready at 1
var safe_frames := 0

# combo / feedback
var combo_count := 0
var combo_damage := 0
var last_hit_frame := -999
var last_frame_advantage := 0
var frame_adv_timer := 0
var hit_flash := 0
var block_flash := 0
## Per-frame events for the view (hit, block, armor...). Written onto the DEFENDER while the attacker updates,
## so they must not be cleared in update() (P2 updates after P1 and would wipe P1's hits). MatchSim.step()
## clears them once at the start of each frame; call clear_events() yourself if you step fighters directly.
var events: Array[Dictionary] = []

# movement
var coyote_time_remaining := 0
var was_grounded_last_frame := true
var dash_timer := 0
var dash_speed := 0.0
var pushback_vel := 0.0               # attacker pushed off a cornered defender (decays every frame)
var jumps_remaining := 1
var air_dash_used := false
## Simple controls dash: tap forward (or back) twice within DOUBLE_TAP_FRAMES.
const DOUBLE_TAP_FRAMES := 12
var tap_dir := 0          # +1 forward / -1 back: the last direction tapped
var tap_timer := 0        # frames left to tap it again

# boxes
var hurtboxes: Array[Box] = []
var active_hitbox: Box = null
var pushbox: Box = null

var input := InputBuffer.new()
var resolver: MoveResolver
## Simple controls (ATTACK auto combo / SPECIAL + direction / SUPER). The game turns it on for human players;
## the CPU and the tools keep the classic inputs, which reach the same moves.
var simple_controls := false


func _init(c: CharacterData, x: float, pid: int = 1) -> void:
	character = c
	player_id = pid
	max_health = c.max_health
	resolver = MoveResolver.new(c)
	reset(x)


# ---------------------------------------------------------------------------
# derived properties
# ---------------------------------------------------------------------------
var x: int:
	get: return int(pos_x)

var facing_right: bool:
	get: return facing == 1

var is_grounded: bool:
	get: return pos_y >= FT.GROUND_Y

var is_crouching: bool:
	get: return state == FT.State.CROUCH or (state == FT.State.BLOCKSTUN and block_crouching)

var current_height: int:
	get:
		if is_crouching:
			return character.crouch_height
		if current_attack and current_attack.height == FT.Height.LOW:
			return character.crouch_height
		return character.height

var can_act: bool:
	get: return FT.actionable(state)

var in_attack: bool:
	get: return FT.attacking(state)


# ---------------------------------------------------------------------------
# main update
# ---------------------------------------------------------------------------
func update(opponent: FighterSim, frame: int, inp: InputFrame) -> void:
	pending_projectile = null
	if hit_flash > 0: hit_flash -= 1
	if block_flash > 0: block_flash -= 1

	# The attacker's combo ends once the opponent is no longer stunned.
	if combo_count and not FT.stunned(opponent.state):
		combo_count = 0
		combo_damage = 0

	opponent_gap = absf(opponent.pos_x - pos_x) - (opponent.character.width / 2.0 - 5.0)
	input.push(inp, facing)
	if safe_frames > 0: safe_frames -= 1
	if jawab_ready() and FT.stunned(state) and health > 0 and hitstop_frames <= JAWAB_FREEZE and inp.has_attack():
		_answer(opponent)
		return

	# Hitstop freeze: no state, no physics (knockback applies after the freeze)
	if hitstop_frames > 0:
		hitstop_frames -= 1
		shake_x *= 0.88
		return

	_update_state(inp, opponent, frame)
	_apply_physics()
	_update_boxes()
	state_timer += 1
	if frame_adv_timer > 0:
		frame_adv_timer -= 1
	shake_x *= 0.88


func jawab_ready() -> bool:
	return jawab >= 1.0


## JAWAB: out of the combo, the attacker down and away.
func _answer(o: FighterSim) -> void:
	jawab = 0.0
	input.consume_buffered()
	hitstop_frames = JAWAB_FREEZE
	hitstun_frames = 0
	knockdown_timer = 0
	vel_x = 0.0
	_set_state(FT.State.IDLE if is_grounded else FT.State.JUMP)
	safe_frames = SAFE_FRAMES
	events.append({"type": "jawab", "x": pos_x, "y": pos_y - current_height * 0.6})
	if absf(o.pos_x - pos_x) > JAWAB_REACH or o.health <= 0:
		return
	var dir := 1 if o.pos_x >= pos_x else -1
	facing = dir
	var damage := mini(maxi(1, int(o.max_health * JAWAB_DAMAGE)), o.health - 1)
	o.current_attack = null
	o.active_hitbox = null
	o.can_cancel_attack = false
	o.is_blocking = false
	o.block_direction = 0
	o.pushback_vel = 0.0
	o.hitstop_frames = JAWAB_FREEZE
	o.hitstun_frames = JAWAB_STUN
	o.hitstun_direction = dir
	o.vel_x = JAWAB_KNOCKBACK.x * dir
	o.vel_y = JAWAB_KNOCKBACK.y
	o._set_state(FT.State.KNOCKDOWN)
	o.health -= damage
	o.hit_flash = 6
	o.events.append({"type": "hit", "x": o.pos_x, "y": o.pos_y - o.current_height * 0.6, "damage": damage, "heavy": true})


func _update_state(inp: InputFrame, opponent: FighterSim, frame: int) -> void:
	match state:
		FT.State.HITSTUN:
			_update_hitstun()
		FT.State.BLOCKSTUN:
			_update_blockstun(inp)
		FT.State.KNOCKDOWN:
			_update_knockdown()
		FT.State.DASH_FORWARD when _dash_attack(inp):
			pass
		FT.State.DASH_FORWARD, FT.State.DASH_BACKWARD:
			_update_dash()
		_:
			if in_attack:
				_update_attack(opponent, frame)
			else:
				# Attacks take priority over movement (so up+button on a charge
				# release doesn't jump).
				face_target(opponent.x)
				if _check_attack_input(inp):
					return
				_update_movement(inp)


# ---------------------------------------------------------------------------
# movement
# ---------------------------------------------------------------------------
func _update_movement(inp: InputFrame) -> void:
	block_direction = 0
	is_blocking = false
	block_crouching = false
	var prev := input.previous()
	var is_back := (inp.left and facing_right) or (inp.right and not facing_right)
	var is_forward := (inp.right and facing_right) or (inp.left and not facing_right)
	var back_sign := -facing

	if is_grounded:
		vel_x = 0.0
		if inp.up and not inp.down and jumps_remaining > 0:
			vel_y = character.jump_force
			vel_x = maxf(character.walk_speed, MIN_JUMP_SPEED) * (1 if inp.right else (-1 if inp.left else 0))
			_set_state(FT.State.JUMP)
			jumps_remaining -= 1
			coyote_time_remaining = 0
			air_dash_used = false
			return
		if inp.down:
			# Only down+back blocks (plain down does not).
			_set_state(FT.State.CROUCH)
			if is_back:
				is_blocking = true
				block_crouching = true
				block_direction = back_sign
			elif is_forward:
				block_crouching = true
				block_direction = -back_sign     # rear guard (see is_block_correct)
		elif is_back:
			vel_x = back_sign * character.walk_speed
			is_blocking = true
			block_direction = back_sign
			_set_state(FT.State.WALK_BACKWARD)
		elif is_forward:
			vel_x = -back_sign * character.walk_speed
			block_direction = -back_sign         # rear guard (see is_block_correct)
			_set_state(FT.State.WALK_FORWARD)
		else:
			_set_state(FT.State.IDLE)

		# Dash: heavy + direction (no attack button); simple controls: double tap
		var heavy_pressed := inp.heavy and not prev.heavy
		var tap := _double_tap(inp, prev)
		if tap != 0 and not inp.down:
			_start_dash(tap > 0)
		elif heavy_pressed and not inp.punch and not inp.kick and not inp.down:
			if is_forward:
				_start_dash(true)
			elif is_back:
				_start_dash(false)
	else:
		# Air control: steer at AIR_CONTROL x walk speed, but holding the way you jumped keeps the jump's speed
		# (it used to slow a forward jump down, so a jump at the opponent landed on their head instead of over them).
		var dir := -1 if inp.left else (1 if inp.right else 0)
		if dir != 0:
			var steer := dir * character.walk_speed * AIR_CONTROL
			if not (signf(vel_x) == dir and absf(vel_x) > absf(steer)):
				vel_x = steer
		if inp.up and not prev.up and jumps_remaining > 0:
			vel_y = character.jump_force * 0.85
			jumps_remaining -= 1
		var air_tap := _double_tap(inp, prev)
		if character.has_air_dash and not air_dash_used and ((inp.heavy and not prev.heavy) or air_tap > 0):
			_start_dash(true)
			air_dash_used = true

	if was_grounded_last_frame and not is_grounded:
		coyote_time_remaining = COYOTE_TIME_FRAMES
	elif is_grounded:
		coyote_time_remaining = 0
	was_grounded_last_frame = is_grounded
	if coyote_time_remaining > 0:
		coyote_time_remaining -= 1


func _start_dash(forward: bool) -> void:
	if forward:
		_set_state(FT.State.DASH_FORWARD)
		dash_timer = character.dash_duration
		dash_speed = character.forward_dash_speed * facing
	else:
		_set_state(FT.State.DASH_BACKWARD)
		dash_timer = character.back_dash_duration
		dash_speed = -character.back_dash_speed * facing


## Simple controls: +1 / -1 when forward / back is tapped the second time within DOUBLE_TAP_FRAMES, else 0.
## Called once per movement frame (it also counts the window down).
func _double_tap(inp: InputFrame, prev: InputFrame) -> int:
	if not simple_controls:
		return 0
	if tap_timer > 0:
		tap_timer -= 1
	var dir := 0
	var fwd_now := (inp.right and facing_right) or (inp.left and not facing_right)
	var back_now := (inp.left and facing_right) or (inp.right and not facing_right)
	var fwd_before := (prev.right and facing_right) or (prev.left and not facing_right)
	var back_before := (prev.left and facing_right) or (prev.right and not facing_right)
	if fwd_now and not fwd_before: dir = 1
	elif back_now and not back_before: dir = -1
	if dir == 0:
		return 0
	if tap_timer > 0 and tap_dir == dir:
		tap_timer = 0
		return dir
	tap_dir = dir
	tap_timer = DOUBLE_TAP_FRAMES
	return 0


func _update_dash() -> void:
	dash_timer -= 1
	vel_x = dash_speed
	if dash_timer <= 0:
		_set_state(FT.State.IDLE if is_grounded else FT.State.JUMP)
		vel_x = 0.0


# ---------------------------------------------------------------------------
# attacks
# ---------------------------------------------------------------------------
func _check_attack_input(inp: InputFrame) -> bool:
	if not can_act:
		return false
	# Buffered presses first (pressed during recovery/stun, replayed now)
	if input.has_buffered():
		var b := input.consume_buffered()
		if b and _resolve_and_start(b):
			return true
	if inp.has_attack() and (input.fresh_press(inp) or (simple_controls and inp.punch)):
		return _resolve_and_start(inp)     # simple controls: holding ATTACK keeps attacking
	return false


func resolve_attack(inp: InputFrame) -> AttackData:
	return resolver.resolve(inp, input.motion, {
		"facing_right": facing_right, "grounded": is_grounded,
		"meter": super_meter, "projectile_active": projectile_active,
		"simple": simple_controls, "current": current_attack.id if current_attack else "",
		"route": attack_route if in_attack else next_route, "dashing": state == FT.State.DASH_FORWARD,
	})


func _resolve_and_start(inp: InputFrame) -> bool:
	var a := resolve_attack(inp)
	if a == null:
		return false
	if simple_controls and is_grounded and inp.punch and a.id == character.combo_route(inp.down, next_route)[0]:
		# The two ATTACK combos take turns, but from further away the one that reaches goes first.
		var other := character.find_attack(character.combo_route(inp.down, next_route + 1)[0])
		attack_route = next_route
		if _falls_short(a) > step_in_max and _falls_short(other) <= step_in_max:
			attack_route = 1 - next_route
			a = other
		next_route = 1 - attack_route
	start_attack(a)
	return true


## How far (px) `a` has to travel to land inside the opponent's body (0 or less: it reaches from here).
func _falls_short(a: AttackData) -> float:
	return opponent_gap - (character.width / 2.0 - 5.0 + a.hitbox_x + a.hitbox_w) + STEP_IN_MARGIN


## Simple controls: ATTACK during a forward dash = the fighter's dash attack, with some of the dash's speed.
func _dash_attack(inp: InputFrame) -> bool:
	if not simple_controls or character.dash_attack == "" or not is_grounded:
		return false
	if not (inp.punch and input.fresh_press(inp)):
		return false
	var a := resolve_attack(inp)
	if a == null or a.id != character.dash_attack:
		return false
	start_attack(a)
	follow_left = DASH_FOLLOW_MAX
	dash_timer = 0
	return true


func start_attack(a: AttackData, from_cancel := false) -> void:
	if from_cancel:
		chain_used.append(a.id)
	else:
		chain_used = [a.id]
	current_attack = a
	attack_frame = 0
	safe_frames = 0
	_set_state(FT.State.ATTACK_STARTUP)
	has_hit_opponent = false
	attack_was_blocked = false
	can_cancel_attack = false
	projectile_spawned = false
	armor_hits_remaining = character.armor_hits if a.has("armor") else 0
	step_in_left = 0.0
	step_in_speed = 0.0
	follow_left = 0.0
	attack_started_airborne = not is_grounded
	if is_grounded:
		vel_x = 0.0          # keep air momentum for jump-ins
		if a.has("airborne"):
			vel_y = AIRBORNE_HOP_VY
			vel_x = AIRBORNE_HOP_VX * facing
	active_hitbox = null
	is_blocking = false
	block_direction = 0
	if a.is_special():
		# Specials consume the motion (and any stored charge); supers spend meter
		input.motion.consume()
		super_meter = maxi(0, super_meter - a.meter_cost)


func _cancel_allowed(cur: AttackData, nxt: AttackData) -> bool:
	if nxt.move_type == FT.MoveType.SUPER:
		return cur.has("super_cancel")
	if nxt.move_type == FT.MoveType.SPECIAL:
		return cur.has("special_cancel")
	return cur.has("chain_cancel") and not chain_used.has(nxt.id)


func _update_attack(opponent: FighterSim, _frame: int) -> void:
	attack_frame += 1
	if current_attack == null:
		_set_state(FT.State.IDLE)
		return
	var a := current_attack
	var startup_end := a.startup
	var active_end := startup_end + a.active
	var recovery_end := active_end + a.recovery
	if attack_frame == 1:
		if chain_used.size() == 1:
			_plan_step_in(opponent)
		elif simple_controls and _can_follow(a):
			follow_left = FOLLOW_MAX

	if attack_frame < startup_end:
		state = FT.State.ATTACK_STARTUP
		active_hitbox = null
	elif attack_frame < active_end:
		if state != FT.State.ATTACK_ACTIVE:
			_on_first_active_frame(opponent)
		state = FT.State.ATTACK_ACTIVE
		if a.is_projectile():
			active_hitbox = null          # the projectile carries the hit
		else:
			active_hitbox = calculate_attack_hitbox()
			if not has_hit_opponent and active_hitbox:
				_check_hit(opponent)
	else:
		state = FT.State.ATTACK_RECOVERY
		active_hitbox = null
	if a.has("lunge") and not attack_started_airborne:
		# a charging move travels through startup and active, and stops once it connects (or is blocked)
		var moving := state != FT.State.ATTACK_RECOVERY and not has_hit_opponent and not attack_was_blocked
		vel_x = LUNGE_SPEED * facing if moving else 0.0
	elif follow_left > 0.0:
		var on := state != FT.State.ATTACK_RECOVERY and not has_hit_opponent and not attack_was_blocked
		var short := _falls_short(a)
		var speed := maxf(FOLLOW_SPEED, short / maxf(1.0, a.startup - attack_frame + 1))      # there when it strikes
		var step := clampf(short, 0.0, minf(speed, follow_left)) if on else 0.0
		follow_left = follow_left - step if on else 0.0
		vel_x = step * facing
	elif step_in_speed > 0.0:
		if step_in_left <= 0.0 or state == FT.State.ATTACK_RECOVERY or has_hit_opponent or attack_was_blocked:
			step_in_left = 0.0
			step_in_speed = 0.0
			vel_x = 0.0
		else:
			var d := minf(step_in_speed, step_in_left)
			step_in_left -= d
			vel_x = d * facing

	can_cancel_attack = (has_hit_opponent and a.cancel_window > 0
		and attack_frame >= active_end and attack_frame < recovery_end
		and attack_frame < active_end + a.cancel_window)

	if can_cancel_attack:
		# Presses made during hitstop are in the buffer, so check it too
		var cur := input.current()
		var candidate: InputFrame = null
		if cur.has_attack() and (input.fresh_press(cur) or (simple_controls and cur.punch)):
			candidate = cur
		elif input.has_buffered():
			candidate = input.consume_buffered()
		if candidate:
			var nxt := resolve_attack(candidate)
			if nxt and _cancel_allowed(a, nxt):
				start_attack(nxt, true)
				return

	if attack_frame >= recovery_end:
		_end_attack()


## Step-in (see STEP_IN_MAX): how far short of the opponent's body my hitbox falls, travelled during startup.
func _plan_step_in(opponent: FighterSim) -> void:
	var a := current_attack
	if not simple_controls and not opponent.simple_controls:
		return
	if a.move_type != FT.MoveType.NORMAL or attack_started_airborne or a.is_throw() or a.is_projectile() \
			or a.has("lunge") or a.has("airborne") or a.teleport_behind:
		return
	# Never chase a reeling opponent: stepping after the knockback would turn a plus-on-hit jab into an infinite.
	if FT.stunned(opponent.state) or opponent.state == FT.State.BLOCKSTUN:
		return
	var gap := _falls_short(a)
	# Only a step that reaches: out of range, the attack stays put (mashing from afar must not walk you in).
	if gap <= 0.0 or step_in_max <= 0.0 or (step_in_only_reaching and gap > step_in_max):
		return
	step_in_left = minf(gap, step_in_max)
	step_in_speed = step_in_left / maxf(1.0, a.startup - 1)


func _can_follow(a: AttackData) -> bool:
	return not (attack_started_airborne or a.is_projectile() or a.has("lunge") or a.has("airborne") or a.teleport_behind
		or a.move_type == FT.MoveType.SUPER)


func _end_attack() -> void:
	_set_state(FT.State.IDLE)
	step_in_left = 0.0
	step_in_speed = 0.0
	follow_left = 0.0
	current_attack = null
	attack_frame = 0
	active_hitbox = null
	can_cancel_attack = false


func _on_first_active_frame(opponent: FighterSim) -> void:
	var a := current_attack
	if a.is_projectile() and not projectile_spawned:
		projectile_spawned = true
		pending_projectile = a
	if a.teleport_behind:
		var side := 1 if opponent.pos_x >= pos_x else -1
		var hw := character.width / 2.0
		pos_x = clampf(opponent.pos_x + side * TELEPORT_BEHIND_GAP, hw, FT.SCREEN_W - hw)
		facing = 1 if opponent.pos_x >= pos_x else -1
		_update_boxes()


func _check_hit(opponent: FighterSim) -> void:
	if active_hitbox == null:
		return
	if current_attack.damage <= 0 and not current_attack.is_throw():
		return      # movement specials (teleports) have no hit; damage would otherwise round up to 1
	for hb in opponent.hurtboxes:
		if active_hitbox.intersects(hb):
			var r := opponent.receive_attack(current_attack, pos_x, facing, combo_scaling())
			_after_contact(opponent, current_attack, r)
			return


## Attacker-side bookkeeping after one of my attacks (melee or projectile) met the defender.
func _after_contact(opponent: FighterSim, a: AttackData, r: Dictionary) -> void:
	var result: int = r["result"]
	if result == FT.HitResult.WHIFF:
		return
	if result == FT.HitResult.PARRY:
		if not a.is_projectile():
			_got_parried()
		return
	has_hit_opponent = true
	if result != FT.HitResult.ARMOR and not a.is_projectile():
		_corner_pushback(opponent, a)
	match result:
		FT.HitResult.HIT:
			hitstop_frames = a.hitstop
			last_frame_advantage = a.advantage_on_hit()
			if input.frame - last_hit_frame > FT.COMBO_DECAY_WINDOW:
				combo_count = 0
				combo_damage = 0
			combo_count += 1
			combo_damage += int(r["damage"])
			last_hit_frame = input.frame
			if combo_count >= APART_HITS and not a.is_throw():
				opponent._knock_apart(1 if opponent.pos_x >= pos_x else -1)
			add_meter(5 + int(r["damage"]) / 4)
			opponent.add_meter(4)               # taking hits builds meter too: a comeback tool
		FT.HitResult.BLOCK:
			hitstop_frames = a.hitstop / 2
			last_frame_advantage = a.advantage_on_block()
			attack_was_blocked = true
			add_meter(2)
			opponent.add_meter(3)
		FT.HitResult.ARMOR:
			hitstop_frames = a.hitstop / 2
			last_frame_advantage = 0
			add_meter(2)
	frame_adv_timer = 60


## The last hit of a combo on me: down and away.
func _knock_apart(dir: int) -> void:
	vel_x = maxf(absf(vel_x), APART_KNOCKBACK.x) * dir
	vel_y = minf(vel_y, APART_KNOCKBACK.y)
	hitstun_frames = maxi(hitstun_frames, APART_STUN)
	_set_state(FT.State.KNOCKDOWN)


func _corner_pushback(opponent: FighterSim, a: AttackData) -> void:
	var dir := 1 if opponent.pos_x >= pos_x else -1        # direction from me to the defender
	var ohw := opponent.character.width / 2.0
	var room := (FT.SCREEN_W - ohw - opponent.pos_x) if dir > 0 else (opponent.pos_x - ohw)
	if room < CORNER_RANGE:
		pushback_vel = -dir * a.knockback_x * CORNER_PUSHBACK


## Called by projectiles: same bookkeeping as a melee contact.
func on_projectile_contact(opponent: FighterSim, a: AttackData, r: Dictionary) -> void:
	var saved_hitstop := hitstop_frames
	_after_contact(opponent, a, r)
	hitstop_frames = saved_hitstop        # thrower isn't frozen by a distant hit


func combo_scaling() -> float:
	return maxf(FT.MIN_COMBO_SCALING, 1.0 - combo_count * FT.COMBO_SCALING_STEP)


func add_meter(n: int) -> void:
	super_meter = clampi(super_meter + n, 0, FT.MAX_SUPER_METER)


# ---------------------------------------------------------------------------
# defender side
# ---------------------------------------------------------------------------
## Is this fighter immune to `a` right now (getting up / invincibility / low profile / high over crouch)?
func evades(a: AttackData) -> bool:
	if safe_frames > 0 or (state == FT.State.KNOCKDOWN and is_grounded and vel_y >= 0.0 and state_timer > FLOOR_FRAMES):
		return true
	if a.height == FT.Height.HIGH and is_crouching:
		return true
	if state == FT.State.DASH_BACKWARD and \
			character.back_dash_duration - dash_timer < character.back_dash_invincible_frames:
		return true
	if in_attack and current_attack:
		var ca := current_attack
		if ca.has("invincible_all") and state != FT.State.ATTACK_RECOVERY:
			return true
		if ca.has("invincible_startup") and state == FT.State.ATTACK_STARTUP:
			return true
		if ca.has("low_profile") and a.height == FT.Height.HIGH and state != FT.State.ATTACK_RECOVERY:
			return true
	return false


## Guarding correctly? Hold AWAY from the source (by position, so cross-ups
## work); lows need a crouch block, overheads a standing block.
## Rear guard: holding toward the opponent guards against an attack from BEHIND (a ball coming back off the wall).
## Only projectiles can come from behind without the fighter turning round, so walking forward never blocks melee.
func is_block_correct(a: AttackData, source_x: float, source_facing: int) -> bool:
	var away: int
	if int(source_x) != x:
		away = 1 if pos_x > source_x else -1
	else:
		away = source_facing
	if block_direction != away:
		return false
	var rear_guard := not is_blocking and block_direction == facing and a.is_projectile()
	if not is_blocking and not rear_guard:
		return false
	if a.height == FT.Height.LOW and not block_crouching:
		return false
	if a.height == FT.Height.OVERHEAD and block_crouching:
		return false
	return true


## Apply attack `a` coming from source_x. Returns {result, damage}.
func receive_attack(a: AttackData, source_x: float, source_facing: int, scaling: float) -> Dictionary:
	if evades(a):
		return {"result": FT.HitResult.WHIFF, "damage": 0}
	var dir_from_source := 1 if pos_x >= source_x else -1
	var is_throw := a.is_throw()
	# Throws can't grab a fighter who is reeling (hitstun, knockdown, blockstun): no throw loops.
	if is_throw and (FT.stunned(state) or state == FT.State.BLOCKSTUN):
		return {"result": FT.HitResult.WHIFF, "damage": 0}

	if not is_throw and in_attack and current_attack != null and current_attack.has("parry") \
			and state == FT.State.ATTACK_ACTIVE:
		return _parry(a, source_x)

	if not is_throw and is_block_correct(a, source_x, source_facing):
		if a.chip > 0:
			health = maxi(0 if a.has("chip_kills") else 1, health - a.chip)
		_set_state(FT.State.BLOCKSTUN)
		blockstun_frames = a.blockstun
		hitstop_frames = a.hitstop / 2
		hitstun_direction = dir_from_source
		vel_x = a.knockback_x * 0.4 * dir_from_source
		block_flash = 8
		events.append({"type": "block", "x": pos_x, "y": pos_y - current_height * 0.6})
		return {"result": FT.HitResult.BLOCK, "damage": a.chip}

	var damage := maxi(1, int(a.damage * scaling))

	# Armor soaks the hit: damage but no stun
	if not is_throw and armor_hits_remaining > 0 and in_attack and state != FT.State.ATTACK_RECOVERY:
		armor_hits_remaining -= 1
		health = maxi(0, health - damage)
		hitstop_frames = a.hitstop / 2
		hit_flash = 4
		events.append({"type": "armor", "x": pos_x, "y": pos_y - current_height * 0.6, "damage": damage})
		return {"result": FT.HitResult.ARMOR, "damage": damage}

	is_blocking = false
	block_direction = 0
	health = maxi(0, health - damage)
	jawab = minf(1.0, jawab + damage / float(max_health) / JAWAB_HEALTH)
	hitstun_frames = a.hitstun
	hitstun_direction = dir_from_source
	hitstop_frames = a.hitstop
	if is_throw:
		vel_x = a.knockback_x * source_facing
		vel_y = a.knockback_y if a.knockback_y < 0 else -10.0
	else:
		vel_x = a.knockback_x * dir_from_source
		vel_y = a.knockback_y
	_set_state(FT.State.KNOCKDOWN if a.has("launcher") else FT.State.HITSTUN)
	current_attack = null
	active_hitbox = null
	shake_x = a.knockback_x * 0.5
	hurt_height = a.height
	hurt_heavy = a.heavy or a.is_special()
	hit_flash = 6
	events.append({"type": "hit", "x": pos_x, "y": pos_y - current_height * 0.6,
		"damage": damage, "heavy": a.heavy or a.is_special()})
	return {"result": FT.HitResult.HIT, "damage": damage}


## I parried `a` (see PARRY_HITSTOP). Melee: turn to face the attacker and start the counter-attack.
func _parry(a: AttackData, source_x: float) -> Dictionary:
	hitstop_frames = PARRY_HITSTOP
	add_meter(PARRY_METER)
	events.append({"type": "parry", "x": pos_x, "y": pos_y - current_height * 0.6})
	var counter_move := character.find_attack(current_attack.counter) if current_attack.counter != "" else null
	if counter_move and not a.is_projectile():
		facing = -1 if source_x < pos_x else 1      # face_target() refuses mid-attack
		start_attack(counter_move)
	return {"result": FT.HitResult.PARRY, "damage": 0}


## My melee attack was parried: no hit, no cancel; I reel for PARRIED_STUN frames (the counter-attack's window).
func _got_parried() -> void:
	hitstop_frames = PARRY_HITSTOP
	current_attack = null
	active_hitbox = null
	can_cancel_attack = false
	vel_x = 0.0
	hitstun_frames = PARRIED_STUN
	hitstun_direction = -facing
	_set_state(FT.State.HITSTUN)


# ---------------------------------------------------------------------------
# stun states
# ---------------------------------------------------------------------------
func _update_hitstun() -> void:
	hitstun_frames -= 1
	vel_x *= 0.95
	if hitstun_frames <= 0 and is_grounded:
		_set_state(FT.State.IDLE)
		vel_x = 0.0


func _update_blockstun(inp: InputFrame) -> void:
	blockstun_frames -= 1
	vel_x *= 0.9
	is_blocking = true
	block_crouching = inp.down
	if blockstun_frames <= 0:
		_set_state(FT.State.CROUCH if inp.down else FT.State.IDLE)
		vel_x = 0.0


func _update_knockdown() -> void:
	knockdown_timer += 1
	hitstun_frames -= 1
	vel_x *= 0.92
	if is_grounded and vel_y >= 0 and hitstun_frames <= 0:
		knockdown_timer = 0
		_set_state(FT.State.IDLE)
		vel_x = 0.0
		safe_frames = SAFE_FRAMES


# ---------------------------------------------------------------------------
# physics / boxes
# ---------------------------------------------------------------------------
func _apply_physics() -> void:
	if not is_grounded:
		vel_y += character.gravity
	pos_x += vel_x + pushback_vel
	pos_y += vel_y
	pushback_vel = 0.0 if absf(pushback_vel) < 0.1 else pushback_vel * PUSHBACK_DECAY
	if pos_y < FT.GROUND_Y - FT.CEILING:
		pos_y = FT.GROUND_Y - FT.CEILING
		vel_y = maxf(vel_y, 0.0)
	if pos_y > FT.GROUND_Y:
		pos_y = FT.GROUND_Y
		vel_y = 0.0
		jumps_remaining = 2 if character.has_double_jump else 1
		if state == FT.State.JUMP:
			_set_state(FT.State.IDLE)
		elif in_attack and attack_started_airborne:
			# Landing cancels an air attack
			_end_attack()
			vel_x = 0.0
	var hw := character.width / 2
	pos_x = clampf(pos_x, hw, FT.SCREEN_W - hw)


func _update_boxes() -> void:
	hurtboxes.clear()
	var h := current_height
	var w := character.width
	hurtboxes.append(Box.new(x - w / 2 + 5, int(pos_y) - h + 5, w - 10, h - 5))
	var hr := character.head_radius
	hurtboxes.append(Box.new(x - hr, int(pos_y) - h - hr * 2, hr * 2, hr * 2))
	# A weapon strike ("weapon" property) can be hit on the weapon while it's out: active and recovery frames get
	# a hurtbox over the near 80 % of the hitbox, so long pokes can be whiff-punished.
	if in_attack and current_attack and current_attack.has("weapon") \
			and (state == FT.State.ATTACK_ACTIVE or state == FT.State.ATTACK_RECOVERY):
		var ab := calculate_attack_hitbox()
		var ww := int(ab.w * 0.8)
		var wx := ab.x if facing == 1 else ab.x + ab.w - ww
		hurtboxes.append(Box.new(wx, ab.y, ww, ab.h))
	var ph := int(h * PUSHBOX_HEIGHT)
	pushbox = Box.new(x - w / 2, int(pos_y) - ph, w, ph)


func calculate_attack_hitbox() -> Box:
	if current_attack == null:
		return null
	var a := current_attack
	var hw := character.width / 2
	var hx: int
	if facing_right:
		hx = x + hw - 5 + a.hitbox_x
	else:
		hx = x - hw - a.hitbox_w + 5 - a.hitbox_x
	var h := current_height
	var y := int(pos_y)
	var hy: int
	match a.height:
		FT.Height.HIGH:
			hy = y - h - 5 + a.hitbox_y
		FT.Height.OVERHEAD:
			hy = y - character.height / 2 - a.hitbox_h   # hits standing AND crouching
		FT.Height.LOW:
			hy = y - a.hitbox_h - 2                      # at the feet
		_:
			hy = y - h / 2 - a.hitbox_h / 2 + a.hitbox_y
	return Box.new(hx, hy, a.hitbox_w, a.hitbox_h)


# ---------------------------------------------------------------------------
# utility
# ---------------------------------------------------------------------------
func clear_events() -> void:
	events.clear()


func _set_state(s: int) -> void:
	if s != state:
		state = s
		state_timer = 0


func face_target(target_x: int) -> void:
	if FT.stunned(state) or in_attack:
		return
	facing = -1 if target_x < x else 1


## keep_meter: super meter carries over between rounds of a match (MatchSim.next_round).
func reset(px: float, keep_meter := false) -> void:
	pos_x = px
	pos_y = FT.GROUND_Y
	vel_x = 0.0
	vel_y = 0.0
	shake_x = 0.0
	state = FT.State.IDLE
	state_timer = 0
	health = max_health
	if not keep_meter:
		super_meter = 0
	current_attack = null
	attack_frame = 0
	hitstop_frames = 0
	hitstun_frames = 0
	blockstun_frames = 0
	combo_count = 0
	combo_damage = 0
	last_hit_frame = -999
	dash_timer = 0
	pushback_vel = 0.0
	step_in_left = 0.0
	step_in_speed = 0.0
	follow_left = 0.0
	attack_route = 0
	next_route = 0
	chain_used.clear()
	tap_dir = 0
	tap_timer = 0
	knockdown_timer = 0
	jawab = 0.0
	safe_frames = 0
	hurt_height = FT.Height.MID
	hurt_heavy = false
	is_blocking = false
	block_direction = 0
	block_crouching = false
	has_hit_opponent = false
	attack_was_blocked = false
	projectile_active = false
	pending_projectile = null
	hit_flash = 0
	block_flash = 0
	jumps_remaining = 2 if character.has_double_jump else 1
	input.clear()
	events.clear()
	_update_boxes()
