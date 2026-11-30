## Frame-data lab: measures moves in the REAL simulation instead of doing arithmetic on the JSON.
##
## For every move of a character it plays the move against a mirror dummy and records:
##   - when it becomes active (checked against the JSON startup),
##   - frame advantage on hit and on block (who can act first afterwards, in frames),
##   - which of the dummy's moves truly punish it on block,
## and it searches for combos (cancels and links) by trying them, including a loop check:
## a combo that can repeat its own pattern three times is an infinite.
##
## Inputs are the ones a player would enter (stick motions for specials), fed frame by frame, so input
## buffering, cancel windows, pushboxes and knockback are all the game's own. Used by tools/frame_audit.gd
## (report) and tests/test_frame_audit.gd (hard checks).
class_name FrameLab
extends RefCounted

const GAP := 4                   # pixels between the two pushboxes at the start
const LIMIT := 150               # frames to wait for something to happen
const MAX_COMBO_LEN := 3         # moves per combo in the search (loops are probed further)
const LOOP_REPEATS := 3

var att: CharacterData
var dfn: CharacterData
var moves: Array[Dictionary] = []      # {id, name, attack, inputs: Array[InputFrame] (right-facing)}
var unreachable: Array[String] = []    # moves in the JSON that no input produces


func _init(attacker: CharacterData, defender: CharacterData = null) -> void:
	att = attacker
	dfn = defender if defender else attacker
	moves = move_list(att, unreachable)


