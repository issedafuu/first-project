extends SceneTree

const Demo = preload("res://demo.json")

func _initialize():
	call_deferred("run")

func run():
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = "user://test-editor-%s.json" % Time.get_ticks_usec()
	root.add_child(editor)
	await process_frame
	await process_frame
	var doc = editor.doc
	print("layout ", editor.size, " toolbar ", editor.bar.size, " graph ", editor.graph.size, " pane ", editor.pane.size)
	assert(editor.size.x <= 1100 and editor.size.y <= 640)
	assert(editor.graph.get_connection_list().size() == 6)
	assert(editor.cards.start.get_output_port_count() == 3)
	assert(editor.cards.train.get_input_port_count() == 1)
	editor.rule_dialog(0)
	var dialog = editor.get_child(-1)
	var form = dialog.get_child(0)
	form.get_child(1).text = "доверие"
	form.get_child(2).select(2)
	form.get_child(3).text = "2,5"
	dialog.confirmed.emit()
	assert(doc.nodes.start.choices[0].set["доверие"] == 2.5)
	assert(doc.set_rule(0, "if", "доверие", "bad") != "")
	doc.selected = "train"
	assert(doc.set_rule(0, "if", "доверие", 2.5) == "")
	assert(doc.preview("left").flags["доверие"] == 2.5)
	doc.remove_rule(0, "if", "доверие")
	editor.reset_demo()
	editor.save_doc()
	editor.blank()
	assert(doc.nodes.size() == 1)
	editor.open_doc()
	assert(doc.nodes == Demo.data)
	for target in ["left", "right"]:
		editor.play(target)
		assert(editor.player.slot.is_empty())
		assert(editor.player.story.current == target)
		assert(editor.player.story.flags.kept == (target == "left"))
		assert(editor.player.story.history.size() == 3)
		editor.close_preview()
	editor.blank()
	editor.add_scene()
	var new_id = doc.selected
	editor.pane.get_child(1).text_changed.emit("Лев")
	editor.pane.get_child(2).text = "Ветер"
	editor.pane.get_child(2).text_changed.emit()
	assert(doc.nodes[new_id].text == "Ветер")
	editor.undo()
	assert(doc.nodes[new_id].text == "Новая сцена")
	editor.undo(true)
	assert(doc.nodes[new_id].text == "Ветер")
	assert(doc.preview(new_id) == null)
	editor.graph.connection_request.emit(editor.cards.start.name, 0, editor.cards[new_id].name, 0)
	await process_frame
	assert(doc.nodes.start.choices[0].to == new_id)
	editor.update("Продолжить", "label", 0)
	editor.moved(Vector2.ZERO, Vector2(300,100), new_id)
	editor.save_doc()
	editor.reset_demo()
	editor.open_doc()
	assert(editor.cards[new_id].position_offset == Vector2(300,100))
	editor.play("start")
	assert(editor.player.box.get_child(2).text == "Продолжить")
	editor.player.box.get_child(2).pressed.emit()
	assert(editor.player.story.current == new_id)
	assert(editor.player.box.get_child(1).text == "Лев\nВетер")
	editor.close_preview()
	doc.selected = new_id
	assert(not doc.remove_node())
	doc.selected = "start"
	doc.link("start",0)
	assert(doc.preview(new_id) == null)
	doc.unlink(0)
	assert(not doc.nodes.start.has("choices"))
	doc.selected = new_id
	assert(doc.remove_node())
	var before = doc.nodes.duplicate(true)
	assert(doc.open_from(editor.path+".missing") != "")
	assert(doc.nodes == before)
	for suffix in ["", ".bak"]:
		assert(DirAccess.remove_absolute(editor.path+suffix) == OK)
	await process_frame
	editor.queue_free()
	await process_frame
	var stage = preload("res://main.tscn").instantiate()
	root.add_child(stage)
	stage.advance(0)
	var copy = stage.story.snapshot()
	var overlay = stage.open_editor("user://test-overlay-%s.json" % Time.get_ticks_usec())
	await process_frame
	await process_frame
	assert(overlay.size.x <= 1100)
	overlay.blank()
	overlay.doc.edit("text", "Длинная реплика. ".repeat(120))
	overlay.play("start")
	await process_frame
	await process_frame
	await process_frame
	var scroll = overlay.player.get_parent()
	assert(scroll.get_v_scroll_bar().max_value > scroll.size.y)
	assert(overlay.size.y <= 640)
	overlay.close_preview()
	overlay.leave()
	assert(overlay.has_node("Unsaved"))
	overlay.get_node("Unsaved").confirmed.emit()
	await process_frame
	assert(stage.visible and stage.story.snapshot() == copy)
	assert(auto_accept_quit)
	stage.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	print("PASS editor roundtrip")
	quit()
