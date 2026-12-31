extends SceneTree

const Schema = preload("res://validate.gd")

func _initialize():
	call_deferred("run")

func run():
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = "user://writer-%d.json" % Time.get_ticks_usec()
	root.add_child(editor)
	var doc = editor.doc
	var original: Dictionary = doc.nodes.duplicate(true)
	var writer = editor.write_lines()
	await process_frame
	await process_frame
	assert(writer.size.x <= 1070 and writer.size.y <= 575)
	writer.source.text = "A: 1\n\nB: 2\n3"
	writer.speaker.text = "C"
	writer.refresh()
	assert(writer.get_ok_button().disabled and writer.rows[0].text == "A: 1")
	writer.parse_names.button_pressed = true
	writer.label.text = "Ответ"
	writer.automatic.button_pressed = true
	writer.refresh()
	assert(not writer.get_ok_button().disabled and writer.rows.size() == 3)
	assert(writer.rows[1].speaker == "B" and writer.rows[2].speaker == "C")
	writer.confirmed.emit()
	await process_frame
	var first: String = doc.selected
	assert(doc.nodes.start.choices.size() == 3 and not doc.nodes.start.get("continue",false))
	assert(doc.nodes.start.choices.slice(0,2) == original.start.choices)
	assert(doc.nodes[first].speaker == "A" and doc.nodes[first].text == "1")
	assert(doc.nodes[first]["continue"] and not doc.nodes[first].shot.motion.has("reveal"))
	var second: String = doc.nodes[first].choices[0].to
	var last: String = doc.nodes[second].choices[0].to
	assert(doc.preview(last).history.size() == 3 and not doc.nodes[last].has("choices"))
	assert(not is_same(doc.nodes[first].shot,doc.nodes[second].shot))
	editor.undo()
	assert(doc.nodes == original and doc.past.is_empty())
	editor.undo(true)
	assert(doc.nodes[last].text == "3" and Schema.check(doc.nodes) == "")
	writer = editor.write_lines()
	writer.source.text = "A\n".repeat(65)
	writer.refresh()
	assert(writer.get_ok_button().disabled)
	writer.hide()
	editor.blank()
	writer = editor.write_lines()
	writer.source.text = "1\n2"
	writer.confirmed.emit()
	assert(doc.nodes.start.choices[0].label == "Далее")
	assert(doc.nodes.size() == 3 and Schema.check(doc.nodes) == "")
	editor.queue_free()
	await process_frame
	await process_frame
	print("PASS writer sequence")
	quit()
