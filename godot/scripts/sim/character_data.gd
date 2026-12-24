## A complete character: stats, palette, normals and specials.
class_name CharacterData
extends RefCounted

class SpecialMove:
	var name := ""
	var motion: int = FT.Motion.NONE
	var button := "punch"
	var meter_cost := 0
	var is_super := false
	var attack: AttackData
	var simple_dir := ""          # simple controls: stick direction for SPECIAL (neutral/forward/down/back)

var id := ""
var display_name := ""
var subtitle := ""
var weapon := ""                     # the weapon they hold (assets/weapons/<id>.json), view only; "" = bare hands
var body_style := "rectangle"

# stats
var max_health := 100
var walk_speed := 5.0
var jump_force := -18.0
var gravity := 0.8
var forward_dash_speed := 12.0
var back_dash_speed := 8.0
var dash_duration := 12
var back_dash_duration := 15
var back_dash_invincible_frames := 5
var width := 60
var height := 120
var crouch_height := 80
var head_radius := 20

var colors := {}                      # name -> Color
var has_air_dash := false
var has_double_jump := false
var armor_hits := 0

var normals: Array[AttackData] = []
var specials: Array[SpecialMove] = []
var extras: Array[AttackData] = []    # moves no input performs (a parry's counter-attack); found by find_attack
# Simple controls: the moves repeated ATTACK presses run through (each step needs the previous to connect)
var auto_combo: Array[String] = []
var auto_combo_low: Array[String] = []
## Every other combo from neutral runs a second route, so plain ATTACK shows more than three moves ([] = none).
var auto_combo_2: Array[String] = []
var auto_combo_low_2: Array[String] = []
var dash_attack := ""                 # simple controls: the move ATTACK does during a forward dash ("" = none)

const SIMPLE_DIRS := ["neutral", "forward", "down", "back"]
## Where a special lands without a "simple" key: by motion, else the first free direction.
const SIMPLE_BY_MOTION := {FT.Motion.QCF: "neutral", FT.Motion.HCF: "neutral", FT.Motion.DPF: "down",
	FT.Motion.DPB: "down", FT.Motion.CHARGE_DOWN: "down", FT.Motion.QCB: "forward",
	FT.Motion.CHARGE_BACK: "forward", FT.Motion.HCB: "back", FT.Motion.ZIGZAG: "back"}

static func from_dict(d: Dictionary) -> CharacterData:
	var c := CharacterData.new()
	c.id = d["id"]
	c.display_name = d.get("name", c.id)
	c.subtitle = d.get("subtitle", "")
	c.weapon = str(d.get("weapon", ""))
	c.body_style = d.get("body_style", "rectangle")
	var s: Dictionary = d.get("stats", {})
	for k in ["max_health", "dash_duration", "back_dash_duration", "back_dash_invincible_frames",
			"width", "height", "crouch_height", "head_radius"]:
		if s.has(k): c.set(k, int(s[k]))
	for k in ["walk_speed", "jump_force", "gravity", "forward_dash_speed", "back_dash_speed"]:
		if s.has(k): c.set(k, float(s[k]))
	var cols: Dictionary = d.get("colors", {})
	for k in cols:
		c.colors[k] = Color.html(cols[k])
	c.has_air_dash = d.get("has_air_dash", false)
	c.has_double_jump = d.get("has_double_jump", false)
	c.armor_hits = int(d.get("armor_hits", 0))
	for n in d.get("normals", []):
		c.normals.append(AttackData.from_dict(n))
	for n in d.get("extras", []):
		var ex := AttackData.from_dict(n)
		if ex.move_type == FT.MoveType.NORMAL:
			ex.move_type = FT.MoveType.SPECIAL
		c.extras.append(ex)
	for sd in d.get("specials", []):
		var sp := SpecialMove.new()
		sp.name = sd.get("name", "")
		sp.motion = FT.MOTION_NAMES.get(sd.get("motion", "none"), FT.Motion.NONE)
		sp.button = sd.get("button", "punch")
		sp.meter_cost = int(sd.get("meter_cost", 0))
		sp.is_super = sd.get("is_super", false)
		sp.attack = AttackData.from_dict(sd["attack"])
		sp.attack.meter_cost = sp.meter_cost
		if sp.is_super:
			sp.attack.move_type = FT.MoveType.SUPER     # is_super wins over the attack's own move_type
		elif sp.attack.move_type == FT.MoveType.NORMAL:
			sp.attack.move_type = FT.MoveType.SPECIAL
		sp.simple_dir = sd.get("simple", "")
		c.specials.append(sp)
	_assign_simple_dirs(c)
	c.dash_attack = str(d.get("dash_attack", ""))
	for k: String in ["auto_combo", "auto_combo_low", "auto_combo_2", "auto_combo_low_2"]:
		var ids: Array[String] = []
		for m in d.get(k, []):
			ids.append(str(m))
		c.set(k, ids)
	if c.auto_combo.is_empty():
		c.auto_combo = c._default_combo([["punch", FT.Height.MID, false], ["kick", FT.Height.MID, false],
			["punch", FT.Height.MID, true]])
	if c.auto_combo_low.is_empty():
		c.auto_combo_low = c._default_combo([["punch", FT.Height.LOW, false], ["kick", FT.Height.LOW, false],
			["kick", FT.Height.LOW, true]])
	return c

static func _assign_simple_dirs(c: CharacterData) -> void:
	var used := {}
	for sp in c.specials:
		if not sp.is_super and sp.simple_dir != "":
			used[sp.simple_dir] = true
	for sp in c.specials:
		if sp.is_super or sp.simple_dir != "":
			continue
		var want: String = SIMPLE_BY_MOTION.get(sp.motion, "neutral")
		if used.has(want):
			for d: String in SIMPLE_DIRS:
				if not used.has(d):
					want = d
					break
		sp.simple_dir = want
		used[want] = true

func _default_combo(steps: Array) -> Array[String]:
	var out: Array[String] = []
	for st: Array in steps:
		for a in normals:
			if a.button == st[0] and a.height == st[1] and a.heavy == st[2]:
				out.append(a.id)
				break
	return out

## The ATTACK combo number `route` (they take turns), standing or crouching.
func combo_route(low: bool, route: int) -> Array[String]:
	var second := auto_combo_low_2 if low else auto_combo_2
	if route % 2 == 1 and not second.is_empty():
		return second
	return auto_combo_low if low else auto_combo

func color(key: String, fallback := Color.WHITE) -> Color:
	return colors.get(key, fallback)

func find_attack(move_id: String) -> AttackData:
	for a in normals:
		if a.id == move_id: return a
	for sp in specials:
		if sp.attack.id == move_id: return sp.attack
	for a in extras:
		if a.id == move_id: return a
	return null

func find_special(special_name: String) -> SpecialMove:
	for sp in specials:
		if sp.name == special_name: return sp
	return null
