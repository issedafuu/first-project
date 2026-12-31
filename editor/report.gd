extends AcceptDialog

signal locate(id: String)
signal simulate(state: int)
const TYPES = {"unreachable":"Нет пути к сцене", "blocked":"Все ответы закрыты",
	"disabled":"Ответ никогда не доступен", "loop":"Цикл без выхода", "end":"Финал"}
var audit
var records := []
var list := ItemList.new()
var detail := RichTextLabel.new()
var play_btn := Button.new()
var jump := Button.new()
var selected := -1

func _init(scan):
	audit = scan
	title = "Проверка сюжета"
	ok_button_text = "Закрыть"
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	add_child(body)
	var summary := Label.new()
	body.add_child(summary)
	summary.text = "Сцены  %d / %d      Состояния  %d      Состояния финалов¹  %d      Замечания  %d" % [
		audit.reached.size(),audit.nodes.size(),audit.states.size(),audit.endings.size(),audit.findings.size()]
	summary.modulate = Color("efbd83")
	if audit.invalid != "" or audit.truncated:
		var warning := Label.new()
		warning.modulate = Color("ffac93")
		warning.text = "Достигнут предел проверки. Результат неполный." if audit.truncated else audit.invalid
		body.add_child(warning)
	records = audit.findings.duplicate()
	for i in audit.endings:
		records.append({"kind":"end","node":audit.states[i].id,"state":i})
	list.custom_minimum_size = Vector2(820,185)
	for record in records:
		var suffix := "  ·  "+str(record.choice) if record.has("choice") else ""
		list.add_item("%s   /   %s%s" % [record.node,TYPES[record.kind],suffix])
	list.item_selected.connect(show_record)
	body.add_child(list)
	detail.custom_minimum_size = Vector2(820,147)
	body.add_child(detail)
	var actions := HBoxContainer.new()
	body.add_child(actions)
	jump.text = "К карточке"
	play_btn.text = "Открыть в игре"
	jump.disabled = true
	play_btn.disabled = true
	actions.add_child(jump)
	actions.add_child(play_btn)
	jump.pressed.connect(func():
		locate.emit(records[selected].node)
		hide())
	play_btn.pressed.connect(func():
		simulate.emit(records[selected].state)
		hide())
	var note := Label.new()
	note.text = "¹ Совпадающие сцены с одинаковыми переменными объединены. Показан один кратчайший путь."
	note.add_theme_font_size_override("font_size",14)
	body.add_child(note)
	if records.size():
		list.select(0)
		show_record(0)
	visibility_changed.connect(func():
		if not visible:
			queue_free())

func show_record(i: int):
	selected = i
	var entry: Dictionary = records[i]
	var state: int = entry.state
	jump.disabled = false
	play_btn.disabled = state < 0
	var text := ""
	if state < 0:
		text = explain_unreachable(entry.node)
	else:
		var steps := PackedStringArray(["start"])
		var session = audit.replay(state)
		for step in session.history:
			steps.append("%s → %s" % [step.choice,step.to])
		text = "Путь   " + "   /   ".join(steps) + "\nПеременные   " + JSON.stringify(session.flags)
		if entry.kind == "blocked" or entry.kind == "disabled":
			var failed_keys := {}
			if entry.kind == "disabled":
				text += "\nПоказан достижимый путь с наименьшим числом невыполненных условий."
			for edge in audit.nodes[entry.node].choices:
				if not entry.has("choice") or entry.choice == edge.id:
					var rules := PackedStringArray()
					for field in audit.Schema.CONDITIONS:
						for key in edge.get(field,{}):
							if audit.Story.condition_matches(field,key,edge[field][key],session.flags):
								continue
							failed_keys[key] = true
							var actual := JSON.stringify(session.flags[key]) if session.flags.has(key) else "не задано"
							rules.append("%s %s %s (сейчас %s)" % [key,audit.Schema.CONDITIONS[field],JSON.stringify(edge[field][key]),actual])
					text += "\n«%s»: не выполнено: %s" % [edge.label,", ".join(rules)]
					for pair in incompatible_pairs(edge):
						text += "\nНесовместимые условия: " + pair
			text += "\nЗначения на показанном пути:\n" + "\n".join(value_origins(state,failed_keys))
		if entry.kind == "loop":
			text += "\nВнутри цикла состояний %d. Добавьте доступный выход." % entry.size
			var steps_inside := PackedStringArray()
			for edge in audit.loop_example(state):
				steps_inside.append("«%s» [%s] → %s" % [edge.label,edge.id,edge.to])
			text += "\nКратчайший повтор (возврат к тем же значениям): " + "   /   ".join(steps_inside)

	detail.text = text


