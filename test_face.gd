extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Face = preload("res://editor/face.gd")
const Projects = preload("res://editor/projects.gd")
const Publisher = preload("res://editor/publisher.gd")
const POINTS = [[88,75],[112,75],[100,107]]
const TARGET = [[138,85],[162,85],[150,117]]

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for file in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for dir in DirAccess.get_directories_at(folder):
		clean(folder.path_join(dir))
	assert(DirAccess.remove_absolute(folder) == OK)

func draw_test(path: String, color: Color):
	var img := Image.create_empty(280,160,false,Image.FORMAT_RGBA8)
	img.fill(Color("212733"))
	img.fill_rect(Rect2i(68,39,65,75),color)
	for x in [88,112]:
		img.fill_rect(Rect2i(x-2,73,4,4),Color.BLACK)
	img.fill_rect(Rect2i(96,95,9,3),Color.WHITE)
	assert(img.save_png(path) == OK)

func click_points(dialog, marks: Array):
	var canvas = dialog.canvas
	for p in marks:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		event.position = canvas.placement()*Vector2(p[0],p[1])
		canvas._gui_input(event)
		event.pressed = false
		canvas._gui_input(event)
	assert(dialog.marks_ok and not dialog.approve.disabled)

func run():
	var temp := "user://faces-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var nodes := {"start":{"text":"X"}}
	var id := projects.create("Тест",nodes)
	var base := projects.folder_for(id)
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = temp+"/draft.json"
	editor.projects = projects
	root.add_child(editor)
	assert(editor.switch_project(id) == "")
	var panel = editor.show_characters()
	await process_frame
	var first := temp+"/first.png"
	var second := temp+"/second.png"
	var frame := temp+"/frame.png"
	draw_test(first,Color.GOLD)
	draw_test(second,Color.DARK_GREEN)
	draw_test(frame,Color.DARK_RED)
	var artwork := Image.load_from_file(first)
	for bad in [[],[[1,2],[5,4]],[[1,2],[1,2],[0,9]],[[3,4],[12,4],[9,1]],[[1,3],[9,2],[4,INF]],[[0,5],[8,5],[4,177]]]:
		assert(not Face.valid_marks(Face.record(artwork,bad)))
	var tilted := [[120,50],[152,74],[104,104]]
	var tr := Face.basis(tilted)*Face.basis(POINTS).affine_inverse()
	assert((tr*Vector2(88,75)).is_equal_approx(Vector2(120,50)))
	assert((tr*Vector2(112,75)).is_equal_approx(Vector2(152,74)))
	assert(Face.valid_marks(Face.record(artwork,tilted)))
	panel.fields.name.text = "Первый"
	panel.fields.look.text = "Школа"
	panel.fields.keep.text = "Линия подбородка"
	panel.fields.notes.text = "Личное"
	panel.attach(first)
	var dialog = panel.pin_face()
	await process_frame
	await process_frame
	assert(dialog.size.x <= 1070 and dialog.size.y <= 590)
	click_points(dialog,POINTS)
	await process_frame
	dialog.confirm()
	await process_frame
	panel.view.select(4)
	panel.attach(frame)
	panel.approve()
	assert(panel.book.data.looks.size() == 1)
	var old: Dictionary = panel.book.data.looks[0]
	var face: Dictionary = old.face
	assert(face.ref.file == old.refs[0].file and face.crop.file != face.ref.file)
	var crop := Image.load_from_file(panel.book.folder.path_join(face.crop.file))
	assert(crop.get_width() < artwork.get_width() and crop.get_width() >= 63)
	assert(not panel.book.approve(old,old.refs,old.character_id,old.look_id))
	panel.fields.keep.text = "Правка описания"
	panel.approve()
	assert(panel.book.data.looks[1].face == old.face and panel.book.data.looks[1].look_revision == 2)
	panel.new_look()
	assert(panel.face.is_empty())
	panel.fields.look.text = "Офис"
	panel.view.select(0)
	panel.attach(second)
	dialog = panel.pin_face()
	await process_frame
	click_points(dialog,POINTS)
	dialog.confirm()
	await process_frame
	panel.approve()
	var adult: Dictionary = panel.book.data.looks[2]
	assert(adult.character_id == old.character_id and old.look_id != adult.look_id)
	assert(adult.face.crop.file != old.face.crop.file)
	panel.tabs.current_tab = 2
	var stage_ref: Dictionary = panel.book.attach(frame,"Композиция")
	panel.receive_stage(stage_ref,{"actors":[{"color":0,"key":Brief.key(adult)}]})
	var staged: Dictionary = panel.book.build(id,"start","У окна",panel.cast,panel.extras)
	assert(staged.cast[0].face == adult.face.crop.file and staged.prompt.contains("Охра — персонаж №1"))
	panel.clear_stage()
	var duplicate: Dictionary = panel.book.approve(old,old.refs,"","",old.face)
	assert(not duplicate.is_empty())
	var both := [{"key":Brief.key(old),"direction":"A","outfit":""},{"key":Brief.key(duplicate),"direction":"B","outfit":""}]
	assert(panel.book.build(id,"start","X",both).is_empty())
	panel.choices.select(0)
	panel.fill_picker(0)
	panel.ref_picker.deselect_all()
	panel.ref_picker.select(1)
	panel.direction.text = "Слева"
	panel.add_role()
	panel.choices.select(2)
	panel.fill_picker(2)
	panel.direction.text = "Справа"
	panel.add_role()
	panel.goal.text = "Стыковка"
	panel.export_task(temp)
	assert(panel.output and panel.tabs.current_tab == 3)
	var job: Dictionary = Projects.Storage.read(panel.output+"/manifest.json")
	assert(job.cast[0].face == face.crop.file and job.cast[0].look_revision == 1)
	assert(job.cast[0].primary_reference == job.files[0].name and job.files[0].reference_role == "primary_face")
	assert(job.cast[1].primary_reference == job.files[2].name)
	assert(job.cast[1].face == adult.face.crop.file and job.files.size() == 3)
	assert(job.prompt.contains("Главный портрет №1") and job.prompt.contains("Главный портрет №2"))
	assert(not job.prompt.contains("Личное") and job.prompt.contains("Линия подбородка"))
	assert(FileAccess.get_sha256(panel.output.path_join(job.files[0].name)) == face.crop.file.get_basename())
	var unbound: Dictionary = panel.book.data.duplicate(true)
	unbound.jobs[0].files.remove_at(2)
	assert(not Brief.valid(unbound))
	unbound = panel.book.data.duplicate(true)
	unbound.jobs[0].cast[0].face = adult.face.crop.file
	assert(not Brief.valid(unbound))
	panel.submit(frame)
	var raw: Dictionary = panel.book.data.results.front()
	assert(panel.role_mark.disabled and panel.accept_button.disabled)
	panel.mark_role(true)
	assert(panel.reviewed_slots.is_empty())
	assert(not panel.book.review(raw.id,true,""))
	assert(not panel.book.confirm_face(raw.id,1,[]))
	dialog = panel.check_face()
	await process_frame
	await process_frame
	assert(dialog.size.x <= 1070 and dialog.size.y <= 590)
	click_points(dialog,TARGET)
	await process_frame
	dialog.imprint()
	await process_frame
	assert(panel.book.data.results.size() == 2)
	var copy: Dictionary = panel.book.data.results.back()
	assert(copy.parent == raw.id and copy.state == "pending" and copy.file != raw.file)
	var changed := Image.load_from_file(panel.book.folder.path_join(copy.file))
	var original := Image.load_from_file(frame)
	assert(changed.get_size() == original.get_size() and panel.book.intact(raw.file))
	assert(changed.get_pixel(150,90) == artwork.get_pixel(100,80))
	assert(changed.get_pixel(138,85) == Color.BLACK)
	# Brow tail, inner mouth and the optional preserved smile.
	assert(changed.get_pixel(133,76) == artwork.get_pixel(83,66))
	assert(changed.get_pixel(150,106) == Color.WHITE)
	var smile := Face.imprint(artwork,Face.record(artwork,POINTS),original,Face.record(original,TARGET),true)
	assert(smile.get_pixel(150,106) == original.get_pixel(150,106))
	assert(smile.get_pixel(138,85) == Color.BLACK)
	var rotated := Face.imprint(artwork,Face.record(artwork,POINTS),original,Face.record(original,tilted))
	assert(rotated.get_pixel(120,50) == Color.BLACK and rotated.get_pixel(152,74) == Color.BLACK)
	for y in changed.get_height():
		for x in changed.get_width():
			if x < 126 or x > 174 or y < 66 or y > 117:
				assert(changed.get_pixel(x,y) == original.get_pixel(x,y))
	dialog = panel.check_face()
	await process_frame
	assert(dialog.slot == 1 and dialog.marks_ok)
	dialog.confirm()
	await process_frame
	assert(panel.role_progress.text == "Сверено: 1 / 2" and panel.accept_button.disabled)
	assert(not panel.book.review(copy.id,true,""))
	panel.hide()
	await process_frame
	panel = editor.show_characters()
	panel.tabs.current_tab = 3
	dialog = panel.check_face()
	await process_frame
	assert(dialog.slot == 2)
	dialog.method.select(1)
	dialog.refresh()
	dialog.confirm()
	await process_frame
	assert(not panel.accept_button.disabled and panel.role_progress.text == "Сверено: 2 / 2")
	panel.notes.text = "Оба проверены"
	panel.request_accept()
	assert(panel.current_result().state == "accepted")
	var edited: Dictionary = panel.book.data.duplicate(true)
	edited.results.back().checks["2"].status = "hidden"
	assert(not panel.book.save(edited))
	assert(not panel.book.confirm_face(copy.id,2,[],"hidden"))
	var broken: Dictionary = panel.book.data.duplicate(true)
	broken.results.back().checks.erase("2")
	assert(not Brief.valid(broken))
	panel.results.select(0)
	panel.show_result(0)
	dialog = panel.check_face()
	await process_frame
	dialog.notes.text = "Вернуть переносицу"
	dialog.correction()
	await process_frame
	panel.retry_job(temp)
	var retry: Dictionary = panel.book.data.jobs.back()
	assert(retry.id != job.id and retry.cast[0].face == face.crop.file and retry.prompt.contains("Вернуть переносицу"))
	assert(retry.files.back().file == raw.file and retry.prompt.contains(job.files[0].name))
	var handoff := projects.send(temp,"Копия",nodes,base)
	var received := projects.receive(handoff+"/project.json")
	var book := Brief.new(projects.folder_for(received))
	assert(book.intact(face.crop.file) and book.data.results.back().checks.size() == 2)
	assert(book.confirm_face(raw.id,1,[],"hidden"))
	assert(not book.review(raw.id,true,"Не проверен второй"))
	assert(book.review(raw.id,false,"Вернуть на доработку"))
	assert(book.data.results.back().state == "accepted")
	var release := Publisher.new()
	release.template = temp+"/template"
	assert(DirAccess.make_dir_absolute(release.template) == OK)
	for file in Publisher.FILES:
		assert(Projects.Storage.write(release.template.path_join(file),{"fixture":true}))
	nodes.start.shot = {"back":Brief.asset(copy)}
	var folder := release.publish(temp,projects,id,nodes)+"/novel"
	assert(DirAccess.get_directories_at(folder) == PackedStringArray(["art"]))
	assert(DirAccess.get_files_at(folder+"/art") == PackedStringArray([Brief.asset(copy)]))
	assert(not FileAccess.get_file_as_string(folder+"/story.json").contains(face.crop.file))
	var missing := book.folder.path_join(face.crop.file)
	assert(DirAccess.remove_absolute(missing) == OK)
	assert(book.face_input(raw.id,1).is_empty())
	var new_job := retry.duplicate(true)
	new_job.id = Brief.uid()
	assert(book.export_job(temp,new_job).is_empty())
	assert(not projects.send(temp,"Повреждён",nodes,book.root))
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS portrait continuity")
	quit()
