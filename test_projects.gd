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
	root.add_child(editor)
	for i in ids.size():
		var base := projects.folder_for(ids[i])
		assert(not FileAccess.file_exists(base+"/art/unused.png"))
		editor.asset_root = base
		assert(editor.doc.open_from(base+"/story.json") == "")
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
	editor.queue_free()
	await process_frame
	await create_timer(.35).timeout
	clean(temp)
	print("PASS isolated projects")
	quit()
