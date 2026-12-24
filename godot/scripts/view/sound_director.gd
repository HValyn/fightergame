## All game audio: sound effects and music (docs/RELEASE_PLAN.md, phase 1).
##
## View-only: it reads the sim after each step and never changes it. Two sources:
##   - FighterSim.events (hit / block / armor), written by the sim;
##   - changes in sim state since the previous frame (an attack reaching its active frames = whoosh, a jump,
##     a landing, a new projectile, the round phase changing...). The sim doesn't need to know about sound.
## Sounds are res://assets/audio/sfx/<name>.wav and music res://assets/audio/music/<name>.ogg, both made by
## tools/audio/make_audio.py. Replace any file with a recorded one of the same name and it just works.
## Announcer lines are res://assets/audio/voice/<name>.wav (cut by tools/audio/cut_announcer.py) and play on their
## own "Voice" bus. Recorded music (tools/audio/import_music.py) loops back to LOOP_OFFSETS[track], not to 0.
## Missing files are skipped silently, so the game also runs with no audio at all.
class_name SoundDirector
extends Node

const SFX_DIR := "res://assets/audio/sfx"
const MUSIC_DIR := "res://assets/audio/music"
const VOICE_DIR := "res://assets/audio/voice"
const VOICES := 12                       # simultaneous effects
const MENU_TRACK := "menu"
## stage keyword -> track; a stage whose id contains the keyword gets that track.
const FIGHT_TRACKS := {"lahore": "basant", "karachi": "stage_karachi", "gwadar": "stage_gwadar", "akhara": "stage_akhara",
	"quetta": "stage_quetta", "peshawar": "stage_peshawar", "studio": "stage_studio"}
## Where a track loops back to, in seconds (must match tools/audio/import_music.py).
const LOOP_OFFSETS := {"basant": 23.85, "menu": 28.288, "stage_karachi": 25.24, "stage_gwadar": 55.655,
	"stage_akhara": 38.417, "stage_quetta": 42.653, "stage_peshawar": 32.531, "street_brawl": 29.897,
	"stage_studio": 32.202}
const ANNOUNCER_DB := 0.0
## How long into the round's outro "Perfect!" comes, after "Knockout!".
const PERFECT_DELAY_FRAMES := 55
const MUSIC_DB := -9.0
const MUSIC_PAUSED_DB := -20.0

var _sfx: Dictionary = {}                # name -> AudioStream
var _lines: Dictionary = {}              # announcer line name -> AudioStream
var _announcer: Array[AudioStreamPlayer] = []   # two, so a line can finish under the next one
var _next_line := 0
var _outro_frames := 0
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _music: AudioStreamPlayer
var _music_name := ""
var _rng := RandomNumberGenerator.new()  # pitch variation only; never touches the sim
## Every sound name requested, in order (tests; also handy when tuning). Off unless record = true.
var record := false
var played: Array[String] = []

# previous-frame snapshot, per fighter index (0, 1)
var _prev: Array[Dictionary] = [{}, {}]
var _prev_phase := -1
var _prev_projectiles := 0
var _prev_bounces := 0          # wall bounces of the live projectiles last frame
var _prev_round := 0


func _ready() -> void:
	_ensure_bus("Music")
	_ensure_bus("SFX")
	_ensure_bus("Voice")
	for i in 2:
		var v := AudioStreamPlayer.new()
		v.bus = "Voice"
		add_child(v)
		_announcer.append(v)
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.volume_db = MUSIC_DB
	add_child(_music)
	_load_wavs(SFX_DIR, _sfx)
	_load_wavs(VOICE_DIR, _lines)


static func _load_wavs(dir: String, into: Dictionary) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f: String in DirAccess.get_files_at(dir):
		# exported builds list "x.wav.import" / "x.wav.remap" instead of the original file
		var name := f.trim_suffix(".import").trim_suffix(".remap")
		if name.ends_with(".wav") and not into.has(name.get_basename()):
			var s := load("%s/%s" % [dir, name]) as AudioStream
			if s: into[name.get_basename()] = s


## Stop and drop every stream on exit; streams still playing at quit leak their playback objects.
func _exit_tree() -> void:
	for p in _players + _announcer + [_music]:
		p.stop()
		p.stream = null
	_sfx.clear()
	_lines.clear()


