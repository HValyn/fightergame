## Overlap and follow-through (docs/RELEASE_PLAN.md, Phase A step 2): the end of a chain trails its parent.
## When the chest turns, the head keeps its old direction a moment and then catches up; when the arm swings, the
## forearm, hand and weapon follow a little later, then carry on past where the arm stopped.
##
## How: each trailing bone's direction follows its target direction with a lag (an exponential follow per sim
## frame, `LAG`), never more than a few degrees behind. Directions are measured against the body, not the screen
## (head against the hips, arms and weapon against the chest): a spinning move (Sana's Tornado Kick) turns the
## whole fighter, and trailing that made the bat snap back on the hit frame. The rest of the chain is unchanged,
## so a bone below a trailing one moves with it.
##
## Rules (the same as PoseBlender's, which owns this and steps it once per sim frame):
##   - View-only. The sim, hitboxes, tests and balance never see it.
##   - Impact frames are exact: the caller passes `mix` = 0 on hit frames and fades it out over the strike frames
##     before them, so the weapon whips into the authored hit pose instead of arriving late.
##   - The trail settles to exactly the target pose (offsets under `REST` degrees are dropped).
class_name PoseOverlap
extends RefCounted

## bone -> [how much of the gap it closes per frame, largest trail in degrees]. Smaller = trails longer.
const LAG := {
	"head": [0.55, 8.0],
	"near_forearm": [0.6, 12.0],
	"near_hand": [0.45, 16.0],
	"far_forearm": [0.6, 12.0],
	"far_hand": [0.45, 16.0],
}
## The held weapon's direction ("pole_aim", absolute degrees): trails the hand that holds it.
const WEAPON_LAG := [0.5, 18.0]
const REST := 0.2

var _lag: Dictionary = {}          # bone name (or "pole_aim") -> the direction drawn last frame, degrees


func reset() -> void:
	_lag.clear()


## The pose to draw: `pose` with the trailing bones a little behind. `mix` 0..1 scales the trail (0 = exactly
## `pose`, used on impact frames).
func apply(pose: Dictionary, rig: FighterRig, mix := 1.0) -> Dictionary:
	if Rig3D.enabled:
		return pose
	var out := pose
	var copied := false
	var n := rig.names.size()
	var tgt := PackedFloat32Array()          # target direction of every bone (degrees; rest angles cancel out)
	var drw := PackedFloat32Array()          # drawn direction
	tgt.resize(n)
	drw.resize(n)
	var chest: int = rig.index.get("chest", 0)
	var hips := maxi(0, rig.parent[chest])
	var grip := rig.weapon >= 0 and pose.has("far_grip")
	var aim := rig.weapon >= 0 and pose.has("pole_aim")
	for i in n:
		var bone := rig.names[i]
		var p := rig.parent[i]
		var local := float(pose.get(bone, 0.0)) * rig.sense[i]
		tgt[i] = local + (tgt[p] if p >= 0 else 0.0)
		drw[i] = local + (drw[p] if p >= 0 else 0.0)
		if not LAG.has(bone) or not pose.has(bone) or (grip and bone.begins_with("far_")) \
				or (aim and i == rig.parent[rig.weapon]):
			_lag.erase(bone)                   # not trailing (the IK grip or pole_aim sets it): start clean later
			continue
		var spec: Array = LAG[bone]
		var r := hips if bone == "head" else chest
		var rel := tgt[i] - tgt[r]
		var off := _trail(bone, rel, spec, mix)
		drw[i] = drw[r] + rel + off
		_lag[bone] = rel + off
		var moved := absf(drw[i] - tgt[i]) > 0.0 or (p >= 0 and absf(drw[p] - tgt[p]) > 0.0)
		if moved:
			if not copied:
				out = pose.duplicate()
				copied = true
			out[bone] = (drw[i] - (drw[p] if p >= 0 else 0.0)) / rig.sense[i]
	if aim:
		# pole_aim is in degrees above forward: Godot's rotation is -90 - pole_aim, so against the chest it's
		# -(pole_aim + chest) up to a constant; trail that, then turn the offset back into pole_aim degrees
		var a := float(pose["pole_aim"])
		var rel := -(a + tgt[chest])
		var off := -_trail("pole_aim", rel, WEAPON_LAG, mix)
		_lag["pole_aim"] = rel - off
		if off != 0.0:
			if not copied:
				out = pose.duplicate()
			out["pole_aim"] = a + off
	else:
		_lag.erase("pole_aim")
	return out


## How far behind `target` the drawn direction of `key` is this frame (degrees, 0 when it has caught up).
func _trail(key: String, target: float, spec: Array, mix: float) -> float:
	if not _lag.has(key):
		return 0.0
	var last: float = _lag[key]
	var follow := last + wrapf(target - last, -180.0, 180.0) * float(spec[0])
	var off := clampf(wrapf(follow - target, -180.0, 180.0), -float(spec[1]), float(spec[1])) * mix
	return 0.0 if absf(off) < REST else off
