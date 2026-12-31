extends RefCounted

const Document = preload("res://editor/document.gd")
const Storage = preload("res://storage.gd")
var path := ""
var baseline := ""
var written := -1
var pending := false
var conflict := false
# On a protected fork only, detect a sidecar changed by another editor since opening.
var journal_stamp := ""

func journal_fingerprint() -> String:
	var stamps := PackedStringArray()
	for suffix in [".pending",".pending.bak"]:
		var file := path + str(suffix)
		stamps.append(FileAccess.get_sha256(file) if FileAccess.file_exists(file) else "absent")
	return ":".join(stamps)


func fingerprint() -> String:
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "absent"

func attach(file: String, doc) -> String:
	path = file
	baseline = fingerprint()
	written = doc.revision
	for suffix in [".pending",".pending.bak"]:
		var record = Storage.read(path+suffix)
		if not usable(record):
			continue
		pending = true
		if record.nodes == doc.nodes:
			discard()
			return ""
		conflict = record.base != baseline or record.get("conflicted",false)
		if conflict:
			baseline = record.base
			journal_stamp = journal_fingerprint()
		doc.replace(record.nodes)
		doc.selected = record.selected
		written = doc.revision
		if conflict:
			return "Файл изменился на диске. Восстановлены правки. Сохраните как новый проект."
		return "Восстановлены правки после сбоя. «Отмена» вернёт версию с диска."
	return ""

static func usable(record: Variant) -> bool:
	if not record is Dictionary or record.get("version") != 1 or not record.get("nodes") is Dictionary:
		return false
	if not record.get("conflicted",false) is bool or not record.get("base") is String or not record.get("selected") is String or not record.nodes.has(record.selected):
		return false
	# A writer can be interrupted between clearing and typing a choice label.
	# Validate a separate copy with those transient blanks filled, then restore verbatim.
	var trial: Dictionary = record.nodes.duplicate(true)
	for node in trial.values():
		if node is Dictionary and node.get("choices") is Array:
			for edge in node.choices:
				if edge is Dictionary and edge.get("label") is String and edge.label.strip_edges().is_empty():
					edge.label = "…"
	return Document.problem(trial).is_empty()

func changed_on_disk() -> bool:
	return conflict or baseline != fingerprint()

func checkpoint(doc) -> bool:
	if doc.revision == written:
		return true
	if conflict and journal_stamp != journal_fingerprint():
		return false
	if doc.nodes == doc.saved:
		discard()
	else:
		var record := {"version":1,"base":baseline,"nodes":doc.nodes,"selected":doc.selected}
		if conflict:
			record.conflicted = true
		if not Storage.write(path+".pending",record):
			return false
		pending = true
		if conflict:
			journal_stamp = journal_fingerprint()
	written = doc.revision
	return true

func discard():
	if path and pending and (not conflict or journal_stamp == journal_fingerprint()):
		for suffix in [".pending",".pending.bak",".pending.tmp"]:
			DirAccess.remove_absolute(path+suffix)
		if conflict:
			journal_stamp = journal_fingerprint()
	pending = false

func synced(doc):
	discard()
	baseline = fingerprint()
	conflict = false
	written = doc.revision