static func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, "Master")


## Play a sound effect. pitch_jitter: random +- fraction so repeated hits don't sound like a machine gun.
func play(sfx_name: String, volume_db := 0.0, pitch_jitter := 0.06) -> void:
	if record:
		played.append(sfx_name)
	var s: AudioStream = _sfx.get(sfx_name)
	if s == null:
		return
	var p := _players[_next]
	_next = (_next + 1) % _players.size()
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)
	p.play()


## Play an announcer line (falls back to the sound effect of the same name, if any).
func say(line: String) -> void:
	var s: AudioStream = _lines.get(line)
	if s == null:
		if _sfx.has(line):
			play(line, 0.0, 0.0)
		elif record:
			played.append(line)
		return
	if record:
		played.append(line)
	var p := _announcer[_next_line]
	_next_line = (_next_line + 1) % _announcer.size()
	p.stream = s
	p.volume_db = ANNOUNCER_DB
	p.play()


## The fighter's name, said by the announcer (select screen, VS screen).
## The knockout shout: "Bo Kata!" (the Basant cry when a kite is cut); the longer take when the KO wins the match.
## Scores are already updated when the OUTRO starts.
static func ko_line(sim: MatchSim) -> String:
	var match_point := sim.p1_score >= FT.ROUNDS_TO_WIN or sim.p2_score >= FT.ROUNDS_TO_WIN
	return "bo_kata_long" if match_point else "bo_kata"


func say_name(character_id: String) -> void:
	say(character_id)


# --------------------------------------------------------------------------- music
func play_music(track: String) -> void:
	if track == _music_name and _music.playing:
		return
	var path := "%s/%s.ogg" % [MUSIC_DIR, track]
	if not ResourceLoader.exists(path):
		return
	var s := load(path) as AudioStreamOggVorbis
	if s == null:
		return
	s.loop = true
	s.loop_offset = LOOP_OFFSETS.get(track, 0.0)
	_music_name = track
	_music.stream = s
	_music.volume_db = MUSIC_DB
	_music.play()


## Music for a fight: the stage's own track if its id names one (e.g. "lahore_rooftop" -> stage_lahore),
## otherwise one picked from the fighters so it varies between matchups.
func play_fight_music(stage_id: String, seed_text: String) -> void:
	for key: String in FIGHT_TRACKS:
		if stage_id != "" and stage_id.contains(key):
			play_music(FIGHT_TRACKS[key])
			return
	var tracks: Array = FIGHT_TRACKS.values()
	play_music(tracks[absi(seed_text.hash()) % tracks.size()])


func play_menu_music() -> void:
	play_music(MENU_TRACK)


func set_paused(paused: bool) -> void:
	_music.volume_db = MUSIC_PAUSED_DB if paused else MUSIC_DB


# --------------------------------------------------------------------------- the fight
## "round_1", "round_2", or "final_round" for the round that could decide the match.
static func round_line(sim: MatchSim) -> String:
	if sim.current_round >= FT.ROUNDS_TO_WIN * 2 - 1:
		return "final_round"
	return "round_%d" % sim.current_round


## The round just ended with the winner untouched.
static func is_perfect(sim: MatchSim) -> bool:
	if sim.round_winner == 0:
		return false
	var w := sim.f1 if sim.round_winner == 1 else sim.f2
	return w.health >= w.max_health


## "you_win" when the one human player beats the CPU; otherwise the winner's name. "" for a drawn match
## or when a human loses to the CPU (no gloating).
static func winner_line(sim: MatchSim) -> String:
	if sim.match_winner == 0:
		return ""
	var cpu_count := int(sim.ai1 != null) + int(sim.ai2 != null)
	var winner_is_cpu := (sim.ai1 != null) if sim.match_winner == 1 else (sim.ai2 != null)
	if cpu_count == 1:
		return "" if winner_is_cpu else "you_win"
	var w := sim.f1 if sim.match_winner == 1 else sim.f2
	return w.character.id

