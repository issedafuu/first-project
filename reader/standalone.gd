extends "res://reader/stage.gd"

# Content is plain JSON plus media next to the executable. Never load scripts from it.
var folder := OS.get_executable_path().get_base_dir().path_join("novel")

func prepare() -> String:
	var info = Storage.read(folder.path_join("project.json"))
	if not info is Dictionary or info.get("version") != 1 or not info.get("title") is String or info.title.strip_edges().is_empty():
		return "Не удалось открыть карточку новеллы"
	var id = info.get("id")
	if not id is String or id.length() != 32 or not id.is_valid_hex_number(false) or id.left(1) in ["+","-"]:
		return "Неизвестный идентификатор новеллы"
	var nodes = Storage.read(folder.path_join("story.json"))
	if not nodes is Dictionary:
		return "Не удалось прочитать сценарий"
	var issue := preload("res://validate.gd").check(nodes)
	if issue:
		return "Ошибка сценария · " + issue
	data = nodes
	slot = "user://novel-"+id+".save"
	caption = info.title.left(64)
	picture.folder = folder.path_join("art/")
	mixer.folder = folder.path_join("audio/")
	return ""

func _ready():
	var problem := prepare()
	if problem:
		add_child(picture)
		add_child(mixer)
		add_child(box)
		var message := Label.new()
		message.text = problem + "\nПроверьте папку novel рядом с программой."
		box.add_child(message)
		if "--verify-build" in OS.get_cmdline_user_args():
			printerr(problem)
			get_tree().quit(1)
		return
	if get_tree().current_scene == self:
		get_window().title = caption
	super()

func verify_release():
	var tree := get_tree()
	await tree.process_frame
	var ok: bool = story != null and picture.issues.is_empty() and mixer.missing.is_empty()
	if ok:
		quick_save()
		var first: Dictionary = story.snapshot()
		if not story.options().is_empty():
			advance(0)
			ok = picture.issues.is_empty() and mixer.missing.is_empty()
		ok = ok and load_path(slot) and story.snapshot() == first
		open_menu(1)
		await tree.process_frame
		ok = ok and menu.tabs.current_tab == 1
		menu.hide()
	for file in DirAccess.get_files_at(slot.get_base_dir()):
		DirAccess.remove_absolute(slot.get_base_dir().path_join(file))
	DirAccess.remove_absolute(slot.get_base_dir())
	finish_check(tree,ok)
	queue_free()

# Runs independently of the stage, which must be freed before checking leaks.
static func finish_check(tree: SceneTree, ok: bool):
	await tree.process_frame
	await tree.process_frame
	await tree.create_timer(.4).timeout
	if ok:
		print("PLAYER_OK ",OS.get_name())
	else:
		printerr("PLAYER_FAILED")
	tree.quit(0 if ok else 1)
