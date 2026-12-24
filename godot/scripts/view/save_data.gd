## The player's settings and progress, kept in user://save.json between runs. (Godot's user:// is a per-game
## folder: ~/.local/share/godot/app_userdata/<game name>/ on Linux, app-private storage on Android.)
## View-only: the sim never reads it.
class_name SaveData
extends RefCounted

const PATH := "user://save.json"
const VERSION := 1
const VOLUME_STEPS := 10
const TOUCH_SIZES := ["SMALL", "MEDIUM", "LARGE"]
const TOUCH_SCALES := [0.85, 1.0, 1.2]

var music := 8                       # 0..VOLUME_STEPS, per audio bus
var effects := 8
var announcer := 8
var touch_size := 1                  # index into TOUCH_SIZES
var cpu := 1                         # AIController.DIFFICULTY_ORDER index for arcade / VS CPU
var stage := ""                      # stage id for VERSUS / PRACTICE ("" = the default)
var endings_seen: Array[String] = [] # fighters whose arcade ending has been watched
var epilogue_seen := false           # story mode's epilogue (after every hero's story) has been shown
var tutorial_done := false           # the tutorial runs by itself on first launch, until finished or left
var fights := 0                      # fights finished against the CPU (the first few go easier)
var story_at := {}                   # fighter -> story fights won so far; no entry = not started (or finished)
var stickers := {}                   # Stickers id -> how many
var path := PATH                     # tests point this somewhere else


static func load_from(file := PATH) -> SaveData:
	var s := SaveData.new()
	s.path = file
	if not FileAccess.file_exists(file):
		return s
	var d = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not (d is Dictionary):
		push_warning("SaveData: %s is unreadable, starting fresh" % file)
		return s
	s.music = clampi(int(d.get("music", s.music)), 0, VOLUME_STEPS)
	s.effects = clampi(int(d.get("effects", s.effects)), 0, VOLUME_STEPS)
	s.announcer = clampi(int(d.get("announcer", s.announcer)), 0, VOLUME_STEPS)
	s.touch_size = clampi(int(d.get("touch_size", s.touch_size)), 0, TOUCH_SIZES.size() - 1)
	s.cpu = clampi(int(d.get("cpu", s.cpu)), 0, AIController.DIFFICULTY_ORDER.size() - 1)
	s.stage = str(d.get("stage", ""))
	s.tutorial_done = bool(d.get("tutorial_done", false))
	s.epilogue_seen = bool(d.get("epilogue_seen", false))
	s.fights = maxi(0, int(d.get("fights", 0)))
	s.story_at = _counts(d.get("story_at", {}))
	s.stickers = _counts(d.get("stickers", {}))
	for id in d.get("endings_seen", []):
		if not s.endings_seen.has(str(id)):
			s.endings_seen.append(str(id))
	return s


func save() -> void:
	var d := {"version": VERSION, "music": music, "effects": effects, "announcer": announcer,
		"touch_size": touch_size, "cpu": cpu, "stage": stage, "endings_seen": endings_seen,
		"tutorial_done": tutorial_done, "epilogue_seen": epilogue_seen, "fights": fights, "story_at": story_at,
		"stickers": stickers}
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_warning("SaveData: cannot write %s" % path)
		return
	f.store_string(JSON.stringify(d, " "))


## JSON numbers come back as floats: keep only name -> whole number above zero.
static func _counts(v: Variant) -> Dictionary:
	var out := {}
	if v is Dictionary:
		for k in v:
			if int(v[k]) > 0:
				out[str(k)] = int(v[k])
	return out


## The opponent's present after a fight. Returns the sticker ("" when they have none to give).
func give_sticker(from: String) -> String:
	var id := Stickers.next_from(from, stickers)
	if id != "":
		stickers[id] = int(stickers.get(id, 0)) + 1
	return id


func touch_scale() -> float:
	return TOUCH_SCALES[touch_size]


## Sets the Music / SFX / Voice bus volumes (SoundDirector creates the buses).
func apply_volumes() -> void:
	for pair: Array in [["Music", music], ["SFX", effects], ["Voice", announcer]]:
		var bus := AudioServer.get_bus_index(pair[0])
		if bus < 0:
			continue
		var v: int = pair[1]
		AudioServer.set_bus_mute(bus, v == 0)
		AudioServer.set_bus_volume_db(bus, linear_to_db(float(v) / VOLUME_STEPS) if v > 0 else -80.0)


func see_ending(char_id: String) -> void:
	if not endings_seen.has(char_id):
		endings_seen.append(char_id)
