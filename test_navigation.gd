extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = "user://nav-%d.json" % Time.get_ticks_usec()
	root.add_child(editor)
	await process_frame
	await process_frame
	var doc = editor.doc
	editor.pane.get_node("SceneTitle").text_changed.emit("Пробная карточка")
	assert(doc.caption("start").contains("Пробная"))
	assert(editor.cards.start.title.contains("Пробная"))
	var long_line := "Общее начало реплики. ".repeat(6)
	doc.nodes["start"].text = long_line + "У северной платформы часы спешат."
	doc.nodes["start"].choices[0].label = "Подождать следующий состав"
	var dialog = editor.navigate()
	await process_frame
	await process_frame
	assert(dialog.size.x <= 1070 and dialog.size.y < 580)
	dialog.filter("")
	var ordinary_label: String = dialog.results.get_item_text(0)
	dialog.filter("КАРТОЧКА  пробная")
	assert(dialog.results.item_count == 1)
	assert(dialog.results.get_item_text(0) == ordinary_label)
	dialog.search.text = "СЕВЕРНОЙ"
	dialog.search.text_changed.emit(dialog.search.text)
	if dialog.results.item_count != 1 or not dialog.results.get_item_text(0).contains("северной платформы"):
		printerr("Scenario search hid a matching passage beyond the default preview")
		quit(1)
		return
	dialog.filter("пробная следующий")
	if dialog.results.item_count != 1 or not dialog.results.get_item_text(0).contains("Подождать следующий состав"):
		printerr("Scenario search hid the matching answer on a multi-field query")
		quit(1)
		return
	assert(dialog.results.get_item_metadata(0).id == "start")
	assert(dialog.results.get_item_tooltip(0) == dialog.results.get_item_text(0))
	dialog.filter("нет-такой-карточки")
	assert(dialog.results.item_count == 0 and dialog.get_ok_button().disabled)
	dialog.filter("kept")
	assert(dialog.results.item_count >= 2)
	dialog.category.select(2)
	dialog.filter("")
	assert(dialog.results.item_count == 2)
	dialog.category.select(0)
	dialog.filter("go_bench")
	assert(dialog.results.item_count == 1)
	dialog.activate()
	assert(doc.selected == "start")
	editor.duplicate_scene()
	await process_frame
	var id: String = doc.selected
	assert(id != "start" and doc.nodes[id].choices.size() == 2)
	assert(not doc.nodes[id].has("vars"))
	doc.edit("label","X",0)
	assert(doc.nodes.start.choices[0].label == "Подождать следующий состав")
	dialog = editor.navigate()
	dialog.category.select(3)
	dialog.filter("")
	assert(dialog.results.item_count == 1)
	dialog.activate()
	assert(doc.selected == id and editor.cards[id].selected)
	editor.undo()
	editor.undo()
	assert(doc.selected == "start" and doc.nodes.size() == 6)
	var command := InputEventKey.new()
	command.ctrl_pressed = true
	command.pressed = true
	command.keycode = KEY_S
	editor._shortcut_input(command)
	assert(FileAccess.file_exists(editor.path))
	editor.blank()
	editor.open_doc()
	assert(doc.caption("start").contains("Пробная"))
	doc.link("start",0)
	var copy: String = doc.duplicate_scene(Vector2.ZERO)
	assert(doc.nodes[copy].choices[0].to == copy and doc.nodes.start.choices[0].to == "start")
	assert(DirAccess.remove_absolute(editor.path) == OK)
	editor.queue_free()
	await process_frame
	await process_frame
	print("PASS graph navigation")
	quit()
