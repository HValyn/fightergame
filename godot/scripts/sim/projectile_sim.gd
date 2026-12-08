## A fireball / kunai / squash ball. Owned by a fighter; hits the other one once.
## Spec keys (AttackData.projectile): speed, lifetime, y_offset, plus
##   bounces  wall bounces left (default 0 = leaves the screen); a bounce reverses it at the stage edge
##   back     true = hit backward (spawns behind the thrower, flies away from the opponent; needs bounces)
## A ball coming back off a wall hits from that side, so guarding (by position) means holding away from the ball.
class_name ProjectileSim
extends RefCounted

const W := 40
const H := 30

var owner: FighterSim
var attack: AttackData
var pos_x := 0.0
var pos_y := 0.0
var vel_x := 0.0
var lifetime := 0
var age := 0
var alive := true
var bounces_left := 0
var bounce_count := 0      # walls hit so far (the view plays a sound when it changes)

static func spawn(f: FighterSim, a: AttackData) -> ProjectileSim:
	var p := ProjectileSim.new()
	p.owner = f
	p.attack = a
	var spec: Dictionary = a.projectile
	var dir := -f.facing if spec.get("back", false) else f.facing
	p.vel_x = float(spec.get("speed", 7.0)) * dir
	p.lifetime = int(spec.get("lifetime", 120))
	p.bounces_left = int(spec.get("bounces", 0))
	p.pos_x = clampf(f.pos_x + dir * (f.character.width / 2.0 + W / 2.0), W / 2.0, FT.SCREEN_W - W / 2.0)
	p.pos_y = f.pos_y + float(spec.get("y_offset", -70))
	return p

func box() -> Box:
	return Box.new(pos_x - W / 2.0, pos_y - H / 2.0, W, H)

## Move, then try to hit `target`. Returns the contact result dictionary or {}.
func step(target: FighterSim) -> Dictionary:
	if not alive:
		return {}
	age += 1
	pos_x += vel_x
	if bounces_left > 0 and (pos_x < W / 2.0 or pos_x > FT.SCREEN_W - W / 2.0):
		# off the wall: reflect back into the stage, same speed
		pos_x = W - pos_x if pos_x < W / 2.0 else 2.0 * FT.SCREEN_W - W - pos_x
		vel_x = -vel_x
		bounces_left -= 1
		bounce_count += 1
	if age >= lifetime or pos_x < -W or pos_x > FT.SCREEN_W + W:
		alive = false
		return {}
	var b := box()
	for hb in target.hurtboxes:
		if b.intersects(hb):
			var r := target.receive_attack(attack, pos_x, owner.facing if vel_x == 0 else int(signf(vel_x)), 1.0)
			if r["result"] != FT.HitResult.WHIFF:
				alive = false
				owner.on_projectile_contact(target, attack, r)
			return r
	return {}
