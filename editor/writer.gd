extends ConfirmationDialog

signal added(id: String)
var editor
var source := TextEdit.new()
var speaker := LineEdit.new()
var parse_names := CheckBox.new()
var label := LineEdit.new()
var style := OptionButton.new()
var automatic := CheckBox.new()
var preview := ItemList.new()
var hint := Label.new()
var rows := []

func _init(host):
	editor = host
	title = "Добавить реплики"
	ok_button_text = "Создать последовательность"
	cancel_button_text = "Отмена"
	dialog_hide_on_ok = false
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation",8)
	add_child(form)
	var note := Label.new()
	note.text = "Одна реплика на строку. Пустые строки пропускаются. До 64 карточек за раз."
	form.add_child(note)
	var top := HBoxContainer.new()
	form.add_child(top)
	speaker.placeholder_text = "Общий говорящий, если нужен"
	speaker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speaker.text_changed.connect(refresh.unbind(1))
	top.add_child(speaker)
	parse_names.text = "Читать имя до двоеточия"
	parse_names.toggled.connect(refresh.unbind(1))
	top.add_child(parse_names)
	var columns := HBoxContainer.new()
	form.add_child(columns)
	source.custom_minimum_size = Vector2(365,225)
	source.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	source.placeholder_text = "Введите или вставьте текст"
	source.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	source.text_changed.connect(refresh)
	columns.add_child(source)
	preview.custom_minimum_size = Vector2(355,225)
	preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(preview)
	var lower := HBoxContainer.new()
	form.add_child(lower)
	label.text = "" if editor.doc.nodes[editor.doc.selected].has("choices") else "Далее"
	label.placeholder_text = "Подпись нового ответа"
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text_changed.connect(refresh.unbind(1))
	lower.add_child(label)
	for text in ["Без постановки","Продолжить кадр и фоновые звуки","Повторить всю постановку"]:
		style.add_item(text)
	style.select(1)
	lower.add_child(style)
	automatic.text = "Разрешить авточтение новых одиночных переходов"
	form.add_child(automatic)
	hint.custom_minimum_size = Vector2(680,45)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(hint)
	confirmed.connect(commit)
	visibility_changed.connect(func():
		if visible:
			source.grab_focus.call_deferred()
		else:
			queue_free())
	refresh()

func refresh():
	rows.clear()
	preview.clear()
	var error := ""
	var lines := source.text.split("\n")
	for i in lines.size():
		var line := lines[i].strip_edges()
		if line.is_empty():
			continue
		var who := speaker.text.strip_edges()
		var delimiter := line.find(":")
		if parse_names.button_pressed and delimiter > 0:
			who = line.left(delimiter).strip_edges()
			line = line.substr(delimiter+1).strip_edges()
		if line.is_empty():
			error = "Введите текст реплики в строке %d" % (i+1)
			break
		if rows.size() >= 64:
			error = "Разделите текст на части до 64 реплик"
			break
		rows.append({"text":line,"speaker":who})
		preview.add_item("%d   %s%s" % [rows.size(),who+"  ·  " if who else "",line.left(80)])
	if not error and not label.text.strip_edges():
		error = "Введите подпись нового ответа. Старые переходы останутся на месте."
	if not error and rows.is_empty():
		error = "Справа появятся реплики в порядке чтения."
	get_ok_button().disabled = not error.is_empty()
	hint.text = error if error else "Новых сцен %d. Добавится переход из «%s». Отменить можно одним действием." % [rows.size(),editor.doc.caption(editor.doc.selected)]

func commit():
	refresh()
	if get_ok_button().disabled:
		return
	var positions := []
	var origin: Vector2 = editor.cards[editor.doc.selected].position_offset
	var right := origin.x
	for card in editor.cards.values():
		right = maxf(right,card.position_offset.x + maxf(220,card.size.x))
	for i in rows.size():
		var row := floori(i/5.0)
		var column := i%5 if row%2 == 0 else 4-i%5
		positions.append(Vector2(right+75+column*310,origin.y+row*245))
	var ids: Array = editor.doc.append_lines(rows,positions,label.text.strip_edges(),style.selected,automatic.button_pressed)
	if ids:
		added.emit(ids.front())
		hide()
