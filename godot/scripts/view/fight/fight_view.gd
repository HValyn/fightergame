## One match on screen: steps the sim at 60 Hz, moves the camera, keeps the view-only effects (sparks, shake,
## afterimages, swing smears, slow motion) and draws the world. The HUD on top is FightHud.
## Read-only toward the sim apart from stepping it, like everything in scripts/view.
##
## Node layout:  FightView (positioned so the 1200x700 design is centred)
##                 ├─ WorldView   transform = camera; stage, fighters, projectiles, sparks
##                 └─ FightHud    health bars, timer, round calls, hype words (not zoomed)
class_name FightView
extends Node2D

signal pause_requested
signal match_over
signal first_hit                     # the first hit of the session (screenshot tooling)
signal tutorial_done

const KO_SLOWMO_FRAMES := 40         # sim frames shown at 1/3 speed after a knockout
const SUPER_SLOWMO_FRAMES := 24
const STAGE_WASH := Color(0.06, 0.05, 0.10, 0.22)
## Hit spark size, lifetime and screen shake per tier (SoundDirector.hit_tier): light, medium, heavy.
const HIT_FX := [{"size": 26.0, "life": 9, "shake": 3.0}, {"size": 36.0, "life": 11, "shake": 6.0},
	{"size": 54.0, "life": 15, "shake": 10.0}]
# Camera (2026-12-24): one size for the whole fight. It slides with the fighters, sideways and a little up with a
# jump, and never zooms out; only a KO or a super punches in. The sim keeps the two within MatchSim.MAX_GAP and
# under FT.CEILING so that they always fit.
const CAM_ZOOM := 2.65               # a fighter fills nearly half the screen height, and the highest jump still fits
const CAM_ZOOM_SHARED := 2.4         # two people on one phone: the fight sits above their controls (strip)
const CAM_SIDE_ROOM := 130.0         # world width around the two at MAX_GAP; a narrow screen zooms less to keep it
const CAM_GROUND_ROOM := 48.0        # screen height of floor below the ground line
const CAM_GROUND_ROOM_MIN := 8.0     # ... and at the top of a jump, when the camera has slid up
const CAM_HEAD_ROOM := 26.0          # screen height kept above the highest head
const HEAD_HEIGHT := 113.0           # world height of a fighter's head above the feet
const CAM_EASE := 0.12
const CAM_EASE_UP := 0.25            # a jump is quicker than a walk

var sim: MatchSim
var stage: StageArt = null
var running := false                 # false while paused or before begin()
var tick := 0
var sound: SoundDirector
var touch: TouchControls
var touch2: TouchControls              # player 2's, on a shared phone
var strip := 0.0                       # px at the bottom of the screen taken by the shared phone's controls
var hype := Hype.new()               # praise words, taunt bubbles, super banner (data/hype.json)
var adv_meter := AdvantageMeter.new()
var debug_overlay := false
var p2_idle := false                 # practice: the partner gets no input at all (it just stands there)
var tutorial: Tutorial = null         # the guided first fight: it drives the partner and watches the player

var sparks: Array[Dictionary] = []
var shake := 0.0
var flash := 0.0                     # full-screen white flash (KO), fades every frame
var dim := 0.0                       # background darkening while a super starts
var ghosts := {}                     # FighterSim -> afterimages [{pose, pos, facing}] behind specials and dashes
var swings := {}                     # FighterSim -> recent weapon positions [[grip, tip], ...] for the swing smear
var blenders := {}                    # FighterSim -> PoseBlender (view-side pose memory)
var _blend_round := -1
var _super_slow := 0                 # sim frames left of the super's slow motion
var _slowmo_skip := 0                # KO slow motion: physics frames left to hold before the next sim step
var _hit_seen := false

var world: WorldView
var hud: FightHud
var cv: CanvasItem                   # the canvas the world helpers draw on (WorldView while it draws)
var cam_zoom := 1.0
var cam_pos := Vector2.ZERO          # the world point at the viewport's top-left corner


## The fight world: moved and scaled as the camera.
class WorldView extends Node2D:
	var view: FightView
	func _draw() -> void:
		view.cv = self
		view._draw_world()


func _init(sound_director: SoundDirector, touch_controls: TouchControls, touch_controls_2: TouchControls) -> void:
	sound = sound_director
	touch = touch_controls
	touch2 = touch_controls_2
	world = WorldView.new()
	world.view = self
	add_child(world)
	hud = FightHud.new()
	hud.view = self
	add_child(hud)
	visible = false