## 0 light, 1 medium, 2 heavy, for a "hit" event. Sound and sparks use the same tiers so they agree.
static func hit_tier(e: Dictionary) -> int:
	var dmg: int = e.get("damage", 0)
	if e.get("heavy", false) or dmg >= 12:
		return 2
	return 1 if dmg >= 7 else 0


## Forget the previous frame (call when a new match starts).
func reset() -> void:
	_prev = [{}, {}]
	_prev_phase = -1
	_prev_projectiles = 0
	_prev_bounces = 0
	_prev_round = 0


## Call once after every sim.step().
func observe(sim: MatchSim) -> void:
	_observe_phase(sim)
	var fs := sim.fighters()
	for i in fs.size():
		_observe_fighter(fs[i], i)
	if sim.projectiles.size() > _prev_projectiles:
		var newest: ProjectileSim = sim.projectiles[-1]
		play("ball_hit" if newest.bounces_left > 0 else "projectile", -2.0)
	_prev_projectiles = sim.projectiles.size()
	var bounces := 0
	for p in sim.projectiles:
		bounces += p.bounce_count
	if bounces > _prev_bounces:
		play("ball_bounce", -3.0)
	_prev_bounces = bounces


func _observe_phase(sim: MatchSim) -> void:
	var ph := sim.phase
	if ph == MatchSim.Phase.INTRO and (_prev_phase != MatchSim.Phase.INTRO or sim.current_round != _prev_round):
		say(round_line(sim))
	elif ph == MatchSim.Phase.FIGHT and _prev_phase == MatchSim.Phase.INTRO:
		say("fight")
	elif ph == MatchSim.Phase.OUTRO and _prev_phase == MatchSim.Phase.FIGHT:
		_outro_frames = 0
		var someone_down := sim.f1.health <= 0 or sim.f2.health <= 0
		if someone_down:
			play("ko", 0.0, 0.0)
			say(ko_line(sim))
		else:
			play("time_up", 0.0, 0.0)
	elif ph == MatchSim.Phase.OUTRO:
		_outro_frames += 1
		if _outro_frames == PERFECT_DELAY_FRAMES and is_perfect(sim):
			say("perfect")
	elif ph == MatchSim.Phase.MATCH_OVER and _prev_phase != MatchSim.Phase.MATCH_OVER:
		var line := winner_line(sim)
		if line != "":
			say(line)
	_prev_phase = ph
	_prev_round = sim.current_round


func _observe_fighter(f: FighterSim, i: int) -> void:
	for e in f.events:
		match e["type"]:
			"hit":
				play(["hit_light", "hit_medium", "hit_heavy"][hit_tier(e)])
			"block":
				play("block", -3.0, 0.08)
			"armor":
				play("armor", -1.0)
			"parry":
				play("parry", -1.0)
			"jawab":
				play("parry", 0.0, 0.0)
				play("super_start", -4.0, 0.0)

	var p: Dictionary = _prev[i]
	var now := {"state": f.state, "grounded": f.is_grounded, "jumps": f.jumps_remaining}
	if not p.is_empty():
		var st: int = now["state"]
		var was: int = p["state"]
		if st == FT.State.ATTACK_STARTUP and was != FT.State.ATTACK_STARTUP and f.current_attack != null \
				and f.current_attack.move_type == FT.MoveType.SUPER:
			play("super_start", 0.0, 0.0)
		# an attack reaching its active frames
		if st == FT.State.ATTACK_ACTIVE and was != FT.State.ATTACK_ACTIVE and f.current_attack != null:
			var a := f.current_attack
			if a.teleport_behind:
				play("teleport", -2.0)
			elif a.is_throw():
				play("grab", -2.0)
			elif not a.has("projectile"):
				play("whoosh_heavy" if a.heavy or a.is_special() else "whoosh_light", -6.0, 0.1)
		if st != was and (st == FT.State.DASH_FORWARD or st == FT.State.DASH_BACKWARD):
			play("dash", -6.0)
		if (st == FT.State.JUMP and was != FT.State.JUMP) or (not now["grounded"] and int(now["jumps"]) < int(p["jumps"])):
			play("jump", -6.0)
		if now["grounded"] and not p["grounded"]:
			if st == FT.State.KNOCKDOWN:
				play("knockdown", -1.0)
			else:
				play("land", -7.0)
	_prev[i] = now
