extends AcceptDialog

var editor
var list := ItemList.new()
var field := LineEdit.new()
var hint := Label.new()
var rename_button: Button
var current := Label.new()
var actions := HBoxContainer.new()

func _init(host):
	editor = host
	title = "Мои проекты"
	ok_button_text = "Закрыть"
	visibility_changed.connect(func():
		if not visible:
			queue_free())
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation",10)
	add_child(form)
	current.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	current.modulate = editor.Gold
	form.add_child(current)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.custom_minimum_size.y = 145
	list.item_activated.connect(func(_i): request_open())
	list.item_selected.connect(select)
	form.add_child(list)
	var row := HBoxContainer.new()
	form.add_child(row)
	editor.action(row,"Открыть выбранный",request_open)
	rename_button = editor.action(row,"Переименовать",rename_project)
	editor.action(row,"Импорт…",choose.bind(false))
	editor.action(row,"Передать…",choose.bind(true)).tooltip_text = "Редактируемая копия для доверенного соавтора, включая сохранённые заметки и отклонённые варианты"
	field.max_length = 64
	field.placeholder_text = "Название нового проекта или новое имя выбранного"
	form.add_child(field)
	form.add_child(actions)
	editor.action(actions,"Создать пустой",create.bind(false))
	editor.action(actions,"Сохранить текущий как…",create.bind(true))
	editor.action(actions,"Собрать для Windows…",choose_release)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(510,50)
	form.add_child(hint)
	rebuild(editor.project_id)

func rebuild(active: String):
	list.clear()
	current.text = "Сейчас открыт   ·   " + editor.project_title
	list.add_item("Общий черновик")
	list.set_item_metadata(0,"")
	var index := 0
	for entry in editor.projects.catalog():
		var i := list.add_item(entry.title + "    ·    " + entry.id.left(6))
		list.set_item_metadata(i,entry.id)
		if entry.id == active:
			index = i
	list.select(index)
	list.ensure_current_is_visible()
	select(index)

func select(index: int):
	var id: String = list.get_item_metadata(index)
	rename_button.disabled = id == ""
	field.text = "" if id == "" else editor.projects.metadata(id).get("title","")
	hint.text = "«Передать…» сохраняет и авторские материалы. Для читателя выберите «Собрать для Windows…»."

func selected() -> String:
	return list.get_item_metadata(list.get_selected_items()[0])

func rename_project():
	var id := selected()
	if not editor.projects.rename(id,field.text):
		hint.text = "Проверьте название и возможность записи"
		return
	if editor.project_id == id:
		editor.set_title(field.text.strip_edges())
	rebuild(id)

func create(copy: bool):
	if not editor.projects.title_ok(field.text):
		hint.text = "Введите название проекта"
		field.grab_focus()
		return
	if not copy and editor.doc.saved != editor.doc.nodes:
		confirm_change(make_project.bind(false))
	else:
		make_project(copy)

func make_project(copy: bool):
	var nodes: Dictionary = editor.doc.nodes if copy else {"start":{"text":"Новая история"}}
	var id: String = editor.projects.create(field.text,nodes,editor.asset_root,"",copy)
	if id == "":
		hint.text = editor.projects.error
		return
	switch_to(id)

func request_open():
	var id := selected()
	if id == editor.project_id:
		hide()
	elif editor.doc.saved != editor.doc.nodes:
		confirm_change(switch_to.bind(id))
	else:
		switch_to(id)

func confirm_change(callback: Callable):
	var prompt := ConfirmationDialog.new()
	prompt.name = "Switch"
	prompt.dialog_text = "В текущем проекте есть изменения. Перейти без сохранения?"
	prompt.ok_button_text = "Перейти без сохранения"
	prompt.cancel_button_text = "Остаться"
	prompt.confirmed.connect(callback)
	prompt.visibility_changed.connect(func():
		if not prompt.visible:
			prompt.queue_free())
	add_child(prompt)
	prompt.popup_centered()

func switch_to(id: String):
	var problem: String = editor.switch_project(id)
	if problem:
		hint.text = problem
	else:
		hide()

func choose(sending: bool):
	if not sending and editor.doc.saved != editor.doc.nodes:
		confirm_change(pick.bind(false))
	else:
		pick(sending)

func pick(sending: bool):
	var picker := FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	if sending:
		picker.title = "Копия для доверенного соавтора"
		var notice := Label.new()
		notice.text = "В копии останутся сохранённые заметки и отклонённые варианты. Для читателя используйте «Собрать для Windows…»."
		notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		picker.get_vbox().add_child(notice)
		picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
		picker.dir_selected.connect(send_copy)
	else:
		picker.title = "Импортировать проект как отдельную копию"
		picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		picker.add_filter("project.json","Карточка проекта")
		picker.file_selected.connect(receive_copy)
	add_child(picker)
	picker.visibility_changed.connect(func():
		if not picker.visible:
			picker.queue_free())
	picker.popup_centered_ratio(.8)

func send_copy(parent: String):
	var path: String = editor.projects.send(parent,editor.project_title,editor.doc.nodes,editor.asset_root)
	hint.text = editor.projects.error if not path else "Передайте всю папку " + path
	hint.tooltip_text = hint.text

func receive_copy(path: String):
	var id: String = editor.projects.receive(path)
	if id:
		switch_to(id)
	else:
		hint.text = editor.projects.error

var publisher := preload("res://editor/publisher.gd").new()

func choose_release():
	if editor.project_id.is_empty():
		hint.text = "Введите название и нажмите «Сохранить текущий как…». Затем откройте «Проекты» снова."
		return
	if not publisher.available():
		hint.text = "Нет шаблона player рядом с редактором. Для экспорта нужна сборка Studio."
		return
	var picker := FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	picker.title = "Куда собрать открытую новеллу «" + editor.project_title + "»?"
	picker.dir_selected.connect(publish)
	add_child(picker)
	picker.visibility_changed.connect(func():
		if not picker.visible:
			picker.queue_free())
	picker.popup_centered_ratio(.8)

func publish(parent: String):
	var path := publisher.publish(parent,editor.projects,editor.project_id,editor.doc.nodes)
	hint.text = publisher.error if not path else "Готово. Передайте всю папку " + path + " и запустите Player.exe."
	hint.tooltip_text = hint.text
