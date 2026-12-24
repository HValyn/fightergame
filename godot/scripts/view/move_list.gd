## The move list for the pause menu, generated from the character JSON for the simple controls players use
## (ATTACK combo, SPECIAL + direction, SUPER), so it can't drift from the real moves.
class_name MoveList
extends RefCounted

const DIR_LABEL := {"neutral": "SPECIAL", "forward": "→ + SPECIAL", "down": "↓ + SPECIAL", "back": "← + SPECIAL"}
const DIR_ORDER := ["neutral", "forward", "down", "back"]


## Rows of [input, move name, note]; a row with an empty input is a section heading.
static func rows(c: CharacterData) -> Array:
	var out: Array = []
	out.append(["", "ATTACK", ""])
	out.append(["ATTACK", _chain(c, c.auto_combo), "hold or mash: a combo while it keeps hitting"])
	if not c.auto_combo_2.is_empty():
		out.append(["then ATTACK", _chain(c, c.auto_combo_2), "the two combos take turns"])
	out.append(["↓ + ATTACK", _chain(c, c.auto_combo_low), "low: block it crouching"])
	if not c.auto_combo_low_2.is_empty():
		out.append(["then ↓ + ATTACK", _chain(c, c.auto_combo_low_2), "ends in a sweep"])
	var dash_move := c.find_attack(c.dash_attack)
	if dash_move:
		out.append(["→→ + ATTACK", dash_move.name, "out of a dash: can't be blocked crouching"])
	out.append(["", "SPECIALS", ""])
	for d: String in DIR_ORDER:
		for sp in c.specials:
			if not sp.is_super and sp.simple_dir == d:
				out.append([DIR_LABEL[d], sp.name, _note(sp.attack)])
	for sp in c.specials:
		if sp.is_super:
			out.append(["", "SUPER", ""])
			out.append(["SUPER", sp.name, "needs %d meter (the bar under your health)" % sp.meter_cost
				if sp.meter_cost < FT.MAX_SUPER_METER else "needs a full meter (the bar under your health)"])
	out.append(["", "MOVING", ""])
	out.append(["← (away)", "Block", "hold away from your opponent; ↓ + away blocks low"])
	out.append(["→→ / ←←", "Dash", "double-tap"])
	if c.has_double_jump:
		out.append(["↑ in the air", "Double jump", ""])
	if c.has_air_dash:
		out.append(["→→ in the air", "Air dash", ""])
	return out


static func _chain(c: CharacterData, ids: Array[String]) -> String:
	var names: Array[String] = []
	for id in ids:
		var a := c.find_attack(id)
		if a:
			names.append(a.name)
		else:
			var sp := c.find_special(id)
			if sp:
				names.append(sp.name)
	return "  ›  ".join(names)


## A short hint from the move's properties (what makes it special to use).
static func _note(a: AttackData) -> String:
	if a == null:
		return ""
	var bits: Array[String] = []
	if a.has("projectile"): bits.append("projectile")
	if a.has("parry"): bits.append("parry: catches an attack and hits back")
	if a.has("invincible_startup"): bits.append("beats jump-ins")
	if a.has("low_profile"): bits.append("ducks under high attacks")
	if a.teleport_behind: bits.append("ends up behind them")
	if a.has("throw") or a.move_type == FT.MoveType.THROW: bits.append("grab: can't be blocked")
	if a.has("lunge"): bits.append("charges forward")
	if a.has("armor"): bits.append("armor: takes a hit without flinching")
	if a.height == FT.Height.LOW: bits.append("low")
	elif a.height == FT.Height.OVERHEAD: bits.append("overhead")
	return ", ".join(bits)