## Starts showing and stepping `m` on `stage_art` (null = the procedural arena).
func begin(m: MatchSim, stage_art: StageArt) -> void:
	sim = m
	tutorial = null
	stage = stage_art
	sparks.clear()
	ghosts.clear()
	swings.clear()
	blenders.clear()
	_blend_round = -1
	hype.reset()
	adv_meter.reset()
	sound.reset()
	_super_slow = 0
	_slowmo_skip = 0
	shake = 0.0
	flash = 0.0
	dim = 0.0
	running = true
	visible = true
	_update_camera(true)


func end() -> void:
	running = false
	visible = false
	sim = null
	tutorial = null


static func super_ready(f: FighterSim) -> bool:
	for sp in f.character.specials:
		if sp.is_super and f.super_meter >= sp.meter_cost:
			return true
	return false


func _physics_process(_delta: float) -> void:
	if sim == null:
		return
	tick += 1
	if running:
		_step()
	_update_camera()
	world.queue_redraw()
	hud.queue_redraw()


func _step() -> void:
	touch2.pause_pressed = false
	if touch.pause_pressed:
		touch.pause_pressed = false
		pause_requested.emit()
		return
	touch.super_ready = super_ready(sim.f1)
	touch2.super_ready = super_ready(sim.f2)
	hype.tick()
	var i1 := GameInput.read(1, touch)
	var i2 := InputFrame.new() if p2_idle else GameInput.read(2, touch2)
	if tutorial:
		i2 = tutorial.partner_input(sim)
	# KO slow motion: for the first frames after a knockout the sim only steps every third physics frame
	# (view pacing only: the sim itself still runs frame by frame, so nothing about the result changes)
	if _slowmo_skip > 0:
		_slowmo_skip -= 1
		_tick_effects()
		return
	var was_fighting := sim.phase == MatchSim.Phase.FIGHT
	sim.step(i1, i2)
	_step_poses()
	sound.observe(sim)
	if hype.observe(sim):
		_super_slow = SUPER_SLOWMO_FRAMES
	_record_ghosts()
	_record_swings()
	for f in sim.fighters():
		if f.state == FT.State.ATTACK_STARTUP and f.current_attack and f.current_attack.move_type == FT.MoveType.SUPER:
			dim = 0.55
	adv_meter.observe(sim)
	for f in sim.fighters():
		for e in f.events:
			_spawn_effect(e, f)
	if sim.phase == MatchSim.Phase.OUTRO and sim.round_end_reason == "ko" \
			and sim.phase_timer > FT.ROUND_OUTRO_FRAMES - KO_SLOWMO_FRAMES:
		if was_fighting:
			shake = maxf(shake, 14.0)
			flash = 0.6
		_slowmo_skip = 2
	if _super_slow > 0:
		_super_slow -= 1
		_slowmo_skip = maxi(_slowmo_skip, 1)      # the super's start plays at half speed
	_tick_effects()
	if tutorial:
		if tutorial.observe(sim, i1):
			sound.play("menu_select")
	if sim.phase == MatchSim.Phase.MATCH_OVER:
		running = false
		if tutorial:
			tutorial_done.emit()
		else:
			match_over.emit()


## The one zoom of the fight: CAM_ZOOM, or less on a screen too narrow to show both fighters at MAX_GAP.
static func fight_zoom(vs: Vector2) -> float:
	var zmin := maxf(vs.x / FT.SCREEN_W, vs.y / FT.SCREEN_H)     # the stage always fills the screen
	return maxf(minf(CAM_ZOOM, vs.x / (MatchSim.MAX_GAP + CAM_SIDE_ROOM)), zmin)


