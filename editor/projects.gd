extends RefCounted

const Storage = preload("res://storage.gd")
const Document = preload("res://editor/document.gd")
const Audio = preload("res://sound/library.gd")
const Picture = preload("res://visual/picture.gd")
const Identity = preload("res://editor/identity.gd")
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

# During Storage.write's final rename gap, the previous manifest is committed
# and the .tmp is not. Browsing the catalogue must never modify either copy.
static func local_manifest(folder: String) -> Variant:
	var path := folder.path_join("project.json")
	if FileAccess.file_exists(path):
		return Storage.read(path)
	var dir := DirAccess.open(folder)
	if not dir or dir.dir_exists("project.json") or dir.is_link("project.json") or dir.is_link("project.json.bak"):
		return null
	return Storage.read(path+".bak")

func metadata(id: String) -> Dictionary:
	var folder := folder_for(id)
	if folder.is_empty():
		return {}
	var meta = local_manifest(folder)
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
static func bindings(nodes: Dictionary) -> Array:
	var result := []
	for scene in nodes:
		var node: Dictionary = nodes[scene]
		var shot: Dictionary = node.get("shot",{})
		for key in ["back","front"]:
			if shot.has(key) and shot[key] not in Picture.Art.Presets:
				result.append({"ref":"art/"+shot[key],"scene":scene,"item":shot,"key":key})
		for actor in shot.get("actors",[]):
			if actor.asset not in Picture.Art.Presets:
				result.append({"ref":"art/"+actor.asset,"scene":scene,"item":actor,"key":"asset"})
		var audio: Dictionary = node.get("audio",{})
		var clips: Array = audio.get("cues",[]).duplicate()
		for key in Audio.TRACKS:
			if audio.has(key):
				clips.append(audio[key])
		for item in clips:
			if Audio.path_ok(item.clip):
				result.append({"ref":"audio/"+item.clip,"scene":scene,"item":item,"key":"clip"})
	return result

static func references(nodes: Dictionary) -> Dictionary:
	var result := {}
	for binding in bindings(nodes):
		result.get_or_add(binding.ref,{})[binding.scene] = true
	return result

# Frame IDs minted by the identity workflow must not silently become ordinary
# editable media while their project still has a passport catalogue.
# A legacy project/reader package without author data remains playable/importable.
static func requires_identity(source: String) -> bool:
	var meta = local_manifest(source)
	return meta is Dictionary and meta.get("author_identity",false) == true

static func identity_provenance(source: String, refs: Dictionary) -> Dictionary:
	var generated := []
	for ref in refs:
		var file: String = ref.get_file()
		if ref.begins_with("art/") and file.get_basename().to_lower().begins_with("frame-") and Identity.hex(file.get_basename().substr(6).to_lower(),32):
			generated.append(ref)
	if generated.is_empty():
		return {"error":"","hashes":{}}
	var book := Identity.new(source)
	if book.locked:
		return {"error":book.error,"hashes":{}}
	if book.revision.is_empty() and not book.recovered:
		# A reader package has no identity directory at all. An author
		# project with residual passport assets but no catalogue cannot be
		# treated as a legacy package: no accepted frame can be verified.
		if DirAccess.dir_exists_absolute(book.folder) or requires_identity(source):
			return {"error":"Нет каталога паспортов. Восстановите book.json перед переносом или выпуском кадра.","hashes":{}}
		return {"error":"","hashes":{}}
	var approved := {}
	for item in book.data.results:
		if item.state == "accepted":
			approved["art/frame-"+item.id+"."+item.file.get_extension()] = item.file
	var hashes := {}
	for ref in generated:
		if not approved.has(ref):
			return {"error":"Нет подтверждения принятого кадра "+ref,"hashes":{}}
		var expected: String = approved[ref]
		if not book.intact(expected) or FileAccess.get_sha256(source.path_join(ref)) != expected.get_basename():
			return {"error":"Изменён или отсутствует принятый кадр "+ref,"hashes":{}}
		hashes[ref] = expected.get_basename()
	return {"error":"","hashes":hashes}

