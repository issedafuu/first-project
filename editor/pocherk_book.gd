extends RefCounted

const Core = preload("res://editor/pocherk.gd")
const MultiView = preload("res://editor/multiview.gd")
const SurfaceMap = preload("res://editor/skin.gd")
const FACE_MAX_DELTA := 15.0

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

# Signed nose direction belongs to the exact approved reference, not a crop
# or the free-text title. The full book validates the linked revision.
static func source_angle(look: Dictionary, file: String) -> Dictionary:
	for view in look.get("multiview",{}).get("views",[]):
		if MultiView.valid_view(view) and view.ref.file == file:
			return {"kind":"reference","yaw":view.yaw}
	return {"kind":"unknown"}

static func requested_yaw(role: Dictionary):
	if role.has("view_yaw") and MultiView.valid_yaw(role.view_yaw):
		return role.view_yaw
	if SurfaceMap.valid_pose(role.get("turn")):
		return role.turn.yaw
	return null

# A requested pose never establishes the actually drawn pose.
static func result_angle(role: Dictionary, observed=null) -> Dictionary:
	if MultiView.valid_yaw(observed):
		return {"kind":"observed","yaw":observed,"requested":requested_yaw(role)}
	return {"kind":"unknown","requested":requested_yaw(role)}

static func angle_label(entry: Dictionary) -> String:
	if not entry.has("angle"):
		return "Ракурс не записан (старая карта)"
	var a: Dictionary = entry.angle
	match a.kind:
		"reference":
			return "Эталон %+.1f°" % a.yaw
		"observed":
			var note := "Наблюдаемый поворот %+.1f°" % a.yaw
			if a.requested != null:
				note += " (задан %+.1f°)" % a.requested
			return note
		_:
			if a.get("requested") != null:
				return "Фактический поворот неизвестен (задан %+.1f°)" % a.requested
			return "Поворот неизвестен"

static func face_compatible(entry: Dictionary,target_yaw) -> bool:
	var a: Dictionary = entry.get("angle",{})
	if not MultiView.valid_yaw(a.get("yaw")) or not MultiView.valid_yaw(target_yaw):
		return true
	return a.yaw*target_yaw >= 0 and absf(a.yaw-target_yaw) <= FACE_MAX_DELTA

static func owns(entry: Dictionary,line: Dictionary,role: Dictionary) -> bool:
	if role.key!=entry.key:
		return false
	if line.kind!="Вещь":
		return true
	var i := int(line.piece)-1
	return i>=0 and role.get("kit",{}).get("id")==entry.kit and i<role.wear.size() and role.wear[i].state=="Виден"

static func enabled(entry: Dictionary,line: Dictionary,role: Dictionary,target_yaw_override=null,use_requested:=true) -> bool:
	if not owns(entry,line,role):
		return false
	var yaw = requested_yaw(role) if use_requested and target_yaw_override == null else target_yaw_override
	return line.kind != "Лицо" or face_compatible(entry,yaw)

static func instruction(entry: Dictionary, role: Dictionary, slot: int) -> String:
	var groups := Core.frames(entry.map)
	var measures := PackedStringArray()
	var includes_face := false
	for n in groups.size():
		var ratios := PackedStringArray()
		for line in entry.map.guides:
			if Core.frame_index(line)!=n or not enabled(entry,line,role):
				continue
			if line.kind == "Лицо":
				includes_face = true
			var name: String = line.name
			if line.kind=="Вещь":
				name = "предмет №%d.%d, " % [slot,line.piece]+name
			ratios.append("%s ≈ %.3f" % [name,Core.distance(line.points)/Core.distance(groups[n].base)])
		if not ratios.is_empty():
			measures.append("За единицу принято «%s». %s." % [groups[n].anchor,", ".join(ratios)])
	if measures.is_empty():
		return ""
	# Legacy entries keep their exact archived instruction. Only new maps
	# with included face measures get the extra angular-context note.
	var angle_note := ""
	if entry.has("angle") and includes_face:
		var yaw = requested_yaw(role)
		angle_note = " " + angle_label(entry) + ". "
		if yaw == null:
			angle_note += "Поворот цели неизвестен. "
		else:
			angle_note += "Поворот цели задан %+.1f°; фактический нужно сверить. " % yaw
		angle_note += "Меры лица условны: используй только при близком видимом ракурсе."
	if entry.has("angle") and not includes_face:
		return "Пропорции героя №%d. %s При смене позы учитывай перспективу и перекрытия. Не рисуй разметку и числа." % [slot," ".join(measures)]
	return "Пропорции героя №%d при близком ракурсе. %s При смене позы учитывай перспективу и перекрытия. Не рисуй разметку и числа.%s" % [slot," ".join(measures),angle_note]

static func valid_entry(entry, links: Dictionary, jobs: Dictionary, results: Dictionary) -> bool:
	if not entry is Dictionary or entry.size()!=(9 if entry.has("angle") else 8) or not Core.label(entry.get("title")):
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
	if entry.has("angle"):
		var angle = entry.angle
		if not angle is Dictionary or not angle.get("kind") is String:
			return false
		if angle.has("yaw") and not MultiView.valid_yaw(angle.yaw):
			return false
		if angle.has("requested") and angle.requested != null and not MultiView.valid_yaw(angle.requested):
			return false
		if entry.source:
			if angle.get("kind") == "observed":
				if not MultiView.valid_yaw(angle.get("yaw")) or angle != result_angle(role,angle.yaw):
					return false
			elif angle != result_angle(role):
				return false
		elif angle != source_angle(links[entry.key],entry.file):
			return false
	for line in entry.map.guides:
		if line.kind in ["Окружение",Core.BAND] or not owns(entry,line,role):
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
	# Old entries remain readable exactly as archived. Newly created maps
	# cannot omit signed source context just by bypassing the dialog.
	if not record.has("angle"):
		if not record.get("source") is String or not record.get("key") is String or not record.get("file") is String:
			return {}
		if record.source.is_empty():
			var look: Dictionary = book.find(record.key)
			if look.is_empty():
				return {}
			record.angle = source_angle(look,record.file)
		else:
			var slot = record.get("slot")
			if not Core.finite(slot) or slot != floor(slot) or slot < 1:
				return {}
			var source_result := {}
			for item in book.data.get("results",[]):
				if item.id == record.source:
					source_result = item
					break
			if source_result.is_empty() or source_result.file != record.file:
				return {}
			var source_job := {}
			for job in book.data.get("jobs",[]):
				if job.id == source_result.job:
					source_job = job
					break
			if source_job.is_empty() or slot > source_job.cast.size():
				return {}
			record.angle = result_angle(source_job.cast[int(slot)-1])
	record.id = book.uid()
	record.title = title.strip_edges()
	record.map = map.duplicate(true)
	var next: Dictionary = book.data.duplicate(true)
	next.get_or_add("pocherk",[]).append(record)
	return record if book.save(next) else {}
