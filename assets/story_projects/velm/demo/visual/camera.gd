extends RefCounted

const MODES = ["smooth","linear","hold"]
const LIMIT = 32

static func valid(keys: Variant) -> bool:
	if not keys is Array or keys.size() < 2 or keys.size() > LIMIT:
		return false
	var previous := -.05
	for key in keys:
		if not key is Dictionary or key.get("ease","smooth") not in MODES:
			return false
		for field in ["at","zoom","x","y"]:
			var v = key.get(field)
			if typeof(v) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(v):
				return false
		if key.at-previous < .049999 or key.at > 60 or key.zoom < 1 or key.zoom > 1.65 or absf(key.x) > 1 or absf(key.y) > 1:
			return false
		previous = key.at
	return keys[0].at == 0

static func pose(key: Dictionary) -> Vector3:
	return Vector3(key.zoom,(key.zoom-1)*key.x,(key.zoom-1)*key.y)

# Interpolate actual image offsets, not raw pan values. This keeps every
# intermediate frame inside the available overscan even when zoom varies.
static func sample(keys: Array, at: float) -> Vector3:
	for i in range(1,keys.size()):
		var end: Dictionary = keys[i]
		if at >= end.at:
			continue
		var start: Dictionary = keys[i-1]
		var u := clampf((at-start.at)/(end.at-start.at),0,1)
		match start.get("ease","smooth"):
			"hold": u = 0
			"smooth": u = smoothstep(0,1,u)
		return pose(start).lerp(pose(end),u)
	return pose(keys.back())

static func from_simple(motion: Dictionary) -> Array:
	var pan: float = motion.get("pan",0)
	var zoom := maxf(motion.get("zoom",1),1.0+absf(pan)*.08)
	var delay: float = motion.get("delay",0)
	var first := {"at":0.0,"zoom":1.0+(zoom-1.0)*absf(pan)*.55,"x":pan,"y":0.0}
	var result := [first]
	if delay >= .05:
		var wait := first.duplicate()
		wait.at = delay
		result.append(wait)
	result.append({"at":delay+motion.get("seconds",5),"zoom":zoom,"x":-pan,"y":0.0})
	return result

static func retime(keys: Array, index: int, time: float):
	if index <= 0 or index >= keys.size():
		return
	var low: float = keys[index-1].at+.05
	var high: float = keys[index+1].at-.05 if index+1 < keys.size() else 60
	if high >= low:
		keys[index].at = clampf(snappedf(time,.05),low,high)
