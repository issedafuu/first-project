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
	print("PASS editor roundtrip")
	quit()
