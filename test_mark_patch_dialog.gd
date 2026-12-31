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
	var temp := "user://mark-patch-ui-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.projects = projects
	editor.path = temp+"/draft.json"
	root.add_child(editor)
	assert(editor.switch_project(projects.create("Проба",{"start":{"text":"X"}})) == "")
	var panel = editor.show_characters()
	await process_frame
	var reference: Dictionary = panel.book.attach(make_image(temp,"reference",Color.GOLD),"Три четверти")
	var view: Dictionary = {"ref":reference,"yaw":25,"size":[160,160],"marks":{"A":[30,30],"B":[110,30],"C":[70,110],"Родинка":[75,70],"Шрам":null}}
	var look: Dictionary = panel.book.approve({"name":"Герой","look":"Основной","keep":"Контур"},[reference],"","",{}, {"version":1,"views":[view]})
	assert(not look.is_empty())
	var cast := [{"key":Brief.key(look),"refs":[reference],"outfit":"","direction":"Три четверти","view_yaw":25}]
	var job: Dictionary = panel.book.build("P","S","Кадр",cast)
	assert(not job.is_empty() and not panel.book.export_job(temp,job).is_empty())
	var file_path := temp.path_join("candidate.png")
	var candidate := Image.create_empty(160,160,false,Image.FORMAT_RGBA8)
	candidate.fill(Color(0.8,0.8,0.8,1))
	candidate.set_pixel(50,70,Color.BLACK)
	assert(candidate.save_png(file_path)==OK)
	var result_id: String = panel.book.submit(job.id,file_path)
	assert(not result_id.is_empty())
	panel.refresh()
	assert(panel.current_result().id==result_id)
	panel.notes.text="Черновик замечания"
	panel.role_mark.button_pressed=true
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
	assert(dialog.patch_button.disabled and dialog.open_patch()==null)
	for anchor in ["A","B","C"]:
		select_label(dialog,anchor)
		dialog.toggle_anchor()
	dialog.freeze_anchors()
	for anchor in ["A","B","C"]:
		select_label(dialog,anchor)
		var coords: Array = view.marks[anchor]
		dialog.set_point(Vector2(coords[0],coords[1]))
	dialog.freeze_anchor_points()
	select_label(dialog,"Родинка")
	dialog.set_point(Vector2(50,70))
	dialog.yaw.value=25
	dialog.yaw_confirm.button_pressed=true
	dialog.calculate()
	assert(dialog.report.status=="ok" and not dialog.patch_button.disabled)
	select_label(dialog,"A")
	assert(dialog.patch_button.disabled)
	select_label(dialog,"Шрам")
	assert(dialog.patch_button.disabled)
	select_label(dialog,"Родинка")
	var patch = dialog.open_patch()
	assert(patch!=null)
	await process_frame
	await process_frame
	assert(patch.size.x<=1080 and patch.size.y<=650)
	assert(patch.ready_input and patch.source==[50,70] and patch.predicted==[75.0,70.0])
	assert(patch.target.is_empty() and patch.donor.is_empty() and patch.quad.is_empty())
	assert(patch.preview_button.disabled and patch.copy_button.disabled and patch.confirm.disabled)
	patch.save_patch()
	assert(panel.book.data==data_before)
	# Explicit unsafe destination, overlapping source; no preview or copy.
	patch.radius.value=5
	patch.set_point(Vector2(52,70))
	patch.set_point(Vector2(50,95))
	for point in [Vector2(35,50),Vector2(100,50),Vector2(100,115),Vector2(35,115)]:
		patch.set_point(point)
	patch.preview_patch()
	assert(patch.preview==null and patch.copy_button.disabled)
	# Move to a manually chosen safe point, not the guide by default.
	patch.placement_mode.select(0)
	patch.set_point(Vector2(80,70))
	patch.preview_patch()
	assert(patch.preview!=null and patch.copy_button.disabled and not patch.confirm.disabled)
	assert(patch.preview.get_pixel(80,70)==Color.BLACK and patch.preview.get_pixel(50,70)!=Color.BLACK)
	patch.confirm.button_pressed=true
	assert(not patch.copy_button.disabled)
	# Any geometry or radius change invalidates both preview and safety confirmation.
	patch.radius.value=6
	assert(patch.preview==null and not patch.confirm.button_pressed and patch.copy_button.disabled)
	patch.save_patch()
	assert(panel.book.data==data_before)
	patch.radius.value=5
	patch.preview_patch()
	patch.confirm.button_pressed=true
	# Refresh/save must detect actual candidate tampering; no stale preview survives.
	var original_bytes := FileAccess.get_file_as_bytes(candidate_path)
	var file := FileAccess.open(candidate_path,FileAccess.WRITE)
	file.store_buffer(FileAccess.get_file_as_bytes(ref_path))
	file.close()
	patch.save_patch()
	assert(patch.preview==null and patch.copy_button.disabled and panel.book.data==data_before)
	file=FileAccess.open(candidate_path,FileAccess.WRITE)
	file.store_buffer(original_bytes)
	file.close()
	assert(patch.recheck_input())
	patch.preview_patch()
	patch.confirm.button_pressed=true
	var ref_bytes := FileAccess.get_file_as_bytes(ref_path)
	file=FileAccess.open(ref_path,FileAccess.WRITE)
	file.store_buffer(original_bytes)
	file.close()
	patch.save_patch()
	assert(patch.preview==null and patch.copy_button.disabled and panel.book.data==data_before)
	file=FileAccess.open(ref_path,FileAccess.WRITE)
	file.store_buffer(ref_bytes)
	file.close()
	assert(patch.recheck_input())
	patch.preview_patch()
	patch.confirm.button_pressed=true
	patch.save_patch()
	await process_frame
	assert(panel.book.data.results.size()==data_before.results.size()+1)
	var copy: Dictionary = panel.book.data.results.back()
	assert(copy.parent==result_id and copy.state=="pending" and copy.notes=="" and not copy.has("checks"))
	assert(copy.mark_patch.target==[80,70] and copy.mark_patch.source==[50,70])
	assert(panel.current_result().id==copy.id and panel.reviewed_slots.is_empty() and panel.notes.text=="")
	assert(panel.book.data.results[0]==data_before.results[0] and FileAccess.get_sha256(ref_path)==ref_digest and FileAccess.get_sha256(candidate_path)==candidate_digest)
	# Rejected result is still reviewable but cannot open a correction.
	assert(panel.book.review(result_id,false,""))
	var rejected = Dialog.new(panel,result_id,1,reference)
	panel.add_child(rejected)
	assert(rejected.ready_input and not rejected.pending_input and rejected.patch_button.disabled)
	for anchor in ["A","B","C"]:
		select_label(rejected,anchor)
		rejected.toggle_anchor()
	rejected.freeze_anchors()
	for anchor in ["A","B","C"]:
		select_label(rejected,anchor)
		var coords: Array = view.marks[anchor]
		rejected.set_point(Vector2(coords[0],coords[1]))
	rejected.freeze_anchor_points()
	select_label(rejected,"Родинка")
	rejected.set_point(Vector2(50,70))
	rejected.yaw.value=25
	rejected.yaw_confirm.button_pressed=true
	rejected.calculate()
	assert(rejected.report.status=="ok" and rejected.patch_button.disabled and rejected.open_patch()==null)
	rejected.queue_free()
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS mark patch dialog explicit safety and pending copy")
	quit()
