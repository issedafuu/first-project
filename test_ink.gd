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

const Proof = preload("res://editor/ink_proof.gd")
const REGIONS := {"near":[0.0,0.0,0.375,1.0],"far":[0.625,0.0,1.0,1.0]}

func window_panel(reverse: bool) -> Image:
	var page := Image.create_empty(384,192,false,Image.FORMAT_RGBA8)
	page.fill(Color.WHITE)
	page.fill_rect(Rect2i(164,0,12,192),Color.BLACK)
	page.fill_rect(Rect2i(176,0,40,192),Color("bbbbbb"))
	for side in 2:
		var step := 6 if (side == 0) != reverse else 24
		for x in range(12,132,step):
			page.fill_rect(Rect2i(side*240+x,12,2,168),Color.BLACK)
	return page

func plane_measure():
	var normal := window_panel(false)
	var swapped := window_panel(true)
	assert(Proof.measure(normal) == Proof.measure(swapped))
	# One JSON rounding step just below a half-pixel must not cut off a column.
	var half := {"near":[0,0,.375,1]}
	var below := {"near":[0,0,.37499999999999994,1]}
	var odd := normal.get_region(Rect2i(0,0,380,192))
	assert(Proof.planes(odd,half) == Proof.planes(odd,below))
	var before := normal.get_data()
	var a := Proof.planes(Proof.page_copy(normal),REGIONS)
	var b := Proof.planes(Proof.page_copy(swapped),REGIONS)
	assert(a.near == b.far and a.far == b.near)
	assert(a.near.edges > a.far.edges and a.near.black > a.far.black)
	var large := normal.duplicate() as Image
	large.resize(768,384,Image.INTERPOLATE_NEAREST)
	var pixels := large.get_data()
	var c := Proof.planes(Proof.page_copy(large),REGIONS)
	assert(c == a and normal.get_data() == before and large.get_data() == pixels)
	assert(Proof.planes(normal,{"near":[.1,.1,.11,.11]}).is_empty())
	assert(Proof.planes(normal,{"far":[.9,.2,1.0,1.0]}).has("far"))
	large.fill(Color(1,0,1,0))
	large.fill_rect(Rect2i(0,0,288,384),Color.WHITE)
	var visible := Proof.planes(Proof.page_copy(large),REGIONS)
	assert(not visible.has("far") and visible.near.paper == 100 and visible.near.edges == 0)
	large.fill(Color(0,0,0,.94))
	assert(Proof.planes(Proof.page_copy(large),REGIONS).is_empty())
	assert(Proof.plane_hints(a,1,1).is_empty())
	assert(Proof.plane_hints(b,1,1)[0].contains("крышами"))
	assert(Proof.plane_hints(b,2,1).is_empty())
	assert(Proof.plane_hints({"near":a.near,"focus":a.far},0,0).is_empty())
	assert(Proof.plane_hints({"near":a.far,"far":{"black":85,"edges":1}},1,2).is_empty())
	assert(Proof.plane_hints({"focus":a.far,"far":a.near},2,2)[0].contains("взгляд"))
	assert(Proof.plane_hints({"focus":a.far,"far":a.near},3,0)[0].contains("предметом"))

