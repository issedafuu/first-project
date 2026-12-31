extends ConfirmationDialog

const Schema = preload("res://validate.gd")
signal locate(id: String)
var search := LineEdit.new()
var results := ItemList.new()
var note := Label.new()
var records := []
var category := OptionButton.new()

func _init(nodes: Dictionary):
	title = "Поиск по сценарию"
	ok_button_text = "К сцене"
	cancel_button_text = "Закрыть"
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation",10)
	add_child(form)
	var bar := HBoxContainer.new()
	form.add_child(bar)
	search.placeholder_text = "Название, реплика, персонаж, ответ или переменная"
	search.clear_button_enabled = true
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(search)
	for text in ["Все сцены","Развилки","Финалы","Без входа","С правилами"]:
		category.add_item(text)
	bar.add_child(category)
	results.custom_minimum_size = Vector2(640,254)
	results.size_flags_vertical = Control.SIZE_EXPAND_FILL
	form.add_child(results)
	form.add_child(note)
	note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var incoming := {}
	for scene in nodes:
		for edge in nodes[scene].get("choices",[]):
			incoming[edge.to] = incoming.get(edge.to,0)+1
	for id in nodes:
		var node: Dictionary = nodes[id]
		var terms := PackedStringArray([id,node.get("title",""),node.get("speaker",""),node.text])
		var edges: Array = node.get("choices",[])
		var variables := {}
		for edge in edges:
			terms.append_array(PackedStringArray([edge.id,edge.label,edge.to]))
			for field in Schema.RULES:
				for key in edge.get(field,{}):
					variables[key] = true
		terms.append_array(PackedStringArray(variables.keys()))
		var caption: String = node.get("title","").strip_edges()
		var line: String = node.get("speaker","") + "  " + node.text.replace("\n"," ")
		var label: String = (caption+"   ·   " if caption else "") + id + "     " + line.strip_edges().left(74)
		records.append({"id":id,"label":label,"terms":" ".join(terms).to_lower(),"total":edges.size(),
			"inputs":incoming.get(id,0),"vars":variables.size()})
	search.text_changed.connect(filter)
	search.text_submitted.connect(func(_text): activate())
	category.item_selected.connect(func(_index): filter(search.text))
	results.item_activated.connect(func(_index): activate())
	results.item_selected.connect(update_note)
	confirmed.connect(jump)
	visibility_changed.connect(func():
		if visible:
			search.grab_focus.call_deferred()
		else:
			queue_free())
	filter("")

func filter(text: String):
	results.clear()
	var words := text.strip_edges().to_lower().split(" ",false)
	for item in records:
		if not [true,item.total > 1,item.total == 0,item.id != "start" and item.inputs == 0,item.vars > 0][category.selected]:
			continue
		var found := true
		for word in words:
			if not item.terms.contains(word):
				found = false
				break
		if found:
			var index := results.add_item(item.label)
			results.set_item_metadata(index,item)
	get_ok_button().disabled = results.item_count == 0
	if results.item_count:
		results.select(0)
		results.ensure_current_is_visible()
		update_note(0)
	else:
		note.text = "Совпадений нет. Измените запрос или фильтр."

func update_note(index: int):
	var item: Dictionary = results.get_item_metadata(index)
	note.text = "Найдено %d из %d    ·    Входов %d    ·    Выходов %d    ·    Переменных %d" % [results.item_count,records.size(),item.inputs,item.total,item.vars]

func jump():
	if not results.get_selected_items().is_empty():
		locate.emit(results.get_item_metadata(results.get_selected_items()[0]).id)

func activate():
	if results.item_count:
		jump()
		hide()