# ---------------------------------------------------------------------------
# inputs
# ---------------------------------------------------------------------------
## Every ground move of `c` with the inputs that perform it (for a right-facing fighter).
static func move_list(c: CharacterData, unreachable_out: Array[String] = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var res := MoveResolver.new(c)
	for a in c.normals:
		var f := InputFrame.new()
		f.set(a.button, true)
		f.heavy = a.heavy
		match a.height:
			FT.Height.LOW: f.down = true
			FT.Height.HIGH: f.up = true
			FT.Height.OVERHEAD:
				f.right = true
				f.heavy = true
		var got := res.resolve(f, MotionDetector.new(), {"facing_right": true, "grounded": true, "meter": FT.MAX_SUPER_METER})
		if got != a:
			unreachable_out.append("%s (%s): input %s gives %s" % [a.id, a.name, str(f), got.id if got else "nothing"])
			continue
		var ins: Array[InputFrame] = [f]
		out.append({"id": a.id, "name": a.name, "attack": a, "inputs": ins})
	for sp in c.specials:
		var ins := AIController.build_motion_inputs(sp.motion, sp.button, true)
		if sp.motion == FT.Motion.CHARGE_BACK:
			# Charge crouching (down-back) like a player would: holding plain back walks out of range.
			for k in ins.size() - 1:
				ins[k].down = true
		out.append({"id": sp.attack.id, "name": sp.name, "attack": sp.attack, "inputs": ins})
	return out


static func mirrored(ins: Array[InputFrame], facing_right: bool) -> Array[InputFrame]:
	if facing_right:
		return ins
	var out: Array[InputFrame] = []
	for f in ins:
		var g := f.copy()
		g.left = f.right
		g.right = f.left
		out.append(g)
	return out


# ---------------------------------------------------------------------------
# match setup
# ---------------------------------------------------------------------------
## Fight already running, timer off, both fighters adjacent and facing each other, full meter.
## corner = the defender has its back to the right wall.
func new_match(corner := false) -> MatchSim:
	var m := MatchSim.new(att, dfn)
	m.phase = MatchSim.Phase.FIGHT
	m.timer_enabled = false
	var hw1 := att.width / 2
	var hw2 := dfn.width / 2
	var dx := (FT.SCREEN_W - hw2 - 1) if corner else 560
	var ax := dx - hw1 - hw2 - GAP
	m.f1.reset(ax)
	m.f2.reset(dx)
	m.f1.facing = 1
	m.f2.facing = -1
	for f in m.fighters():
		f.super_meter = FT.MAX_SUPER_METER
	return m


## Perfect guard against `a`: back (+ down for lows). In this engine guarding = walking back, so block
## measurements put the defender's back to the wall; otherwise slow moves whiff on a retreating dummy.
static func guard(f: FighterSim, a: AttackData) -> InputFrame:
	var i := hold_back(f)
	i.down = a.height == FT.Height.LOW
	return i


static func hold_back(f: FighterSim) -> InputFrame:
	var i := InputFrame.new()
	if f.facing_right: i.left = true
	else: i.right = true
	return i


static func is_free(f: FighterSim) -> bool:
	return f.can_act and not f.in_attack


## Did the defender take a hit / block / armor this frame?
static func contact(f: FighterSim) -> String:
	for e: Dictionary in f.events:
		var t: String = e["type"]
		if t in ["hit", "block", "armor"]:
			return t
	return ""


# ---------------------------------------------------------------------------
# single-move measurements
# ---------------------------------------------------------------------------
## Play one move from neutral against a dummy that blocks (block=true) or stands still.
## Returns {startup, result, adv, contact_frame, att_free, def_free} (adv: + = attacker acts first).
func measure(mv: Dictionary, block: bool) -> Dictionary:
	var m := new_match(block)
	var a: AttackData = mv["attack"]
	var ins: Array[InputFrame] = mv["inputs"]
	var press := ins.size() - 1
	var r := {"startup": -1, "result": "whiff", "adv": 0, "contact_frame": -1, "att_free": -1, "def_free": -1}
	for t in LIMIT:
		var i1: InputFrame = ins[t] if t < ins.size() else InputFrame.new()
		var i2: InputFrame = guard(m.f2, a) if block else InputFrame.new()
		m.step(i1, i2)
		if int(r["startup"]) < 0 and m.f1.state == FT.State.ATTACK_ACTIVE:
			r["startup"] = t - press
		var c := contact(m.f2)
		if c != "" and int(r["contact_frame"]) < 0:
			r["result"] = c
			r["contact_frame"] = t
		if int(r["contact_frame"]) >= 0:
			if int(r["att_free"]) < 0 and is_free(m.f1): r["att_free"] = t
			if int(r["def_free"]) < 0 and is_free(m.f2): r["def_free"] = t
			if int(r["att_free"]) >= 0 and int(r["def_free"]) >= 0:
				r["adv"] = int(r["def_free"]) - int(r["att_free"])
				return r
	return r


## On block, find the defender's moves that hit the attacker before it can guard. Returns ids, fastest first.
func punishers(mv: Dictionary) -> Array[String]:
	var m := new_match(true)
	var ins: Array[InputFrame] = mv["inputs"]
	var a: AttackData = mv["attack"]
	var def_free := -1
	var snap: Dictionary = {}
	var snap_t := -1
	for t in LIMIT:
		m.step(ins[t] if t < ins.size() else InputFrame.new(), guard(m.f2, a))
		if snap_t < 0 and contact(m.f2) == "block":
			snap = SimState.capture(m)
			snap_t = t
		if snap_t >= 0 and is_free(m.f2):
			def_free = t
			break
	if def_free < 0:
		return []
	var out: Array[String] = []
	var dmoves := move_list(dfn)
	for pm in dmoves:
		var pins := mirrored(pm["inputs"], false)
		# Press so the button lands from 3 frames before the defender is free (buffered) to 1 frame after.
		for land in range(def_free - 3, def_free + 2):
			var start := land - (pins.size() - 1)
			if start <= snap_t:
				continue
			SimState.restore(m, snap)
			var hit := false
			for t in range(snap_t + 1, snap_t + LIMIT):
				var i2: InputFrame = pins[t - start] if t >= start and t - start < pins.size() else InputFrame.new()
				m.step(hold_back(m.f1), i2)
				if contact(m.f1) == "hit":
					hit = true
					break
				if t > land + 60:
					break
			if hit:
				out.append("%s (%s)" % [pm["name"], pm["id"]])
				break
	return out


# ---------------------------------------------------------------------------
# combo search
# ---------------------------------------------------------------------------
## Try to land `mv` as the next hit of a combo, starting from `snap` (taken at frame `t0`).
## Tries every press timing from now to a few frames after the attacker is free; returns the first that
## combos as {snap, t, damage} or {} if none does.
func _extend(m: MatchSim, snap: Dictionary, t0: int, mv: Dictionary, hits_before: int) -> Dictionary:
	var latest := t0 + 45
	var n_inputs: int = (mv["inputs"] as Array).size()
	for land in range(t0 + 1, latest):
		var start := land - (n_inputs - 1)
		if start <= t0:
			continue
		SimState.restore(m, snap)
		var ins := mirrored(mv["inputs"], m.f1.facing_right)
		var gave_up := false
		for t in range(t0 + 1, land + LIMIT):
			var i1: InputFrame = ins[t - start] if t >= start and t - start < ins.size() else InputFrame.new()
			m.step(i1, InputFrame.new())
			if hits_before > 0 and t < land and is_free(m.f1) and is_free(m.f2):
				gave_up = true          # both recovered before the press: no combo with any later timing either
				break
			var c := contact(m.f2)
			if c != "" and t >= land:
				if c == "hit" and m.f1.combo_count > hits_before:
					return {"snap": SimState.capture(m), "t": t, "damage": m.f1.combo_damage, "hits": m.f1.combo_count}
				break
			if t >= land and is_free(m.f1) and is_free(m.f2):
				break
		if gave_up:
			return {}
	return {}


## All combos of up to MAX_COMBO_LEN moves that start with a move landing from neutral.
## Returns {combos: [{moves: [ids], damage}], loops: [description]}.
func combos(corner := false) -> Dictionary:
	var found: Array[Dictionary] = []
	var loops: Array[String] = []
	var m := new_match(corner)
	var start_snap := SimState.capture(m)
	for first in moves:
		var r := _extend(m, start_snap, -1, first, 0)
		if r.is_empty():
			continue
		_dfs(m, [first], r, found, loops)
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["damage"]) > int(b["damage"]))
	return {"combos": found, "loops": loops}


