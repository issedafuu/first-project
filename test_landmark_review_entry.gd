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

func fixture(temp: String, name: String, color: Color) -> String:
	var path := temp.path_join(name+".png")
	var image := Image.create_empty(160,160,false,Image.FORMAT_RGBA8)
	image.fill(color)
	assert(image.save_png(path) == OK)
	return path

func ref_index(panel, slot: int, ref: Dictionary) -> int:
	for i in panel.review_files.size():
		var f: Dictionary = panel.review_files[i]
		if int(f.slot) == slot and f.file == ref.file and f.view == ref.view:
			return i
	return -1

func run():
	var temp := "user://landmark-review-entry-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var id := projects.create("Проверка",{"start":{"text":"X"}})
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.projects = projects
	editor.path = temp+"/draft.json"
	root.add_child(editor)
	assert(editor.switch_project(id) == "")
	var panel = editor.show_characters()
	await process_frame
	assert(panel.inspect_landmarks.disabled)
	var front: Dictionary = panel.book.attach(fixture(temp,"front",Color.BLUE),"Анфас")
	var profile_path := fixture(temp,"profile",Color.AQUA)
	var profile: Dictionary = panel.book.attach(profile_path,"Три четверти")
	var later: Dictionary = panel.book.attach(fixture(temp,"later",Color.GOLD),"Три четверти")
	var second: Dictionary = panel.book.attach(fixture(temp,"second",Color.GREEN),"Анфас")
	var frame := fixture(temp,"frame",Color.CORAL)
	var marks := {"eye_a":[30,45],"eye_b":[100,48],"nose":[61,84],"scar":[90,65]}
	var annotations := {"version":1,"views":[{"ref":profile,"yaw":42,"size":[160,160],"marks":marks}]}
	var fields := {"name":"Первый","look":"Основной","keep":"Контур"}
	var old: Dictionary = panel.book.approve(fields,[front,profile],"","",{},annotations)
	assert(not old.is_empty())
	# Newest revision drops and replaces the old annotated view. It must not
	# influence diagnostics for an existing job that cites version one.
	var newest: Dictionary = panel.book.approve(fields,[front,later],old.character_id,old.look_id,{},
		{"version":1,"views":[{"ref":later,"yaw":42,"size":[160,160],"marks":marks}]})
	assert(newest.look_revision == 2)
	assert(not panel.book.approve({"name":"Второй","look":"Основной","keep":"Контур"},[second]).is_empty())
	panel.refresh()
	for i in [0,2]:
		panel.choices.select(i)
		panel.fill_picker(i)
		panel.ref_picker.deselect_all()
		panel.ref_picker.select(0)
		panel.direction.text = "Фигура %d" % i
		panel.add_role()
	panel.goal.text = "Проверить две фигуры"
	panel.export_task(temp)
	var supplemental := ref_index(panel,1,profile)
	var unmarked := ref_index(panel,1,front)
	var other := ref_index(panel,2,second)
	assert(supplemental >= 0 and unmarked >= 0 and other >= 0)
	assert(panel.review_files[supplemental].name == "доп. эталон")
	assert(ref_index(panel,1,later) == -1)
	panel.show_reference(supplemental)
	assert(panel.inspect_landmarks.disabled and panel.check_landmarks() == null)
	panel.submit(frame)
	panel.show_reference(unmarked)
	assert(panel.inspect_landmarks.disabled and panel.check_landmarks() == null)
	panel.show_reference(other)
	assert(panel.inspect_landmarks.disabled and panel.check_landmarks() == null)
	panel.show_reference(supplemental)
	assert(not panel.inspect_landmarks.disabled and panel.selected_review_ref() == profile)
	var snapshot: Dictionary = panel.book.data.duplicate(true)
	var stamp: String = panel.book.stamp()
	var manual: Dictionary = panel.reviewed_slots.duplicate(true)
	var draft: Dictionary = panel.draft_marks.duplicate(true)
	# Changing a cached label alone is not enough to open the diagnostic.
	panel.review_files[supplemental].view = "Профиль"
	assert(panel.check_landmarks() == null)
	panel.review_files[supplemental].view = profile.view
	var dialog = panel.check_landmarks()
	assert(dialog != null and dialog.visible)
	await process_frame
	dialog.hide()
	await process_frame
	assert(panel.book.stamp() == stamp and panel.book.data == snapshot)
	assert(panel.reviewed_slots == manual and panel.draft_marks == draft and panel.accept_button.disabled)
	# The old preview is still cached. A freshly changed exact source must
	# nevertheless fail on click; no substitution with the newest revision.
	var target: String = panel.book.folder.path_join(profile.file)
	assert(DirAccess.remove_absolute(target) == OK)
	assert(DirAccess.copy_absolute(frame,target) == OK)
	assert(panel.check_landmarks() == null)
	assert(panel.book.stamp() == stamp and panel.book.data == snapshot and panel.reviewed_slots == manual)
	assert(DirAccess.remove_absolute(target) == OK)
	assert(DirAccess.copy_absolute(profile_path,target) == OK)
	var frame_target: String = panel.book.folder.path_join(panel.current_result().file)
	assert(DirAccess.remove_absolute(frame_target) == OK)
	assert(DirAccess.copy_absolute(profile_path,frame_target) == OK)
	assert(panel.check_landmarks() == null)
	assert(panel.book.stamp() == stamp and panel.book.data == snapshot and panel.reviewed_slots == manual)
	assert(DirAccess.remove_absolute(frame_target) == OK)
	assert(DirAccess.copy_absolute(frame,frame_target) == OK)
	# Read-only diagnostic is independent of ordinary manual rejection.
	panel.notes.text = "Другой ракурс"
	panel.decide(false)
	assert(panel.book.data.results[0].state == "rejected" and panel.book.data.results[0].notes == "Другой ракурс")
	assert(panel.reviewed_slots.is_empty() and panel.accept_button.disabled)
	panel.show_reference(supplemental)
	assert(not panel.inspect_landmarks.disabled)
	var rejected: Dictionary = panel.book.data.duplicate(true)
	dialog = panel.check_landmarks()
	assert(dialog != null)
	dialog.hide()
	await process_frame
	assert(panel.book.data == rejected and panel.reviewed_slots.is_empty() and panel.accept_button.disabled)
	await process_frame
	assert(panel.size.x <= 1070 and panel.size.y <= 590)
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS landmark review entry exact selected role and read-only review")
	quit()
