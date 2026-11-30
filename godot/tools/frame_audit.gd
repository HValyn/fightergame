## Frame-data audit report (measured in the real simulation, see tools/frame_lab.gd).
##
##   godot --headless --path godot -s res://tools/frame_audit.gd -- [--out=/abs/report.md] [--chars=ryokan,titan]
##   [--allow-infinites]   report infinite combos as known issues instead of failing
## Prints a Markdown report (and writes it to --out). Exit code 1 if it finds an infinite combo, a move whose
## measured startup disagrees with its JSON, or a move no input can perform.
extends SceneTree

func _init() -> void:
	var opts := {"out": "", "chars": ""}
	var report := FrameAudit.new()
	for a: String in OS.get_cmdline_user_args():
		if a == "--allow-infinites":
			report.allow_infinites = true
		if a.begins_with("--") and a.contains("="):
			opts[a.substr(2, a.find("=") - 2)] = a.get_slice("=", 1)
	var ids: Array = CharacterDB.ids()
	if String(opts["chars"]) != "":
		ids = Array(String(opts["chars"]).split(","))
	for id: String in ids:
		report.audit(CharacterDB.get_character(id))
	var md := report.markdown()
	print(md)
	if String(opts["out"]) != "":
		var f := FileAccess.open(String(opts["out"]), FileAccess.WRITE)
		f.store_string(md)
		f.close()
	quit(1 if report.problems.size() > 0 else 0)
