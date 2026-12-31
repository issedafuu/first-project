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
	var image := Image.create_empty(160,160,false,Image.FORMAT_RGBA8)
	image.fill(color)
	assert(image.save_png(path)==OK)
	return path

func mark(dialog, label: String, point: Vector2, hidden := false):
	dialog.new_mark()
	dialog.mark_name.text = label
	dialog.set_point(point)
	dialog.save_mark(hidden)

func select_label(dialog, label: String):
	for i in dialog.mark_list.item_count:
		if dialog.mark_list.get_item_metadata(i) == label:
			dialog.select_mark(i)
			return
	assert(false)

func run():
	var temp := "user://multi-calibration-ui-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.projects = projects
	editor.path = temp+"/draft.json"
	root.add_child(editor)
	assert(editor.switch_project(projects.create("Проба",{"start":{"text":"X"}})) == "")
	var panel = editor.show_characters()
	await process_frame
	panel.fields.name.text = "Герой"
	panel.fields.look.text = "Основной"
	panel.fields.keep.text = "Контур"
	panel.attach(make_image(temp,"front",Color.GOLD))
	panel.view.select(3)
	panel.attach(make_image(temp,"side",Color.GREEN))
	panel.attach(make_image(temp,"near_side",Color.BLUE))
	panel.images.select(0)
	var dialog = panel.edit_multiview()
	await process_frame
	dialog.yaw.value = 0
	dialog.register_view()
	assert(dialog.calibration_button.disabled)
	mark(dialog,"Начало",Vector2(80,40))
	mark(dialog,"Масштаб",Vector2(80,120))
	mark(dialog,"Родинка",Vector2(100,75))
	assert(not dialog.calibration_button.disabled)
	dialog.select_reference(1)
	dialog.yaw.value = 60
	dialog.register_view()
	mark(dialog,"Начало",Vector2(80,40))
	mark(dialog,"Масштаб",Vector2(80,120))
	mark(dialog,"Родинка",Vector2(90,75))
	mark(dialog,"Шрам",Vector2.ZERO,true)
	assert(not dialog.set_calibration("Начало","Начало"))
	assert(not dialog.set_calibration("Начало","Нет"))
	assert(dialog.set_calibration("Начало","Масштаб"))
	assert(dialog.draft.calibration == {"origin":"Начало","scale":"Масштаб"})
	var report: String = dialog.calibration_text()
	assert(report.contains("Пригодных ракурсов: 2") and report.contains("RMS") and report.contains("не оценка узнаваемости"))
	assert(report.contains("Родинка") and report.contains("не проверено третьим"))
	# Three observations do not necessarily provide angular redundancy.
	dialog.select_reference(2)
	dialog.yaw.value = 60.5
	dialog.register_view()
	mark(dialog,"Начало",Vector2(80,40))
	mark(dialog,"Масштаб",Vector2(80,120))
	mark(dialog,"Родинка",Vector2(90,75))
	assert(dialog.calibration_text().contains("угловой избыточности недостаточно"))
	dialog.remove_view()
	dialog.select_reference(1)
	assert(not panel.multiview.has("calibration")) # still nested draft
	var calibration = dialog.open_calibration()
	await process_frame
	await process_frame
	assert(dialog.size.x <= 1070 and dialog.size.y <= 590 and calibration.size.x <= 1070 and calibration.size.y <= 590)
	calibration.hide()
	await process_frame
	dialog.apply()
	await process_frame
	panel.approve()
	assert(panel.book.data.looks.size()==1)
	assert(panel.book.data.looks[0].multiview.calibration.origin == "Начало")
	panel.images.select(1)
	dialog = panel.edit_multiview()
	await process_frame
	select_label(dialog,"Масштаб")
	dialog.delete_mark() # still exists in front
	assert(not dialog.selected_view().marks.has("Масштаб"))
	dialog.select_reference(0)
	select_label(dialog,"Масштаб")
	dialog.delete_mark() # last occurrence: must refuse
	assert(dialog.selected_view().marks.has("Масштаб") and dialog.status.text.contains("последнюю метку базы"))
	dialog.mark_name.text = "Иное имя"
	dialog.save_mark(false) # last occurrence rename: must refuse
	assert(dialog.selected_view().marks.has("Масштаб") and not dialog.selected_view().marks.has("Иное имя"))
	dialog.remove_view() # last occurrence of baseline: must refuse
	assert(dialog.draft.views.size()==2)
	dialog.remove_calibration()
	dialog.remove_view()
	assert(dialog.draft.views.size()==1 and not dialog.draft.has("calibration"))
	dialog.apply()
	await process_frame
	panel.approve()
	assert(panel.book.data.looks.size()==2 and not panel.book.data.looks[1].multiview.has("calibration"))
	assert(panel.book.data.looks[0].multiview.calibration.scale == "Масштаб")
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS multiview calibration UI baseline and draft protection")
	quit()
