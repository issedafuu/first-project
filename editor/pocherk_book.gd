extends RefCounted

const Core = preload("res://editor/pocherk.gd")

static func for_id(book: Dictionary,id: String) -> Dictionary:
	for entry in book.get("pocherk",[]):
		if entry.id==id:
			return entry
	return {}

static func retired(book: Dictionary,entry: Dictionary) -> bool:
	for item in book.results:
		if item.id==entry.source:
			return item.state=="rejected"
	return false

static func enabled(entry: Dictionary, line: Dictionary, role: Dictionary) -> bool:
	if role.key!=entry.key:
		return false
	if line.kind!="Вещь":
		return true
	var i := int(line.piece)-1
	return i>=0 and role.get("kit",{}).get("id")==entry.kit and i<role.wear.size() and role.wear[i].state=="Виден"

static func instruction(entry: Dictionary, role: Dictionary, slot: int) -> String:
	var groups := Core.frames(entry.map)
	var measures := PackedStringArray()
	for n in groups.size():
		var ratios := PackedStringArray()
		for line in entry.map.guides:
			if Core.frame_index(line)!=n or not enabled(entry,line,role):
				continue
			var name: String = line.name
			if line.kind=="Вещь":
				name = "предмет №%d.%d, " % [slot,line.piece]+name
			ratios.append("%s ≈ %.3f" % [name,Core.distance(line.points)/Core.distance(groups[n].base)])
		if not ratios.is_empty():
			measures.append("За единицу принято «%s». %s." % [groups[n].anchor,", ".join(ratios)])
	if measures.is_empty():
		return ""
	# Preserve exact v1 wording for archived jobs.
	return "Пропорции героя №%d при близком ракурсе. %s При смене позы учитывай перспективу и перекрытия. Не рисуй разметку и числа." % [slot," ".join(measures)]

static func valid_entry(entry, links: Dictionary, jobs: Dictionary, results: Dictionary) -> bool:
	if not entry is Dictionary or entry.size()!=8 or not Core.label(entry.get("title")):
		return false
	if not entry.get("id") is String or entry.id.length()!=32 or not entry.id.is_valid_hex_number(false):
		return false
	for field in ["key","file","source","kit"]:
		if not entry.get(field) is String:
			return false
	if not links.has(entry.key) or not entry.get("map") is Dictionary:
		return false
	var dims = entry.map.get("size")
	if not dims is Array or dims.size()!=2:
		return false
	for v in dims:
		if not Core.finite(v) or v<1 or v>65536 or v!=floor(v):
			return false
	if not Core.valid(entry.map,Vector2i(dims[0],dims[1])):
		return false
	var role := {"key":entry.key}
	if entry.source:
		var result: Dictionary = results.get(entry.source,{})
		if not result or result.file!=entry.file or not Core.finite(entry.get("slot")):
			return false
		var cast: Array = jobs[result.job].cast
		if entry.slot<1 or entry.slot>cast.size() or entry.slot!=floor(entry.slot):
			return false
		role = cast[int(entry.slot)-1]
		if role.key!=entry.key or role.get("kit",{}).get("id","")!=entry.kit:
			return false
	elif entry.get("slot")!=0 or entry.kit or not links[entry.key].refs.any(func(ref): return ref.file==entry.file):
		return false
	for line in entry.map.guides:
		if line.kind in ["Окружение",Core.BAND] or not enabled(entry,line,role):
			return false
	return true

static func valid(book: Dictionary, links: Dictionary, jobs: Dictionary, results: Dictionary) -> bool:
	if not book.get("pocherk",[]) is Array:
		return false
	var catalog := {}
	for entry in book.get("pocherk",[]):
		if not valid_entry(entry,links,jobs,results) or catalog.has(entry.id):
			return false
		catalog[entry.id]=entry
	for job in book.jobs:
		for i in job.cast.size():
			var role: Dictionary = job.cast[i]
			if not role.has("pocherk"):
				continue
			if not role.pocherk is String or not catalog.has(role.pocherk):
				return false
			var entry: Dictionary = catalog[role.pocherk]
			var text := instruction(entry,role,i+1)
			if not text or text not in job.prompt.split("\n") or role.get("slot")!=i+1:
				return false
			if entry.source and results[entry.source].job==job.id:
				return false
	return true

static func intact(book, entry: Dictionary) -> bool:
	if not book.intact(entry.file):
		return false
	var image := Image.load_from_file(book.folder.path_join(entry.file))
	return image and not image.is_empty() and Core.valid(entry.map,image.get_size())

static func save(book, origin: Dictionary, title: String, map: Dictionary) -> Dictionary:
	var record := origin.duplicate(true)
	record.id = book.uid()
	record.title = title.strip_edges()
	record.map = map.duplicate(true)
	var next: Dictionary = book.data.duplicate(true)
	next.get_or_add("pocherk",[]).append(record)
	return record if book.save(next) else {}
