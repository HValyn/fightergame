## Builds the frame-data audit (tools/frame_audit.gd prints it, tests/test_frame_audit.gd checks it).
class_name FrameAudit
extends RefCounted

const TOP_COMBOS := 5

var problems: Array[String] = []     # these fail CI
var warnings: Array[String] = []     # reported, but don't fail
## Infinites are warnings instead of failures while the chain/throw rules are being decided
## (docs/TESTING.md, "Known issues"). Remove --allow-infinites from CI once they're fixed.
var allow_infinites := false
var sections: Array[String] = []


func audit(c: CharacterData) -> void:
	var lab := FrameLab.new(c)
	var rows: Array[String] = []
	rows.append("| Move | Startup (JSON) | Measured | On hit | On block | JSON formula | Punished on block by |")
	rows.append("|---|---|---|---|---|---|---|")
	for u in lab.unreachable:
		problems.append("%s: unreachable move %s" % [c.id, u])
	for mv in lab.moves:
		var a: AttackData = mv["attack"]
		var hit := lab.measure(mv, false)
		var blk := lab.measure(mv, true)
		var measured := int(hit["startup"])
		if measured >= 0 and measured != a.startup:
			problems.append("%s: %s startup is %d in the JSON but %d in the game" % [c.id, a.id, a.startup, measured])
		var pun: Array[String] = []
		if blk["result"] == "block" and int(blk["adv"]) < 0:
			pun = lab.punishers(mv)
		rows.append("| %s `%s` | %d | %s | %s | %s | %s | %s |" % [
			mv["name"], a.id, a.startup, "-" if measured < 0 else str(measured),
			_adv(hit), _adv(blk, true), "%+d / %+d" % [a.advantage_on_hit(), a.advantage_on_block()],
			", ".join(pun) if not pun.is_empty() else ("—" if blk["result"] == "block" else "")])

	var lines: Array[String] = ["## %s (%s)" % [c.display_name, c.id], ""]
	lines.append_array(rows)
	lines.append("")
	for corner in [false, true]:
		var res := lab.combos(corner)
		var found: Array = res["combos"]
		lines.append("**Best combos, %s** (%d found):" % ["corner" if corner else "midscreen", found.size()])
		for k in mini(TOP_COMBOS, found.size()):
			var cb: Dictionary = found[k]
			lines.append("- %d dmg: %s" % [int(cb["damage"]), " > ".join(cb["moves"])])
		if found.is_empty():
			lines.append("- none")
		for l: String in res["loops"]:
			var msg := "%s: INFINITE (%s) %s" % [c.id, "corner" if corner else "midscreen", l]
			if allow_infinites: warnings.append(msg)
			else: problems.append(msg)
		lines.append("")
	sections.append("\n".join(lines))


func _adv(r: Dictionary, block := false) -> String:
	if block and String(r["result"]) == "hit":
		return "unblockable"
	match String(r["result"]):
		"whiff": return "whiff"
		"armor": return "armored"
	if String(r["result"]) == "hit" and int(r["def_free"]) < 0:
		return "hit (no recovery)"
	return ("%+d" % int(r["adv"])) + (" KD" if String(r["result"]) == "hit" and int(r["adv"]) > 30 else "")


func markdown() -> String:
	var out: Array[String] = ["# Frame-data audit", ""]
	out.append("Measured by playing each move in the real simulation against a mirror dummy at point-blank range " +
		"(on block: the dummy guards perfectly with its back to the wall, since guarding = walking back). " +
		"**Startup** = frames from the button press to the first active frame (in the usual notation where the press " +
		"is frame 1, the first active frame is startup + 1). **On hit / on block** = frames the attacker can act " +
		"before the defender (+ good, − punishable). **JSON formula** = stun − recovery from the JSON (off by several frames; the F1 overlay measures instead) " +
		"for comparison. **Punished by** = defender moves that land a real hit if pressed as early as possible.")
	out.append("")
	if problems.is_empty():
		out.append("**No problems found** (startups match the JSON, every move is reachable%s)." % ("" if allow_infinites else ", no infinites"))
	else:
		out.append("**Problems (fail CI):**")
		for p in problems:
			out.append("- " + p)
	out.append("")
	if not warnings.is_empty():
		out.append("**Known issues (%d, allowed for now):**" % warnings.size())
		for w in warnings:
			out.append("- " + w)
		out.append("")
	out.append_array(sections)
	return "\n".join(out)
