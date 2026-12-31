extends SceneTree

const Story = preload("res://story.gd")
const Schema = preload("res://validate.gd")
const Audit = preload("res://editor/audit.gd")
const Document = preload("res://editor/document.gd")

func _initialize():
	call_deferred("run")

func run():
	var plus := {"by":1,"min":0,"max":3}
	var data := {"start":{"text":"A","vars":{"n":"number","tag":"string"},"choices":[
		{"id":"a","label":"A","to":"mid","counter":{"n":plus},"set":{"tag":"A"}},
		{"id":"b","label":"B","to":"mid","set":{"n":0,"tag":"B"}}]},
		"mid":{"text":"M","choices":[{"id":"add","label":"+","to":"gate","counter":{"n":plus}}]},
		"gate":{"text":"C","choices":[
			{"id":"high","label":"H","to":"high","at_least":{"n":2},"unless":{"tag":"B"}},
			{"id":"low","label":"L","to":"low","below":{"n":2}}]},
		"high":{"text":"H"},"low":{"text":"L"}}
	assert(Schema.check(data) == "")
	assert(not Story.allowed({"unless":{"tag":"A"}},{}))
	assert(not Story.allowed({"below":{"n":10}},{}))
	var scan := Audit.new(data)
	assert(scan.findings.is_empty() and scan.endings.size() == 2)
	for id in ["a","b"]:
		var session := Story.new(data)
		assert(session.choose_id(id) and session.choose_id("add"))
		var saved = JSON.parse_string(JSON.stringify(session.snapshot()))
		var result := "high" if id == "a" else "low"
		assert(session.choose(0) and session.current == result)
		assert(session.restore(saved) and session.options().size() == 1)
		saved.flags.n += 1
		assert(not session.restore(saved))
		assert(session.choose_id(result) and session.status() == "end")
		assert(scan.replay(scan.reached[result]).flags == session.flags)
	var cyclic := {"start":{"text":"X","choices":[
		{"id":"again","label":"+","to":"start","counter":{"n":plus}},
		{"id":"done","label":"Y","to":"end","at_least":{"n":3}}]},"end":{"text":"E"}}
	scan = Audit.new(cyclic)
	assert(not scan.truncated and scan.findings.is_empty() and scan.states.size() == 5)
	assert(scan.route(scan.reached.end) == ["again","again","again","done"])
	var values := {"n":2}
	Story.apply_actions(values,{"counter":{"n":{"by":-4,"min":-1,"max":3}}})
	assert(values.n == -1)
	for bad in [{},{"by":0,"min":0,"max":3},{"by":1,"min":5,"max":4},{"by":.1,"min":0,"max":3},null]:
		assert(Schema.rule_type("counter",bad) == "")
	var doc := Document.new(data)
	assert(doc.set_rule(0,"set","n",1) != "")
	assert(doc.set_rule(0,"below","tag","A") != "")
	assert(doc.set_rule(0,"counter","n",{"by":2,"min":0,"max":4}) == "")
	assert(doc.nodes.start.choices[0].counter.n.by == 2)
	doc.undo()
	assert(doc.nodes == data)
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = "user://test-rules-%d.json" % Time.get_ticks_usec()
	root.add_child(editor)
	editor.doc.replace(data)
	editor.draw_all()
	var dialog = editor.rule_dialog(0,"counter","n",plus)
	await process_frame
	await process_frame
	assert(dialog.size.x < 650 and dialog.size.y < 540)
	assert(dialog.input.text == "1" and dialog.upper.value == 3)
	dialog.input.text = "1.5"
	dialog.confirmed.emit()
	assert(dialog.visible and not dialog.error.text.is_empty())
	dialog.input.text = "2"
	dialog.confirmed.emit()
	assert(editor.doc.nodes.start.choices[0].counter.n.by == 2)
	editor.doc.selected = "gate"
	editor.inspect_scene()
	# Adding a rule must not replace an existing threshold; editing it is explicit.
	var before_duplicate = editor.doc.nodes.duplicate(true)
	var revision_before = editor.doc.revision
	var undo_before = editor.doc.past.size()
	var add_dialog = editor.rule_dialog(0)
	add_dialog.operation.select(Schema.RULES.find("at_least"))
	add_dialog.change_operation(add_dialog.operation.selected)
	assert(add_dialog.existing.item_count == 2 and add_dialog.existing.get_item_text(1) == "n")
	add_dialog.use_variable(1)
	add_dialog.input.text = "3"
	add_dialog.confirmed.emit()
	if not (add_dialog.visible and add_dialog.error.text.contains("n") and editor.doc.nodes == before_duplicate):
		printerr("FAIL: adding a duplicate silently replaced the existing threshold")
		quit(1)
		return
	assert(editor.doc.revision == revision_before and editor.doc.past.size() == undo_before)
	# The author can correct the rejected add without reopening it. Same variable,
	# different operator on this answer is a legal independent bound.
	add_dialog.operation.select(Schema.RULES.find("below"))
	add_dialog.change_operation(add_dialog.operation.selected)
	add_dialog.input.text = "7"
	add_dialog.confirmed.emit()
	assert(not add_dialog.visible and editor.doc.nodes.gate.choices[0].below.n == 7)
	assert(editor.doc.nodes.gate.choices[0].at_least.n == 2)
	editor.doc.remove_rule(0,"below","n")
	assert(editor.doc.nodes == before_duplicate)
	editor.undo()
	assert(editor.doc.nodes.gate.choices[0].below.n == 7)
	editor.undo()
	assert(editor.doc.nodes == before_duplicate)
	dialog = editor.rule_dialog(0,"at_least","n",2)
	assert(not dialog.existing.visible and not dialog.variable.editable)
	assert(dialog.variable.text == "n" and dialog.kind.disabled)
	dialog.input.text = "3"
	dialog.confirmed.emit()
	assert(editor.doc.nodes.gate.choices[0].at_least.n == 3)
	assert(editor.doc.preview("high").flags.n == 3)
	editor.undo()
	assert(editor.doc.nodes.gate.choices[0].at_least.n == 2)
	editor.queue_free()
	await process_frame
	await process_frame
	print("PASS delayed rules")
	quit()