## Centres the 1200x700 design on the screen and slides the camera along with the fight (constants above). View
## only: the sim never sees any of this.
func _update_camera(snap := false) -> void:
	var vs := get_viewport_rect().size
	position = ((vs - Vector2(FT.SCREEN_W, FT.SCREEN_H)) / 2.0).floor()
	if sim == null:
		return
	var a := sim.f1
	var b := sim.f2
	var focus := (a.pos_x + b.pos_x) / 2.0
	var z := fight_zoom(vs)
	if strip > 0.0:
		z = minf(z, CAM_ZOOM_SHARED)
	var floor_y := vs.y - strip              # the ground line stays above the shared controls
	# punch in: the KO (on the loser) and a super's start (on the attacker)
	if sim.phase == MatchSim.Phase.OUTRO and sim.round_end_reason == "ko" \
			and sim.phase_timer > FT.ROUND_OUTRO_FRAMES - KO_SLOWMO_FRAMES - 20 and sim.round_winner > 0:
		var loser := sim.f2 if sim.round_winner == 1 else sim.f1
		focus = lerpf(focus, loser.pos_x, 0.6)
		z *= 1.2
	else:
		for f in sim.fighters():
			if f.in_attack and f.current_attack and f.current_attack.move_type == FT.MoveType.SUPER \
					and f.state == FT.State.ATTACK_STARTUP:
				focus = lerpf(focus, f.pos_x, 0.35)
				z *= 1.08
	var k := 1.0 if snap else CAM_EASE
	cam_zoom = lerpf(cam_zoom, z, k)
	var view := vs / cam_zoom
	# the ground line rests CAM_GROUND_ROOM above the bottom edge; a jump slides the camera up until the head fits
	var rest_y := FT.GROUND_Y - (floor_y - CAM_GROUND_ROOM) / cam_zoom
	var top_y := FT.GROUND_Y - (floor_y - CAM_GROUND_ROOM_MIN) / cam_zoom
	var head := minf(a.pos_y, b.pos_y) - HEAD_HEIGHT
	var want_y := clampf(head - CAM_HEAD_ROOM / cam_zoom, top_y, rest_y)
	cam_pos.x = clampf(lerpf(cam_pos.x, focus - view.x / 2.0, k), 0.0, FT.SCREEN_W - view.x)
	cam_pos.y = clampf(lerpf(cam_pos.y, want_y, 1.0 if snap else CAM_EASE_UP), 0.0, FT.SCREEN_H - view.y)
	world.transform = Transform2D(0.0, Vector2(cam_zoom, cam_zoom), 0.0, -cam_pos * cam_zoom - position)


# ---------------------------------------------------------------------------
# effects
# ---------------------------------------------------------------------------
## The pose each fighter is drawn in: the sim's pose blended across state changes (PoseBlender, view-side
## memory). Stepped once per sim frame, right after MatchSim.step(); a new round starts without a blend.
func _step_poses() -> void:
	if sim.current_round != _blend_round:
		blenders.clear()
		_blend_round = sim.current_round
	for f in sim.fighters():
		var rig := FighterRig.for_character(f.character.id, f.player_id)
		if rig == null:
			continue
		if not blenders.has(f):
			blenders[f] = PoseBlender.new()
		blenders[f].step(f, rig, pose_context(f))


## The pose to draw `f` in this frame (falls back to the sim's own pose before the first step).
func pose_of(f: FighterSim, rig: FighterRig) -> Dictionary:
	var b: PoseBlender = blenders.get(f)
	if b != null and not b.pose.is_empty():
		return b.pose
	var pose := RigPoses.pose_for(f, rig.id, pose_context(f))
	rig.add_cloth_sway(pose, f)
	return pose


## Afterimages: while a fighter does a special, a super or a dash, every other frame leaves a fading copy behind.
func _record_ghosts() -> void:
	for f in sim.fighters():
		var rig := FighterRig.for_character(f.character.id, f.player_id)
		if rig == null:
			continue
		var trail: Array = ghosts.get(f, [])
		var showy := f.state == FT.State.DASH_FORWARD or f.state == FT.State.DASH_BACKWARD \
			or (f.in_attack and f.current_attack != null and f.current_attack.is_special())
		if sim.frame % 2 == 0:
			if showy:
				var pose := pose_of(f, rig)
				trail.append({"pos": Vector2(f.pos_x, f.pos_y), "facing": f.facing, "pose": pose})
				if trail.size() > 4:
					trail.pop_front()
			elif not trail.is_empty():
				trail.pop_front()
		ghosts[f] = trail


## Swing smear: while a fighter attacks, keep the last few positions of what strikes (view only, like the ghosts):
## the weapon, or else the striking limb (forearm to past the fist, shin to past the foot; from the v4 APK).
func _record_swings() -> void:
	for f in sim.fighters():
		var rig := FighterRig.for_character(f.character.id, f.player_id)
		var trail: Array = swings.get(f, [])
		var a: AttackData = f.current_attack if f.in_attack else null
		var use_weapon := rig != null and rig.weapon >= 0 and a != null and (a.button != "kick" or a.has("weapon"))
		var use_limb := rig != null and a != null and not use_weapon and not a.is_projectile() \
			and f.state != FT.State.ATTACK_RECOVERY
		if not use_weapon and not use_limb:
			trail.clear()
		elif f.hitstop_frames <= 0:
			var pose := pose_of(f, rig)
			var at := Vector2(f.pos_x, f.pos_y)
			if use_weapon:
				trail.append(rig.weapon_ends(pose, at, f.facing))
			else:
				var kick := a.button == "kick"
				var p0 := rig.joint_world(pose, "near_shin" if kick else "near_forearm", at, f.facing)
				var p1 := rig.joint_world(pose, "near_foot" if kick else "near_hand", at, f.facing)
				trail.append([p0, p1 + (p1 - p0) * 0.45])
			if trail.size() > 5:
				trail.pop_front()
		swings[f] = trail


