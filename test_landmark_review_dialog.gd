extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Projects = preload("res://editor/projects.gd")
const Dialog = preload("res://editor/landmark_review_dialog.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for file in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for d in DirAccess.get_directories_at(folder):
		clean(folder.path_join(d))
	assert(DirAccess.remove_absolute(folder) == OK)

func make_image(folder: String, name: String, color: Color) -> String:
	var path := folder.path_join(name+".png")
	var image := Image.create_empty(160,160,false,Image.FORMAT_RGBA8)
	image.fill(color)
	assert(image.save_png(path)==OK)
	return path

func select_label(dialog, label: String) -> int:
	for i in dialog.marks.item_count:
		if dialog.marks.get_item_metadata(i) == label:
			dialog.marks.select(i)
			dialog.select_mark(i)
			return i
	assert(false)
	return -1

func run():
	var temp := "user://landmark-review-ui-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.projects = projects
	editor.path = temp+"/draft.json"
	root.add_child(editor)
	assert(editor.switch_project(projects.create("Проба",{"start":{"text":"X"}})) == "")
	var panel = editor.show_characters()
	await process_frame
	var reference: Dictionary = panel.book.attach(make_image(temp,"reference",Color.GOLD),"Три четверти")
	var view: Dictionary = {"ref":reference,"yaw":25,"size":[160,160],"marks":{"A":[30,30],"B":[110,30],"C":[70,110],"Родинка":[75,60],"Шрам":null,"Веснушка":[80,80]}}
	var look: Dictionary = panel.book.approve({"name":"Герой","look":"Основной","keep":"Контур"},[reference],"","",{}, {"version":1,"views":[view]})
	assert(not look.is_empty())
	var cast := [{"key":Brief.key(look),"refs":[reference],"outfit":"","direction":"Три четверти","view_yaw":25}]
	var job: Dictionary = panel.book.build("P","S","Кадр",cast)
	assert(not job.is_empty() and not panel.book.export_job(temp,job).is_empty())
	var result_id: String = panel.book.submit(job.id,make_image(temp,"candidate",Color.LIGHT_BLUE))
	assert(not result_id.is_empty())
	var data_before: Dictionary = panel.book.data.duplicate(true)
	var ref_path: String = panel.book.folder.path_join(reference.file)
	var result_file: String = panel.book.data.results.back().file
	var candidate_path: String = panel.book.folder.path_join(result_file)
	var ref_digest := FileAccess.get_sha256(ref_path)
	var candidate_digest := FileAccess.get_sha256(candidate_path)
	var dialog = Dialog.new(panel,result_id,1,reference)
	panel.add_child(dialog)
	dialog.popup_centered(Vector2i(1050,615))
	await process_frame
	await process_frame
	assert(dialog.size.x <= 1080 and dialog.size.y <= 630)
	assert(dialog.ready_input and not dialog.anchors_frozen and not dialog.yaw_confirm.button_pressed and dialog.check_button.disabled)
	assert(dialog.yaw.value==0 and dialog.annotations.is_empty())
	assert(dialog.reference_canvas.marks==view.marks and dialog.candidate_canvas.marks.is_empty())
	select_label(dialog,"Родинка")
	dialog.set_point(Vector2(85,70))
	assert(dialog.annotations.is_empty())
	select_label(dialog,"Шрам")
	assert(dialog.anchor_toggle.disabled)
	for anchor in ["A","B","C"]:
		select_label(dialog,anchor)
		dialog.toggle_anchor()
	assert(dialog.anchors==["A","B","C"] and not dialog.freeze_button.disabled)
	dialog.freeze_anchors()
	assert(dialog.anchors_frozen and dialog.freeze_button.disabled and dialog.anchor_toggle.disabled)
	select_label(dialog,"Родинка")
	dialog.toggle_anchor()
	assert(dialog.anchors==["A","B","C"])
	dialog.set_point(Vector2(90,70))
	assert(dialog.annotations.is_empty() and dialog.freeze_points_button.disabled)
	for i in range(3):
		select_label(dialog,["A","B","C"][i])
		var coords: Array = view.marks[["A","B","C"][i]]
		dialog.set_point(Vector2(coords[0]+10,coords[1]+10))
	assert(not dialog.freeze_points_button.disabled)
	dialog.freeze_anchor_points()
	assert(dialog.anchor_points_frozen and dialog.freeze_points_button.disabled)
	select_label(dialog,"A")
	dialog.set_point(Vector2(60,60))
	assert(dialog.annotations.A==[40.0,40.0])
	select_label(dialog,"Родинка")
	dialog.x.value=90
	dialog.y.value=70
	dialog.save_visible()
	select_label(dialog,"Шрам")
	dialog.save_hidden()
	assert(dialog.annotations.has("Шрам") and dialog.annotations["Шрам"]==null)
	assert(dialog.check_button.disabled)
	dialog.calculate()
	assert(dialog.report.is_empty())
	dialog.yaw.value=30
	dialog.yaw_confirm.button_pressed=true
	dialog.calculate()
	assert(dialog.report.status=="ok" and dialog.candidate_canvas.holdout_marks.size()==1)
	var entry: Dictionary = dialog.candidate_canvas.holdout_marks["Родинка"]
	assert(entry.predicted==[85.0,70.0] and entry.observed==[90.0,70.0] and entry.error>0)
	assert(dialog.report.marks["Шрам"].status=="hidden" and dialog.report.marks["Веснушка"].status=="missing")
	assert(not dialog.report.marks.has("A") and not dialog.report.marks.has("B") and not dialog.report.marks.has("C"))
	assert(dialog.status.text.contains("не оценка сходства") and dialog.hint.text.contains("ошибка / база"))
	var mark_index := select_label(dialog,"Родинка")
	assert(dialog.marks.get_item_text(mark_index).contains("ош."))
	dialog.remove_mark()
	assert(dialog.report.is_empty() and dialog.candidate_canvas.holdout_marks.is_empty())
	dialog.calculate()
	assert(dialog.report.status=="ok" and dialog.candidate_canvas.holdout_marks.is_empty() and dialog.status.text.contains("Свидетельства сходства нет"))
	dialog.set_point(Vector2(95,70))
	dialog.calculate()
	assert(dialog.candidate_canvas.holdout_marks["Родинка"].predicted==entry.predicted)
	dialog.yaw.value=-30
	assert(not dialog.yaw_confirm.button_pressed and dialog.report.is_empty() and dialog.candidate_canvas.holdout_marks.is_empty())
	dialog.yaw_confirm.button_pressed=true
	dialog.calculate()
	assert(dialog.report.status=="angle_mismatch" and dialog.candidate_canvas.holdout_marks.is_empty())
	assert(dialog.hint.text.contains("разные стороны"))
	dialog.yaw.value=30
	dialog.yaw_confirm.button_pressed=true
	dialog.calculate()
	assert(dialog.report.status=="ok")
	assert(panel.book.data==data_before and FileAccess.get_sha256(ref_path)==ref_digest and FileAccess.get_sha256(candidate_path)==candidate_digest)
	# A stale reference or candidate must clear the report, never keep an old overlay.
	var ref_bytes := FileAccess.get_file_as_bytes(ref_path)
	var candidate_bytes := FileAccess.get_file_as_bytes(candidate_path)
	var file := FileAccess.open(ref_path,FileAccess.WRITE)
	file.store_buffer(candidate_bytes)
	file.close()
	assert(not dialog.recheck_input() and dialog.report.is_empty() and dialog.candidate_canvas.holdout_marks.is_empty())
	file=FileAccess.open(ref_path,FileAccess.WRITE)
	file.store_buffer(ref_bytes)
	file.close()
	assert(dialog.recheck_input())
	dialog.calculate()
	assert(dialog.report.status=="ok")
	file=FileAccess.open(candidate_path,FileAccess.WRITE)
	file.store_buffer(ref_bytes)
	file.close()
	dialog.calculate()
	assert(not dialog.ready_input and dialog.report.is_empty() and dialog.candidate_canvas.holdout_marks.is_empty())
	file=FileAccess.open(candidate_path,FileAccess.WRITE)
	file.store_buffer(candidate_bytes)
	file.close()
	assert(dialog.recheck_input())
	dialog.hide()
	await process_frame
	assert(panel.book.data==data_before and FileAccess.get_sha256(ref_path)==ref_digest and FileAccess.get_sha256(candidate_path)==candidate_digest)
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS landmark review dialog read-only diagnostic")
	quit()
