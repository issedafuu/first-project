extends SceneTree

const Player = preload("res://reader/standalone.tscn")
const Store = preload("res://storage.gd")

func _initialize():
	call_deferred("run")

func run():
	var temp := "user://player-%d" % Time.get_ticks_usec()
	assert(DirAccess.make_dir_absolute(temp) == OK)
	var meta := {"title":"Проверка","id":"a".repeat(32),"version":1}
	var nodes := {"start":{"text":"A","choices":[{"id":"one","label":"→","to":"b"}]},"b":{"text":"B"}}
	var stage = Player.instantiate()
	stage.folder = temp
	assert(stage.prepare() != "")
	assert(Store.write(temp+"/project.json",meta))
	assert(Store.write(temp+"/story.json",nodes))
	assert(stage.prepare() == "")
	var first: String = stage.slot
	meta.id = "b".repeat(32)
	assert(Store.write(temp+"/project.json",meta))
	assert(stage.prepare() == "" and stage.slot != first)
	meta.id = "../"+"b".repeat(29)
	assert(Store.write(temp+"/project.json",meta))
	assert(stage.prepare() != "")
	meta.id = "a".repeat(32)
	assert(Store.write(temp+"/project.json",meta))
	root.add_child(stage)
	await process_frame
	assert(stage.slot == first and not stage.has_method("open_editor"))
	assert(stage.caption == "Проверка" and stage.line.text == "A")
	assert(stage.picture.folder == temp+"/art/" and stage.mixer.folder == temp+"/audio/")
	stage.advance(0)
	assert(stage.story.current == "b" and stage.line.text == "B")
	stage.queue_free()
	await process_frame
	await create_timer(.35).timeout
	for file in DirAccess.get_files_at(temp):
		assert(DirAccess.remove_absolute(temp.path_join(file)) == OK)
	assert(DirAccess.remove_absolute(temp) == OK)
	print("PASS standalone player")
	quit()
