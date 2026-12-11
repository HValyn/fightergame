## Headless test runner:  godot --headless --path godot -s res://tests/run_tests.gd [-- filter]
## Runs every test_*() method of every res://tests/test_*.gd. Exit code 1 on failure.
extends SceneTree

## Counts script errors. A GDScript runtime error aborts the test method silently, so without this a crashing
## test would be counted as passed.
class ErrorCounter:
	extends Logger
	var count := 0
	var last := ""
	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_SCRIPT:
			count += 1
			last = "%s (%s:%d %s)" % [rationale if rationale != "" else code, file, line, function]


## Waits one frame first: before that the root window isn't in the tree, so nodes a test adds wouldn't get _ready.
func _initialize() -> void:
	await process_frame
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	var filter := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		filter = args[0]
	var files := Array(DirAccess.get_files_at("res://tests"))
	files.sort()
	var passed := 0
	var failed: Array[String] = []
	for f in files:
		if not (f.begins_with("test_") and f.ends_with(".gd")) or f == "test_case.gd":
			continue
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			failed.append("%s: failed to load (parse error?)" % f)
			continue
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_") or (filter != "" and not (f + "::" + name).contains(filter)):
				continue
			var t: TestCase = script.new()
			t._current = f + "::" + name
			t.tree = self
			var errors_before := errors.count
			t.call(name)
			if errors.count > errors_before:
				t.failures.append("%s: script error: %s" % [t._current, errors.last])
			if t.failures.is_empty():
				passed += 1
			else:
				failed.append_array(t.failures)
				printerr("FAIL ", t._current)
	for msg in failed:
		printerr("  ", msg)
	print("%d passed, %d failed" % [passed, failed.size()])
	quit(1 if failed.size() > 0 else 0)