# Walk the displayed BFS witness, not other histories that may converge here.
# Read the actual before/after states so a clamped counter or identical set
# is not mistaken for the last effective change. Do not store a trace per state.
func value_origins(state: int, keys: Dictionary) -> PackedStringArray:
	var unresolved := keys.duplicate()
	var found := {}
	for key in keys:
		if not audit.states[state].flags.has(key):
			found[key] = "%s: не задавалась на этом пути" % key
			unresolved.erase(key)
	while state >= 0 and not unresolved.is_empty():
		var after: Dictionary = audit.states[state]
		state = after.parent
		if state < 0:
			break
		var before: Dictionary = audit.states[state]
		var source := ""
		for key in unresolved.keys():
			if before.flags.get(key) == after.flags.get(key):
				continue
			if source.is_empty():
				for edge in audit.nodes[before.id].choices:
					if edge.id == after.choice:
						source = "%s / «%s» [%s]" % [before.id,edge.label,edge.id]
						break
			var old := JSON.stringify(before.flags[key]) if before.flags.has(key) else "не задано"
			found[key] = "%s: %s → %s · %s" % [key,old,JSON.stringify(after.flags[key]),source]
			unresolved.erase(key)
	var lines := PackedStringArray()
	for key in keys:
		if found.has(key):
			lines.append(found[key])
	return lines

# Static contradictions on this answer, not guesses about other scenes.
# All conditions require a present flag. Numeric flags may be fractional:
# a narrow non-empty half-open range is not by itself a contradiction.
func incompatible_pairs(edge: Dictionary) -> PackedStringArray:
	var pairs := PackedStringArray()
	for key in edge.get("if",{}):
		var required: Variant = edge["if"][key]
		for field in ["unless","at_least","below"]:
			if edge.get(field,{}).has(key) and not audit.Story.condition_matches(field,key,edge[field][key],{key:required}):
				pairs.append("%s = %s и %s %s %s" % [key,JSON.stringify(required),key,
					audit.Schema.CONDITIONS[field],JSON.stringify(edge[field][key])])
	for key in edge.get("at_least",{}):
		if edge.get("below",{}).has(key) and edge.at_least[key] >= edge.below[key]:
			pairs.append("%s ≥ %s и %s < %s" % [key,JSON.stringify(edge.at_least[key]),key,JSON.stringify(edge.below[key])])
	return pairs

# Only complete audits create unreachable records. A static link from a
# reachable source to an unreachable target must be disabled on every visit.
func explain_unreachable(target: String) -> String:
	const LIMIT := 5
	var reachable := PackedStringArray()
	var isolated := PackedStringArray()
	var count := 0
	for source in audit.nodes:
		for edge in audit.nodes[source].get("choices",[]):
			if edge.to != target:
				continue
			count += 1
			var prefix := "%s / «%s» [%s]: " % [source,edge.label,edge.id]
			if audit.reached.has(source):
				if reachable.size() < LIMIT:
					reachable.append(prefix + "ответ закрыт на всех путях")
			elif isolated.size() < LIMIT:
				isolated.append(prefix + "исходная сцена недостижима")
	if count == 0:
		return "Нет входящих переходов. Свяжите эту карточку с достижимой сценой."
	var lines := reachable + isolated.slice(0,LIMIT-reachable.size())
	if count > lines.size():
		lines.append("Ещё входящих переходов: %d." % (count-lines.size()))
	return "Входящие переходы:\n" + "\n".join(lines)
