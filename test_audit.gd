extends SceneTree

const Audit = preload("res://editor/audit.gd")
const Demo = preload("res://demo.json")

func _initialize():
	call_deferred("run")

func has_issue(scan, kind: String, node: String) -> bool:
	return scan.findings.any(func(item): return item.kind == kind and item.node == node)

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
	report.play_btn.pressed.emit()
	assert(editor.player.story.status() == "blocked" and not editor.player.story.flags.kept)
	editor.close_preview()
	editor.check_story()
	report = editor.get_child(-1)
	report.jump.pressed.emit()
	assert(editor.doc.selected == "train")
	editor.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	print("PASS graph audit")
	quit()
