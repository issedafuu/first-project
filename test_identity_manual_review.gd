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

func make_image(folder: String, name: String, color: Color) -> String:
	var path := folder.path_join(name+".png")
	var image := Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	image.fill(color)
	assert(image.save_png(path)==OK)
	return path

func run():
	var temp := "user://identity-manual-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.projects = projects
	editor.path = temp+"/draft.json"
	root.add_child(editor)
	assert(editor.switch_project(projects.create("Проба",{"start":{"text":"X"}})) == "")
	var panel = editor.show_characters()
	await process_frame
	var first := make_image(temp,"first",Color.BLUE)
	var angle := make_image(temp,"angle",Color.GREEN)
	var candidate_a := make_image(temp,"candidate_a",Color.GOLD)
	var candidate_b := make_image(temp,"candidate_b",Color.RED)
	panel.fields.name.text = "Герой"
	panel.fields.look.text = "Основной"
	panel.fields.keep.text = "Контур"
	panel.attach(first)
	panel.view.select(3)
	panel.attach(angle)
	panel.approve()
	panel.direction.text = "Справа"
	panel.add_role()
	panel.goal.text = "Проба"
	panel.export_task(temp)
	panel.submit(candidate_a)
	var a: Dictionary = panel.current_result()
	panel.show_reference(1)
	panel.mark_role(true)
	assert(not panel.accept_button.disabled)
	panel.submit(candidate_b)
	assert(panel.reviewed_slots.is_empty())
	panel.show_result(0)
	assert(not panel.accept_button.disabled and panel.role_mark.button_pressed)
	panel.retry_job(temp)
	panel.show_job(0)
	panel.show_result(0)
	assert(not panel.accept_button.disabled)
	# The exact reference used to mark the role is removed; surviving alternate
	# angles cannot preserve the old manual decision.
	var ref_path: String = panel.book.folder.path_join(panel.review_files[1].file)
	assert(DirAccess.remove_absolute(ref_path)==OK)
	panel.show_reference(0)
	assert(panel.accept_button.disabled and panel.reviewed_slots.is_empty())
	assert(DirAccess.copy_absolute(angle,ref_path)==OK)
	panel.show_reference(1)
	assert(panel.accept_button.disabled and not panel.role_mark.button_pressed)
	panel.mark_role(true)
	assert(not panel.accept_button.disabled)
	# Recheck bytes again on click, even if the cached preview is visible.
	var candidate_path: String = panel.book.folder.path_join(a.file)
	assert(DirAccess.remove_absolute(candidate_path)==OK)
	panel.request_accept()
	assert(panel.current_result().state=="pending" and panel.reviewed_slots.is_empty() and panel.accept_button.disabled)
	assert(DirAccess.copy_absolute(candidate_a,candidate_path)==OK)
	panel.show_result(0)
	assert(panel.accept_button.disabled)
	panel.mark_role(true)
	assert(not panel.accept_button.disabled)
	panel.decide(false)
	assert(not panel.draft_marks.has(a.id) and panel.accept_button.disabled)
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS identity manual review restoration and integrity")
	quit()
