extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Projects = preload("res://editor/projects.gd")
const Publisher = preload("res://editor/publisher.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for file in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for dir in DirAccess.get_directories_at(folder):
		clean(folder.path_join(dir))
	assert(DirAccess.remove_absolute(folder) == OK)

func tap(window: Window, key: Key, character := 0, shifted := false):
	var event := InputEventKey.new()
	event.keycode = key
	event.unicode = character
	event.shift_pressed = shifted
	event.pressed = true
	window.push_input(event)
	event.pressed = false
	window.push_input(event)

func click_row(window: Window, list: ItemList, row: int):
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = list.get_global_transform_with_canvas() * list.get_item_rect(row).get_center()
	event.pressed = true
	window.push_input(event)
	event.pressed = false
	window.push_input(event)

func run():
	var temp := "user://identity-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var nodes := {"start":{"text":"X"}}
	var id := projects.create("Проба",nodes)
	var base := projects.folder_for(id)
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = temp+"/draft.json"
	editor.projects = projects
	root.add_child(editor)
	assert(editor.show_characters() == null)
	assert(editor.switch_project(id) == "")
	var panel = editor.show_characters()
	await process_frame
	await process_frame
	assert(panel.tabs.get_tab_count() == 4)
	assert(panel.size.x <= 1070 and panel.size.y <= 590)
	var first := temp+"/first.png"
	var second := temp+"/second.png"
	var image := Image.create_empty(32,32,false,Image.FORMAT_RGBA8)
	image.fill(Color.BLUE)
	assert(image.save_png(first) == OK)
	image.fill(Color.GOLD)
	assert(image.save_png(second) == OK)
	panel.fields.name.text = "Первый"
	panel.fields.keep.text = "Глаза"
	panel.fields.look.text = "Школа"
	panel.fields.notes.text = "Личная заметка"
	panel.attach(first)
	panel.approve()
	assert(panel.book.data.looks.size() == 1)
	var old: Dictionary = panel.book.data.looks[0].duplicate(true)
	var stale = Brief.new(base)
	panel.attach(second)
	panel.approve()
	assert(panel.book.data.looks[1].look_revision == 2)
	assert(panel.book.data.looks[0] == old)
	assert(not stale.save(stale.data))
	panel.new_look()
	panel.fields.look.text = "Офис"
	panel.attach(second)
	panel.approve()
	assert(panel.book.data.looks[2].character_id == old.character_id)
	assert(panel.book.data.looks[2].look_id != old.look_id)
	panel.reset()
	panel.fields.name.text = "Друг"
	panel.fields.keep.text = "Рост"
	panel.fields.look.text = "Вечер"
	panel.attach(first)
	panel.approve()
	panel.hide()
	await process_frame
	panel = editor.show_characters()
	await process_frame
	assert(panel.looks.item_count == 4)
	panel.tabs.current_tab = 1
	assert(panel.style.selected == 0 and not panel.uses_graphite())
	panel.style.select(panel.style.item_count-1)
	panel.fill_styles()
	assert(panel.uses_graphite())
	panel.style_text.text = "Акварель"
	panel.save_style(first)
	assert(panel.style.selected == 1 and not panel.uses_graphite())
	panel.tabs.current_tab = 2
	for i in [0,2,3]:
		panel.choices.select(i)
		panel.fill_picker(i)
		panel.direction.text = "Профиль %d" % i
		panel.outfit.text = "Куртка" if i == 0 else "Рубашка"
		panel.add_role()
	panel.goal.text = "Сравнить ракурсы"
	panel.add_extra(second)
	panel.export_task(temp)
	assert(panel.output != "" and panel.tabs.current_tab == 3)
	var job = Projects.Storage.read(panel.output+"/manifest.json")
	assert(job.cast.size()==3 and job.files.size()==5 and job.style==1 and job.prompt.contains("Акварель"))
	assert(job.cast[0].character_id == job.cast[1].character_id and job.cast[0].character_id != job.cast[2].character_id)
	assert(job.cast[0].look_revision == 1 and job.scene == "start" and job.project == id)
	assert(job.prompt.contains("Куртка") and job.prompt.contains("Рубашка") and not job.prompt.contains("Личная заметка"))
	for item in job.files:
		assert(job.prompt.contains(item.name))
		assert(FileAccess.get_sha256(panel.output.path_join(item.name)) == item.sha256)
	panel.submit(first)
	panel.notes.text = "Уточнить лицо"
	panel.decide(false)
	assert(panel.book.data.results[0].state == "rejected")
	panel.retry_job(temp)
	assert(panel.prompt.text.contains("Уточнить лицо"))
	assert(panel.book.data.jobs[1].files[-1].view == "Исправляемый кадр")
	panel.submit(second)
	panel.submit(first)
	await process_frame
	panel.notes.grab_focus()
	tap(panel,KEY_B,98)
	assert(panel.notes.text == "b")
	click_row(panel,panel.results,0)
	assert(panel.results.get_selected_items() == PackedInt32Array([0]) and panel.notes.text == "")
	panel.notes.grab_focus()
	tap(panel,KEY_A,97)
	click_row(panel,panel.results,1)
	if panel.notes.text != "b":
		printerr("FAIL pending candidate lost its own review draft: ", panel.notes.text)
		quit(1)
		return
	click_row(panel,panel.results,0)
	assert(panel.notes.text == "a")
	assert(panel.book.data.results[1].notes == "" and panel.book.data.results[2].notes == "")
	var overlay = panel.compare()
	await process_frame
	assert(overlay != null and overlay.visible)
	var comparison: ColorRect = overlay.find_children("*","ColorRect",true,false)[0]
	var candidate_layer: TextureRect = comparison.get_child(1)
	if comparison.focus_mode != Control.FOCUS_ALL:
		printerr("FAIL comparison layer cannot be aligned with the keyboard")
		quit(1)
		return
	comparison.grab_focus()
	tap(overlay,KEY_RIGHT)
	tap(overlay,KEY_UP,0,true)
	assert(candidate_layer.position == Vector2(1,-10))
	assert(comparison.get_child(0).position == Vector2.ZERO)
	var slider: HSlider = overlay.find_children("*","HSlider",true,false)[0]
	slider.grab_focus()
	tap(overlay,KEY_RIGHT)
	assert(candidate_layer.position == Vector2(1,-10))
	for btn in overlay.find_children("*","Button",true,false):
		if btn.text == "Сброс":
			btn.pressed.emit()
	assert(candidate_layer.position == Vector2.ZERO)
	assert(panel.book.data.results[1].state == "pending" and panel.reviewed_slots.is_empty())
	overlay.hide()
	panel.decide(true)
	var accepted = panel.book.data.results[1]
	var filename := Brief.asset(accepted)
	assert(accepted.state == "accepted" and accepted.notes == "a" and not panel.notes.editable)
	assert(FileAccess.file_exists(base+"/art/"+filename))
	panel.jobs.select(0)
	panel.jobs.item_selected.emit(0)
	assert(not panel.notes.editable and panel.notes.text == "Уточнить лицо")
	panel.jobs.select(1)
	panel.jobs.item_selected.emit(1)
	assert(panel.notes.editable and panel.notes.text == "b")
	panel.hide()
	await process_frame
	panel = editor.show_characters()
	await process_frame
	assert(panel.notes.editable and panel.notes.text == "" and panel.results.get_selected_items() == PackedInt32Array([1]))
	assert(not panel.book.review(accepted.id,false,""))
	assert(editor.doc.nodes == nodes)
	var handoff := projects.send(temp,"Проба",nodes,base)
	assert(handoff != "")
	var other := projects.receive(handoff+"/project.json")
	assert(other and other != id)
	var copied := Brief.new(projects.folder_for(other))
	assert(FileAccess.file_exists(copied.root.path_join("art/"+filename)))
	assert(copied.data == Projects.Storage.read(panel.book.index) and copied.intact(old.refs[0].file))
	var blank := projects.create("Пустой",nodes,base,"",false)
	assert(Brief.new(projects.folder_for(blank)).data.looks.is_empty())
	var publisher := Publisher.new()
	publisher.template = temp+"/template"
	assert(DirAccess.make_dir_absolute(publisher.template) == OK)
	for name in Publisher.FILES:
		assert(Projects.Storage.write(publisher.template.path_join(name),{"fixture":true}))
	nodes.start.shot = {"back":filename}
	var dest := publisher.publish(temp,projects,id,nodes)
	assert(dest != "" and DirAccess.get_directories_at(dest+"/novel") == PackedStringArray(["art"]))
	assert(DirAccess.get_files_at(dest+"/novel/art") == PackedStringArray([filename]))
	assert(not FileAccess.get_file_as_string(dest+"/novel/story.json").contains("Личная заметка"))
	var broken: Dictionary = copied.data.duplicate(true)
	broken.jobs[0].files[0].name = "../wrong.png"
	assert(not Brief.valid(broken))
	var reopened: Dictionary = copied.data.jobs[0].duplicate(true)
	reopened.id = Brief.uid()
	reopened.project = other
	assert(copied.export_job(temp,reopened) != "")
	var missing: String = copied.folder.path_join(old.refs[0].file)
	assert(DirAccess.remove_absolute(missing) == OK)
	assert(not copied.intact(old.refs[0].file))
	assert(not projects.send(temp,"X",{"start":{"text":"X"}},copied.root))
	assert(Projects.Storage.write(base+"/identity/book.json",{"version":-1}))
	var recovered := Brief.new(base)
	assert(recovered.recovered and not recovered.save(recovered.data))
	assert(projects.send(temp,"Восстановление",nodes,base) != "")
	assert(not Brief.valid_file("../a.png"))
	panel.hide()
	editor.compose()
	await process_frame
	var composer = editor.get_child(-1)
	assert(composer is ConfirmationDialog and composer.size.x <= 1070)
	var nested = editor.show_characters(composer)
	await process_frame
	assert(nested.visible and nested.book.data.looks.size() == 4)
	nested.hide()
	await process_frame
	composer.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS identity workflow")
	quit()
