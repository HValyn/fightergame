## Save, restore and hash the whole simulation state, by reflection.
##
## Nothing in scripts/sim/ has to know about this: it walks every script variable of a MatchSim (fighters,
## input buffers, motion detectors, AI controllers and their RNGs, projectiles) and copies it. Immutable data
## (characters, moves) is kept by reference.
##
## What it's for: the rollback check in the soak (snapshot -> simulate -> restore -> re-simulate -> same hash).
## If a new variable is ever added to the sim that this can't capture, that check fails, which is exactly the
## warning we want before building rollback netcode.
class_name SimState
extends RefCounted


## Deep snapshot of `root` (usually a MatchSim). Pass the result to restore() or digest().
static func capture(root: Object) -> Dictionary:
	return _capture(root, {})


## Put `root` back into the state recorded in `snap`. Objects with a fixed identity (the MatchSim, both
## fighters, the AIs) are refilled in place; variable things (projectiles, input history) are rebuilt.
static func restore(root: Object, snap: Dictionary) -> void:
	_fill(root, snap, {})


## Stable fingerprint of the current state.
static func digest(root: Object) -> String:
	return _text(capture(root)).md5_text()


# ---------------------------------------------------------------------------

static func _is_data(o: Object) -> bool:
	return o is CharacterData or o is AttackData or o is MoveResolver or o is CharacterData.SpecialMove


static func _capture(v: Variant, seen: Dictionary) -> Variant:
	if v is Object:
		var o: Object = v
		if o == null:
			return null
		if _is_data(o):
			return {"$keep": o}
		if o is RandomNumberGenerator:
			var r: RandomNumberGenerator = o
			return {"$rng": [r.seed, r.state]}
		if seen.has(o):
			return {"$ref": seen[o]}
		var id: int = seen.size()
		seen[o] = id
		var props := {}
		for p: Dictionary in o.get_property_list():
			if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
				var pname: String = p["name"]
				props[pname] = _capture(o.get(pname), seen)
		return {"$obj": id, "$script": o.get_script(), "props": props}
	if v is Array:
		var out := []
		for e: Variant in v:
			out.append(_capture(e, seen))
		return out
	if v is Dictionary:
		var d: Dictionary = v
		var out := {}
		for k: Variant in d:
			out[k] = _capture(d[k], seen)
		return out
	return v


static func _fill(o: Object, snap: Dictionary, live: Dictionary) -> void:
	live[snap["$obj"]] = o
	var props: Dictionary = snap["props"]
	for pname: String in props:
		var cur: Variant = o.get(pname)
		var rebuilt: Variant = _rebuild(cur, props[pname], live)
		if cur is Array and rebuilt is Array:
			var a: Array = cur
			a.assign(rebuilt)          # keeps the property's element type (Array[InputFrame] etc.)
		else:
			o.set(pname, rebuilt)


static func _rebuild(cur: Variant, s: Variant, live: Dictionary) -> Variant:
	if s is Dictionary:
		var d: Dictionary = s
		if d.has("$keep"):
			return d["$keep"]
		if d.has("$rng"):
			var r: RandomNumberGenerator = cur if cur is RandomNumberGenerator else RandomNumberGenerator.new()
			r.seed = d["$rng"][0]
			r.state = d["$rng"][1]
			return r
		if d.has("$ref"):
			return live[d["$ref"]]
		if d.has("$obj"):
			var script: Script = d["$script"]
			var target: Object = null
			if cur is Object and cur != null and (cur as Object).get_script() == script:
				target = cur
			else:
				target = script.new()
			_fill(target, d, live)
			return target
		var out := {}
		for k: Variant in d:
			out[k] = _rebuild(null, d[k], live)
		return out
	if s is Array:
		var out := []
		for e: Variant in s:
			out.append(_rebuild(null, e, live))
		return out
	return s


## Deterministic text form of a capture (dictionary keys sorted, data objects by id).
static func _text(v: Variant) -> String:
	if v is Dictionary:
		var d: Dictionary = v
		if d.has("$keep"):
			var o: Object = d["$keep"]
			return "<%s|%s>" % [str(o.get("id")), str(o.get("name"))]
		if d.has("$script"):
			return "%s#%d%s" % [(d["$script"] as Script).resource_path.get_file(), int(d["$obj"]), _text(d["props"])]
		var keys := d.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
		var parts: Array[String] = []
		for k: Variant in keys:
			parts.append("%s:%s" % [str(k), _text(d[k])])
		return "{" + ",".join(parts) + "}"
	if v is Array:
		var parts: Array[String] = []
		for e: Variant in v:
			parts.append(_text(e))
		return "[" + ",".join(parts) + "]"
	return var_to_str(v)
