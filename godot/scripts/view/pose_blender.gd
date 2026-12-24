## View-side memory for one fighter's pose (docs/RELEASE_PLAN.md, Phase A; user's decision 2026-12-16).
##
## RigPoses.pose_for() is a pure function of the sim, so every change of state snapped: standing to a crouching
## attack, walk to idle, attack to getting hit. This remembers the pose that was last drawn and, when the target
## jumps, blends from it to the new target over a few frames.
##
## Rules (they keep the sim's guarantees intact):
##   - step() is called once per SIM frame, after MatchSim.step(), never per render frame: hitstop freezes the blend
##     and a 120 Hz phone blends at the same speed as a 60 Hz one.
##   - Only the drawing uses it. The sim, hitboxes, tests and balance never see it.
##   - Impact frames (ATTACK_ACTIVE) are never blended: the hit pose lines up with the hitbox, and a blend into
##     startup always ends before the move goes active.
##   - After a rollback (online play, 1.1) the drawn pose can differ from a clean run for a few frames. Accepted.
##
## On top of the blend, PoseOverlap (Phase A step 2) lets the head, forearms, hands and weapon trail a frame or
## two behind; it fades out over the strike frames so impact frames stay exact. `overlap = null` turns it off.
##
## Godot note for Python devs: RefCounted is like a plain Python object (freed when nothing references it).
class_name PoseBlender
extends RefCounted

## A target that moves more than this (degrees, any bone) in one frame without a state change also gets a blend,
## e.g. a hit that restarts hitstun or a loop that jumps back to its first key.
const JUMP_DEG := 15.0
const JUMP_FRAMES := 3

var pose: Dictionary = {}          # what is drawn this frame
var overlap: PoseOverlap = PoseOverlap.new()
var _base: Dictionary = {}         # the blended pose before the overlap (blends start from it)
var _from: Dictionary = {}         # where the current blend started
var _target: Dictionary = {}       # last frame's target
var _left := 0                     # blend frames still to show
var _len := 0
var _key := ""


func reset() -> void:
	pose = {}
	_base = {}
	if overlap:
		overlap.reset()
	_from = {}
	_target = {}
	_left = 0
	_len = 0
	_key = ""


## What the fighter is doing, as far as the choice of pose goes. A change of key starts a blend.
static func key_of(f: FighterSim, ctx: Dictionary) -> String:
	var k := str(f.state)
	if f.in_attack and f.current_attack:
		k += ":" + f.current_attack.id
	if f.is_blocking:
		k += ":block"
	if f.state == FT.State.HITSTUN:
		k += ":" + RigPoses.hurt_name(f)
	if not f.is_grounded:
		k += ":air"
	if ctx.has("intro"):
		k = "intro"
	elif ctx.has("result"):
		k += ":" + str(ctx["result"])
	return k


## How many sim frames to blend into the fighter's new state.
static func frames_into(f: FighterSim, ctx: Dictionary) -> int:
	if ctx.has("intro") or ctx.has("result"):
		return 8
	var S := FT.State
	match f.state:
		S.ATTACK_ACTIVE:
			return 0                       # impact frames snap, by design
		S.ATTACK_STARTUP:
			var a := f.current_attack
			# finish before the strike (RigPoses.strike_frames) and one frame before the hit: blending over the
			# strike damped its acceleration and the hit frame jumped (a 1-2 frame startup isn't blended)
			var n := a.startup if a else 1
			return clampi(n - RigPoses.strike_frames(n) - 1, 0, 4)
		S.ATTACK_RECOVERY:
			return 0                       # recovery already starts from the active pose
		S.HITSTUN, S.BLOCKSTUN:
			return 2                       # reactions must read at once
		S.KNOCKDOWN:
			return 4
		S.JUMP, S.DASH_FORWARD, S.DASH_BACKWARD:
			return 3
		_:
			return 5                       # idle, walk, crouch


## Advance one sim frame and return the pose to draw. Hitstop holds the drawn pose, unless the state changed on
## this very frame: a hit on the first active frame starts hitstop at once, and the impact pose must still show.
func step(f: FighterSim, rig: FighterRig, ctx := {}) -> Dictionary:
	var key := key_of(f, ctx)
	if f.hitstop_frames > 0 and not pose.is_empty() and key == _key:
		return pose
	var target := RigPoses.pose_for(f, rig.id, ctx)
	rig.add_cloth_sway(target, f)
	if _base.is_empty():
		_base = target
		_target = target
		_key = key
		pose = _with_overlap(f, rig)
		return pose
	var n := -1                            # -1 = no new blend
	if key != _key:
		n = frames_into(f, ctx)
	elif f.state != FT.State.ATTACK_ACTIVE and not striking(f) and max_turn(_target, target) > JUMP_DEG:
		n = JUMP_FRAMES
	if n == 0:
		_left = 0                          # cut any blend still running (impact frames)
	elif n > 0:
		_from = _base.duplicate()
		_len = n
		_left = n
	_key = key
	_target = target
	if _left > 0:
		var t := float(_len - _left + 1) / _len
		_base = RigPoses.blend(_from, target, 1.0 - (1.0 - t) * (1.0 - t))     # ease-out: moves off at once
		_left -= 1
	else:
		_base = target
	pose = _with_overlap(f, rig)
	return pose


func _with_overlap(f: FighterSim, rig: FighterRig) -> Dictionary:
	return overlap.apply(_base, rig, overlap_mix(f)) if overlap else _base


## How much of the overlap trail to show: none on impact frames (they must match the hitbox), fading out over the
## strike frames before them (the hand and weapon whip into the hit pose), full everywhere else.
static func overlap_mix(f: FighterSim) -> float:
	if f.state == FT.State.ATTACK_ACTIVE:
		return 0.0
	if f.state != FT.State.ATTACK_STARTUP or f.current_attack == null:
		return 1.0
	var n := f.current_attack.startup
	var to_hit := n - f.attack_frame                      # 1 on the last startup frame
	var w := maxi(RigPoses.strike_frames(n), 2)
	return clampf(float(to_hit) / (w + 1), 0.0, 1.0)


## In the fast frames at the end of startup that accelerate into the hit (RigPoses.strike_frames): big turns per
## frame are meant there, and softening them made the hit frame itself jump.
static func striking(f: FighterSim) -> bool:
	if f.state != FT.State.ATTACK_STARTUP or f.current_attack == null:
		return false
	var n := f.current_attack.startup
	return f.attack_frame + 1 > n - RigPoses.strike_frames(n)


## Largest change of any numeric pose key between two poses (degrees for angles).
static func max_turn(a: Dictionary, b: Dictionary) -> float:
	var m := 0.0
	for k in b:
		if b[k] is float or b[k] is int:
			m = maxf(m, absf(float(b[k]) - float(a.get(k, 0.0))))
	for k in a:
		if not b.has(k) and (a[k] is float or a[k] is int):
			m = maxf(m, absf(float(a[k])))
	return m