func _tick_effects() -> void:
	for s in sparks:
		s["t"] += 1
	sparks = sparks.filter(func(s): return s["t"] < s["life"])
	shake *= 0.85
	flash = maxf(0.0, flash - 0.05)
	dim = maxf(0.0, dim - 0.04)


func _spawn_effect(e: Dictionary, victim: FighterSim) -> void:
	var pos := Vector2(e["x"], e["y"])
	match e["type"]:
		"hit":
			if not _hit_seen:
				_hit_seen = true
				first_hit.emit()
			var fx: Dictionary = HIT_FX[SoundDirector.hit_tier(e)]
			pos.x -= _away_from_attacker(victim) * victim.character.width * 0.4   # the side that got hit
			var attacker := sim.f2 if victim == sim.f1 else sim.f1
			var spark_col := Color("#ffd23f")
			if attacker.current_attack and attacker.current_attack.is_special():
				spark_col = attacker.character.color("accent", spark_col).lightened(0.25)   # specials in the fighter's colour
			elif e.get("heavy", false):
				spark_col = Color("#fff1b8")
			_spawn_glow(e, pos, attacker, spark_col, fx)          # under the burst
			sparks.append({"pos": pos, "t": 0, "life": fx["life"], "color": spark_col,
				"size": fx["size"], "kind": "burst", "dir": _away_from_attacker(victim)})
			sparks.append({"pos": pos + Vector2(0, -40), "t": 0, "life": 40, "color": Color.WHITE,
				"text": str(e["damage"]), "kind": "text"})
			shake = maxf(shake, fx["shake"])
		"block":
			sparks.append({"pos": pos, "t": 0, "life": 10, "color": Color("#7fc8ff"), "size": 26.0, "kind": "ring"})
			sparks.append({"pos": pos, "t": 0, "life": 8, "color": Color("#cfeaff"), "size": 22.0, "kind": "burst",
				"dir": -_away_from_attacker(victim)})
		"parry":
			# the parrier (`victim` = who received the attack) flashes a ring of her colour
			var c := victim.character.color("accent", Color.WHITE).lightened(0.3)
			sparks.append({"pos": pos, "t": 0, "life": 16, "color": c, "size": 46.0, "kind": "ring"})
			sparks.append({"pos": pos, "t": 0, "life": 22, "color": Color.WHITE, "size": 70.0, "kind": "ring"})
			sparks.append({"pos": pos, "t": 0, "life": 12, "color": c, "size": 40.0, "kind": "burst",
				"dir": -_away_from_attacker(victim)})
			shake = maxf(shake, 5.0)
			flash = maxf(flash, 0.25)
		"jawab":
			# broke out of a beating: a big flash of the fighter's colour
			var c := victim.character.color("accent", Color.WHITE).lightened(0.2)
			for ring: Array in [[60.0, 14], [120.0, 20], [190.0, 26]]:
				sparks.append({"pos": pos, "t": 0, "life": ring[1], "color": c, "size": ring[0], "kind": "ring"})
			sparks.append({"pos": pos, "t": 0, "life": 18, "color": Color.WHITE, "size": 80.0, "kind": "burst",
				"dir": -_away_from_attacker(victim)})
			shake = maxf(shake, 9.0)
			flash = maxf(flash, 0.35)
		"armor":
			sparks.append({"pos": pos, "t": 0, "life": 12, "color": victim.character.color("accent"),
				"size": 40.0, "kind": "ring"})
			shake = maxf(shake, 3.0)


## Impact glow under the spark (from the v4 APK): blue for kicks, orange for hands and weapons, the fighter's
## colour for specials; kicks and heavy hits add crackling bolts and heavies a short screen flash. The bolts'
## shapes come from a view-side RNG seeded by the frame, so screenshots repeat (the sim's RNG is never touched).
func _spawn_glow(e: Dictionary, pos: Vector2, attacker: FighterSim, spark_col: Color, fx: Dictionary) -> void:
	var a := attacker.current_attack
	var kick_hit := a != null and a.button == "kick"
	var heavy: bool = e.get("heavy", false)
	var col := Color("#7fd8ff") if kick_hit else Color("#ffa53b")
	if a != null and a.is_special():
		col = spark_col
	var bolts: Array = []
	if kick_hit or heavy:
		var rng := RandomNumberGenerator.new()
		rng.seed = tick * 7919 + attacker.player_id
		for j in 4:
			var ang := rng.randf() * TAU
			var pts := PackedVector2Array([Vector2.ZERO])
			for q in range(1, 5):
				pts.append(Vector2.from_angle(ang + rng.randf_range(-0.5, 0.5)) * float(fx["size"]) * 0.2 * q)
			bolts.append(pts)
	sparks.append({"pos": pos, "t": 0, "life": int(fx["life"]) + 5, "color": col,
		"size": float(fx["size"]) * 0.8, "kind": "glow", "bolts": bolts})
	if heavy:
		flash = maxf(flash, 0.12)


