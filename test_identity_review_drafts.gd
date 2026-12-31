extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Projects = preload("res://editor/projects.gd")
const Face = preload("res://editor/face.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for file in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for dir in DirAccess.get_directories_at(folder):
		clean(folder.path_join(dir))
	assert(DirAccess.remove_absolute(folder) == OK)

func run():
	var temp := "user://identity-drafts-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var id := projects.create("Проверка",{"start":{"text":"X"}})
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.projects = projects
	editor.path = temp+"/draft.json"
	root.add_child(editor)
	assert(editor.switch_project(id) == "")
	var panel = editor.show_characters()
	await process_frame
	var path := temp+"/portrait.png"
	var art := Image.create_empty(160,160,false,Image.FORMAT_RGBA8)
	art.fill(Color.GRAY)
	assert(art.save_png(path)==OK)
	panel.fields.name.text = "Герой"
	panel.fields.look.text = "Основной"
	panel.fields.keep.text = "Форма глаз"
	panel.attach(path)
	panel.face = Face.record(art,[[60,60],[100,60],[80,105]])
	panel.face.ref = panel.refs[0]
	panel.approve()
	assert(panel.book.data.looks.size() == 1)
	panel.direction.text = "Справа"
	panel.add_role()
	panel.goal.text = "Сцена"
	panel.export_task(temp)
	panel.submit(path)
	var first_id: String = panel.current_result().id
	panel.notes.text = "Лицо №1: вернуть форму века"
	panel.submit(path)
	assert(panel.notes.text.is_empty())
	panel.notes.text = "Другая проба: не менять свет"
	panel.show_result(0)
	assert(panel.current_result().id == first_id and panel.notes.text == "Лицо №1: вернуть форму века")
	panel.show_result(1)
	assert(panel.notes.text == "Другая проба: не менять свет")
	panel.show_result(0)
	panel.show_result(0)
	assert(panel.notes.text == "Лицо №1: вернуть форму века")
	# Hidden is an intentional decision, not a successful visual comparison.
	assert(panel.book.confirm_face(first_id,1,[],"hidden"))
	panel.fill_results()
	panel.show_result(0)
	assert(panel.role_progress.text.contains("скрыто: 1"))
	assert(panel.role_context.tooltip_text.contains("сходство не оценивалось"))
	assert(not panel.accept_button.disabled and panel.notes.text == "Лицо №1: вернуть форму века")
	panel.retry_job(temp)
	assert(panel.prompt.text.contains("вернуть форму века") and not panel.prompt.text.contains("не менять свет"))
	panel.show_job(0)
	panel.show_result(0)
	assert(panel.notes.text == "Лицо №1: вернуть форму века")
	panel.decide(false)
	assert(panel.book.data.results.front().notes == "Лицо №1: вернуть форму века")
	assert(not panel.notes.editable)
	assert(not panel.draft_notes.has(first_id))
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS identity review correction drafts and hidden decisions")
	quit()
