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

func select_label(dialog, label: String) -> int:
	for i in dialog.mark_list.item_count:
		if dialog.mark_list.get_item_metadata(i) == label:
			dialog.select_mark(i)
			return i
	assert(false)
	return -1

func run():
	var temp := "user://multi-holdout-ui-"+Brief.uid()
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
	panel.attach(make_image(temp,"left",Color.GREEN))
	panel.attach(make_image(temp,"right",Color.BLUE))
	panel.images.select(0)
	var dialog = panel.edit_multiview()
	await process_frame
	await process_frame
	assert(dialog.size.x <= 1070 and dialog.size.y <= 590)
	assert(not dialog.holdout_toggle.button_pressed and dialog.canvas.holdout_marks.is_empty())
	dialog.holdout_toggle.button_pressed = true
	assert(dialog.hint.text.contains("нужен записанный ракурс"))
	for i in range(3):
		dialog.select_reference(i)
		dialog.yaw.value = [0,-60,60][i]
		dialog.register_view()
		mark(dialog,"Начало",Vector2(80,40))
		mark(dialog,"Масштаб",Vector2(80,120))
		mark(dialog,"Родинка",Vector2([112,83.1,96.9][i],68))
		mark(dialog,"Шрам",Vector2(80,68),i==0)
		if i!=0:
			mark(dialog,"Неразмеченная спереди",Vector2(80,70))
		if i!=2:
			mark(dialog,"Мало точек",Vector2(78,75))
	assert(dialog.set_calibration("Начало","Масштаб"))
	dialog.select_reference(0)
	assert(dialog.canvas.holdout_marks.size()==1)
	var entry: Dictionary = dialog.canvas.holdout_marks["Родинка"]
	assert(entry.observed == [112.0,68.0])
	assert(absf(entry.predicted[0]-100.0)<0.2 and absf(entry.predicted[1]-68.0)<0.01)
	assert(absf(entry.error-0.15)<0.003)
	assert(dialog.hint.text.contains("1 прогнозов") and dialog.hint.tooltip_text.contains("не оценка узнаваемости"))
	var mark_index := select_label(dialog,"Родинка")
	assert(dialog.mark_list.get_item_text(mark_index).contains("ош. 0.150"))
	assert(dialog.mark_list.get_item_tooltip(mark_index).contains("длины базы"))
	assert(dialog.mark_list.get_item_tooltip(select_label(dialog,"Шрам")).contains("не оценивается"))
	assert(dialog.mark_list.get_item_text(select_label(dialog,"Мало точек")).contains("мало точек"))
	assert(dialog.mark_list.get_item_tooltip(select_label(dialog,"Начало")).contains("регистрация, не оценивается"))
	var before: Dictionary = dialog.draft.duplicate(true)
	var source: String = panel.book.folder.path_join(dialog.selected_view().ref.file)
	var digest := FileAccess.get_sha256(source)
	# Toggling and moving the overlay neither edits annotations nor artwork.
	dialog.canvas.zoom = 3.0
	dialog.canvas.shift = Vector2(23,-17)
	dialog.canvas.queue_redraw()
	await process_frame
	dialog.holdout_toggle.button_pressed = false
	assert(dialog.canvas.holdout_marks.is_empty() and not dialog.mark_list.get_item_text(mark_index).contains("ош."))
	dialog.holdout_toggle.button_pressed = true
	assert(dialog.canvas.holdout_marks["Родинка"]==entry and dialog.draft==before and FileAccess.get_sha256(source)==digest)
	dialog.yaw.value=10
	assert(dialog.canvas.holdout_marks.is_empty() and dialog.hint.text.contains("запишите изменённый угол"))
	dialog.yaw.value=0
	assert(dialog.canvas.holdout_marks.size()==1)
	# An edit to the observed target must update only its error, not prediction.
	select_label(dialog,"Родинка")
	dialog.set_point(Vector2(116,68))
	dialog.save_mark(false)
	assert(dialog.canvas.holdout_marks["Родинка"].predicted==entry.predicted)
	assert(absf(dialog.canvas.holdout_marks["Родинка"].error-0.2)<0.003)
	# A non-target file with wrong bytes or dimensions blocks the entire diagnostic.
	var training: String = panel.book.folder.path_join(dialog.draft.views[1].ref.file)
	var bytes := FileAccess.get_file_as_bytes(training)
	var file := FileAccess.open(training,FileAccess.WRITE)
	file.store_buffer(FileAccess.get_file_as_bytes(source))
	file.close()
	dialog.refresh_overlay()
	assert(dialog.canvas.holdout_marks.is_empty() and dialog.hint.text.contains("изменён исходник"))
	assert(dialog.calibration_text().contains("Оценка недоступна"))
	file = FileAccess.open(training,FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()
	dialog.draft.views[1].size = [161,160]
	dialog.refresh_overlay()
	assert(dialog.canvas.holdout_marks.is_empty() and dialog.hint.text.contains("неверен его размер"))
	assert(dialog.calibration_text().contains("Оценка недоступна"))
	dialog.draft.views[1].size = [160,160]
	dialog.refresh_overlay()
	assert(dialog.canvas.holdout_marks.size()==1)
	# A target switch or removal of calibration must not leave the former overlay.
	dialog.select_reference(1)
	assert(not dialog.canvas.holdout_marks.has("Неразмеченная спереди"))
	dialog.remove_calibration()
	assert(dialog.canvas.holdout_marks.is_empty() and dialog.hint.text.contains("метки базы"))
	dialog.hide()
	await process_frame
	assert(panel.multiview.is_empty())
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS multiview holdout UI source overlay and integrity")
	quit()
