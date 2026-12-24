## The first fight (runs by itself on the first launch, and from HOW TO PLAY): a real one-round fight against an
## easy partner, with a pointing hand (GuideHand) that shows the next thing to try. Nothing here blocks: every hint
## goes away once it's done or after TRY_FRAMES, the partner comes to a player who doesn't move, and it always ends
## in a win (the partner stops swinging when the player is low).
## View-side: it reads the sim's state and FighterSim.events, and only returns the partner's input.
class_name Tutorial
extends RefCounted

enum Hint { ATTACK, SPECIAL, BLOCK, SUPER, NONE }

const HITS_WANTED := 3                 # hits landed that count as "found ATTACK"
const TRY_FRAMES := 480                # a hint nobody follows is dropped after 8 s on screen
const PAUSE_FRAMES := 45               # nothing shown between two hints
const REACH := 120.0                   # centre-to-centre: closer than this, ATTACK connects
const PARTNER_RANGE := 100.0           # the partner walks up to here, inside its own jab's reach
const PARTNER_WAITS := 180             # frames before it comes over by itself
const PARTNER_SWING_EVERY := 80        # frames between its punches (from the BLOCK hint on)
const PARTNER_STOPS := 0.45            # it leaves a player under this share of health alone
const PARTNER_HEALTH := 1.5            # x its normal health, so there's time to try things

var hint: int = Hint.ATTACK
var too_far := false                   # the hand shows "walk over" first
var toward := 1                        # which way the partner is (+1 = right)
var shown := 0                         # frames the current hint has been up
var pause := 0
var _hits := 0
var _done := {}                        # Hint -> true
var _frames := 0
var _swing_timer := 0


## The match it runs in: one round, no clock, the player's super ready from the start.
static func make_match(player: CharacterData, partner: CharacterData) -> MatchSim:
	var m := MatchSim.new(player, partner)
	m.timer_enabled = false
	m.p1_score = FT.ROUNDS_TO_WIN - 1
	m.f1.simple_controls = true
	m.f1.super_meter = FT.MAX_SUPER_METER
	m.f2.max_health = int(m.f2.max_health * PARTNER_HEALTH)
	m.f2.health = m.f2.max_health
	return m


## The hint to show now (NONE between hints and after the last).
func current() -> int:
	return Hint.NONE if pause > 0 else hint


func did(h: int) -> bool:
	return _done.has(h)


## Call after every sim.step() with the player's input. Returns true when they just did what the hand showed.
func observe(sim: MatchSim, inp: InputFrame) -> bool:
	if sim.phase != MatchSim.Phase.FIGHT:
		pause = maxi(pause, 1)
		return false
	_frames += 1
	var me := sim.f1
	var partner := sim.f2
	toward = 1 if partner.pos_x >= me.pos_x else -1
	too_far = absf(me.pos_x - partner.pos_x) > REACH
	# what the player has found, asked for or not
	for e in partner.events:
		if e["type"] == "hit":
			_hits += 1
	for e in me.events:
		if e["type"] == "block" or e["type"] == "parry":
			_done[Hint.BLOCK] = true
	if _hits >= HITS_WANTED:
		_done[Hint.ATTACK] = true
	if inp.special and me.current_attack and me.current_attack.move_type == FT.MoveType.SPECIAL:   # (ATTACK combos end in one too)
		_done[Hint.SPECIAL] = true
	if me.current_attack and me.current_attack.move_type == FT.MoveType.SUPER:
		_done[Hint.SUPER] = true
	if pause > 0:
		pause -= 1
		return false
	if hint == Hint.NONE:
		return false
	shown += 1
	var ok := _done.has(hint)
	if ok or shown >= TRY_FRAMES:
		_next()
	return ok


func _next() -> void:
	while hint != Hint.NONE:
		hint += 1
		if not _done.has(hint):
			break
	shown = 0
	pause = PAUSE_FRAMES


## The partner stands still, comes over after a while, and swings slowly once it's time to learn blocking.
func partner_input(sim: MatchSim) -> InputFrame:
	var inp := InputFrame.new()
	if sim.phase != MatchSim.Phase.FIGHT or FT.stunned(sim.f2.state):
		return inp            # (an attack press while reeling would be a JAWAB: not against a beginner)
	var me := sim.f2
	var player := sim.f1
	var fights_back := hint >= Hint.BLOCK
	if absf(player.pos_x - me.pos_x) > PARTNER_RANGE:
		if _frames > PARTNER_WAITS or fights_back:
			inp.right = player.pos_x > me.pos_x
			inp.left = not inp.right
		return inp
	if not fights_back or player.health < player.max_health * PARTNER_STOPS:
		return inp
	_swing_timer += 1
	if _swing_timer >= PARTNER_SWING_EVERY:
		_swing_timer = 0
		inp.punch = true
	return inp
