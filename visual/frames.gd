extends RefCounted

const MODES = ["loop","pingpong","once"]

static func valid(config: Variant) -> bool:
	if not config is Dictionary or config.get("mode","loop") not in MODES:
		return false
	for key in ["columns","rows","count","fps","delay"]:
		var value = config.get(key,0 if key == "delay" else null)
		if typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(value):
			return false
		if key != "delay" and (value < 1 or floor(value) != value or value > 256):
			return false
	return config.columns <= 32 and config.rows <= 32 and config.count >= 2 \
		and config.count <= config.columns*config.rows and config.fps <= 60 \
		and config.get("delay",0) >= 0 and end(config) <= 60

static func fits(config: Dictionary, size: Vector2i) -> bool:
	return size.x % int(config.columns) == 0 and size.y % int(config.rows) == 0

static func end(config: Dictionary) -> float:
	var count: int = config.count
	if config.get("mode","loop") == "pingpong":
		count = count*2-2
	return config.get("delay",0) + float(count)/config.fps

static func frame(config: Dictionary, time: float, stopped := false) -> int:
	var mode: String = config.get("mode","loop")
	var n: int = config.count
	if stopped:
		return n-1 if mode == "once" else 0
	var tick := floori(maxf(0,time-config.get("delay",0))*config.fps + 0.000001)
	match mode:
		"once": return mini(n-1,tick)
		"pingpong": return n-1-absi(n-1-tick%(2*n-2))
		_: return tick%n
