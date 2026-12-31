extends SceneTree

const Audit = preload("res://editor/audit.gd")
const Demo = preload("res://demo.json")

func _initialize():
	call_deferred("run")

func has_issue(scan, kind: String, node: String) -> bool:
	return scan.findings.any(func(item): return item.kind == kind and item.node == node)

# The first path is shorter but lacks three requirements. Two later paths
# both lack one; the shorter of those must be the reproducible witness.
func delayed_gate() -> Dictionary:
	return {
		"start":{"text":"A","choices":[
			{"id":"direct","label":"A","to":"gate"},
			{"id":"late","label":"B","to":"detour","set":{"ticket":true,"color":"blue","other":true}},
			{"id":"closer","label":"C","to":"turn","set":{"ticket":true,"color":"blue"}}
		]},
		"detour":{"text":"B","choices":[{"id":"walk","label":"D","to":"turn"}]},
		"turn":{"text":"C","choices":[{"id":"arrive","label":"E","to":"gate"}]},
		"gate":{"text":"D","choices":[
			{"id":"inspect","label":"Осмотреть","to":"end","if":{"ticket":true,"color":"blue","stamp":false}},
			{"id":"leave","label":"Уйти","to":"end"}]},
		"end":{"text":"E"}
	}

func run():
	var good := Audit.new(Demo.data)
	assert(good.findings.is_empty() and not good.truncated)
	assert(good.states.size() == 7 and good.endings.size() == 2)
	assert(good.reached.size() == 6 and good.count == 6)
	var broken = Demo.data.duplicate(true)
	broken.train.choices[1]["if"].kept = true
	var scan := Audit.new(broken)
	assert(has_issue(scan,"blocked","train"))
	var bad = scan.findings[0].state
	assert(scan.route(bad) == ["go_bench","go_train"])
	assert(scan.replay(bad).status() == "blocked")
	var partial := Audit.new(broken,2)
	assert(partial.truncated and partial.findings.is_empty())
	var cycle := {"start":{"text":"A","choices":[{"id":"go","label":"A","to":"b"}]},
		"b":{"text":"B","choices":[{"id":"back","label":"B","to":"start"}]},
		"c":{"text":"C"}}
	var closed := Audit.new(cycle)
	assert(has_issue(closed,"loop","start") and has_issue(closed,"unreachable","c"))
	cycle.b.choices.append({"id":"exit","label":"C","to":"c","if":{"ready":true}})
	var disabled := Audit.new(cycle)
	assert(has_issue(disabled,"disabled","b") and has_issue(disabled,"loop","start"))
	cycle.b.choices[0]["set"] = {"ready":true}
	var unlock := Audit.new(cycle)
	assert(unlock.findings.is_empty() and unlock.endings.size() == 1)
	assert(unlock.route(unlock.endings[0]) == ["go","back","go","exit"])
	assert(Audit.new({}).invalid != "")
	assert(Audit.state_key("a",{"x":true,"y":1}) == Audit.state_key("a",{"y":1,"x":true}))
	var gate := Audit.new(delayed_gate())
	assert(gate.findings.size() == 1)
	var witness: Dictionary = gate.findings[0]
	assert(witness.kind == "disabled" and witness.choice == "inspect")
	assert(gate.route(witness.state) == ["closer","arrive"], "Expected closest reachable witness, not first visit")
	assert(gate.replay(witness.state).flags == {"ticket":true,"color":"blue"})
	# Truncation is not evidence that a choice is permanently disabled.
	assert(not has_issue(Audit.new(delayed_gate(),3),"disabled","gate"))
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = "user://audit-test-%s.json" % Time.get_ticks_usec()
	root.add_child(editor)
	editor.doc.replace(broken)
	editor.draw_all()
	editor.check_story()
	var report = editor.get_child(-1)
	await process_frame
	await process_frame
	assert(report.size.x <= 1070 and report.size.y <= 610)
	assert(report.detail.text.contains("go_bench"))
	assert(report.detail.text.contains("kept: нужно true, сейчас false"))
	report.play_btn.pressed.emit()
	assert(editor.player.story.status() == "blocked" and not editor.player.story.flags.kept)
	editor.close_preview()
	editor.check_story()
	report = editor.get_child(-1)
	report.jump.pressed.emit()
	assert(editor.doc.selected == "train")
	editor.doc.replace(delayed_gate())
	editor.draw_all()
	editor.check_story()
	report = editor.get_child(-1)
	assert(report.detail.text.contains("closer") and report.detail.text.contains("arrive"))
	assert(report.detail.text.contains("stamp: нужно false, сейчас не задано"))
	assert(not report.detail.text.contains("ticket: нужно"))
	report.play_btn.pressed.emit()
	assert(editor.player.story.current == "gate" and editor.player.story.flags == {"ticket":true,"color":"blue"})
	editor.close_preview()
	editor.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	print("PASS graph audit")
	quit()
