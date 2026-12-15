## Story mode's text and order (data/story/story.json, docs/STORY.md). Plain lookups, no state: ArcadeRun.story()
## takes the fights from here and main.gd asks for the lines to show around them.
##
## A hero's story: intro, the five round-robin meetings in round order (each meeting written once, shown in both
## heroes' stories), the champion (saving the hero's friend), the boss, then the hero's ending. The epilogue comes
## once every hero's story is done.
class_name Story
extends RefCounted

const PATH := "res://data/story/story.json"

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_data = d if d is Dictionary else {}
	return _data


## The heroes that have a story (everyone in the round-robin).
static func heroes() -> Array[String]:
	var out: Array[String] = []
	for meeting: Dictionary in data()["rounds"][0]:
		for id: String in meeting["pair"]:
			out.append(id)
	return out


static func has_story(hero: String) -> bool:
	return heroes().has(hero)


## A hero's fights in order: [{"opponent", "stage", "key"}]. key = the meeting's key, "champion" or "boss".
static func fights(hero: String) -> Array[Dictionary]:
	var d := data()
	var out: Array[Dictionary] = []
	for round: Array in d["rounds"]:
		for meeting: Dictionary in round:
			var pair: Array = meeting["pair"]
			if pair.has(hero):
				var other: String = pair[1] if pair[0] == hero else pair[0]
				out.append({"opponent": other, "stage": meeting["stage"], "key": "%s+%s" % [pair[0], pair[1]]})
	out.append({"opponent": d["champion"], "stage": d["finale_stage"], "key": "champion"})
	out.append({"opponent": d["boss"], "stage": d["finale_stage"], "key": "boss"})
	return out


static func intro(hero: String) -> Array:
	return data()["intros"].get(hero, [])


## The lines before fight `index` of `hero`'s story.
static func before(hero: String, index: int) -> Array:
	var d := data()
	var f: Dictionary = fights(hero)[index]
	match f["key"]:
		"champion":
			var rescue: Dictionary = d["champion_rescue"].get(hero, {})
			return d["champion_intro"] + rescue.get("lines", [])
		"boss":
			return d["boss_intro"] + [{"who": hero, "text": d["boss_line"].get(hero, "")}]
	return d["meetings"][f["key"]]["before"]


## The lines after fight `index` of `hero`'s story, won by the hero (the opponent lost).
static func after(hero: String, index: int) -> Array:
	var d := data()
	var f: Dictionary = fights(hero)[index]
	match f["key"]:
		"champion":
			return d["champion_after"]
		"boss":
			return d["boss_after"]
	var a: Dictionary = d["meetings"][f["key"]]["after"]
	return a.get(f["opponent"], a.get("any", []))


static func epilogue() -> Array:
	return data()["epilogue"]


## The display name of a speaker: a fighter's name, "TV", or both names for "a+b".
static func speaker_name(who: String) -> String:
	if who == "tv":
		return "TV"
	if who == "scene":
		return ""
	var names: Array[String] = []
	for id in who.split("+"):
		var c := CharacterDB.get_character(id)
		names.append(c.display_name.to_upper() if c else id.to_upper())
	return " & ".join(names)
