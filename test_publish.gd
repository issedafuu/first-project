extends SceneTree

const Projects = preload("res://editor/projects.gd")
const Brief = preload("res://editor/brief.gd")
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
	nodes.start.shot = {"back":"a.png","motion":{"pan":0.5,"zoom":1.4,"seconds":4}}
	nodes.start.shot.actors = [{"asset":"a.png","identity_private":"PRIVATE","animation":{"columns":2,"rows":2,"count":4,"fps":5,"private":"PRIVATE"}}]
	nodes.start.shot.motion.camera = [{"at":0,"zoom":1,"x":0,"y":0,"private":"PRIVATE"},{"at":2,"zoom":1.2,"x":0.2,"y":0}]
	nodes.start.audio = {"bed":{"clip":"wind","curve":[{"at":0,"gain":1,"private":"PRIVATE"}],"private":"PRIVATE"},"cues":[{"clip":"cloth","at":1,"private":"PRIVATE"}]}
	nodes.start.choices = [{"id":"follow","label":"Дальше","to":"second","private":"PRIVATE"}]
	nodes["second"] = {"text":"Вторая","shot":nodes.start.shot.duplicate(true)}
	nodes.second.shot.continuous = true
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
	assert(game.caption == "Тест" and game.story and game.picture.layers() == ["a.png","a.png"])
	assert(not game.data.start.has("pos") and not game.data.start.has("notes"))
	assert(not FileAccess.get_file_as_string(folder+"/story.json").contains("PRIVATE"))
	assert(game.data.start.shot.actors[0].animation.count == 4 and game.data.start.shot.motion.camera.size() == 2)
	assert(game.data.start.audio.bed.curve[0].gain == 1 and game.data.start.audio.cues[0].at == 1)
	assert(game.slot.contains(id))
	game.picture._process(0.65)
	var clock: float = game.picture.elapsed
	game.advance(0)
	assert(game.story.current == "second" and game.picture.camera_offset == clock)
	game.mixer.reset()
	game.queue_free()
	await process_frame
	await create_timer(.35).timeout
	nodes.start.text = "B"
	var next := publisher.publish(temp,projects,id,nodes)
	assert(next != dest and next != "")
	assert(Projects.Storage.read(folder+"/story.json").start.text == "A")
	assert(Projects.Storage.read(next+"/novel/story.json").start.text == "B")
	# A valid but altered raster cannot masquerade as an accepted frame.
	var book := Brief.new(base)
	var ref := book.attach(base+"/art/a.png","Анфас")
	var look := book.approve({"name":"A","look":"A","keep":"Face"},[ref])
	assert(not look.is_empty())
	var job := book.build(id,"start","Fixture",[{"key":book.key(look),"direction":"Анфас","outfit":"","refs":[ref]}])
	assert(book.export_job(temp,job) != "")
	var candidate := book.submit(job.id,base+"/art/a.png")
	assert(not candidate.is_empty())
	var pending := "frame-"+candidate+".png"
	assert(DirAccess.copy_absolute(base+"/art/a.png",base+"/art/"+pending) == OK)
	var generated := {"start":{"text":"A","shot":{"back":pending}}}
	assert(publisher.publish(temp,projects,id,generated) == "" and publisher.error.contains("подтверждения"))
	assert(projects.send(temp,"Rejected",generated,base) == "" and projects.error.contains("подтверждения"))
	assert(DirAccess.remove_absolute(base+"/art/"+pending) == OK)
	assert(book.review(candidate,true,""))
	assert(publisher.publish(temp,projects,id,generated) != "")
	var handoff := projects.send(temp,"Accepted",generated,base)
	assert(handoff != "")
	var transferred := projects.receive(handoff+"/project.json")
	assert(transferred != "" and Brief.new(projects.folder_for(transferred)).intact(ref.file))
	assert(FileAccess.get_sha256(projects.folder_for(transferred)+"/art/"+pending) == ref.file.get_basename())
	image.fill(Color.BLUE)
	assert(image.save_png(base+"/art/"+pending) == OK)
	assert(publisher.publish(temp,projects,id,generated) == "" and publisher.error.contains("принятый кадр"))
	assert(projects.send(temp,"Corrupt",generated,base) == "" and projects.error.contains("принятый кадр"))
	clean(temp)
	print("PASS publish standalone")
	quit()
