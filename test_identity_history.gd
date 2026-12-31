extends SceneTree

const Brief = preload("res://editor/brief.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for file in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for dir in DirAccess.get_directories_at(folder):
		clean(folder.path_join(dir))
	assert(DirAccess.remove_absolute(folder) == OK)

func run():
	var temp := "user://identity-history-"+Brief.uid()
	assert(DirAccess.make_dir_recursive_absolute(temp) == OK)
	var portrait := temp.path_join("face.png")
	var image := Image.create_empty(16,16,false,Image.FORMAT_RGBA8)
	image.fill(Color.BLUE)
	assert(image.save_png(portrait) == OK)
	var book := Brief.new(temp)
	var ref := book.attach(portrait,"Лицо")
	var fields := {"name":"Fixture","look":"Adult","keep":"Eyes"}
	var approved := book.approve(fields,[ref])
	assert(not approved.is_empty())
	var code := Brief.key(approved)
	var saved: Dictionary = Brief.Storage.read(book.index)
	var stamp := book.revision
	# API results and mutable save inputs cannot silently rewrite the earlier
	# look; even edits made to the exposed data object cannot poison baseline.
	approved.keep = "Wrong"
	var found := book.find(code)
	found.refs[0].view = "Эскиз"
	assert(book.find(code).keep == "Eyes" and book.find(code).refs[0].view == "Лицо")
	var next := book.data.duplicate(true)
	next.looks[0].keep = "Wrong"
	assert(not book.save(next))
	book.data.looks[0].keep = "Wrong"
	assert(not book.save(book.data))
	assert(book.find(code).keep == "Eyes")
	assert(book.stamp() == stamp)
	var target := temp.path_join("handoff")
	assert(DirAccess.make_dir_absolute(target) == OK)
	assert(book.transfer(target) != "")
	assert(not DirAccess.dir_exists_absolute(target.path_join("identity")))
	# Reopen, correct deliberately as a new version, and retain prior record.
	book = Brief.new(temp)
	assert(book.data == saved)
	fields.keep = "Eyes and jaw"
	var updated := book.approve(fields,[ref],approved.character_id,approved.look_id)
	assert(updated.look_revision == 2 and book.find(code).keep == "Eyes")
	assert(book.approve({"name":4},[ref]).is_empty())
	assert(book.approve(fields,[4]).is_empty())
	assert(book.approve(fields,[{"file":"../fake.png","view":"Лицо"}]).is_empty())
	assert(book.add_style("Graphite",portrait))
	var job := book.build("test","start","Portrait",[{"key":code,"refs":[ref],"outfit":"","direction":"Front"}],[],1)
	assert(book.export_job(temp,job) != "")
	next = book.data.duplicate(true)
	next.styles[0].text = "Changed"
	assert(not book.save(next))
	next = book.data.duplicate(true)
	next.jobs[0].prompt = "Changed"
	assert(not book.save(next))
	next = book.data.duplicate(true)
	next.jobs.clear()
	assert(not book.save(next))
	# Missing source bytes or selected references in a new revision/job
	# cannot enter history even through the generic save interface.
	next = book.data.duplicate(true)
	var ghost := updated.duplicate(true)
	ghost.look_revision += 1
	ghost.refs[0].file = "0".repeat(64)+".png"
	next.looks.append(ghost)
	assert(not book.save(next))
	var incomplete := job.duplicate(true)
	incomplete.id = Brief.uid()
	incomplete.files.remove_at(1)
	next = book.data.duplicate(true)
	next.jobs.append(incomplete)
	assert(not book.save(next))
	incomplete = job.duplicate(true)
	incomplete.id = Brief.uid()
	incomplete.files.remove_at(0)
	incomplete.files[0].name = "01_01.png"
	next = book.data.duplicate(true)
	next.jobs.append(incomplete)
	assert(not book.save(next))
	var id := book.submit(job.id,portrait)
	assert(id != "")
	next = book.data.duplicate(true)
	next.results[0].state = "accepted"
	assert(not book.save(next)) # no frame installed
	next.results[0].state = "rejected"
	next.results[0].file = "0".repeat(64)+".png"
	assert(not book.save(next)) # candidate identity cannot be replaced
	assert(book.review(id,true,"Looks right"))
	next = book.data.duplicate(true)
	next.results[0].state = "rejected"
	assert(not book.save(next))
	next = book.data.duplicate(true)
	next.results[0].notes = "Changed"
	assert(not book.save(next))
	next = book.data.duplicate(true)
	next.results.clear()
	assert(not book.save(next))
	assert(book.find(code).keep == "Eyes")
	# An old open panel cannot import new bytes after the book was changed.
	var stale := Brief.new(temp)
	assert(book.add_style("Updated",portrait))
	assert(stale.attach(portrait,"Лицо").is_empty())
	# Saving a stage is still a legitimate mutable operation.
	next = book.data.duplicate(true)
	next.stages = {"next":preload("res://editor/blocking.gd").fresh()}
	assert(book.save(next))
	next.stages.clear()
	assert(book.data.stages.has("next"))
	assert(book.transfer(target) == "")
	assert(Brief.new(target).data == Brief.Storage.read(book.index))
	clean(temp)
	print("PASS identity history")
	quit()
