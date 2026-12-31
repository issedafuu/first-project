extends RefCounted

const Storage = preload("res://storage.gd")
const SLOTS = 6
const DEFAULTS = {"size":23, "speed":0, "spacing":4, "still":false, "auto":false}
var path: String
var settings := DEFAULTS.duplicate()

func _init(base: String):
	path = base
	if path.is_empty():
		return
	for suffix in [".prefs",".prefs.bak"]:
		var prefs = Storage.read(path+suffix)
		if valid(prefs):
			settings = prefs
			break

static func valid(prefs: Variant) -> bool:
	if not prefs is Dictionary or not prefs.get("muted",false) is bool:
		return false
	for key in ["size","speed","spacing"]:
		if typeof(prefs.get(key)) not in [TYPE_INT, TYPE_FLOAT]:
			return false
	return prefs.get("still") is bool and prefs.get("auto") is bool \
		and prefs.size >= 18 and prefs.size <= 32 and float(prefs.speed) in [0.0,20.0,40.0,65.0] \
		and prefs.spacing >= 0 and prefs.spacing <= 14

func configure(prefs: Dictionary) -> bool:
	if path.is_empty() or not valid(prefs) or not Storage.write(path+".prefs",prefs):
		return false
	settings = prefs.duplicate()
	return true

func file(index: int) -> String:
	if path.is_empty() or index < 0 or index > SLOTS:
		return ""
	return path + (".auto" if index == 0 else ".%d" % index)

func occupied(index: int) -> bool:
	var target := file(index)
	return target != "" and (FileAccess.file_exists(target) or FileAccess.file_exists(target+".bak"))

func write_slot(index: int, title: String, story) -> bool:
	var target := file(index)
	if target.is_empty() or story.status() == "blocked":
		return false
	var record: Dictionary = story.snapshot()
	record.title = title.strip_edges().left(48)
	record.saved = Time.get_datetime_string_from_system(false,true)
	return Storage.write(target,record)

func describe(index: int) -> String:
	if not occupied(index):
		return "Свободно"
	for suffix in ["",".bak"]:
		var record = Storage.read(file(index)+suffix)
		if record is Dictionary and record.get("title") is String and record.get("saved") is String:
			return "%s   ·   %s" % [record.title,record.saved.left(16)]
	return "Требуется проверка"

static func transcript(story) -> Array:
	var entries := []
	for step in story.history:
		var node: Dictionary = story.nodes[step.from]
		for edge in node.choices:
			if edge.id == step.choice:
				entries.append({"who":node.get("speaker",""), "line":node.text, "answer":edge.label})
				break
	var current: Dictionary = story.nodes[story.current]
	entries.append({"who":current.get("speaker",""), "line":current.text, "answer":""})
	return entries
