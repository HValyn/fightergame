## The first-launch tutorial: six short steps in a training fight against a sparring partner. Each step is done
## when the sim shows the player actually did it (read from sim state and FighterSim.events, view-side only).
## The partner stands still, except in the BLOCK step, where `partner_input` walks it in and swings.
## Steps: walk in, ATTACK combo, SPECIAL, SPECIAL + direction, block, SUPER. ~60 seconds for a new player.
class_name Tutorial
extends RefCounted

enum Step { WALK, ATTACK, SPECIAL, SPECIAL_DIR, BLOCK, SUPER, DONE }

const COMBO_HITS := 3
const BLOCKS_NEEDED := 3
const WALK_CLOSE := 120.0              # centre-to-centre distance that counts as "walked over" (in jab range)
const NICE_FRAMES := 50                # the "NICE!" pause between steps
const PARTNER_SWING_EVERY := 55        # frames between the partner's punches in the BLOCK step
const PARTNER_RANGE := 100.0           # the partner walks in until this close, inside its jab's reach

var step: int = Step.WALK
var touch := false                     # word the prompts for the on-screen controls
var nice := 0                          # frames of "NICE!" left; the next step starts when it runs out
var _count := 0
var _swing_timer := 0
var _super_started := false


func _init(on_touch := false) -> void:
	touch = on_touch


func finished() -> bool:
	return step == Step.DONE and nice == 0


## Big line and small line for the banner.
func prompt(sim: MatchSim) -> Array[String]:
	var f := sim.f1
	match step:
		Step.WALK:
			return ["Walk over to your sparring partner",
				"Slide your thumb on the left side of the screen" if touch else "Hold → (arrow keys or stick)"]
		Step.ATTACK:
			return ["Press ATTACK. Keep pressing or hold it",
				"Hit %d times in a row for a combo  (%d/%d)" % [COMBO_HITS, mini(_count, COMBO_HITS), COMBO_HITS]]
		Step.SPECIAL:
			return ["Press SPECIAL", "%s: your special move" % _special_name(f.character, "neutral")]
		Step.SPECIAL_DIR:
			return ["Hold a direction and press SPECIAL",
				"→ or ↓ with SPECIAL gives a different move" + ("" if touch else "  (S key)")]
		Step.BLOCK:
			return ["Now they fight back! Hold AWAY from them to block",
				"Blocked %d/%d  ·  ↓ + away blocks low attacks" % [mini(_count, BLOCKS_NEEDED), BLOCKS_NEEDED]]
		Step.SUPER:
			return ["Your super bar is full. Press SUPER!",
				"The bar under your health fills as you fight" + ("" if touch else "  (D key)")]
	return ["You're ready!", "That's all you need. The rest is practice."]


## Call after every sim.step(). Returns true when a step was just completed.
func observe(sim: MatchSim) -> bool:
	if nice > 0:
		nice -= 1
		if nice == 0 and step != Step.DONE:
			_count = 0
		return false
	if step == Step.DONE:
		return false
	var me := sim.f1
	var partner := sim.f2
	var done := false
	match step:
		Step.WALK:
			done = absf(me.pos_x - partner.pos_x) < WALK_CLOSE
		Step.ATTACK:
			for e in partner.events:
				if e["type"] == "hit":
					_count = me.combo_count
			done = _count >= COMBO_HITS
		Step.SPECIAL:
			done = _started_special(me, "neutral")
		Step.SPECIAL_DIR:
			done = _started_special(me, "forward") or _started_special(me, "down") or _started_special(me, "back")
		Step.BLOCK:
			for e in me.events:
				if e["type"] == "block":
					_count += 1
			done = _count >= BLOCKS_NEEDED
		Step.SUPER:
			var a := me.current_attack
			if a and a.move_type == FT.MoveType.SUPER:
				_super_started = true
			done = _super_started and not me.in_attack
	if done:
		step += 1
		nice = NICE_FRAMES
	return done


## The partner's input: nothing, except in the BLOCK step (walk in, then a punch every PARTNER_SWING_EVERY frames).
func partner_input(sim: MatchSim) -> InputFrame:
	var inp := InputFrame.new()
	if step != Step.BLOCK or nice > 0:
		return inp
	var me := sim.f2
	var toward_right := sim.f1.pos_x > me.pos_x
	if absf(sim.f1.pos_x - me.pos_x) > PARTNER_RANGE:     # holding away walks back: follow (the wall stops them)
		inp.right = toward_right
		inp.left = not toward_right
		return inp
	_swing_timer += 1
	if _swing_timer >= PARTNER_SWING_EVERY:
		_swing_timer = 0
		inp.punch = true
	return inp


func _started_special(f: FighterSim, dir: String) -> bool:
	var a := f.current_attack
	if a == null or a.move_type != FT.MoveType.SPECIAL:
		return false
	for sp in f.character.specials:
		if sp.attack.id == a.id:
			return sp.simple_dir == dir
	return false


static func _special_name(c: CharacterData, dir: String) -> String:
	for sp in c.specials:
		if not sp.is_super and sp.simple_dir == dir:
			return sp.name
	return "Your special"
