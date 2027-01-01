extends RefCounted

# A session stores user observations only. Never trust a saved score, target
# geometry from a search, or an approval flag on reopening.
const P = preload("res://editor/pocherk.gd")
const VISIBILITY = ["occluded","out_of_frame","expected_missing","unknown","removed"]
const REQUIRED = ["version","map","source","target","anchors","manual","skip"]
const OPTIONAL = ["regions","visibility","observed_yaw","role_scope","expression"]

static func is_visibility(status) -> bool:
	return status is String and status in VISIBILITY

static func valid_yaw(value) -> bool:
	return P.finite(value) and value>=-90.0 and value<=90.0

static func stamp(map: Dictionary) -> String:
	# Round-trip before sorting, so a JSON integer and the float read back
	# by Godot have the same canonical representation.
	var parsed = JSON.parse_string(JSON.stringify(map,"",true,true))
	return JSON.stringify(parsed,"",true,true).sha256_text()

static func pack(map: Dictionary, source: String, target: String, pairs: Dictionary, records: Dictionary, regions := {}, observed_yaw = null) -> Dictionary:
	var groups := P.frames(map)
	var observations := {}
	var manual := {}
	var expression := []
	var skip := []
	var visibility := {}
	for i in groups.size():
		if pairs.has(i):
			observations[groups[i].anchor] = pairs[i].duplicate(true)
	for i in map.guides.size():
		var rec: Dictionary = records.get(i,{})
		if rec.get("status")=="manual":
			manual[map.guides[i].name] = rec.points.duplicate(true)
			if rec.get("expression")==true and map.guides[i].kind=="Лицо":
				expression.append(map.guides[i].name)
		elif rec.get("status")=="occluded":
			skip.append(map.guides[i].name)
		elif is_visibility(rec.get("status")):
			visibility[map.guides[i].name]=rec.status
	var packed := {"version":1,"map":stamp(map),"source":source,"target":target,
		"anchors":observations,"manual":manual,"skip":skip}
	if expression:
		packed.expression=expression
	if not regions.is_empty():
		var areas := {}
		for i in groups.size():
			if regions.has(i):
				areas[groups[i].anchor] = regions[i].duplicate(true)
		packed.regions = areas
	if not visibility.is_empty():
		packed.visibility=visibility
	if observed_yaw!=null:
		if not valid_yaw(observed_yaw):
			return {}
		packed.observed_yaw=observed_yaw
	return packed

static func unpack(data, map: Dictionary, source: String, target: String, size: Vector2i) -> Dictionary:
	if not data is Dictionary or not P.finite(data.get("version")) or data.get("version")!=1 or data.get("map")!=stamp(map):
		return {}
	for key in REQUIRED:
		if not data.has(key):
			return {}
	for key in data:
		if key not in REQUIRED and key not in OPTIONAL:
			return {}
	if data.has("observed_yaw") and not valid_yaw(data.observed_yaw):
		return {}
	if data.has("role_scope"):
		var token = data.role_scope
		if not token is String or token.length()!=64 or not token.is_valid_hex_number(false) or token.begins_with("-") or token.begins_with("+"):
			return {}
	var visibility := {}
	if data.has("visibility"):
		if not data.visibility is Dictionary or data.visibility.is_empty():
			return {}
		visibility=data.visibility
		for state in visibility.values():
			# Occlusion remains in the legacy skip list. Do not allow two
			# spellings of the same state or silently accept unknown states.
			if not is_visibility(state) or state=="occluded":
				return {}
	if data.get("source")!=source or data.get("target")!=target:
		return {}
	if not data.get("anchors") is Dictionary or not data.get("manual") is Dictionary or not data.get("skip") is Array:
		return {}
	var groups := P.frames(map)
	var regions := {}
	if data.has("regions"):
		if not data.regions is Dictionary or data.regions.is_empty():
			return {}
		for i in groups.size():
			var key: String=groups[i].anchor
			if data.regions.has(key):
				if not data.regions[key] is Array or not P.valid_region(data.regions[key],size):
					return {}
				regions[i]=data.regions[key].duplicate(true)
		if regions.size()!=data.regions.size():
			return {}
	var pairs := {}
	for i in groups.size():
		var key: String = groups[i].anchor
		if data.anchors.has(key):
			if not P.segment(data.anchors[key],size,12.0) or not P.region_segment(regions.get(i,[]),data.anchors[key]):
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
			if not pairs.has(P.frame_index(line)) or not P.segment(data.manual[line.name],size) or not P.region_segment(regions.get(P.frame_index(line),[]),data.manual[line.name]):
				return {}
			records[i]={"status":"manual","points":data.manual[line.name].duplicate(true)}
		elif visibility.has(line.name):
			records[i]={"status":visibility[line.name]}
	# Counting all entries also rejects duplicate skips, unknown guide names
	# and any overlap between manual measurements, skips and observations.
	if records.size()!=data.manual.size()+data.skip.size()+visibility.size():
		return {}
	if data.has("expression"):
		if not data.expression is Array or not data.expression or data.expression.size()>data.manual.size():
			return {}
		var marked := 0
		for i in map.guides.size():
			if map.guides[i].name in data.expression:
				if map.guides[i].kind!="Лицо" or records.get(i,{}).get("status")!="manual":
					return {}
				records[i].expression=true
				marked+=1
		if marked!=data.expression.size():
			return {}
	var restored := {"pairs":pairs,"records":records,"regions":regions}
	if data.has("role_scope"):
		restored.role_scope=data.role_scope
	if data.has("observed_yaw"):
		restored.observed_yaw=data.observed_yaw
	return restored
