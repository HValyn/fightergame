## One run: the player's fighter against CPU opponents in a row, each a little tougher, with free continues, then
## the fighter's ending. Plain state, no nodes: main.gd asks it what the next match is.
## Story mode (the main menu's STORY, 2026-12-15) = for_story(): the hero's seven story fights (Story). The plain
## arcade ladder (FIGHTS shuffled opponents) is kept for heroes without a story and the tests.
##
## Difficulty: fight i starts the CPU at base + i * STEP (base = the CPU LEVEL option), capped one level above it.
## The adaptive CPU still moves it round by round inside a match. A continue retries the same fight, a bit easier
## each time, so a casual player always gets through. A story's first fight is a warm-up (STORY_WARM_UP below base).
class_name ArcadeRun
extends RefCounted

const FIGHTS := 5
const STEP := 0.3                    # skill added per fight
const CONTINUE_EASIER := 0.4         # skill taken off each continue
const STORY_WARM_UP := 0.5           # a story starts this much easier than the CPU LEVEL

var fighter := ""
var opponents: Array[String] = []    # in fight order
var stages: Array[String] = []       # stage id per fight ("" = procedural arena)
var base_skill := 1.0
var fight := 0                       # index of the current fight
var continues := 0                   # used on the current fight
var total_continues := 0
var story := false                   # a story run: Story has the lines around each fight


## `roster` = the selectable fighter ids; `stage_ids` = painted stage ids to rotate through.
func _init(player: String, roster: Array, stage_ids: Array, cpu_level: int, seed_value := -1) -> void:
	fighter = player
	base_skill = float(cpu_level)
	var rng := RandomNumberGenerator.new()
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	var pool: Array[String] = []
	for id in roster:
		if str(id) != player:
			pool.append(str(id))
	if pool.is_empty():
		pool.append(player)
	_shuffle(pool, rng)
	while opponents.size() < FIGHTS:          # fewer than FIGHTS others: go round again
		opponents.append(pool[opponents.size() % pool.size()])
	var st: Array[String] = []
	for s in stage_ids:
		st.append(str(s))
	if st.is_empty():
		st.append("")
	var first := rng.randi_range(0, st.size() - 1)
	for i in FIGHTS:
		stages.append(st[(first + i) % st.size()])


## The hero's story: the five other heroes in round-robin order, then the champion and the boss. `won` = fights
## already won in an earlier sitting (SaveData.story_at).
static func for_story(player: String, cpu_level: int, won := 0) -> ArcadeRun:
	var run := ArcadeRun.new(player, [], [], cpu_level, 0)
	run.story = true
	run.opponents.clear()
	run.stages.clear()
	for f: Dictionary in Story.fights(player):
		run.opponents.append(str(f["opponent"]))
		run.stages.append(str(f["stage"]))
	run.base_skill -= STORY_WARM_UP
	run.fight = clampi(won, 0, run.fights() - 1)
	return run


func fights() -> int:
	return opponents.size()


static func _shuffle(a: Array[String], rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := a[i]
		a[i] = a[j]
		a[j] = tmp


func opponent() -> String:
	return opponents[fight]


func stage() -> String:
	return stages[fight]


## The CPU's starting skill for the current fight.
func skill() -> float:
	var s := base_skill + fight * STEP - continues * CONTINUE_EASIER
	return clampf(s, AIController.SKILL_MIN, base_skill + 1.0 + (STORY_WARM_UP if story else 0.0))


func is_last() -> bool:
	return fight == fights() - 1


## After a won fight. Returns true when that was the last one (show the ending).
func win() -> bool:
	if is_last():
		return true
	fight += 1
	continues = 0
	return false


## After a lost (or drawn) fight: try the same fight again, a little easier.
func continue_run() -> void:
	continues += 1
	total_continues += 1
