extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Projects = preload("res://editor/projects.gd")
const Publisher = preload("res://editor/publisher.gd")

func _initialize():
	call_deferred("run")

func clean(path: String):
	for f in DirAccess.get_files_at(path):
		assert(DirAccess.remove_absolute(path.path_join(f)) == OK)
	for d in DirAccess.get_directories_at(path):
		clean(path.path_join(d))
	assert(DirAccess.remove_absolute(path) == OK)

func run():
	var temp := "user://ink-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var nodes := {"start":{"text":"A"}}
	var id := projects.create("Test",nodes)
	var root_dir := projects.folder_for(id)
	var book := Brief.new(root_dir)
	var page := Image.create_empty(160,120,false,Image.FORMAT_RGBA8)
	for i in 4:
		page.fill(Color.WHITE)
		page.fill_rect(Rect2i(12+i*12,6,36,90),Color.BLACK)
		assert(page.save_png(temp+"/%d.png" % i) == OK)
	var a := temp+"/0.png"
	var b := temp+"/1.png"
	assert(not book.pin_ink(a,a))
	assert(book.pin_ink(a,b))
	assert(book.pin_ink(a,b) and book.data.ink_editions.size() == 1)
	assert(not book.set_ink(2) and book.data.ink_active == 1)
	# A project with only the style pair must survive a handoff too.
	var only := projects.send(temp,"Only ink",nodes,root_dir)
	assert(not only.is_empty() and Brief.new(only).data == Brief.new(root_dir).data)
	var pair: Array = book.data.ink_editions.front()
	assert(Brief.new(only).intact(pair[0]) and Brief.new(only).intact(pair[1]))
	var face := book.attach(temp+"/2.png","Анфас")
	var look := book.approve({"name":"A","look":"A","keep":"B"},[face])
	var cast := [{"key":Brief.key(look),"direction":"Анфас","outfit":""}]
	assert(book.build(id,"start","A",cast,[],0,true).is_empty())
	assert(book.build(id,"start","A",cast,[{"view":"Стиль","file":face.file}]).is_empty())
	assert(book.build(id,"start","A",cast,[{"view":"Стык","file":pair[1]}]).is_empty())
	for i in Brief.Ink.PLANS.size():
		var brief := book.build(id,"start","A",cast,[],0,false,i)
		assert(brief.ink.plan == i and brief.ink.version == 1)
		assert(brief.prompt.contains(Brief.Ink.DIRECTIONS[i]) and brief.prompt.contains(Brief.Ink.RULES))
		assert(brief.files.size()==3 and brief.files[0].file==face.file)
		assert(brief.files[1].file==pair[0] and brief.files[2].file==pair[1])
	var job := book.build(id,"start","A",cast)
	assert(book.export_job(temp,job) != "")
	for change in ["prompt","version","missing","swap","tag","plan"]:
		var corrupt := book.data.duplicate(true)
		var bad: Dictionary = corrupt.jobs[0]
		match change:
			"prompt": bad.prompt = "override"
			"version": bad.ink.version = -1
			"missing": bad.files.pop_back()
			"swap": corrupt.ink_editions[0].reverse()
			"tag": bad.files[1].reference_role = "primary_face"
			"plan": bad.ink.plan = 3
		assert(not Brief.valid(corrupt),change)
	assert(book.pin_ink(b,a) and book.data.ink_active == 2)
	var retry := job.duplicate(true)
	retry.id = Brief.uid()
	assert(book.export_job(temp,retry) == "")
	assert(book.set_ink(1))
	assert(book.export_job(temp,retry) != "")
	var transfer := projects.send(temp,"Fixture",nodes,root_dir)
	var other := projects.receive(transfer+"/project.json")
	assert(not other.is_empty())
	var copy := Brief.new(projects.folder_for(other))
	assert(copy.data == Brief.new(root_dir).data)
	var again := copy.build(other,"start","A",cast)
	assert(again.prompt == job.prompt and again.files == job.files)
	assert(DirAccess.remove_absolute(copy.folder.path_join(pair[0])) == OK)
	assert(copy.build(other,"start","A",cast).is_empty())
	assert(not projects.send(temp,"Broken",nodes,copy.root))
	var publisher := Publisher.new()
	publisher.template = temp+"/template"
	assert(DirAccess.make_dir_absolute(publisher.template) == OK)
	for file in Publisher.FILES:
		assert(Projects.Storage.write(publisher.template.path_join(file),{}))
	var out := publisher.publish(temp,projects,id,nodes)
	assert(not out.is_empty() and DirAccess.get_directories_at(out+"/novel").is_empty())
	assert(Projects.Storage.read(out+"/novel/story.json")==nodes)
	var studio = preload("res://editor/editor.tscn").instantiate()
	studio.projects = projects
	studio.path = temp+"/draft.json"
	root.add_child(studio)
	assert(studio.switch_project(id) == "")
	var panel = studio.show_characters()
	await process_frame
	panel.tabs.current_tab = 1
	await process_frame
	assert(panel.size.x <= 1070 and panel.size.y <= 590)
	assert(panel.style.disabled and panel.ink_plan.visible and panel.ink_version.selected==1)
	assert(panel.ink_samples[1].texture != null)
	panel.switch_ink(0)
	assert(not panel.style.disabled and not panel.ink_plan.visible)
	panel.set_ink_sample(a,0)
	panel.set_ink_sample(b,1)
	assert(not panel.ink_pin.disabled)
	panel.pin_ink()
	assert(panel.style.disabled and panel.ink_version.selected==1)
	panel.tabs.current_tab = 2
	panel.ink_plan.select(2)
	panel.direction.text = "Анфас"
	panel.add_role()
	panel.goal.text = "Кадр"
	panel.export_task(temp)
	assert(panel.current_job().ink.plan == 2)
	panel.hide()
	studio.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS ink series")
	quit()
