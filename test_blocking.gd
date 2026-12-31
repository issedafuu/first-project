extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Projects = preload("res://editor/projects.gd")
const Model = preload("res://editor/blocking.gd")
const Renderer = preload("res://editor/blocking_render.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for file in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for dir in DirAccess.get_directories_at(folder):
		clean(folder.path_join(dir))
	assert(DirAccess.remove_absolute(folder) == OK)

func geometry():
	var renderer := Renderer.new()
	for i in Model.SETS.size():
		var state := Model.preset(i)
		assert(Model.valid(state,{}))
		var image := renderer.render(state,160)
		assert(image.get_size() == Vector2i(160,90))
		assert(image.get_pixel(80,45) != image.get_pixel(0,0))
	var stage := Model.fresh()
	var a: Dictionary = stage.actors[0]
	var frames := []
	for i in Model.POSES.size():
		Model.pose(a,i)
		var pixels := renderer.render(stage,160).get_data()
		assert(not frames.has(pixels))
		frames.append(pixels)
	stage.view.azimuth = 80
	assert(frames[-1] != renderer.render(stage,160).get_data())
	# Compare the actual projected marks in the school and office close-ups.
	for i in [1,2]:
		stage = Model.preset(i)
		a = stage.actors[0]
		a.height = 1.53 if i == 1 else 1.92
		a.nod = -15 if i == 1 else 16
		Model.focus(stage,0,true)
		assert(Model.valid(stage,{}))
		var closeup := renderer.render(stage,320)
		for side in [-1,1]:
			var mark := Model.head_center(a)+Model.head_axes(a)*Vector3(0.041*side,0.005,0.104)
			var screen := renderer.project(renderer.camera*renderer.local*mark)
			assert(absf(screen.x-(160+side*69.35)) < 0.1 and absf(screen.y-90) < 0.1)
			var eye := closeup.get_pixel(roundi(screen.x),90)
			var brow := closeup.get_pixel(roundi(screen.x),70)
			assert(eye.r+0.12 < brow.r)
	var pair := Model.preset(3)
	var before := renderer.render(pair,160).get_data()
	pair.actors.reverse()
	assert(before == renderer.render(pair,160).get_data())
	pair.actors[0].color = pair.actors[1].color
	assert(not Model.valid(pair,{}))
	stage.view.fov = NAN
	assert(not Model.valid(stage,{}))

func check_return_view(stage):
	var renderer := Renderer.new()
	stage.apply_set(1)
	stage.add_actor()
	stage.select_actor(0)
	stage.sliders.orbit.value = -63
	stage.sliders.roll.value = 9
	var master: Dictionary = stage.state.view.duplicate()
	var pixels := renderer.render(stage.state,320).get_data()
	assert(stage.return_view_button.disabled)
	stage.focus(true)
	assert(not stage.return_view_button.disabled)
	assert(renderer.render(stage.state,320).get_data() != pixels)
	stage.select_actor(1)
	stage.focus(false)
	stage.focus(true)
	stage.return_view_button.pressed.emit()
	assert(stage.return_view_button.disabled and stage.state.view == master)
	assert(renderer.render(stage.state,320).get_data() == pixels)

	# Return only the lens/transform. Direction and pose edits made in close-up survive.
	stage.focus(false)
	stage.sliders.azimuth.value = 82
	stage.sliders.nod.value = -12
	stage.return_view_button.pressed.emit()
	master.azimuth = 82.0
	assert(stage.state.view == master and stage.state.actors[1].nod == -12)
	stage.focus(true)
	stage.wide()
	assert(stage.return_view_button.disabled and stage.state.view.orbit == Model.VIEW.orbit[4])
	stage.focus(true)
	stage.apply_set(2)
	assert(stage.return_view_button.disabled)
	stage.focus(false)
	stage.restore()
	assert(stage.return_view_button.disabled and stage.state.set_id == 1)

func run():
	geometry()
	var temp := "user://blocking-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var nodes := {"start":{"text":"X"},"next":{"text":"Y"}}
	var id := projects.create("Кадр",nodes)
	var base := projects.folder_for(id)
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = temp+"/draft.json"
	editor.projects = projects
	root.add_child(editor)
	assert(editor.switch_project(id) == "")
	var panel = editor.show_characters()
	panel.tabs.current_tab = 2
	var stage = panel.open_blocking()
	await process_frame
	await process_frame
	assert(stage.visible and stage.size.x <= 1070 and stage.size.y <= 590)
	check_return_view(stage)
	stage.apply_set(1)
	stage.apply_set(2)
	stage.restore()
	assert(stage.state.set_id == 1)
	stage.add_actor()
	stage.change_color(0)
	assert(stage.state.actors[0].color == 1)
	stage.remove_actor()
	stage.focus(true)
	assert(stage.save_stage())
	for i in 6:
		stage.add_actor()
	assert(stage.state.actors.size() == Model.MAX_ACTORS and Model.valid(stage.state,{}))
	stage.apply_set(1)
	stage.wide()
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	stage.orbit(wheel)
	assert(stage.state.view.distance < 3.8)
	stage.sliders.nod.value = 11
	assert(stage.state.actors[0].nod == 11)
	assert(stage.save_stage())
	var copy := projects.send(temp,"Без рисунков",nodes,base)
	assert(copy and Brief.new(copy).data.stages.start.actors[0].nod == 11)
	var first: String = stage.export_png(temp)
	var image := Image.load_from_file(first)
	assert(image.get_size() == Vector2i(1280,720))
	var deadline := Time.get_ticks_msec()+4000
	while not stage.preview.texture and Time.get_ticks_msec() < deadline:
		await process_frame
	assert(stage.preview.texture != null)
	stage.hide()
	await process_frame
	panel.hide()
	await process_frame
	panel = editor.show_characters()
	stage = panel.open_blocking()
	assert(stage.state.actors[0].nod == 11 and stage.return_view_button.disabled)
	assert(Renderer.new().render(stage.state,1280).get_data() == image.get_data())
	var broken: Dictionary = panel.book.data.duplicate(true)
	broken.stages.start.actors[0].key = "unknown"
	assert(not Brief.valid(broken))
	broken.stages.start = Model.preset(1)
	broken.stages.start.view.distance = -1
	assert(not Brief.valid(broken))
	stage.hide()
	await process_frame
	for who in ["Джимми","Друг"]:
		panel.reset()
		panel.fields.name.text = who
		panel.fields.look.text = "Офис"
		panel.fields.keep.text = "Глаза"
		panel.fields.notes.text = "Скрыто"
		panel.attach(first)
		panel.approve()
	panel.tabs.current_tab = 2
	panel.choices.select(0)
	panel.fill_picker(0)
	panel.direction.text = "У стола"
	panel.outfit.text = "Рубашка"
	panel.add_role()
	panel.add_extra(first)
	stage = panel.open_blocking()
	stage.apply_set(3)
	stage.bind_look(1)
	stage.select_actor(1)
	stage.bind_look(2)
	stage.send()
	await process_frame
	assert(panel.cast.size() == 2 and panel.extras.size() == 2)
	stage = panel.open_blocking()
	stage.select_actor(1)
	stage.sliders.head.value = -12
	stage.send()
	await process_frame
	assert(panel.cast.size() == 2 and panel.extras.size() == 2)
	assert(panel.book.build(id,"start","X",[panel.cast[0]],panel.extras).is_empty())
	panel.goal.text = "Разговор"
	panel.export_task(temp)
	assert(panel.output)
	var job = Projects.Storage.read(panel.output+"/manifest.json")
	assert(job.scene == "start" and job.files.size() == 4)
	assert(job.prompt.contains("Бирюзовый — персонаж №2") and job.prompt.contains("Охра — персонаж №1"))
	assert(job.prompt.contains("Рубашка") and not job.prompt.contains("Скрыто"))
	var ref: Dictionary = job.files[-1]
	assert(ref.view == "Композиция" and FileAccess.get_sha256(panel.output.path_join(ref.name)) == ref.sha256)
	var sent := projects.send(temp,"С рисунками",nodes,base)
	var received := projects.receive(sent+"/project.json")
	var other := Brief.new(projects.folder_for(received))
	assert(other.intact(ref.file) and other.data.stages.start.actors[1].head == -12)
	panel.attachments.select(1)
	panel.remove_entry(panel.attachments,panel.extras)
	assert(panel.cast.size() == 1 and panel.extras.size() == 1 and panel.cast[0].outfit == "Рубашка")
	assert(editor.doc.nodes == nodes)
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS blocking workflow")
	quit()
