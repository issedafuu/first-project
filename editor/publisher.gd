extends RefCounted

const Projects = preload("res://editor/projects.gd")
const Audit = preload("res://editor/audit.gd")
const FILES = ["Player.exe","Player.pck","GODOT-NOTICES.txt"]

var template := OS.get_executable_path().get_base_dir().path_join("player")
var error := ""

func available() -> bool:
	for file in FILES:
		if not FileAccess.file_exists(template.path_join(file)):
			return false
	return true

func publish(parent: String, projects, id: String, nodes: Dictionary) -> String:
	var meta: Dictionary = projects.metadata(id)
	if meta.is_empty():
		error = "Сначала сохраните историю как именованный проект"
		return ""
	if not available():
		error = "Нет шаблона player. Используйте сборку редактора Studio."
		return ""
	var audit := Audit.new(nodes)
	if audit.invalid:
		error = audit.invalid
		return ""
	if audit.truncated:
		error = "Проверка маршрутов не завершена. Откройте «Проверить сюжет»."
		return ""
	for issue in audit.findings:
		if issue.kind in ["blocked","loop"]:
			error = "Нет выхода в сцене " + issue.node + ". Откройте «Проверить сюжет»."
			return ""
	if audit.endings.is_empty():
		error = "Нет достижимого финала"
		return ""
	var name := "Novel-" + id.left(8)
	var dest := parent.path_join(name)
	var index := 1
	while DirAccess.dir_exists_absolute(dest) or FileAccess.file_exists(dest):
		dest = parent.path_join(name+"-"+str(index))
		index += 1
	var staging := parent.path_join(".novel-"+Crypto.new().generate_random_bytes(12).hex_encode())
	error = "Не удалось создать папку для сборки"
	if DirAccess.make_dir_absolute(staging) != OK:
		return ""
	# Do not ship unreachable drafts, positions, history or arbitrary node metadata.
	var published := {}
	for scene in audit.reached:
		published[scene] = runtime_node(nodes[scene])
	# Keep targets of disabled choices valid. Require author to resolve orphaned content.
	if published.size() != nodes.size():
		error = "Есть недостижимые сцены. Проверьте сюжет перед выпуском."
		DirAccess.remove_absolute(staging)
		return ""
	var package := Projects.new(staging)
	var sub := package.create(meta.title,published,projects.folder_for(id),id)
	if sub == "":
		error = package.error
		DirAccess.remove_absolute(staging)
		return ""
	var novel := staging.path_join("novel")
	error = "Не удалось собрать комплект"
	if DirAccess.rename_absolute(package.folder_for(sub),novel) != OK:
		remove_staging(staging,package.folder_for(sub),published)
		return ""
	for file in FILES:
		if DirAccess.copy_absolute(template.path_join(file),staging.path_join(file)) != OK:
			remove_staging(staging,novel,published)
			return ""
	if DirAccess.rename_absolute(staging,dest) != OK:
		remove_staging(staging,novel,published)
		return ""
	error = ""
	return dest

func remove_staging(staging: String, novel: String, nodes: Dictionary):
	for file in FILES:
		DirAccess.remove_absolute(staging.path_join(file))
	DirAccess.remove_absolute(novel.path_join("project.json"))
	Projects.new().discard_new(novel,Projects.references(nodes))
	DirAccess.remove_absolute(staging)

# The story schema deliberately tolerates additional fields inside e.g. actors,
# camera keys, choices and sound tracks. A release must omit these author-only
# annotations even when they are nested in otherwise playable structures.
static func pick(source: Dictionary, keys: Array) -> Dictionary:
	var result := {}
	for key in keys:
		if source.has(key):
			result[key] = source[key]
	return result

static func runtime_node(node: Dictionary) -> Dictionary:
	var result := pick(node,["text","speaker","shot","audio","vars","continue","choices"]).duplicate(true)
	if result.has("shot"):
		var shot: Dictionary = result.shot
		if shot.has("actors"):
			var actors := []
			for item in shot.actors:
				var actor := pick(item,["asset","x","y","height","flip","animation"])
				if actor.has("animation"):
					actor.animation = pick(actor.animation,["columns","rows","count","fps","mode","delay"])
				actors.append(actor)
			shot.actors = actors
		if shot.get("motion",{}).has("camera"):
			shot.motion.camera = shot.motion.camera.map(func(key): return pick(key,["at","zoom","x","y","ease"]))
	if result.has("audio"):
		var audio: Dictionary = result.audio
		for track in Projects.Audio.TRACKS:
			if audio.has(track):
				var item := pick(audio[track],["clip","gain","curve"])
				if item.has("curve"):
					item.curve = item.curve.map(func(key): return pick(key,["at","gain"]))
				audio[track] = item
		if audio.has("cues"):
			audio.cues = audio.cues.map(func(item): return pick(item,["clip","gain","at"]))
	if result.has("choices"):
		result.choices = result.choices.map(func(edge): return pick(edge,["id","label","to"]+Projects.Document.Schema.RULES))
	return result
