extends SceneTree

const Projects = preload("res://editor/projects.gd")
const Publisher = preload("res://editor/publisher.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for file in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for dir in DirAccess.get_directories_at(folder):
		clean(folder.path_join(dir))
	assert(DirAccess.remove_absolute(folder) == OK)

func run():
	var temp := "user://publish-%d" % Time.get_ticks_usec()
	var projects := Projects.new(temp+"/projects")
	var nodes := {"start":{"text":"A","pos":[100,200],"notes":"ignored"}}
	var id := projects.create("Тест",nodes,temp)
	var publisher := Publisher.new()
	publisher.template = temp+"/template"
	assert(DirAccess.make_dir_absolute(publisher.template) == OK)
	assert(publisher.publish(temp,projects,id,nodes) == "")
	for name in Publisher.FILES + ["extra.txt"]:
		assert(Projects.Storage.write(publisher.template.path_join(name),{"fixture":true}))
	assert(publisher.publish(temp,projects,id,{"start":{"text":"A","choices":[{"id":"loop","to":"start","label":"X"}]}}) == "")
	assert(publisher.publish(temp,projects,id,{"start":{"text":"A","shot":{"back":"missing.png"}}}) == "")
	assert(DirAccess.get_directories_at(temp).size() == 2)
	var base := projects.folder_for(id)
	assert(DirAccess.make_dir_absolute(base+"/art") == OK)
	var image := Image.create_empty(8,8,false,Image.FORMAT_RGBA8)
	assert(image.save_png(base+"/art/a.png") == OK)
	assert(image.save_png(base+"/art/unused.png") == OK)
	nodes.start.shot = {"back":"a.png"}
	var dest := publisher.publish(temp,projects,id,nodes)
	assert(dest != "" and publisher.error == "")
	assert(DirAccess.get_files_at(dest).size() == 3)
	assert(not FileAccess.file_exists(dest+"/extra.txt"))
	var folder := dest+"/novel"
	assert(DirAccess.get_files_at(folder).size() == 2)
	assert(DirAccess.get_files_at(folder+"/art") == PackedStringArray(["a.png"]))
	var game = preload("res://reader/standalone.tscn").instantiate()
	game.folder = folder
	root.add_child(game)
	await process_frame
	assert(game.caption == "Тест" and game.story and game.picture.layers() == ["a.png"])
	assert(not game.data.start.has("pos") and not game.data.start.has("notes"))
	assert(game.slot.contains(id))
	game.queue_free()
	await process_frame
	nodes.start.text = "B"
	var next := publisher.publish(temp,projects,id,nodes)
	assert(next != dest and next != "")
	assert(Projects.Storage.read(folder+"/story.json").start.text == "A")
	assert(Projects.Storage.read(next+"/novel/story.json").start.text == "B")
	# Author bundles preserve annotations on choices; readers receive only playable fields.
	var notes := {"draft":"fixture-only: review the fork"}
	var edge := {"id":"next","to":"middle","label":"Next","set":{"seen":true,"locked":false},"counter":{"n":{"by":1,"min":0,"max":3}}}
	var gate := {"id":"finish","to":"end","label":"Finish","if":{"seen":true},"unless":{"locked":true},"at_least":{"n":1},"below":{"n":2}}
	var annotated := {"start":{"text":"A","choices":[edge.duplicate(true)]},"middle":{"text":"B","choices":[gate.duplicate(true)]},"end":{"text":"C"}}
	for scene in ["start","middle"]:
		annotated[scene].choices[0].author_notes = notes.duplicate(true)
	var source_copy: Dictionary = JSON.parse_string(JSON.stringify(annotated))
	var handoff := projects.send(temp,"Fixture",annotated,base)
	var imported := projects.receive(handoff.path_join("project.json"))
	assert(imported != "")
	var from_disk = Projects.Storage.read(projects.folder_for(imported).path_join("story.json"))
	assert(from_disk.start.choices == source_copy.start.choices and from_disk.middle.choices == source_copy.middle.choices)
	var before_publish: Dictionary = from_disk.duplicate(true)
	var player_dir := publisher.publish(temp,projects,imported,from_disk)
	assert(not player_dir.is_empty())
	var release = Projects.Storage.read(player_dir.path_join("novel/story.json"))
	var expected := before_publish.duplicate(true)
	for scene in ["start","middle"]:
		expected[scene].choices[0].erase("author_notes")
	if release.start.choices != expected.start.choices or release.middle.choices != expected.middle.choices:
		printerr("FAIL standalone choice export must preserve rules but omit author annotations")
		quit(1)
		return
	assert(from_disk == before_publish and Projects.Storage.read(handoff.path_join("story.json")) == source_copy)
	# Saves from a release before filtering replay by stable choice IDs.
	var previous = preload("res://story.gd").new(before_publish)
	assert(previous.choose_id("next"))
	var play = preload("res://story.gd").new(release)
	assert(play.restore(previous.snapshot()) and play.summary() == previous.summary())
	assert(play.choose_id("finish") and play.status() == "end")
	clean(temp)
	print("PASS publish standalone")
	quit()
