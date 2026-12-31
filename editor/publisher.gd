extends RefCounted

const Projects = preload("res://editor/projects.gd")
const Schema = preload("res://validate.gd")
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
		var node: Dictionary = nodes[scene]
		var copy := {}
		for key in ["text","speaker","shot","audio","vars","continue"]:
			if node.has(key):
				copy[key] = node[key]
		if node.has("choices"):
			copy.choices = []
			for edge in node.choices:
				var choice := {}
				for key in ["id","label","to"] + Schema.RULES:
					if edge.has(key):
						choice[key] = edge[key]
				copy.choices.append(choice)
		published[scene] = copy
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