## +1 if the hit pushes the victim to the right, -1 to the left.
func _away_from_attacker(victim: FighterSim) -> float:
	var other := sim.f2 if victim == sim.f1 else sim.f1
	return 1.0 if victim.pos_x >= other.pos_x else -1.0


## Round intro / result for the rig's intro, victory and defeat poses.
func pose_context(f: FighterSim) -> Dictionary:
	match sim.phase:
		MatchSim.Phase.INTRO:
			return {"intro": FT.ROUND_INTRO_FRAMES - sim.phase_timer}
		MatchSim.Phase.OUTRO, MatchSim.Phase.MATCH_OVER:
			if sim.round_winner == 0:
				return {}
			var me := 1 if f == sim.f1 else 2
			return {"result": "win" if sim.round_winner == me else "lose", "t": tick}
	return {}


# ---------------------------------------------------------------------------
# drawing the world (in world coordinates, on WorldView)
# ---------------------------------------------------------------------------
func _text(s: String, pos: Vector2, size: int, color := Color.WHITE, align := HORIZONTAL_ALIGNMENT_LEFT,
		width := -1.0, outline := 0) -> void:
	UiKit.text(cv, s, pos, size, color, align, width, outline)


func _draw_world() -> void:
	if sim == null:
		return
	var off := Vector2(randf_range(-shake, shake), randf_range(-shake, shake)) if shake > 0.5 else Vector2.ZERO
	cv.draw_set_transform(off)
	_draw_background()
	if dim > 0.0:
		cv.draw_rect(Rect2(-50, -50, 1300, 800), Color(0.05, 0.0, 0.1, dim))
	# draw the attacker on top
	var order: Array[FighterSim] = [sim.f1, sim.f2]
	if sim.f1.in_attack and not sim.f2.in_attack:
		order = [sim.f2, sim.f1]
	for f in order:
		_draw_ghosts(f)
		cv.draw_set_transform(off)
		_draw_swing(f)
	for f in order:
		_draw_fighter(f, f.pos_x + f.shake_x)
		cv.draw_set_transform(off)
	_draw_projectiles()
	for s in sparks:
		var k: float = s["t"] / float(s["life"])
		match s["kind"]:
			"burst":
				# streaks fly mostly away from the attacker (the hit's direction), longest straight along it
				var dir: float = s.get("dir", 1.0)
				var size: float = s["size"]
				for i in 9:
					var spread := (i - 4) / 4.0                      # -1 .. 1
					var ang: float = spread * 1.1 + (0.0 if dir > 0 else PI)
					var reach: float = size * (0.5 + 1.2 * k) * (1.0 - 0.45 * absf(spread))
					var from: Vector2 = s["pos"] + Vector2.from_angle(ang) * size * k * 0.4
					cv.draw_line(from, s["pos"] + Vector2.from_angle(ang) * reach, Color(s["color"], 1.0 - k),
						maxf(1.5, 5.0 * (1.0 - k)))
				# a few short streaks backwards so it reads as an impact, not a jet
				for i in 3:
					var ang2: float = (i - 1) * 0.6 + (PI if dir > 0 else 0.0)
					cv.draw_line(s["pos"], s["pos"] + Vector2.from_angle(ang2) * size * 0.45 * (1.0 - k),
						Color(s["color"], 0.8 * (1.0 - k)), 3.0)
				cv.draw_circle(s["pos"], size * 0.28 * (1.0 - k), Color(1, 1, 1, 0.85 * (1.0 - k)))
			"ring":
				cv.draw_arc(s["pos"], s["size"] * (0.4 + k), 0, TAU, 24, Color(s["color"], 1.0 - k), 5.0)
			"glow":
				var gs: float = s["size"] * (0.55 + 0.75 * k)
				for j in 4:
					cv.draw_circle(s["pos"], gs * (1.0 - j * 0.22), Color(s["color"], (0.12 + j * 0.09) * (1.0 - k)))
				cv.draw_circle(s["pos"], gs * 0.22, Color(1, 1, 1, 0.9 * (1.0 - k)))
				cv.draw_arc(s["pos"], gs * 1.05, 0, TAU, 28, Color(1, 1, 1, 0.6 * (1.0 - k)), 3.0)
				for pts: PackedVector2Array in s.get("bolts", []):
					var moved := PackedVector2Array()
					for pt in pts:
						moved.append(s["pos"] + pt * (0.7 + 0.8 * k))
					cv.draw_polyline(moved, Color(1, 1, 1, 0.95 * (1.0 - k)), 3.0)
					cv.draw_polyline(moved, Color(s["color"], 0.7 * (1.0 - k)), 7.0)
			"text":
				_text(s["text"], s["pos"] + Vector2(-30, -k * 40), 26, Color(s["color"], 1.0 - k),
					HORIZONTAL_ALIGNMENT_CENTER, 60, 4)
	if debug_overlay:
		_draw_debug()
	cv.draw_set_transform(Vector2.ZERO)


