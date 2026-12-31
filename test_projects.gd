extends SceneTree

const Projects = preload("res://editor/projects.gd")
const Library = preload("res://sound/library.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for file in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for dir in DirAccess.get_directories_at(folder):
		clean(folder.path_join(dir))
	assert(DirAccess.remove_absolute(folder) == OK)

func run():
	var temp := "user://suite-%d" % Time.get_ticks_usec()
	var projects := Projects.new(temp.path_join("projects"))
	var graph := {"start":{"text":"A","shot":{"back":"item.png","actors":[{"asset":"item.png"}]},
		"audio":{"bed":{"clip":"effect.wav"},"cues":[{"clip":"effect.wav","at":1}]}}}
	assert(projects.create("Пример",graph,temp) == "" and projects.error.contains("item.png"))
	assert(projects.create("",graph) == "")
	assert(projects.create("A",{"start":{"text":"","shot":{"back":"../item.png"}}}) == "")
	assert(projects.folder_for("../".repeat(10)+"ab") == "")
	assert(DirAccess.make_dir_recursive_absolute(temp+"/art") == OK)
	assert(DirAccess.make_dir_recursive_absolute(temp+"/audio") == OK)
	var wav := Library.synthesize("cloth")
	assert(wav.save_to_wav(temp+"/audio/effect.wav") == OK)
	var ids := []
	for width in [12,16]:
		var image := Image.create_empty(width,8,false,Image.FORMAT_RGBA8)
		assert(image.save_png(temp+"/art/item.png") == OK)
		assert(image.save_png(temp+"/art/unused.png") == OK)
		var id := projects.create("Тест",graph,temp)
		assert(id != "")
		ids.append(id)
	assert(projects.catalog().size() == 2 and ids[0] != ids[1])
	assert(projects.rename(ids[0]," Тест 1 ") and projects.metadata(ids[0]).title == "Тест 1")
	assert(projects.metadata(ids[1]).title == "Тест")
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = temp+"/dummy.json"
	editor.projects = projects
	root.add_child(editor)
	# Reproduce the two-rename interruption in Storage.write. Only the backup was committed.
	var manifest: String = projects.folder_for(ids[0]).path_join("project.json")
	var parent_folder := manifest.get_base_dir()
	var story_hash := FileAccess.get_sha256(parent_folder.path_join("story.json"))
	var prior: Dictionary = projects.metadata(ids[0])
	prior["author_identity"] = true
	assert(Projects.Storage.write(manifest,prior))
	var committed_hash := FileAccess.get_sha256(manifest)
	assert(DirAccess.remove_absolute(manifest+".bak") == OK)
	assert(DirAccess.rename_absolute(manifest,manifest+".bak") == OK)
	assert(Projects.Storage.write(manifest+".tmp",{"version":1,"title":"Незавершённое имя"}))
	var picker = editor.show_projects()
	var found := false
	for i in picker.list.item_count:
		if picker.list.get_item_metadata(i) == ids[0]:
			picker.list.select(i)
			picker.request_open()
			found = true
			break
	if not found or editor.project_id != ids[0]:
		printerr("Interrupted rename hid a recoverable named project from Studio")
		quit(1)
		return
	assert(editor.project_title == prior.title and editor.doc.nodes.start.text == "A")
	assert(not FileAccess.file_exists(manifest) and FileAccess.get_sha256(manifest+".bak") == committed_hash)
	assert(Projects.requires_identity(parent_folder))
	# An explicit new rename recreates the active manifest without losing its fields.
	assert(projects.rename(ids[0],"Возвращённый") and Projects.Storage.read(manifest).author_identity)
	assert(FileAccess.get_sha256(parent_folder.path_join("story.json")) == story_hash)
	assert(Projects.Storage.write(manifest,{"version":2,"title":"Новый формат"}))
	assert(projects.metadata(ids[0]).is_empty()) # Never mask a newer active manifest with an older backup.
	assert(Projects.Storage.write(manifest,{"version":1,"title":"Тест 1"}))
	await process_frame
	for i in ids.size():
		var base := projects.folder_for(ids[i])
		assert(not FileAccess.file_exists(base+"/art/unused.png"))
		assert(editor.switch_project(ids[i]) == "")
		editor.play("start")
		assert(editor.player.picture.items[0].sprite.texture.get_width() == [12,16][i])
		assert(editor.player.mixer.channels.has("bed") and editor.player.mixer.missing.is_empty())
		editor.close_preview()
		editor.compose()
		var composer = editor.get_child(-1)
		assert(composer.picture.issues.is_empty())
		composer.hide()
		editor.open_timeline()
		var timeline = editor.get_child(-1)
		assert(timeline.picture.issues.is_empty() and timeline.mix.folder == base+"/audio/")
		timeline.hide()
		await process_frame
	editor.doc.edit("text","Исправление")
	var dialog = editor.show_projects()
	await process_frame
	await process_frame
	print("Catalog ",dialog.size)
	assert(dialog.size.x <= 850 and dialog.size.y <= 570)
	dialog.field.text = "Копия"
	dialog.create(true)
	await process_frame
	var copy_id: String = editor.project_id
	assert(copy_id != ids[1] and editor.project_title == "Копия")
	assert(editor.doc.nodes.start.text == "Исправление" and editor.doc.past.is_empty())
	editor.doc.edit("text","Правка")
	dialog = editor.show_projects()
	dialog.list.select(0)
	dialog.request_open()
	assert(dialog.has_node("Switch") and editor.project_id == copy_id)
	dialog.get_node("Switch").confirmed.emit()
	await process_frame
	assert(editor.project_id == "" and editor.doc.nodes.size() == 6)
	assert(editor.switch_project(ids[1]) == "" and editor.doc.nodes.start.text == "A")
	dialog = editor.show_projects()
	dialog.field.text = "Новый"
	dialog.create(false)
	await process_frame
	assert(editor.doc.nodes.size() == 1 and not editor.doc.nodes.start.has("shot"))
	editor.doc.edit("text","B")
	editor.save_doc()
	var damaged: String = editor.project_id
	var path: String = editor.path
	assert(editor.switch_project(copy_id) == "")
	assert(DirAccess.remove_absolute(path) == OK)
	assert(editor.switch_project(damaged) == "" and editor.doc.saved.is_empty())
	assert(editor.doc.nodes.start.text == "Новая история")
	assert(editor.switch_project(copy_id) == "")
	assert(DirAccess.remove_absolute(path+".bak") == OK)
	assert(editor.switch_project(damaged) != "" and editor.project_id == copy_id)
	assert(editor.doc.nodes.start.text == "Исправление")
	dialog = editor.show_projects()
	dialog.send_copy(temp+"/exchange")
	var dirs := DirAccess.get_directories_at(temp+"/exchange")
	assert(dirs.size() == 1)
	var package := temp+"/exchange/"+dirs[0]
	assert(DirAccess.get_files_at(package).size() == 2)
	assert(Projects.Storage.write(package+"/private.json",{"test":true}))
	dialog.receive_copy(package+"/project.json")
	await process_frame
	assert(editor.project_id != copy_id and editor.doc.nodes.start.text == "Исправление")
	assert(not FileAccess.file_exists(editor.asset_root+"/private.json"))
	assert(FileAccess.file_exists(editor.asset_root+"/audio/effect.wav"))
	var count := projects.catalog().size()
	assert(DirAccess.remove_absolute(package+"/art/item.png") == OK)
	assert(projects.receive(package+"/project.json") == "" and projects.error.contains("item.png"))
	assert(Projects.Storage.write(package+"/story.json",{"start":{"text":"B","pos":[0]}}))
	assert(projects.receive(package+"/project.json") == "" and projects.error.contains("координат"))
	assert(Projects.Storage.write(package+"/project.json",{"title":"B","version":2}))
	assert(projects.receive(package+"/project.json") == "" and projects.catalog().size() == count)
	assert(Projects.media_problem(temp,{"art/CON.png":{"start":true}}) != "")
	assert(Projects.media_problem(temp,{"art/item.png":{"start":true},"art/ITEM.png":{"start":true}}) != "")
	editor.queue_free()
	await process_frame
	await create_timer(.35).timeout
	clean(temp)
	print("PASS isolated projects")
	quit()
