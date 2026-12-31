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
	var original_packet := book.export_job(temp,job)
	assert(original_packet != "")
	var candidate := book.submit(job.id,base+"/art/a.png")
	assert(not candidate.is_empty())
	var pending := "frame-"+candidate+".png"
	assert(DirAccess.copy_absolute(base+"/art/a.png",base+"/art/"+pending) == OK)
	var generated := {"start":{"text":"A","shot":{"back":pending}}}
	assert(publisher.publish(temp,projects,id,generated) == "" and publisher.error.contains("подтверждения"))
	assert(projects.send(temp,"Rejected",generated,base) == "" and projects.error.contains("подтверждения"))
	assert(DirAccess.remove_absolute(base+"/art/"+pending) == OK)
	assert(book.review(candidate,true,""))
	# An immutable portrait crop and projected skin guide must survive the
	# same exchange, byte for byte, without entering the reader release.
	var portrait := Image.create_empty(160,160,false,Image.FORMAT_RGBA8)
	portrait.fill(Color.GRAY)
	portrait.fill_rect(Rect2i(44,81,3,3),Color.DIM_GRAY)
	assert(portrait.save_png(temp+"/portrait.png") == OK)
	var portrait_ref := book.attach(temp+"/portrait.png","Анфас")
	var face := {"size":[160,160],"marks":[[48,72],[112,72],[80,150]],"ref":portrait_ref,
		"skin":{"shape":Brief.SurfaceMap.pose(0),"zones":{"Щека слева на портрете":[[38,76],[58,76],[58,96],[38,96]]}}}
	var pinned := book.approve({"name":"B","look":"B","keep":"Face"},[portrait_ref],"","",face)
	assert(not pinned.is_empty())
	var projected := book.build(id,"start","Fixture skin",[{"key":book.key(pinned),"direction":"Три четверти","outfit":"","turn":Brief.SurfaceMap.pose(36,8)}])
	assert(not projected.is_empty() and projected.cast[0].has("projection"))
	var skin_packet := book.export_job(temp,projected)
	assert(skin_packet != "")
	var reader_release := publisher.publish(temp,projects,id,generated)
	assert(reader_release != "")
	var handoff := projects.send(temp,"Accepted",generated,base)
	assert(handoff != "")
	var transferred := projects.receive(handoff+"/project.json")
	assert(transferred != "")
	assert(Projects.Storage.read(handoff+"/project.json").author_identity)
	assert(projects.metadata(transferred).author_identity)
	# If the entire catalogue is lost, the author-copy marker prevents it
	# from silently turning into a legacy reader package.
	assert(DirAccess.rename_absolute(handoff+"/identity",temp+"/detached") == OK)
	assert(projects.receive(handoff+"/project.json") == "" and projects.error.contains("каталога паспортов"))
	assert(projects.send(temp,"No frames yet",{"start":{"text":"A"}},handoff) == "" and projects.error.contains("каталога паспортов"))
	assert(DirAccess.rename_absolute(temp+"/detached",handoff+"/identity") == OK)
	# Failure after copying runtime media must leave neither a project nor
	# a partial author folder; source assets must not be changed.
	var lost: String = handoff+"/identity/"+projected.cast[0].projection.file
	assert(DirAccess.rename_absolute(lost,temp+"/lost.png") == OK)
	assert(projects.send(temp+"/failed","Partial",generated,handoff) == "" and projects.error.contains("паспорта"))
	var failed_dir := DirAccess.open(temp+"/failed")
	assert(failed_dir != null)
	failed_dir.include_hidden = true
	assert(failed_dir.get_directories().is_empty() and failed_dir.get_files().is_empty())
	assert(FileAccess.get_sha256(handoff+"/art/"+pending) == ref.file.get_basename())
	assert(DirAccess.rename_absolute(temp+"/lost.png",lost) == OK)
	var copied_book := Brief.new(projects.folder_for(transferred))
	assert(copied_book.intact(ref.file))
	assert(FileAccess.get_sha256(projects.folder_for(transferred)+"/art/"+pending) == ref.file.get_basename())
	var copy_job: Dictionary = copied_book.data.jobs.front().duplicate(true)
	copy_job.id = Brief.uid()
	copy_job.project = transferred
	var rebuilt_packet := copied_book.export_job(temp,copy_job)
	assert(rebuilt_packet != "")
	assert(FileAccess.get_file_as_bytes(original_packet+"/prompt.txt") == FileAccess.get_file_as_bytes(rebuilt_packet+"/prompt.txt"))
	for item in copy_job.files:
		assert(FileAccess.get_file_as_bytes(original_packet.path_join(item.name)) == FileAccess.get_file_as_bytes(rebuilt_packet.path_join(item.name)))
	var restored_skin: Dictionary = copied_book.data.jobs[1].duplicate(true)
	assert(restored_skin == Projects.Storage.read(skin_packet+"/manifest.json") and copied_book.intact(pinned.face.crop.file))
	restored_skin.id = Brief.uid()
	restored_skin.project = transferred
	var restored_packet := copied_book.export_job(temp,restored_skin)
	assert(restored_packet != "")
	assert(FileAccess.get_file_as_bytes(skin_packet+"/prompt.txt") == FileAccess.get_file_as_bytes(restored_packet+"/prompt.txt"))
	for item in restored_skin.files:
		assert(FileAccess.get_file_as_bytes(skin_packet.path_join(item.name)) == FileAccess.get_file_as_bytes(restored_packet.path_join(item.name)))
	# A stripped reader package intentionally has no author folder and can
	# still be opened as an independent ordinary project.
	assert(not DirAccess.dir_exists_absolute(reader_release+"/novel/identity"))
	assert(projects.receive(reader_release+"/novel/project.json") != "")
	image.fill(Color.BLUE)
	assert(image.save_png(base+"/art/"+pending) == OK)
	assert(publisher.publish(temp,projects,id,generated) == "" and publisher.error.contains("принятый кадр"))
	assert(projects.send(temp,"Corrupt",generated,base) == "" and projects.error.contains("принятый кадр"))
	# Losing both catalogues must not silently downgrade an author frame
	# to unchecked legacy media, even when its pixels remain correct.
	assert(DirAccess.copy_absolute(base+"/art/a.png",base+"/art/"+pending) == OK)
	assert(DirAccess.remove_absolute(book.index) == OK)
	assert(DirAccess.remove_absolute(book.index+".bak") == OK)
	assert(publisher.publish(temp,projects,id,generated) == "" and publisher.error.contains("каталога паспортов"))
	assert(projects.send(temp,"Lost catalogue",generated,base) == "" and projects.error.contains("каталога паспортов"))
	clean(temp)
	print("PASS publish standalone")
	quit()
