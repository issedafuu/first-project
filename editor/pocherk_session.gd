extends RefCounted

# A session stores user observations only. Never trust a saved score, target
# geometry from a search, or an approval flag on reopening.
const P = preload("res://editor/pocherk.gd")

static func stamp(map: Dictionary) -> String:
	# Round-trip before sorting, so a JSON integer and the float read back
	# by Godot have the same canonical representation.
	var parsed = JSON.parse_string(JSON.stringify(map,"",true,true))
	return JSON.stringify(parsed,"",true,true).sha256_text()

static func pack(map: Dictionary, source: String, target: String, pairs: Dictionary, records: Dictionary) -> Dictionary:
	var groups := P.frames(map)
	var observations := {}
	var manual := {}
	var skip := []
	for i in groups.size():
		if pairs.has(i):
			observations[groups[i].anchor] = pairs[i].duplicate(true)
	for i in map.guides.size():
		var rec: Dictionary = records.get(i,{})
		if rec.get("status")=="manual":
			manual[map.guides[i].name] = rec.points.duplicate(true)
		elif rec.get("status")=="occluded":
			skip.append(map.guides[i].name)
	return {"version":1,"map":stamp(map),"source":source,"target":target,
		"anchors":observations,"manual":manual,"skip":skip}

static func unpack(data, map: Dictionary, source: String, target: String, size: Vector2i) -> Dictionary:
	if not data is Dictionary or data.size()!=7 or data.get("version")!=1 or data.get("map")!=stamp(map):
		return {}
	if data.get("source")!=source or data.get("target")!=target:
		return {}
	if not data.get("anchors") is Dictionary or not data.get("manual") is Dictionary or not data.get("skip") is Array:
		return {}
	var groups := P.frames(map)
	var pairs := {}
	for i in groups.size():
		var key: String = groups[i].anchor
		if data.anchors.has(key):
			if not P.segment(data.anchors[key],size,12.0):
				return {}
			pairs[i]=data.anchors[key].duplicate(true)
	if pairs.size()!=data.anchors.size():
		return {}
	var records := {}
	for i in map.guides.size():
		var line: Dictionary = map.guides[i]
		if line.name in data.skip:
			records[i]={"status":"occluded"}
		elif data.manual.has(line.name):
			if not pairs.has(P.frame_index(line)) or not P.segment(data.manual[line.name],size):
				return {}
			records[i]={"status":"manual","points":data.manual[line.name].duplicate(true)}
	if records.size()!=data.manual.size()+data.skip.size():
		return {}
	return {"pairs":pairs,"records":records}
