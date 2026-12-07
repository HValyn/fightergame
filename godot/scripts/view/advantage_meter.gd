## Measured frame advantage for the F1 overlay (and training mode later).
##
## The JSON formulas (AttackData.advantage_on_hit/block = stun - recovery) ignore the active frames and the order
## of updates, so they're off by several frames (docs/TESTING.md, known issue 2). This measures instead, exactly
## like FrameLab.measure: from the frame a hit/block lands, count until each fighter can act again; the advantage
## is (defender free) - (attacker free). + means the attacker acts first. View-only: it just watches the sim.
class_name AdvantageMeter
extends RefCounted

const GIVE_UP := 150      # frames; a probe that hasn't resolved by then is dropped
const SHOW := 90          # frames the result stays on screen

var _probe := {}          # {attacker: int, t: int, att_free: int, def_free: int, kind: String}
## Last result per attacker index (0/1): {adv: int, kind: "hit"/"block", timer: int}; empty = nothing to show.
var shown: Array[Dictionary] = [{}, {}]


static func is_free(f: FighterSim) -> bool:
	return f.can_act and not f.in_attack


## Call once after every sim.step().
func observe(sim: MatchSim) -> void:
	var fs := sim.fighters()
	for s in shown:
		if not s.is_empty():
			s["timer"] = int(s["timer"]) - 1
			if int(s["timer"]) <= 0:
				s.clear()
	for d in 2:
		for e: Dictionary in fs[d].events:
			var t: String = e["type"]
			if t == "hit" or t == "block":
				# a new contact (also the next hit of a combo) restarts the count
				_probe = {"attacker": 1 - d, "t": 0, "att_free": -1, "def_free": -1, "kind": t}
	if _probe.is_empty():
		return
	var a: int = _probe["attacker"]
	if int(_probe["att_free"]) < 0 and is_free(fs[a]): _probe["att_free"] = _probe["t"]
	if int(_probe["def_free"]) < 0 and is_free(fs[1 - a]): _probe["def_free"] = _probe["t"]
	if int(_probe["att_free"]) >= 0 and int(_probe["def_free"]) >= 0:
		shown[a] = {"adv": int(_probe["def_free"]) - int(_probe["att_free"]), "kind": _probe["kind"], "timer": SHOW}
		_probe = {}
		return
	_probe["t"] = int(_probe["t"]) + 1
	if int(_probe["t"]) > GIVE_UP:
		_probe = {}


func reset() -> void:
	_probe = {}
	shown = [{}, {}]
