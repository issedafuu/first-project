extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Projects = preload("res://editor/projects.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for file in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for dir in DirAccess.get_directories_at(folder):
		clean(folder.path_join(dir))
	assert(DirAccess.remove_absolute(folder) == OK)

func image_at(temp: String, name: String, color: Color) -> String:
	var path := temp.path_join(name+".png")
	var image := Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	image.fill(color)
	assert(image.save_png(path) == OK)
	return path

func run():
	var temp := "user://identity-review-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var id := projects.create("Проверка",{"start":{"text":"X"}})
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = temp+"/draft.json"
	editor.projects = projects
	root.add_child(editor)
	assert(editor.switch_project(id) == "")
	var panel = editor.show_characters()
	await process_frame
	assert(panel.accept_button.disabled and panel.role_mark.disabled and panel.reject_button.disabled)
	var first := image_at(temp,"first",Color.BLUE)
	var profile := image_at(temp,"profile",Color.AQUA)
	var later := image_at(temp,"later",Color.GOLD)
	var other := image_at(temp,"other",Color.GREEN)
	panel.fields.name.text = "Первый"
	panel.fields.keep.text = "Синий контур"
	panel.fields.look.text = "Основной"
	panel.attach(first)
	panel.view.select(3) # profile
	panel.attach(profile)
	panel.approve()
	var old: Dictionary = panel.book.data.looks[0]
	panel.attach(later)
	panel.approve()
	panel.reset()
	panel.fields.name.text = "Второй"
	panel.fields.keep.text = "Зелёный контур"
	panel.fields.look.text = "Основной"
	panel.attach(other)
	panel.approve()
	panel.style_text.text = "Технические фигуры"
	panel.save_style(first)
	for i in [0,2]:
		panel.choices.select(i)
		panel.fill_picker(i)
		panel.ref_picker.deselect_all()
		panel.ref_picker.select(0)
		panel.direction.text = "Фигура %d" % i
		panel.add_role()
	panel.goal.text = "Проверить две фигуры"
	panel.export_task(temp)
	assert(panel.original.item_count == 4) # style + two sent refs + one supplemental old ref
	assert(panel.review_files[-1].file == old.refs[1].file)
	assert(panel.review_files[-1].name == "доп. эталон")
	assert(panel.role_context.text.contains("Первый") and panel.role_context.text.contains("v1"))
	assert(panel.role_mark.disabled)
	panel.submit(first)
	panel.show_reference(0) # style cannot satisfy role confirmation
	assert(panel.role_mark.disabled)
	panel.mark_role(true)
	assert(panel.accept_button.disabled and panel.reviewed_slots.is_empty())
	panel.show_reference(panel.review_files.size()-1)
	assert(not panel.role_mark.disabled and panel.role_context.text.contains("Синий контур"))
	panel.mark_role(true)
	assert(panel.accept_button.disabled and panel.role_progress.text == "Сверено: 1 / 2")
	panel.request_accept()
	assert(panel.book.data.results[0].state == "pending")
	panel.next_role()
	assert(panel.selected_slot() == 2 and panel.role_context.text.contains("Второй"))
	panel.mark_role(true)
	assert(not panel.accept_button.disabled)
	panel.submit(other)
	assert(panel.reviewed_slots.is_empty() and panel.accept_button.disabled)
	panel.show_result(0)
	assert(panel.reviewed_slots.size()==2 and not panel.accept_button.disabled)
	panel.notes.text = "Не тот профиль"
	panel.decide(false)
	assert(panel.reject_button.disabled and panel.accept_button.disabled)
	assert(panel.book.data.results[0].notes == "Не тот профиль")
	panel.retry_job(temp)
	assert(panel.reviewed_slots.is_empty() and panel.accept_button.disabled)
	assert(panel.prompt.text.contains("Не тот профиль"))
	panel.submit(later)
	assert(panel.selected_slot() == 1)
	panel.mark_role(true)
	panel.next_role()
	panel.mark_role(true)
	assert(not panel.accept_button.disabled)
	panel.request_accept()
	assert(panel.book.data.results[-1].state == "accepted")
	assert(panel.accept_button.disabled and panel.reject_button.disabled and panel.role_mark.disabled)
	assert(editor.doc.nodes == {"start":{"text":"X"}})
	await process_frame
	assert(panel.size.x <= 1070 and panel.size.y <= 590)
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS identity review gates, revisions and candidate isolation")
	quit()