func _dfs(m: MatchSim, chain: Array, state: Dictionary, found: Array[Dictionary], loops: Array[String]) -> void:
	if chain.size() >= 2:
		var ids: Array[String] = []
		for mv: Dictionary in chain: ids.append(mv["id"])
		found.append({"moves": ids, "damage": state["damage"]})
	if chain.size() >= MAX_COMBO_LEN:
		return
	for nxt in moves:
		var r := _extend(m, state["snap"], int(state["t"]), nxt, int(state["hits"]))
		if r.is_empty():
			continue
		var chain2 := chain.duplicate()
		chain2.append(nxt)
		# A move that comes back means a repeatable pattern: probe whether it really loops.
		var first_idx := -1
		for k in chain.size():
			if chain[k]["id"] == nxt["id"]:
				first_idx = k
				break
		if first_idx >= 0:
			var cycle := chain2.slice(first_idx + 1)
			var cyc: Array[String] = []
			for mv: Dictionary in cycle: cyc.append(mv["id"])
			var key := cyc.duplicate()
			key.sort()
			var tag := "[%s]" % " + ".join(key)
			if not loops.any(func(l: String) -> bool: return l.begins_with(tag)) and _loops(m, r, cycle):
				var ids: Array[String] = []
				for mv: Dictionary in chain2: ids.append(mv["id"])
				loops.append("%s loops forever, e.g. %s > ..." % [tag, " > ".join(ids)])
			continue
		_dfs(m, chain2, r, found, loops)


func _loops(m: MatchSim, state: Dictionary, cycle: Array) -> bool:
	var s := state
	for rep in LOOP_REPEATS:
		for mv: Dictionary in cycle:
			s = _extend(m, s["snap"], int(s["t"]), mv, int(s["hits"]))
			if s.is_empty():
				return false
	return true
