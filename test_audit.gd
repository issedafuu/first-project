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
	# The direct visit has four failed conditions. The counter route only
	# misses the upper bound; an equal but longer detour must not replace it.
	var gates := {"start":{"text":"A","choices":[
		{"id":"direct","label":"A","to":"gate","set":{"stamp":false,"line":"B","visits":1,"late":4}},
		{"id":"near","label":"B","to":"hall","set":{"stamp":true,"line":"A","visits":1,"late":4}},
		{"id":"detour","label":"C","to":"delay","set":{"stamp":true,"line":"A","visits":3,"late":4}}]},
		"hall":{"text":"H","choices":[{"id":"arrive","label":"H","to":"gate","counter":{"visits":{"by":1,"min":0,"max":5}}}]},
		"delay":{"text":"D","choices":[{"id":"via","label":"D","to":"hall"}]},
		"gate":{"text":"G","choices":[{"id":"open","label":"Вход","to":"end","if":{"stamp":true},
			"unless":{"line":"B"},"at_least":{"visits":2},"below":{"late":4}}]},
		"end":{"text":"E"},"island":{"text":"I","choices":[{"id":"also","label":"Обход","to":"end"}]},
		"alone":{"text":"N"}}
	# All predicates must agree on absence; threshold boundary is inclusive
	# for at_least and exclusive for below. No numeric weighting is used.
	for rule in [["if",false,true,false],["unless",false,false,true],
		["at_least",2,true,false],["below",2,false,true]]:
		var other: Variant = true if typeof(rule[1]) == TYPE_BOOL else 1
		assert(not Audit.Story.condition_matches(rule[0],"v",rule[1],{}))
		assert(Audit.Story.condition_matches(rule[0],"v",rule[1],{"v":rule[1]}) == rule[2])
		assert(Audit.Story.condition_matches(rule[0],"v",rule[1],{"v":other}) == rule[3])
	var probe := Audit.new(gates)
	var witness: Dictionary = probe.findings.filter(func(e): return e.kind == "disabled" and e.node == "gate")[0]
	if probe.route(witness.state) != ["near","arrive"]:
		printerr("Wrong witness for mixed rules: ",probe.route(witness.state))
		quit(1)
		return
	assert(not Audit.new(gates,2).findings.any(func(e): return e.kind == "disabled" or e.kind == "unreachable"))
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
	editor.doc.replace(gates)
	editor.draw_all()
	editor.check_story()
	report = editor.get_child(-1)
	for i in report.records.size():
		var rec = report.records[i]
		report.show_record(i)
		if rec.kind == "disabled" and rec.node == "gate":
			assert(report.detail.text.contains("late < 4") and not report.detail.text.contains("stamp ="))
			assert(report.detail.text.contains("late: не задано → 4 · start / «B» [near]"))
			assert(not report.detail.text.contains("line ≠") and not report.detail.text.contains("visits ≥"))
		elif rec.kind == "unreachable" and rec.node == "end":
			assert(report.detail.text.contains("gate / «Вход»") and report.detail.text.contains("ответ закрыт"))
			assert(report.detail.text.contains("island / «Обход»") and report.detail.text.contains("исходная сцена недостижима"))
		elif rec.kind == "unreachable" and rec.node == "alone":
			assert(report.detail.text.contains("Нет входящих переходов"))
	for i in report.records.size():
		if report.records[i].kind == "disabled" and report.records[i].node == "gate":
			report.show_record(i)
			report.play_btn.pressed.emit()
			break
	assert(editor.player.story.current == "gate" and editor.player.story.flags.visits == 2)
	editor.close_preview()
	# A missing value on this route is different from conditions that no value
	# can satisfy. Read the diagnosis in the actual editor's report.
	var fixture := {"start":{"text":"A","choices":[
		{"id":"range","label":"Диапазон","to":"end","at_least":{"n":3},"below":{"n":3}},
		{"id":"opposite","label":"Флаг","to":"end","if":{"ok":false},"unless":{"ok":false}},
		{"id":"equal_lower","label":"Число","to":"end","if":{"n":2.5},"at_least":{"n":3}},
		{"id":"equal_upper","label":"Число","to":"end","if":{"n":3},"below":{"n":3}},
		{"id":"flag_ok","label":"Другой флаг","to":"end","if":{"ok":false},"unless":{"ok":true}},
		{"id":"other_range","label":"Обратный интервал","to":"end","at_least":{"n":4},"below":{"n":3}},
		{"id":"possible","label":"Условие","to":"end","at_least":{"n":2.5},"below":{"n":3},"unless":{"n":2.5}},
		{"id":"different","label":"Условие","to":"end","at_least":{"n":3},"below":{"m":3}},
		{"id":"compatible","label":"Условие","to":"end","if":{"n":3},"at_least":{"n":3},"below":{"n":4}},
		{"id":"pass","label":"Без условий","to":"end"}]},"end":{"text":"E"}}
	var expected := {"range":["n ≥ 3","n < 3"], "opposite":["ok = false","ok ≠ false"],
		"equal_lower":["n = 2.5","n ≥ 3"],"equal_upper":["n = 3","n < 3"],"other_range":["n ≥ 4","n < 3"]}
	editor.doc.replace(fixture)
	editor.draw_all()
	editor.check_story()
	report = editor.get_child(-1)
	var checked := 0
	for i in report.records.size():
		var rec: Dictionary = report.records[i]
		if rec.kind != "disabled":
			continue
		report.show_record(i)
		var message: String = report.detail.text
		var hint := "Несовместимые условия: "
		if message.contains(hint) != expected.has(rec.choice):
			printerr("Incorrect conflict diagnosis for ",rec.choice,": ",message)
			quit(1)
			return
		if expected.has(rec.choice):
			var line: String = message.split(hint, true, 1)[1].split("\n")[0]
			for predicate in expected[rec.choice]:
				assert(line.contains(predicate))
		assert(message.contains("не задано"))
		checked += 1
	assert(checked == 9 and editor.doc.nodes == fixture)
	var incomplete := Audit.new(fixture,1)
	assert(incomplete.truncated and not incomplete.findings.any(func(f): return f.kind == "disabled"))
	report.hide()
	await process_frame
	# A fan-in with dead source cards before a reachable gate must still
	# show the actionable entry within the five displayed examples.
	var fan := {"start":{"text":"S","choices":[{"id":"go","label":"Go","to":"gate"}]}}
	for n in range(6):
		fan["orphan%d" % n] = {"text":"O","choices":[{"id":"side","label":"Side","to":"target"}]}
	fan["gate"] = {"text":"G","choices":[{"id":"lock","label":"Gate","to":"target","if":{"ready":true}}]}
	fan["target"] = {"text":"T"}
	editor.doc.replace(fan)
	editor.draw_all()
	editor.check_story()
	report = editor.get_child(-1)
	var selected_target := false
	for i in report.records.size():
		if report.records[i].kind == "unreachable" and report.records[i].node == "target":
			report.show_record(i)
			var rows: PackedStringArray = report.detail.text.split("\n")
			if rows.size() != 7 or not rows[1].begins_with("gate /") or not rows[-1].ends_with("2."):
				printerr("FAIL: the reachable gate is buried in a truncated incoming-links report: ",rows)
				quit(1)
				return
			assert(rows[2].begins_with("orphan0 /") and rows[5].begins_with("orphan3 /"))
			selected_target = true
	assert(selected_target and editor.doc.nodes == fan)
	report.hide()
	await process_frame
	# Reproduce a closed cycle through Studio, with the same scene ID on both
	# sides of the first action but a different flag. A disabled first answer
	# must not shift the displayed ID; a longer live detour is not the example.
	var loop_nodes := {"start":{"text":"S","choices":[{"id":"enter","label":"Войти","to":"hub","set":{"phase":false}}]},
		"hub":{"text":"H","choices":[
			{"id":"sealed","label":"Закрыто","to":"end","if":{"key":true}},
			{"id":"long","label":"Обойти","to":"side","if":{"phase":false}},
			{"id":"flip","label":"Переключить","to":"hub","if":{"phase":false},"set":{"phase":true}},
			{"id":"undo","label":"Вернуть","to":"hub","if":{"phase":true},"set":{"phase":false}}]},
		"side":{"text":"B","choices":[{"id":"via","label":"Дальше","to":"far"}]},
		"far":{"text":"C","choices":[{"id":"back","label":"Назад","to":"hub"}]},
		"end":{"text":"E"}}
	editor.doc.replace(loop_nodes)
	editor.draw_all()
	editor.check_story()
	report = editor.get_child(-1)
	var tested_loop := false
	for i in report.records.size():
		var rec: Dictionary = report.records[i]
		if rec.kind != "loop":
			continue
		report.show_record(i)
		var shown: String = report.detail.text
		if not shown.contains("«Переключить» [flip]") or not shown.contains("«Вернуть» [undo]"):
			printerr("FAIL: report has no executable repeat for the trapped state: ",shown)
			quit(1)
			return
		assert(shown.find("[flip]") < shown.find("[undo]"))
		assert(not shown.contains("[long]") and not shown.contains("[sealed]"))
		report.play_btn.pressed.emit()
		var player_story = editor.player.story
		var before := Audit.state_key(player_story.current, player_story.flags)
		assert(player_story.choose_id("flip") and Audit.state_key(player_story.current, player_story.flags) != before)
		assert(player_story.choose_id("undo") and Audit.state_key(player_story.current, player_story.flags) == before)
		editor.close_preview()
		tested_loop = true
		break
	assert(tested_loop and editor.doc.nodes == loop_nodes)
	var only := {"start":{"text":"S","choices":[{"id":"stay","label":"Остаться","to":"start"}]}}
	var one := Audit.new(only)
	assert(one.loop_example(0).size() == 1 and one.loop_example(0)[0].id == "stay")
	assert(partial.loop_example(0).is_empty() and good.loop_example(0).is_empty())
	# The shared gate's shortest witness contains two no-op writes; neither
	# caused the failed conditions. A state on the other branch is not a witness.
	var provenance := {"start":{"text":"S","choices":[
		{"id":"take","label":"Взять","to":"hall","set":{"n":1,"ready":true}},
		{"id":"side","label":"В сторону","to":"away","set":{"missing":true}}]},
		"hall":{"text":"H","choices":[{"id":"turn","label":"Повернуть","to":"later",
			"set":{"ready":false},"counter":{"n":{"by":5,"min":0,"max":3}}}]},
		"later":{"text":"L","choices":[{"id":"again","label":"Повторить","to":"gate",
			"set":{"ready":false},"counter":{"n":{"by":1,"min":0,"max":3}}}]},
		"gate":{"text":"G","choices":[{"id":"locked","label":"Вход","to":"away",
			"if":{"ready":true,"missing":true},"below":{"n":3}}]},"away":{"text":"A"}}
	editor.doc.replace(provenance)
	editor.draw_all()
	editor.check_story()
	report = editor.get_child(-1)
	var inspected := 0
	for i in report.records.size():
		var rec: Dictionary = report.records[i]
		if rec.node != "gate" or rec.kind not in ["blocked","disabled"]:
			continue
		report.show_record(i)
		var message: String = report.detail.text
		if not message.contains("ready: true → false") or not message.contains("n: 1 → 3"):
			printerr("Missing last change on the reported path: ",message)
			quit(1)
			return
		assert(message.count("hall / «Повернуть» [turn]") == 2)
		assert(not message.contains("[again]") and not message.contains("[side]"))
		assert(message.contains("missing: не задавалась на этом пути"))
		inspected += 1
	assert(inspected == 2 and editor.doc.nodes == provenance)
	editor.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	print("PASS graph audit")
	quit()
