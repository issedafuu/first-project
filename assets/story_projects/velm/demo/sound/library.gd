extends RefCounted

const FOLDER = "user://audio/"
const BEDS = {"wind":"Ветер на перроне", "rails":"Колёса вагона"}
const EFFECTS = {"buzz":"Вибрация телефона", "cloth":"Шорох ткани"}
const TRACKS = {"music":"Музыка", "bed":"Атмосфера", "air":"Второй фон"}
const EXTENSIONS = ["ogg","mp3","wav"]
static var presets := {}

static func path_ok(id: Variant) -> bool:
	return id is String and id.is_valid_filename() and id.get_extension().to_lower() in EXTENSIONS

static func range_ok(value: Variant, limit: float) -> bool:
	return (value is float or value is int) and is_finite(value) and value >= 0 and value <= limit

static func valid_clip(item: Variant, track: String) -> bool:
	if not item is Dictionary or not item.get("clip") is String or not range_ok(item.get("gain",.65),1):
		return false
	if item.has("bridge") and (track != "cue" or not item.bridge is bool):
		return false
	if item.has("curve") and (track == "cue" or not valid_curve(item.curve)):
		return false
	if path_ok(item.clip):
		return true
	if track == "cue":
		return item.clip in EFFECTS
	return track != "music" and item.clip in BEDS

static func check(config: Variant) -> String:
	if not config is Dictionary or not range_ok(config.get("fade",.8),10):
		return "invalid audio fade"
	for key in config:
		if key == "fade":
			continue
		if key == "cues":
			if not config.cues is Array or config.cues.size() > 32:
				return "invalid sound cues"
			for item in config.cues:
				if not valid_clip(item,"cue") or not range_ok(item.get("at"),60):
					return "invalid sound cue"
		elif key not in TRACKS or not valid_clip(config[key],key):
			return "invalid track " + str(key)
	return ""

static func decode(path: String) -> AudioStream:
	if not FileAccess.file_exists(path):
		return null
	match path.get_extension().to_lower():
		"wav": return AudioStreamWAV.load_from_file(path)
		"ogg": return AudioStreamOggVorbis.load_from_file(path)
		"mp3": return AudioStreamMP3.load_from_file(path)
	return null

static func stream_for(id: String, looped: bool, folder := FOLDER) -> AudioStream:
	if id in BEDS or id in EFFECTS:
		if not presets.has(id):
			var path := "res://prepared/%s.res" % id
			presets[id] = ResourceLoader.load(path,"AudioStreamWAV") if ResourceLoader.exists(path) else synthesize(id)
		return presets[id]
	if not path_ok(id):
		return null
	var stream := decode(folder + id)
	if not stream or stream.get_length() <= 0:
		return null
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD if looped else AudioStreamWAV.LOOP_DISABLED
		stream.loop_begin = 0
		stream.loop_end = roundi(stream.get_length()*stream.mix_rate)
	else:
		stream.loop = looped
	return stream

static func import_file(path: String, folder := FOLDER) -> String:
	var name := path.get_file()
	if not path_ok(name) or not FileAccess.file_exists(path):
		return ""
	var sample := decode(path)
	if not sample or sample.get_length() <= 0 or DirAccess.make_dir_recursive_absolute(folder) != OK:
		return ""
	var id := name
	var n := 1
	while FileAccess.file_exists(folder + id):
		id = "%s-%d.%s" % [name.get_basename(),n,name.get_extension()]
		n += 1
	return id if DirAccess.copy_absolute(path,folder+id) == OK else ""

# Small original non-musical Foley fixtures. Smooth the loop seam across 80 ms.
static func synthesize(id: String) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 16000
	var count := 76800 if id in BEDS else 9600
	var overlap := 1280 if id in BEDS else 0
	var samples := PackedFloat32Array()
	samples.resize(count+overlap)
	var rng := RandomNumberGenerator.new()
	rng.seed = 527
	var low := 0.0
	var mid := 0.0
	for i in samples.size():
		var t := float(i)/wav.mix_rate
		var noise := rng.randf_range(-1,1)
		low += .045*(noise-low)
		mid += .26*(noise-mid)
		match id:
			"wind":
				samples[i] = (low*.68+mid*.045)*(.68+.18*sin(t*2.7)+.12*sin(t*4.1))
			"rails":
				var hit := fmod(t,.8)
				var impulse := exp(-hit*38) + .66*exp(-absf(hit-.14)*54)
				samples[i] = .94*low + .32*mid*impulse + .13*sin(420*t)*impulse
			"buzz":
				var pulse := clampf((.1-absf(fmod(t,.3)-.15))*60,0,1)
				samples[i] = (.23*sin(930*t)+low*.17)*pulse
			"cloth":
				samples[i] = (mid-low)*.44*pow(sin(PI*t/.6),2)
	var bytes := PackedByteArray()
	bytes.resize(count*2)
	for i in count:
		var v := samples[i+overlap]
		if i >= count-overlap:
			v = lerpf(v,samples[i+overlap-count],float(i-count+overlap)/overlap)
		bytes.encode_s16(i*2,roundi(clampf(v,-1,1)*32767))
	wav.data = bytes
	if id in BEDS:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = count
	return wav

static func valid_curve(points: Variant) -> bool:
	if not points is Array or points.size() > 32:
		return false
	var previous := -1.0
	for point in points:
		if not point is Dictionary or not range_ok(point.get("at"),60) or not range_ok(point.get("gain"),1):
			return false
		if point.at <= previous:
			return false
		previous = point.at
	return true

# Relative to the channel fader. An implicit 100% key at zero is overridden
# by an explicit first key at zero. The final key holds until the next cut.
static func level(points: Array, at: float) -> float:
	var start := 0.0
	var gain := 1.0
	for point in points:
		if at < point.at and point.at > start:
			return lerpf(gain,point.gain,clampf((at-start)/(point.at-start),0,1))
		start = point.at
		gain = point.gain
	return gain
