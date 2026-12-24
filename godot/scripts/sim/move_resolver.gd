## Turns an input frame into the move a character performs.
## Priority: supers > specials > normals.
##   forward + heavy + button -> overhead
##   down + button            -> low
##   up + button              -> high (if the character has one; otherwise jump)
class_name MoveResolver
extends RefCounted

var character: CharacterData
var _normals := {}    # "button|height|heavy" -> AttackData

func _init(c: CharacterData) -> void:
	character = c
	for a in c.normals:
		var key := _key(a.button, a.height, a.heavy)
		if not _normals.has(key):
			_normals[key] = a

static func _key(button: String, height: int, heavy: bool) -> String:
	return "%s|%d|%s" % [button, height, heavy]

## ctx: {facing_right, grounded, meter, projectile_active, simple, current (move id or ""), route, dashing}
func resolve(inp: InputFrame, motion: MotionDetector, ctx: Dictionary) -> AttackData:
	if not inp.has_attack():
		return null
	if ctx.get("simple", false):
		return resolve_simple(inp, ctx)
	var meter: int = ctx.get("meter", 0)
	var projectile_active: bool = ctx.get("projectile_active", false)
	var grounded: bool = ctx.get("grounded", true)

	# Supers first, then specials (both on the ground only)
	if grounded:
		for pass_supers in [true, false]:
			for sp in character.specials:
				if sp.is_super != pass_supers:
					continue
				if sp.meter_cost > meter:
					continue
				if sp.attack.is_projectile() and projectile_active:
					continue
				if inp.button(sp.button) and motion.detect(sp.motion):
					return sp.attack

	var facing_right: bool = ctx.get("facing_right", true)
	var forward := (inp.right and facing_right) or (inp.left and not facing_right)
	for btn in inp.attack_buttons():
		if btn == "special":
			continue
		if not grounded:
			var air := _lookup(btn, FT.Height.MID, inp.heavy)
			if air: return air
			continue
		if forward and inp.heavy and not inp.down:
			var oh: AttackData = _normals.get(_key(btn, FT.Height.OVERHEAD, true))
			if oh: return oh
		var h := FT.Height.MID
		if inp.down: h = FT.Height.LOW
		elif inp.up: h = FT.Height.HIGH
		var a := _lookup(btn, h, inp.heavy)
		if a: return a
	return null

## Simple controls (the player's scheme): SUPER = the super, SPECIAL + stick direction = a special (no motions),
## ATTACK = the next step of the auto combo (down + ATTACK: the low combo). In the air ATTACK is a jump attack,
## during a forward dash the dash attack.
## Priority when several are pressed on one frame: SUPER, SPECIAL, ATTACK.
func resolve_simple(inp: InputFrame, ctx: Dictionary) -> AttackData:
	var meter: int = ctx.get("meter", 0)
	var projectile_active: bool = ctx.get("projectile_active", false)
	var grounded: bool = ctx.get("grounded", true)
	if grounded and inp.super_btn:
		for sp in character.specials:
			if sp.is_super and sp.meter_cost <= meter and not (sp.attack.is_projectile() and projectile_active):
				return sp.attack
	if grounded and inp.special:
		var sp := special_for(simple_direction(inp, ctx.get("facing_right", true)))
		if sp and not (sp.attack.is_projectile() and projectile_active):
			return sp.attack
	if not inp.punch:
		return null
	if not grounded:
		var air := _lookup("kick", FT.Height.MID, true)
		return air if air else _lookup("punch", FT.Height.MID, false)
	if ctx.get("dashing", false) and character.dash_attack != "":
		return character.find_attack(character.dash_attack)
	var route: int = ctx.get("route", 0)
	var current: String = ctx.get("current", "")
	var combo := character.combo_route(inp.down, route)
	if current != "" and combo.find(current) < 0:
		combo = character.combo_route(inp.down, route + 1)     # the stick moved mid-combo: the other route may go on
	if combo.is_empty():
		return null
	var i := combo.find(current)
	var nxt: AttackData = character.find_attack(combo[i + 1] if i >= 0 and i + 1 < combo.size() else combo[0])
	if nxt and nxt.is_projectile() and projectile_active:
		return null
	return nxt

## neutral / forward / down / back, relative to facing (up counts as neutral: up already jumps).
static func simple_direction(inp: InputFrame, facing_right: bool) -> String:
	if inp.down:
		return "down"
	if (inp.right and facing_right) or (inp.left and not facing_right):
		return "forward"
	if inp.left or inp.right:
		return "back"
	return "neutral"

## The special on a stick direction; an empty direction falls back to the neutral special.
func special_for(dir: String) -> CharacterData.SpecialMove:
	var fallback: CharacterData.SpecialMove = null
	for sp in character.specials:
		if sp.is_super:
			continue
		if sp.simple_dir == dir:
			return sp
		if sp.simple_dir == "neutral" and fallback == null:
			fallback = sp
	return fallback

func _lookup(btn: String, h: int, heavy: bool) -> AttackData:
	var a: AttackData = _normals.get(_key(btn, h, heavy))
	if a == null and heavy:
		a = _normals.get(_key(btn, h, false))
	return a
