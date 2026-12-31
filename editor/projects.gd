extends RefCounted

const Storage = preload("res://storage.gd")
const Document = preload("res://editor/document.gd")
const Audio = preload("res://sound/library.gd")
const Picture = preload("res://visual/picture.gd")
const ROOT = "user://projects"
const VERSION = 1
var root: String
var error := ""

func _init(folder := ROOT):
	root = folder

func folder_for(id: String) -> String:
	if id.length() != 32 or not id.is_valid_hex_number(false) or id != id.to_lower() or id.left(1) in ["+","-"]:
		return ""
	return root.path_join(id)

func title_ok(value: Variant) -> bool:
	return value is String and value.length() <= 64 and not value.strip_edges().is_empty() and not "\n" in value and not "\r" in value

func metadata(id: String) -> Dictionary:
	var folder := folder_for(id)
	if folder.is_empty():
		return {}
	var meta = Storage.read(folder.path_join("project.json"))
	if not meta is Dictionary or meta.get("version") != VERSION or not title_ok(meta.get("title")):
		return {}
	return meta

func catalog() -> Array:
	var entries := []
	if DirAccess.dir_exists_absolute(root):
		for id in DirAccess.get_directories_at(root):
			var meta := metadata(id)
			if not meta.is_empty():
				var path := folder_for(id).path_join("story.json")
				var stamp := FileAccess.get_modified_time(path) if FileAccess.file_exists(path) else 0
				entries.append({"id":id,"title":meta.title,"time":stamp})
	entries.sort_custom(func(a,b): return a.time > b.time if a.time != b.time else a.id < b.id)
	return entries

func rename(id: String, title: String) -> bool:
	var meta := metadata(id)
	if meta.is_empty() or not title_ok(title):
		return false
	meta.title = title.strip_edges()
	return Storage.write(folder_for(id).path_join("project.json"),meta)

# Only files referenced by the validated story may cross a project boundary.
static func references(nodes: Dictionary) -> Dictionary:
	var result := {}
	for scene in nodes:
		var node: Dictionary = nodes[scene]
		var shot: Dictionary = node.get("shot",{})
		var ids := [shot.get("back",""),shot.get("front","")]
		for actor in shot.get("actors",[]):
			ids.append(actor.asset)
		for id in ids:
			if id != "" and id not in Picture.Art.Presets:
				result.get_or_add("art/"+id,{})[scene] = true
		var audio: Dictionary = node.get("audio",{})
		var clips: Array = audio.get("cues",[]).duplicate()
		for key in Audio.TRACKS:
			if audio.has(key):
				clips.append(audio[key])
		for item in clips:
			if Audio.path_ok(item.clip):
				result.get_or_add("audio/"+item.clip,{})[scene] = true
	return result

func create(title: String, nodes: Dictionary, source := "user://") -> String:
	error = "Введите название от 1 до 64 символов"
	if not title_ok(title):
		return ""
	error = Document.Schema.check(nodes)
	if error:
		return ""
	var refs := references(nodes)
	for ref in refs:
		if not FileAccess.file_exists(source.path_join(ref)):
			error = "Нет файла " + ref
			return ""
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	var folder := folder_for(id)
	error = "Не удалось создать проект"
	if DirAccess.make_dir_recursive_absolute(root) != OK or DirAccess.make_dir_absolute(folder) != OK:
		return ""
	for ref in refs:
		var path := folder.path_join(ref)
		if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK or DirAccess.copy_absolute(source.path_join(ref),path) != OK:
			error = "Не удалось скопировать " + ref
			discard_new(folder,refs)
			return ""
	if not Storage.write(folder.path_join("story.json"),nodes) or not Storage.write(folder.path_join("project.json"),{"version":VERSION,"title":title.strip_edges()}):
		discard_new(folder,refs)
		return ""
	error = ""
	return id

func discard_new(folder: String, refs: Dictionary):
	for name in refs.keys() + ["story.json","story.json.tmp","project.json.tmp","art","audio"]:
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)