func _draw_background() -> void:
	if stage and not stage.layers.is_empty():
		for t in stage.layers:
			cv.draw_texture_rect(t, Rect2(0, 0, FT.SCREEN_W, FT.SCREEN_H), false)
		# a light wash so the fighters stand out from busy painted backgrounds
		cv.draw_rect(Rect2(0, 0, FT.SCREEN_W, FT.SCREEN_H), STAGE_WASH)
		return
	# procedural "basic arena" (used when no painted stage is selected)
	var top := Color("#1b1d2e")
	var bot := Color("#3a2f4f")
	for i in 14:
		var y := i * FT.GROUND_Y / 14.0
		cv.draw_rect(Rect2(0, y, FT.SCREEN_W, FT.GROUND_Y / 14.0 + 1), top.lerp(bot, i / 13.0))
	for x in range(0, FT.SCREEN_W, 80):
		cv.draw_line(Vector2(x, 0), Vector2(x, FT.GROUND_Y), Color(1, 1, 1, 0.04), 1.0)
	cv.draw_rect(Rect2(0, FT.GROUND_Y, FT.SCREEN_W, FT.SCREEN_H - FT.GROUND_Y), Color("#5b4636"))
	for i in 8:
		cv.draw_line(Vector2(600, FT.GROUND_Y), Vector2(-600 + i * 343, FT.SCREEN_H), Color(0, 0, 0, 0.15), 2.0)
	cv.draw_line(Vector2(0, FT.GROUND_Y), Vector2(FT.SCREEN_W, FT.GROUND_Y), Color("#c8b48c"), 3.0)


func _draw_fighter(f: FighterSim, rx: float) -> void:
	# the cutout rig, or a procedural placeholder for a character without one
	var rig := FighterRig.for_character(f.character.id, f.player_id)
	if rig:
		cv.draw_set_transform(Vector2(rx, FT.GROUND_Y + 2), 0, Vector2(1, 0.25))
		cv.draw_circle(Vector2.ZERO, f.character.width * 0.7, Color(0, 0, 0, 0.35))
		cv.draw_set_transform(Vector2.ZERO)
		var ctx := pose_context(f)
		var props: Dictionary = RigPoses.library(rig.id)["props"]
		if f.projectile_active and props.has("projectile"):
			ctx["hide"] = [props["projectile"]]          # it's in the air, not on the hip
		rig.draw(cv, f, rx, ctx, pose_of(f, rig))
		return
	FighterDrawer.draw(cv, f, tick, rx)


func _draw_ghosts(f: FighterSim) -> void:
	var trail: Array = ghosts.get(f, [])
	if trail.is_empty():
		return
	var col := f.character.color("accent", Color.WHITE).lightened(0.3)
	for i in trail.size():
		var g: Dictionary = trail[i]
		var c := Color(col, 0.10 + 0.07 * i)
		FighterRig.for_character(f.character.id, f.player_id).draw_pose(cv, g["pose"], g["pos"], g["facing"], c)


