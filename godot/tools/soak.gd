## Long invariant soak from the command line (see tools/soak_runner.gd for what is checked).
##
##   godot --headless --path godot -s res://tools/soak.gd -- --matches=500 --seed=1
##   options: --matches=N (default 200)  --seed=S (default 1)  --rollback-every=F (default 120, 0 = off)
##            --chars=ryokan,titan (limit the roster)
## Exit code 1 if any invariant broke; each failure prints the command that replays it exactly.
extends SceneTree

func _init() -> void:
	var opts := {"matches": "200", "seed": "1", "rollback-every": "120", "chars": ""}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			opts[a.substr(2, a.find("=") - 2)] = a.get_slice("=", 1)
	var r := SoakRunner.new()
	r.rollback_every = int(opts["rollback-every"])
	var chars: Array = []
	if String(opts["chars"]) != "":
		chars = Array(String(opts["chars"]).split(","))
	r.run(int(opts["matches"]), int(opts["seed"]), chars)
	print(r.summary())
	for f in r.failures:
		printerr("FAIL ", f)
	quit(1 if r.failures.size() > 0 else 0)