func measure():
	plane_measure()
	var img := Image.create_empty(800,420,false,Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	for x in range(0,800,16):
		img.fill_rect(Rect2i(x,0,6,420),Color.BLACK)
	var original := img.get_data()
	var base := Proof.measure(img)
	assert(img.get_data()==original and base.color == 0 and base.span > 220)
	assert(Proof.hints(base,base,base).is_empty())
	var dark := base.duplicate()
	dark.paper = 5
	dark.black = 65
	assert(Proof.hints(dark,base,base,2).is_empty())
	assert(Proof.hints(dark,base,base,1)[0].contains("города"))
	dark.edges = 0
	assert(Proof.hints(dark,base,base,1,2).is_empty())
	assert(Proof.hints(dark,base,base,1,3).is_empty())
	img.fill(Color("e5c4a0"))
	assert(Proof.hints(Proof.measure(img),base,base).size() >= 3)
	img.fill(Color(1,0,0,0))
	assert(Proof.measure(img).is_empty())
	img.fill_rect(Rect2i(0,0,400,420),Color.WHITE)
	assert(Proof.measure(img).color == 0)

func drag_region(sheet, start: Vector2, end: Vector2):
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	mouse.position = sheet.placement()*(start*sheet.artwork.get_size())
	sheet._gui_input(mouse)
	var motion := InputEventMouseMotion.new()
	motion.position = sheet.placement()*(end*sheet.artwork.get_size())
	sheet._gui_input(motion)
	mouse.pressed = false
	mouse.position = motion.position
	sheet._gui_input(mouse)

func check_planes(dialog):
	var trial = dialog.open_planes()
	await process_frame
	drag_region(trial.sheet,Vector2(.1,.2),Vector2(.5,.8))
	trial.hide()
	await process_frame
	assert(dialog.regions.is_empty())
	var view = dialog.open_planes()
	await process_frame
	view.sheet.zoom = 1.1
	view.sheet.shift = Vector2(8,5)
	drag_region(view.sheet,Vector2(.4,.8),Vector2(.1,.1))
	view.select_role(1)
	drag_region(view.sheet,Vector2(.36,.2),Vector2(.61,.7))
	view.select_role(2)
	drag_region(view.sheet,Vector2(.75,.35),Vector2(.751,.36))
	while view.worker.is_started():
		await process_frame
	assert(view.stats.size() == 2 and view.rows[2].text.contains("Мало данных"))
	view.clear_active()
	assert(not view.sheet.boxes.has("far"))
	drag_region(view.sheet,Vector2(.68,.2),Vector2(.92,.6))
	while view.worker.is_started():
		await process_frame
	assert(view.stats.size() == 3 and view.stats.far.black == 0)
	assert(view.rows[1].text.contains("границы") and view.stats.focus.black > 50)
	assert(is_equal_approx(view.sheet.boxes.near[0],.1))
	assert(view.size.x <= 1070 and view.size.y <= 590)
	view.confirmed.emit()
	view.hide()
	await process_frame
	assert(dialog.regions.size() == 3 and dialog.plane_button.text.ends_with("3"))

func same_regions(boxes: Dictionary, original: Dictionary) -> bool:
	if boxes.size() != original.size():
		return false
	for key in original:
		if not boxes.has(key) or PackedFloat32Array(boxes[key]) != PackedFloat32Array(original[key]):
			return false
	return true

func check_reopen(panel, original: Dictionary):
	var reopened = panel.inspect_ink()
	await process_frame
	assert(reopened.job.ink.version == 1 and same_regions(reopened.regions,original))
	assert(reopened.controls.size() == 6 and reopened.controls[3].selected == 2)
	var inspect = reopened.open_planes()
	while inspect.worker.is_started():
		await process_frame
	assert(inspect.stats.size() == 3 and inspect.stats.focus.black > 50)
	inspect.select_role(2)
	inspect.clear_active()
	inspect.hide()
	await process_frame
	assert(same_regions(reopened.regions,original))
	reopened.hide()
	await process_frame

func check_release(publisher, projects, id, temp, item):
	var art := Brief.asset(item)
	var scene := {"start":{"text":"A","shot":{"back":art}}}
	var out: String = publisher.publish(temp,projects,id,scene)
	assert(not out.is_empty(),publisher.error)
	var folder := out+"/novel"
	assert(DirAccess.get_files_at(out).size() == Publisher.FILES.size())
	assert(DirAccess.get_directories_at(out) == PackedStringArray(["novel"]))
	assert(DirAccess.get_directories_at(folder) == PackedStringArray(["art"]))
	assert(DirAccess.get_files_at(folder).size() == 2)
	assert(DirAccess.get_files_at(folder+"/art") == PackedStringArray([art]))
	assert(Projects.Storage.read(folder+"/story.json") == scene)
	assert(not FileAccess.get_file_as_string(folder+"/project.json").contains("ink_check"))
	var reader = preload("res://reader/standalone.tscn").instantiate()
	reader.folder = folder
	root.add_child(reader)
	await process_frame
	assert(reader.story and reader.picture.layers() == [art])
	reader.mixer.reset()
	reader.queue_free()
	await process_frame

func check_patches():
	# Stable interior crops in the three immutable originals. Test against the
	# same sheets the user receives, without keeping any rejected portraits.
	var crops := [
		[Rect2i(356,380,273,142),Rect2i(391,772,136,68),Rect2i(482,801,115,106)],
		[Rect2i(355,104,365,186),Rect2i(572,533,191,100),Rect2i(708,544,141,148)],
		[Rect2i(1140,240,201,101),Rect2i(1127,506,64,42),Rect2i(1076,520,72,73)]]
	for i in 3:
		var frame := Image.load_from_file(Brief.Ink.Style.ROOT+Brief.Ink.Style.definition.references[i].file)
		frame.convert(Image.FORMAT_RGBA8)
		var dims := Vector2(frame.get_size())
		var boxes := {}
		for j in 3:
			var r: Rect2i = crops[i][j]
			var a := Vector2(r.position)/dims
			var b := Vector2(r.end)/dims
			boxes[Proof.PATCHES[j]] = [a.x,a.y,b.x,b.y]
		var stats := Proof.patches(frame,boxes)
		assert(stats.size()==3 and Proof.patch_warnings(stats).is_empty())
		assert(stats.hair.black > 98 and stats.cheek.spread < 10 and stats.features.shade < 7)
	var page := Image.create_empty(120,40,false,Image.FORMAT_RGBA8)
	var areas := {"hair":[0,0,.3333,1],"cheek":[.3333,0,.6667,1],"features":[.6667,0,1,1]}
	page.fill(Color(0,0,0,0))
	assert(Proof.patches(page,areas).is_empty())
	page.fill(Color.BLACK)
	page.fill_rect(Rect2i(40,0,80,40),Color("b0b0b0"))
	page.fill_rect(Rect2i(96,24,12,2),Color.BLACK)
	assert(Proof.patch_warnings(Proof.patches(page,areas)).is_empty())
	for x in [5,45,85]:
		page.fill_rect(Rect2i(x,0,11,40),Color.WHITE)
	assert(Proof.patch_warnings(Proof.patches(page,areas)).size()==3)
	assert(Proof.patches(page,{"hair":[0,0,.05,1]}).is_empty())
	assert(Proof.patch_warnings({}).is_empty())
	assert(not Proof.valid_regions(areas) and not Proof.valid_regions(REGIONS,Proof.PATCHES))

func check_character_style(panel, temp, projects, id, nodes, root_dir, publisher):
	const Style = Brief.Ink.Style
	var book: Brief = panel.book
	var old := book.data.jobs.back().duplicate(true) as Dictionary
	var count: int = book.data.ink_editions.size()
	panel.pin_character_ink()
	panel.pin_character_ink()
	await process_frame
	assert(book.data.ink_active == count+1 and book.data.ink_editions.size() == count+1,book.error)
	assert(panel.ink_samples[2].texture and panel.size.x <= 1070 and panel.size.y <= 590)
	assert(book.data.jobs.has(old) and Brief.Ink.valid_job(book.data,old))
	var edition: Array = book.data.ink_editions.back()
	assert(Style.matches(edition))
	for plan in 4:
		for light in 3:
			var draft := book.build(id,"start","Проверка",panel.cast,[],0,false,plan,light)
			assert(draft.get("style_preset") == Style.ID,book.error)
			assert(draft.prompt.contains(Style.definition.plans[Style.PLANS[plan]]))
			assert(draft.prompt.contains(Style.definition.light[Style.LIGHTS[light]]))
			assert(not draft.prompt.contains(Brief.Ink.CITY))
	panel.export_task(temp)
	var job: Dictionary = panel.current_job()
	assert(job.style_preset == Style.ID and job.ink.relief)
	assert(job.prompt.contains(Style.definition.relief) and not job.prompt.contains(Brief.Ink.LIGHT_BREAK))
	var out: String = panel.output
	assert(FileAccess.get_file_as_string(out+"/prompt.txt") == job.prompt)
	var manifest: Dictionary = Projects.Storage.read(out+"/manifest.json")
	for i in 3:
		var file: Dictionary = manifest.files[i-3]
		assert(file.file == edition[i] and file.reference_role == Style.definition.references[i].role)
		assert(FileAccess.get_sha256(out.path_join(file.name)) == Style.definition.references[i].sha256)
	for change in ["missing","order","role","rules","plan","style","duplicate","light"]:
		var bad: Dictionary = book.data.duplicate(true)
		var bad_job: Dictionary = bad.jobs.back()
		match change:
			"missing": bad_job.files.pop_back()
			"order": bad.ink_editions.back().reverse()
			"role": bad_job.files[-1].reference_role = "ink_space"
			"rules": bad_job.prompt = bad_job.prompt.replace(Style.definition.rules[1],"")
			"plan": bad_job.ink.plan = 0
			"style": bad_job.style_preset = Brief.Ink.ID
			"duplicate": bad_job.files[0].file = edition[2]
			"light": bad_job.ink.exposure = 0
		assert(not Brief.valid(bad),change)
	panel.submit(temp+"/3.png")
	var dialog = panel.inspect_ink()
	while dialog.worker.is_started():
		await process_frame
	assert(dialog.metrics.size() == 4 and dialog.controls.size() == 6)
	var local = dialog.open_planes(true)
	await process_frame
	drag_region(local.sheet,Vector2(.32,.08),Vector2(.50,.75))
	local.select_role(1)
	drag_region(local.sheet,Vector2(.4,.1),Vector2(.7,.75))
	while local.worker.is_started():
		await process_frame
	assert(local.stats.hair.black > 99 and local.stats.cheek.spread > 200)
	assert(local.notes.text.contains("щеке") and local.size.x <= 1070 and local.size.y <= 590)
	local.confirmed.emit()
	local.hide()
	await process_frame
	assert(dialog.patches.size() == 2 and dialog.regions.is_empty())
	assert(dialog.size.x <= 1070 and dialog.size.y <= 590)
	for menu in dialog.controls:
		menu.select(1)
	dialog.controls[3].select(2)
	dialog.commit()
	await process_frame
	var persisted := Brief.new(root_dir)
	assert(persisted.data.results.back().ink_check.patches.size() == 2)
	var bad_patch := persisted.data.duplicate(true)
	bad_patch.results.back().ink_check.patches = REGIONS
	assert(not Brief.valid(bad_patch))
	var reopened = panel.inspect_ink()
	assert(reopened.patches.size() == 2 and reopened.controls[3].selected == 2)
	reopened.hide()
	await process_frame
	panel.retry_job(temp)
	var retry: Dictionary = panel.current_job()
	assert(retry.id != job.id and retry.style_preset == Style.ID)
	assert(retry.files.slice(-4,-1) == job.files.slice(-3) and retry.files.back().view == "Исправляемый кадр")
	assert(retry.ink_correction.contains(Style.REPAIRS[3]) and not retry.ink_correction.contains(Style.REPAIRS[2]))
	assert(retry.prompt.count(Style.ID) == 1 and retry.ink_correction.contains(Brief.Ink.CHECKS[3]))
	panel.switch_ink(1)
	assert(not panel.ink_samples[2].texture)
	panel.switch_ink(count+1)
	var copy := projects.send(temp,"Style",nodes,root_dir) as String
	var received := projects.receive(copy+"/project.json") as String
	assert(not received.is_empty())
	var other := Brief.new(projects.folder_for(received))
	assert(other.data.jobs.back().prompt == retry.prompt and other.data.results.back().ink_check.patches.size() == 2)
	var release := publisher.publish(temp,projects,received,nodes) as String
	assert(not release.is_empty() and DirAccess.get_directories_at(release+"/novel").is_empty())
	for file in edition:
		assert(other.intact(file))
	assert(DirAccess.remove_absolute(other.folder.path_join(edition[2])) == OK)
	assert(other.build(received,"start","Test",panel.cast).is_empty())
	assert(not projects.send(temp,"Missing",nodes,other.root))

func run():
	check_patches()
	measure()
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
		assert(brief.prompt.contains(Brief.Ink.CITY) and not brief.prompt.contains("Оставь лицо светлым") and brief.prompt.contains(Brief.Ink.DIRECTIONS[i].trim_prefix("Оставь лицо светлым. ")) and brief.prompt.contains(Brief.Ink.RULES))
		assert(brief.files.size()==3 and brief.files[0].file==face.file)
		assert(brief.files[1].file==pair[0] and brief.files[2].file==pair[1])
	for key in [1,2]:
		var directed := book.build(id,"start","A",cast,[],0,false,1,key)
		assert(directed.prompt.contains(Brief.Ink.EXPOSURE[key]))
		directed.ink.exposure = 0
		assert(not Brief.Ink.valid_job(book.data,directed))
	assert(book.build(id,"start","A",cast,[],0,false,0,3).is_empty())
	var job := book.build(id,"start","A",cast)
	var legacy := job.duplicate(true)
	legacy.ink.erase("city")
	legacy.ink.erase("exposure")
	legacy.prompt = Brief.Ink.direction(1,0,[job.files[1].name,job.files[2].name])
	assert(Brief.Ink.valid_job(book.data,legacy))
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
	panel.ink_light.select(1)
	panel.direction.text = "Анфас"
	panel.add_role()
	var stage = panel.open_blocking()
	stage.apply_set(1)
	stage.set_key(0)
	stage.toggle_relief(true)
	stage.set_fabric(2)
	stage.set_garment(2)
	stage.sliders.ease.value = 3.25
	stage.set_fabric(1)
	stage.display_mode(4)
	assert(stage.state.actors[0].fabric.ease == 3.25)
	stage.set_key(0)
	assert(stage.volume_mode.selected==1 and stage.state.view.azimuth==162)
	stage.focus(false)
	stage.set_scenario(1)
	var light = Brief.Ink.Stage.light_snapshot(stage.state)
	stage.send()
	await process_frame
	assert(panel.extras.size()==1 and panel.extras[0].has("light_guide"))
	panel.goal.text = "Кадр"
	await check_character_style(panel,temp,projects,id,nodes,root_dir,publisher)
	panel.switch_ink(1)
	panel.export_task(temp)
	assert(panel.current_job().ink.plan == 2)
	assert(panel.current_job().prompt.contains(Brief.Ink.Stage.light_direction(light)))
	assert(not panel.current_job().prompt.contains("Построй свет от одного источника."))
	var bad_light: Dictionary = panel.current_job().duplicate(true)
	bad_light.files[1].lighting.power2 = .95
	assert(not Brief.Ink.valid_job(panel.book.data,bad_light))
	assert(panel.current_job().files[2].eyes["Охра"].size()==2)
	assert(panel.current_job().prompt.contains(Brief.Ink.Guide.TITLE))
	var wrong_eyes: Dictionary = panel.current_job().duplicate(true)
	wrong_eyes.files[2].eyes["Охра"][0][0] += 5
	assert(not Brief.Ink.valid_job(panel.book.data,wrong_eyes))
	assert(panel.current_job().ink.relief and panel.current_job().prompt.contains(Brief.Ink.LIGHT_BREAK))
	var removed: Dictionary = panel.current_job().duplicate(true)
	removed.ink.erase("relief")
	assert(not Brief.Ink.valid_job(panel.book.data,removed))
	assert(panel.current_job().prompt.contains("Поплин") and panel.current_job().prompt.contains("3.25 см"))
	assert(Brief.new(root_dir).data.stages.start.actors[0].fabric.material == 1)
	assert(Brief.new(root_dir).data.stages.start.actors[0].fabric.garment == 2)
	assert(panel.current_job().prompt.contains("Спущенный капюшон"))
	assert(panel.current_job().files[2].reference_role == "ink_light")
	assert(panel.current_job().prompt.contains(Brief.Ink.light_note(panel.current_job().files[2].name)))
	panel.submit(temp+"/3.png")
	await process_frame
	var result := str(panel.current_result().id)
	assert(panel.ink_button.visible and not panel.ink_button.disabled)
	assert(not panel.book.review(result,true,"") and panel.book.error.contains("туши"))
	assert(not panel.book.confirm_ink(result,["ok"]))
	var dialog = panel.inspect_ink()
	await process_frame
	assert(dialog.size.x<=1070 and dialog.size.y<=590)
	dialog.commit()
	assert(dialog.visible and dialog.error.text != "")
	await check_planes(dialog)
	var probe = dialog.open_probe()
	await process_frame
	assert(probe.size.x <= 1070 and probe.size.y <= 590)
	probe.canvas.marks = [[12,12],[80,40]]
	probe.changed()
	assert(probe.guide_canvas != null)
	probe.guide_canvas.marks = [[210,170],[180,200]]
	probe.changed()
	assert(probe.value.text.contains("Схема"))
	probe.select_part(5)
	assert(probe.take_eyes.visible)
	probe.use_eyes(1)
	assert(probe.guide_canvas.marks.size()==2)
	await process_frame
	assert(probe.size.x <= 1070)
	probe.canvas.marks = [[28,20],[80,40]]
	probe.guide_canvas.marks = [[210,170],[280,200]]
	probe.changed()
	assert(probe.value.text.contains("пропорции") and probe.canvas.guide.is_empty())
	var old_frame: Image = probe.frame
	probe.frame = Image.create(1280,720,false,Image.FORMAT_RGBA8)
	probe.changed()
	assert(probe.canvas.guide.size()==2)
	assert(is_equal_approx(probe.canvas.guide[0][0],210.0*1280/probe.guide_image.get_width()))
	probe.select_part(0)
	assert(probe.canvas.guide.is_empty())
	probe.frame = old_frame
	probe.select_part(0)
	probe.confirmed.emit()
	probe.hide()
	assert(dialog.probes.has("Лицо") and dialog.guide_probes.has("Лицо"))
	for menu in dialog.controls:
		menu.select(1)
	dialog.controls[3].select(2)
	dialog.controls[5].select(3)
	var original: Dictionary = dialog.regions.duplicate(true)
	panel.notes.text = "draft"
	dialog.commit()
	await process_frame
	assert(panel.notes.text == "draft")
	assert(is_equal_approx(Brief.new(root_dir).data.results.back().ink_check.probes["Лицо"][1][1],40.0/120))
	assert(Brief.new(root_dir).data.results.back().ink_check.guide_probes.has("Лицо"))
	var pending := Brief.new(root_dir)
	var saved: Dictionary = pending.data.results.back().ink_check
	assert(same_regions(saved.regions,original) and saved.version == 1 and saved.candidate == result)
	assert(Proof.planes(page,saved.regions) == Proof.planes(page,original))
	assert(saved.marks == ["ok","ok","ok","fix","ok","hidden"])
	# Replacing one sample creates a new edition. Review stays on the job's pair.
	panel.set_ink_sample(a,0)
	panel.set_ink_sample(temp+"/2.png",1)
	panel.pin_ink()
	assert(panel.book.data.ink_active == 4)
	await check_reopen(panel,original)
	panel.switch_ink(1)
	for invalid_regions in [[],{"other":[0,0,1,1]},{"near":[0,0,1,1.1]},{"focus":[0,0,0,1]},
			{"far":[.1,.2,.3]},{"focus":[0,"0",1,1]},{"near":[0,0,NAN,1]},{"far":[0,.8,.9,.4]}]:
		var broken: Dictionary = panel.book.data.duplicate(true)
		broken.results.back().ink_check.regions = invalid_regions
		assert(not Brief.valid(broken))
	for key in ["candidate","frame","version","job"]:
		var broken: Dictionary = panel.book.data.duplicate(true)
		if key == "version":
			broken.results.back().ink_check.version = 2
		else:
			broken.results.back().ink_check[key] = "wrong"
		assert(not Brief.valid(broken))
	var wrong: Dictionary = panel.book.data.duplicate(true)
	wrong.results.back().ink_check.probes["Лицо"][0][0] = -1
	assert(not Brief.valid(wrong))
	assert(panel.accept_button.disabled and not panel.book.review(result,true,""))
	panel.retry_job(temp)
	var correction: Dictionary = panel.current_job()
	assert(correction.ink.exposure == 1)
	assert(correction.ink.plan == 2 and correction.prompt.contains(Brief.Ink.CHECKS[3]))
	assert(correction.ink_correction == Brief.Ink.FIX+Brief.Ink.CHECKS[3]+".")
	assert(correction.files.size()==6 and correction.files.back().view=="Исправляемый кадр")
	panel.submit(temp+"/3.png")
	assert(not panel.current_result().has("ink_check"))
	var invalid: Dictionary = panel.book.data.duplicate(true)
	invalid.results[-1].ink_check = invalid.results[-2].ink_check
	assert(not Brief.valid(invalid))
	var ok := ["ok","ok","ok","ok","ok","hidden"]
	var current := str(panel.current_result().id)
	assert(panel.book.confirm_ink(current,ok))
	var loaded := Brief.new(root_dir)
	assert(loaded.data.results.back().ink_check.marks == ok)
	assert(not loaded.data.results.back().ink_check.has("regions"))
	assert(not loaded.confirm_ink(current,ok,{},{},{"near":[0,0,2,1]}))
	assert(loaded.confirm_ink(current,ok,{},{},original))
	assert(loaded.confirm_ink(current,ok,{},{},{}))
	assert(not Brief.new(root_dir).data.results.back().ink_check.has("regions"))
	assert(loaded.confirm_ink(current,ok,{},{},original))
	assert(loaded.review(current,true,""))
	assert(not loaded.confirm_ink(current,ok))
	var locked = preload("res://editor/ink_dialog.gd").new(panel,loaded.data.results.back())
	panel.add_child(locked)
	locked.popup_centered(Vector2i(992,562))
	var frozen = locked.open_planes()
	await process_frame
	assert(frozen.sheet.read_only and not frozen.erase.visible)
	drag_region(frozen.sheet,Vector2(.1,.1),Vector2(.9,.9))
	frozen.clear_active()
	assert(same_regions(frozen.sheet.boxes,original))
	frozen.hide()
	locked.hide()
	await process_frame
	nodes.start.shot = {"back":Brief.asset(loaded.data.results.back())}
	var checked := projects.send(temp,"Checked",nodes,root_dir)
	assert(not checked.is_empty() and Brief.new(checked).data.results.back().state == "accepted")
	var received := projects.receive(checked+"/project.json")
	assert(not received.is_empty())
	var transferred := Brief.new(projects.folder_for(received))
	assert(same_regions(transferred.data.results.back().ink_check.regions,original))
	var prior: Dictionary = transferred.data.results[-2].ink_check
	assert(same_regions(prior.regions,saved.regions) and prior.version == 1 and prior.marks == saved.marks)
	await check_release(publisher,projects,received,temp,transferred.data.results.back())
	var missing := Brief.new(checked)
	assert(DirAccess.remove_absolute(missing.folder.path_join(pair[0])) == OK)
	assert(not missing.confirm_ink(result,ok))
	assert(not missing.review(result,true,""))
	panel.hide()
	studio.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS ink series")
	quit()