## The smear itself: a band swept between consecutive weapon positions, fading toward the oldest. Only drawn where
## the tip moved fast, so a held pose doesn't leave a band.
func _draw_swing(f: FighterSim) -> void:
	var trail: Array = swings.get(f, [])
	if trail.size() < 2:
		return
	var col := f.character.color("accent", Color.WHITE).lightened(0.55)
	for i in range(1, trail.size()):
		var a: Array = trail[i - 1]
		var b: Array = trail[i]
		if a[1].distance_to(b[1]) < 9.0:
			continue
		var alpha := 0.55 * float(i) / (trail.size() - 1)
		# from 40 % along the weapon to its tip: the fast part of the swing
		var a0: Vector2 = a[0].lerp(a[1], 0.4)
		var b0: Vector2 = b[0].lerp(b[1], 0.4)
		# two triangles, not one quad: a weapon pivoting inside the band makes the quad cross itself, which
		# draw_polygon can't fill (Jalal's short cane did); a triangle with no area is skipped
		var c0 := Color(col, 0.0)
		var c1 := Color(col, alpha)
		var c2 := Color(Color.WHITE, alpha)
		for tri: Array in [[a0, a[1], b[1], c0, c1, c2], [a0, b[1], b0, c0, c2, c0]]:
			var p0: Vector2 = tri[0]
			var p1: Vector2 = tri[1]
			var p2: Vector2 = tri[2]
			if absf((p1 - p0).cross(p2 - p0)) > 1.0:
				cv.draw_polygon(PackedVector2Array([p0, p1, p2]), PackedColorArray([tri[3], tri[4], tri[5]]))


func _draw_drone(p: ProjectileSim, spec: Dictionary) -> void:
	var at := Vector2(p.pos_x, p.pos_y)
	var dir := signf(p.vel_x) if p.vel_x != 0.0 else 1.0
	var col := Color(str(spec.get("color", "#1c1f2a")))
	var gold := Color("#d9a93a")
	var bob := sin(p.age * 0.35) * 2.0
	at.y += bob
	# arms and rotors (a rotor is a flat ellipse whose width flickers as it spins)
	for side: float in [-1.0, 1.0]:
		var hub := at + Vector2(side * 16.0, -8.0)
		cv.draw_line(at + Vector2(side * 5.0, -2.0), hub, col, 3.0)
		var w := 11.0 * absf(sin(p.age * 1.7 + side))
		cv.draw_line(hub + Vector2(-w - 2.0, -2.0), hub + Vector2(w + 2.0, -2.0), Color(0.85, 0.85, 0.9, 0.6), 2.0)
	# body, gold trim, camera with a lens facing where it flies
	cv.draw_rect(Rect2(at + Vector2(-10, -6), Vector2(20, 11)), col)
	cv.draw_rect(Rect2(at + Vector2(-10, -6), Vector2(20, 11)), gold, false, 1.5)
	var lens := at + Vector2(dir * 7.0, 7.0)
	cv.draw_circle(lens, 4.5, Color("#0c0c10"))
	cv.draw_circle(lens, 2.2, Color("#5fb4ff"))
	if p.age % 24 < 4:    # the flash
		cv.draw_circle(lens, 18.0, Color(1, 1, 1, 0.35))
		cv.draw_circle(lens, 8.0, Color(1, 1, 0.9, 0.85))


func _draw_projectiles() -> void:
	for p in sim.projectiles:
		# a rig prop thrown as the projectile (data/poses/<rig>.json "props": {"projectile": part, "tether": bool})
		var rig := FighterRig.for_character(p.owner.character.id, p.owner.player_id)
		if rig:
			var props: Dictionary = RigPoses.library(rig.id)["props"]
			if props.has("wave"):    # a breaking wave rolling along the ground ("wave": {"color", "height"})
				_draw_wave(p, props["wave"])
				continue
			if props.has("drone"):   # Jalal's camera drone: body, spinning rotors, a lens that flashes ("drone": {"color"})
				_draw_drone(p, props["drone"])
				continue
			if props.has("ball"):    # a small ball with a motion trail ("ball": {"radius", "color"})
				var spec: Dictionary = props["ball"]
				var rad := float(spec.get("radius", 7))
				var col := Color(str(spec.get("color", "#141414")))
				for k in range(4, 0, -1):
					var back := Vector2(p.pos_x - p.vel_x * k * 0.9, p.pos_y)
					cv.draw_circle(back, rad * (1.0 - k * 0.15), Color(1, 1, 1, 0.10 * (5 - k)))
				cv.draw_circle(Vector2(p.pos_x, p.pos_y), rad + 1.5, Color(1, 1, 1, 0.85))
				cv.draw_circle(Vector2(p.pos_x, p.pos_y), rad, col)
				cv.draw_circle(Vector2(p.pos_x - rad * 0.35, p.pos_y - rad * 0.35), rad * 0.3, Color(1, 1, 1, 0.5))
				continue
			if props.has("projectile"):
				var at := Vector2(p.pos_x, p.pos_y)
				if props.get("tether", false):
					var o := p.owner
					var hand := rig.joint_world(pose_of(o, rig), "near_hand", Vector2(o.pos_x, o.pos_y), o.facing)
					var ends := rig.weapon_ends(pose_of(o, rig), Vector2(o.pos_x, o.pos_y), o.facing)
					if not ends.is_empty():
						hand = ends[1]                # the kite string runs from the pole's tip
					var sag := Vector2(0, minf(40.0, absf(at.x - hand.x) * 0.08))
					cv.draw_polyline(PackedVector2Array([hand, (hand + at) / 2 + sag, at]), Color(1, 1, 1, 0.75), 1.5, true)
				if rig.draw_part(cv, str(props["projectile"]), at, p.age * 0.45, int(signf(p.vel_x)), 1.6):
					continue
		var c := p.owner.character.color("accent", Color.CYAN)
		var pulse := 1.0 + sin(p.age * 0.5) * 0.15
		cv.draw_circle(Vector2(p.pos_x, p.pos_y), 24 * pulse, Color(c, 0.35))
		cv.draw_circle(Vector2(p.pos_x, p.pos_y), 15 * pulse, c)
		cv.draw_circle(Vector2(p.pos_x, p.pos_y), 7, Color.WHITE)


