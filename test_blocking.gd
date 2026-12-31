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
	# Neutral v1 saves have no face field; explicit defaults must render identically.
	stage = Model.fresh()
	a = stage.actors[0]
	assert(not a.has("face") and Model.valid(stage,{}))
	Model.focus(stage,0)
	var neutral := renderer.render(stage,160).get_data()
	a.face = Model.defaults(Model.FACE)
	assert(neutral == renderer.render(stage,160).get_data())
	# Adjustable proportions are retained across pose changes and rendered angles.
	a.face.merge({"face_width":1.12,"face_length":0.92,"jaw_width":0.79,"eye_spacing":1.17,"nose_projection":1.22},true)
	var proportions: Dictionary = a.face.duplicate(true)
	for angle in [0.0,45.0,90.0,-45.0,-90.0]:
		Model.focus(stage,0,false,angle)
		assert(Model.valid(stage,{}))
		var shaped := renderer.render(stage,160).get_data()
		var legacy := stage.duplicate(true)
		legacy.actors[0].erase("face")
		assert(shaped != renderer.render(legacy,160).get_data())
	Model.pose(a,1)
	assert(a.face == proportions)
	# Eye montage aligns independently of morphology and posture.
	for spacing in [0.8,1.2]:
		a.face.eye_spacing = spacing
		a.head = 24
		a.nod = -15
		Model.focus(stage,0,true)
		var closeup := renderer.render(stage,320)
		for side in [-1,1]:
			var mark := Model.head_center(a)+Model.head_axes(a)*Model.eye_offset(a,side)
			var screen := renderer.project(renderer.camera*renderer.local*mark)
			assert(absf(screen.x-(160+side*69.35)) < 0.1 and absf(screen.y-90) < 0.1)
			var eye := closeup.get_pixel(roundi(screen.x),90)
			var brow := closeup.get_pixel(roundi(screen.x),70)
			assert(eye.r+0.12 < brow.r)
	a.face.eye_spacing = NAN
	assert(not Model.valid(stage,{}))
	a.face = proportions
	a.face.erase("jaw_width")
	assert(not Model.valid(stage,{}))
	a.erase("face")
	assert(Model.valid(stage,{}))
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
	for angle in [45.0,90.0]:
		stage.face_angle(angle)
		assert(not stage.return_view_button.disabled and not stage.eye_button.button_pressed)
		stage.return_view()
		assert(stage.state.view == master)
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

# Eye match cuts must remain aligned while editing the selected mannequin.
func check_live_match(stage):
	stage.apply_set(0)
	stage.eye_button.button_pressed = true
	stage.eye_button.pressed.emit()
	assert(stage.eye_button.button_pressed and stage.following_eyes)
	var render := Renderer.new()
	for change in [["eye_spacing",1.20],["height",1.50],["nod",21],["head",-35],["z",0.30]]:
		stage.sliders[change[0]].value = change[1]
		render.render(stage.state,320)
		var a: Dictionary = stage.state.actors[0]
		for side in [-1,1]:
			var point := Model.head_center(a)+Model.head_axes(a)*Model.eye_offset(a,side)
			var screen := render.project(render.camera*render.local*point)
			var target := Vector3(160+side*69.35,90,screen.z)
			if screen.distance_to(target) >= 0.1:
				printerr("eye anchor drift after ",change[0],": ",screen.distance_to(target)," pixels")
				quit(1)
				return
	stage.eye_button.button_pressed = false
	stage.eye_button.pressed.emit()
	var released: Dictionary = stage.state.view.duplicate()
	stage.sliders.height.value = 1.8
	assert(stage.state.view == released)
	stage.focus(true)
	stage.sliders.roll.value = 11
	assert(not stage.eye_button.button_pressed)
	var manual: Dictionary = stage.state.view.duplicate()
	stage.sliders.eye_spacing.value = 0.85
	assert(stage.state.view == manual)
	stage.focus(true)
	stage.select_actor(0)
	assert(not stage.eye_button.button_pressed)
	stage.focus(true)
	stage.return_view()
	assert(not stage.eye_button.button_pressed and stage.state.view == Model.preset(0).view)
	stage.apply_set(0)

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
	check_live_match(stage)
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
	stage.sliders.eye_spacing.value = 1.15
	stage.sliders.jaw_width.value = 0.88
	assert(stage.state.actors[0].nod == 11)
	assert(is_equal_approx(stage.state.actors[0].face.eye_spacing,1.15))
	stage.face_angle(45.0)
	assert(stage.save_stage())
	var copy := projects.send(temp,"Без рисунков",nodes,base)
	assert(copy and Brief.new(copy).data.stages.start.actors[0].nod == 11)
	assert(is_equal_approx(Brief.new(copy).data.stages.start.actors[0].face.eye_spacing,1.15))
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
	assert(is_equal_approx(stage.sliders.eye_spacing.value,1.15))
	assert(not stage.reuse_face())
	assert(Renderer.new().render(stage.state,1280).get_data() == image.get_data())
	var broken: Dictionary = panel.book.data.duplicate(true)
	broken.stages.start.actors[0].key = "unknown"
	assert(not Brief.valid(broken))
	broken.stages.start = Model.preset(1)
	broken.stages.start.view.distance = -1
	assert(not Brief.valid(broken))
	stage.reset_face()
	assert(not stage.state.actors[0].has("face"))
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
	stage.sliders.face_width.value = 1.1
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
	await process_frame
	editor.doc.selected = "next"
	panel = editor.show_characters()
	stage = panel.open_blocking()
	assert(stage.saved_scenes().keys() == ["start"])
	stage.face_angle(90.0)
	assert(not stage.return_view_button.disabled)
	var picker = stage.choose_stage()
	await process_frame
	assert(picker.results.item_count == 1)
	picker.confirmed.emit()
	picker.hide()
	assert(stage.return_view_button.disabled and not stage.eye_button.button_pressed)
	assert(stage.state.actors.size() == 2 and stage.state.actors[1].head == -12)
	assert(is_equal_approx(stage.state.actors[1].face.face_width,1.1))
	stage.restore()
	assert(stage.state.actors.size() == 1)
	stage.copy_stage("start")
	stage.select_actor(1)
	stage.sliders.head.value = 25
	assert(stage.save_stage())
	assert(panel.book.data.stages.start.actors[1].head == -12)
	assert(panel.book.data.stages.next.actors[1].head == 25)
	stage.reset_face()
	assert(stage.reuse_face())
	assert(is_equal_approx(stage.state.actors[1].face.face_width,1.1))
	stage.sliders.face_width.value = 0.9
	assert(stage.save_stage())
	stage.reset_face()
	assert(not stage.reuse_face()) # Two saved shapes for the same look.
	assert(not stage.state.actors[1].has("face"))
	stage.sliders.face_width.value = 0.88
	stage.bind_look(1)
	assert(not stage.state.actors[1].has("face"))
	assert(panel.book.data.stages.start.actors[0].key == panel.book.data.stages.next.actors[0].key)
	assert(panel.book.data.stages.start.view == panel.book.data.stages.next.view)
	assert(editor.doc.nodes == nodes)
	stage.hide()
	await process_frame
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS blocking workflow")
	quit()
