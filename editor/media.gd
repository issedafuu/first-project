extends RefCounted

const Picture = preload("res://visual/picture.gd")
const Audio = preload("res://sound/library.gd")
const Projects = preload("res://editor/projects.gd")
var error := ""

static func inventory(nodes: Dictionary, root: String) -> Array:
	var refs := Projects.references(nodes)
	var all := refs.duplicate()
	for kind in ["art","audio"]:
		var folder := root.path_join(kind)
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for file in DirAccess.get_files_at(folder):
			if valid_name(file,kind):
				all.get_or_add(kind+"/"+file,{})
	var keys := all.keys()
	keys.sort()
	var result := []
	for ref in keys:
		var path := root.path_join(ref)
		result.append({"ref":ref,"file":ref.get_file(),"kind":ref.get_base_dir(),
			"scenes":all[ref].keys(),"missing":not FileAccess.file_exists(path)})
	return result

static func valid_name(file: String, kind: String) -> bool:
	if kind == "audio":
		return Audio.path_ok(file)
	return kind == "art" and file not in Picture.Art.Presets and Picture.legal(file,"back")

func import_art(path: String, folder: String) -> String:
	var name := path.get_file()
	error = "Выберите PNG, JPEG или WebP"
	if not valid_name(name,"art") or not FileAccess.file_exists(path):
		return ""
	var image := Image.load_from_file(path)
	error = "Не удалось открыть рисунок"
	if image == null or image.is_empty():
		return ""
	error = "Не удалось создать папку рисунков"
	if DirAccess.make_dir_recursive_absolute(folder) != OK:
		return ""
	var id := name
	var i := 1
	while FileAccess.file_exists(folder.path_join(id)):
		id = "%s-%d.%s" % [name.get_basename(),i,name.get_extension()]
		i += 1
	error = "Не удалось скопировать рисунок"
	if DirAccess.copy_absolute(path,folder.path_join(id)) != OK:
		return ""
	error = ""
	return id

# A replacement can affect several tracks and scenes. Check the complete new
# reference before adding a single undo entry. Never move or delete originals.
static func relink(doc, root: String, ref: String, name: String) -> String:
	var kind := ref.get_base_dir()
	if not valid_name(name,kind) or not Projects.references(doc.nodes).has(ref):
		return "Выберите используемый файл и замену того же типа"
	var target := kind+"/"+name
	if ref == target:
		return "Уже используется этот файл"
	var trial: Dictionary = doc.nodes.duplicate(true)
	for binding in Projects.bindings(trial):
		if binding.ref == ref:
			binding.item[binding.key] = name
	var problem := Projects.Document.Schema.check(trial)
	if problem:
		return problem
	var refs := Projects.references(trial)
	problem = Projects.media_problem(root,{target:refs[target]},trial)
	if problem:
		return problem
	var selection: String = doc.selected
	doc.replace(trial)
	doc.selected = selection
	return ""