## Crashing Wave: a curling crest, foam on its lip and spray behind, in the fighter's sea colour.
func _draw_wave(p: ProjectileSim, spec: Dictionary) -> void:
	var col := Color(str(spec.get("color", "#22d3c5")))
	var h := float(spec.get("height", 64))
	var dir := signf(p.vel_x) if p.vel_x != 0.0 else 1.0
	var base := Vector2(p.pos_x, FT.GROUND_Y)
	var surge := 1.0 + 0.08 * sin(p.age * 0.6)
	var pts := PackedVector2Array()
	for i in 13:                                  # back slope up to the crest, then the curl down the front
		var u := i / 12.0
		var x := lerpf(-70.0, 22.0, u)
		var y := -h * surge * pow(sin(u * PI * 0.62), 1.4)
		pts.append(base + Vector2(x * dir, y))
	pts.append(base + Vector2(34.0 * dir, -h * 0.55 * surge))
	pts.append(base + Vector2(26.0 * dir, -h * 0.25))
	pts.append(base + Vector2(14.0 * dir, 0))
	cv.draw_colored_polygon(pts, Color(col, 0.82))
	cv.draw_polyline(pts, col.lightened(0.45), 3.0, true)
	for k in 6:                                   # foam on the lip
		var u := (k + 0.5) / 6.0
		var at := base + Vector2(lerpf(-10.0, 30.0, u) * dir, -h * surge * (0.95 - 0.5 * u * u))
		cv.draw_circle(at, 5.0 - k * 0.5, Color(1, 1, 1, 0.85))
	for k in 5:                                   # spray thrown up behind
		var ph := fmod(p.age * 0.13 + k * 0.37, 1.0)
		cv.draw_circle(base + Vector2((-40.0 - 50.0 * ph) * dir, -h * (0.3 + 0.7 * ph)), 3.5 * (1.0 - ph),
			Color(col.lightened(0.5), 0.8 * (1.0 - ph)))


func _draw_debug() -> void:
	for f in sim.fighters():
		for hb in f.hurtboxes:
			cv.draw_rect(hb.to_rect(), Color(0.2, 0.5, 1, 0.8), false, 1.5)
		if f.pushbox:
			cv.draw_rect(f.pushbox.to_rect(), Color(0.2, 1, 0.3, 0.5), false, 1.0)
		if f.active_hitbox:
			cv.draw_rect(f.active_hitbox.to_rect(), Color(1, 0.2, 0.2, 0.45))
		var label := FT.state_name(f.state)
		if f.current_attack:
			label += " %s f%d" % [f.current_attack.id, f.attack_frame]
		_text(label, Vector2(f.pos_x - 100, f.pos_y + 40), 14, Color.YELLOW, HORIZONTAL_ALIGNMENT_CENTER, 200, 3)
		var shown: Dictionary = adv_meter.shown[0 if f == sim.f1 else 1]
		if not shown.is_empty():   # measured, not the JSON formula (AdvantageMeter)
			var adv: int = shown["adv"]
			_text("%+d on %s" % [adv, shown["kind"]], Vector2(f.pos_x - 80, f.pos_y - f.current_height - 70), 20,
				Color.GREEN if adv >= 0 else Color.RED, HORIZONTAL_ALIGNMENT_CENTER, 160, 3)
	for p in sim.projectiles:
		cv.draw_rect(p.box().to_rect(), Color(1, 0.2, 0.2, 0.45))