func create(title: String, nodes: Dictionary, source := "user://", release_id := "", copy_author := true) -> String:
	error = "Введите название от 1 до 64 символов"
	if not title_ok(title):
		return ""
	error = Document.Schema.check(nodes)
	if error:
		return ""
	var refs := references(nodes)
	error = media_problem(source,refs,nodes)
	if error:
		return ""
	var provenance := identity_provenance(source,refs)
	error = provenance.error
	if error:
		return ""
	var author_copy := not release_id and copy_author and source != "user://" and DirAccess.dir_exists_absolute(source)
	if author_copy and requires_identity(source):
		var book := Identity.new(source)
		if book.locked or (book.revision.is_empty() and not book.recovered):
			error = "Нет каталога паспортов. Восстановите book.json перед переносом проекта."
			return ""
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	# Only publish an ID after all media, passports and metadata have been
	# copied; an interrupted transfer must not appear as a playable project.
	var folder := root.path_join(".copy-"+id)
	error = "Не удалось создать проект"
	if DirAccess.make_dir_recursive_absolute(root) != OK or DirAccess.make_dir_absolute(folder) != OK:
		return ""
	for ref in refs:
		var path := folder.path_join(ref)
		if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK or DirAccess.copy_absolute(source.path_join(ref),path) != OK:
			error = "Не удалось скопировать " + ref
			discard_new(folder,refs)
			return ""
		if provenance.hashes.has(ref) and FileAccess.get_sha256(path) != provenance.hashes[ref]:
			error = "Изменён принятый кадр во время копирования "+ref
			discard_new(folder,refs)
			return ""
	var meta := {"version":VERSION,"title":title.strip_edges()}
	if release_id:
		meta.id = release_id
	if author_copy:
		error = Identity.new(source).transfer(folder)
		if error:
			discard_new(folder,refs)
			return ""
		# The author catalogue is mutable, so mark its presence, not a stale
		# hash. This distinguishes a damaged author copy from a reader export.
		if FileAccess.file_exists(folder.path_join("identity/book.json")):
			meta.author_identity = true
		elif requires_identity(source):
			error = "Не удалось перенести каталог паспортов"
			discard_new(folder,refs)
			return ""
	error = "Не удалось завершить копирование проекта"
	if not Storage.write(folder.path_join("story.json"),nodes) or not Storage.write(folder.path_join("project.json"),meta) or DirAccess.dir_exists_absolute(folder_for(id)) or FileAccess.file_exists(folder_for(id)) or DirAccess.rename_absolute(folder,folder_for(id)) != OK:
		discard_new(folder,refs)
		return ""
	error = ""
	return id

# Only used for a new staging folder owned by this copy/release attempt.
# Roll back unreferenced accepted art and partial identity assets too, without
# following links if a staging entry was replaced by a link.
func discard_new(folder: String, _refs: Dictionary):
	var parent := DirAccess.open(folder.get_base_dir())
	if parent and parent.is_link(folder.get_file()):
		DirAccess.remove_absolute(folder)
		return
	var dir := DirAccess.open(folder)
	if not dir:
		return
	dir.include_hidden = true
	for name in dir.get_files():
		DirAccess.remove_absolute(folder.path_join(name))
	for name in dir.get_directories():
		var path := folder.path_join(name)
		if dir.is_link(name):
			DirAccess.remove_absolute(path)
		else:
			discard_new(path,{})
	DirAccess.remove_absolute(folder)

# A handoff is an ordinary project folder. Never enumerate or import unrelated files.
func receive(manifest: String) -> String:
	error = "Выберите файл project.json из папки проекта"
	if manifest.get_file() != "project.json":
		return ""
	var source := manifest.get_base_dir()
	var source_dir := DirAccess.open(source)
	if not source_dir or source_dir.is_link("project.json") or source_dir.is_link("story.json"):
		error = "Вместо ссылки нужен файл проекта"
		return ""
	var meta = Storage.read(manifest)
	if not meta is Dictionary or meta.get("version") != VERSION or not title_ok(meta.get("title")):
		error = "Неизвестный формат или версия проекта"
		return ""
	var doc := Document.new({})
	error = doc.open_from(source.path_join("story.json"))
	if error:
		return ""
	return create(meta.title,doc.nodes,source)

func send(parent: String, title: String, nodes: Dictionary, source: String) -> String:
	var target = get_script().new(parent)
	var id: String = target.create(title,nodes,source)
	error = target.error
	return target.folder_for(id) if id else ""

static func media_problem(source: String, refs: Dictionary, nodes := {}) -> String:
	var seen := {}
	var root_dir := DirAccess.open(source)
	for ref in refs:
		var file: String = ref.get_file()
		var stem := file.get_slice(".",0).strip_edges().to_upper()
		if stem in ["CON","PRN","AUX","NUL","COM1","COM2","COM3","COM4","COM5","COM6","COM7","COM8","COM9","LPT1","LPT2","LPT3","LPT4","LPT5","LPT6","LPT7","LPT8","LPT9"] or seen.has(ref.to_lower()):
			return "Неоднозначное имя для Windows: " + ref
		seen[ref.to_lower()] = true
		var path := source.path_join(ref)
		if not root_dir or not FileAccess.file_exists(path):
			return "Нет файла " + ref + " · " + str(refs[ref].keys()[0])
		if root_dir.is_link(ref.get_base_dir()) or root_dir.is_link(ref):
			return "Вместо ссылки нужен файл " + ref
		if ref.begins_with("art/"):
			var image := Image.load_from_file(path)
			if not image or image.is_empty():
				return "Не читается рисунок " + ref
			for scene in refs[ref]:
				for actor in nodes.get(scene,{}).get("shot",{}).get("actors",[]):
					if actor.asset == file and actor.has("animation") and not Picture.Frames.fits(actor.animation,image.get_size()):
						return "Проверьте сетку кадров " + file + " · " + scene
		else:
			var stream := Audio.decode(path)
			if not stream or stream.get_length() <= 0:
				return "Не читается звук " + ref
	return ""
