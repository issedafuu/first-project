extends VBoxContainer

const Document = preload("res://editor/document.gd")
const Demo = preload("res://demo.json")
const Schema = preload("res://validate.gd")
const Layout = {"start":[30,160], "pocket":[285,40], "bench":[285,290],
	"train":[540,160], "left":[795,40], "right":[795,290]}
const Gold = Color("efbd83")
const Blue = Color("81ccec")
var doc = Document.new(Demo.data)
var path := "user://draft.json"
var asset_root := "user://"
var projects = preload("res://editor/projects.gd").new()
var project_id := ""
var project_title := "Общий черновик"
const Recovery = preload("res://editor/recovery.gd")
var recovery := Recovery.new()
var recovery_timer := Timer.new()
var recovered := false
var legacy_path: String
var project_button: Button
var graph := GraphEdit.new()
var pane := VBoxContainer.new()
var info := Label.new()
var footer := HBoxContainer.new()
var bar := HBoxContainer.new()
var workspace := HBoxContainer.new()
var cards := {}
var ids := {}
var preview_panel: Control
var player
var dirty := Label.new()

func action(parent, title: String, callback: Callable):
	var button := Button.new()
	button.text = title
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func label_at(parent, value: String) -> Label:
	var label := Label.new()
	label.text = value
	parent.add_child(label)
	return label

func _ready():
	previous_auto_quit = get_tree().auto_accept_quit
	get_tree().auto_accept_quit = false
	if return_to_game.get_connections().size() > 0:
		action(bar, "← Игра", leave)
	add_theme_constant_override("separation", 10)
	add_child(bar)
	legacy_path = path
	recovery_timer.wait_time = 5
	recovery_timer.timeout.connect(checkpoint)
	add_child(recovery_timer)
	recovery_timer.start()
	project_button = action(bar, "Проекты", show_projects)
	project_button.modulate = Gold
	set_title(project_title)
	action(bar, "+ Сцена", add_scene)
	action(bar, "Отмена", undo)
	action(bar, "Повтор", undo.bind(true))
	action(bar, "Сохранить", save_doc)
	action(bar, "Перечитать", open_doc).tooltip_text = "Вернуться к записи на диске. Отмена вернёт правки."
	action(bar, "С нуля", blank)
	action(bar, "Перрон", reset_demo)
	action(bar, "▶ С начала", play.bind("start"))
	bar.add_child(dirty)
	add_child(workspace)
	workspace.size_flags_vertical = SIZE_EXPAND_FILL
	graph.size_flags_horizontal = SIZE_EXPAND_FILL
	graph.minimap_enabled = false
	graph.zoom = 0.72
	workspace.add_child(graph)
	graph.connection_request.connect(connect_cards)
	var scroll := ScrollContainer.new()
	scroll.name = "Inspector"
	scroll.custom_minimum_size.x = 320
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	workspace.add_child(scroll)
	pane.custom_minimum_size.x = 292
	pane.add_theme_constant_override("separation", 10)
	scroll.add_child(pane)
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(footer)
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	footer.add_child(info)
	action(footer,"Персонажи",show_characters)
	action(footer,"Библиотека",show_library)
	action(footer,"Найти сцену",navigate).tooltip_text = "Ctrl+F"
	action(footer,"Проверить сюжет",check_story)
	draw_all()
	graph.scroll_offset = Vector2.ZERO
	if path == "user://draft.json":
		var last = Document.Storage.read(projects.root.path_join("last.json"))
		if last is Dictionary and last.get("id") is String and last.id != "":
			var problem := switch_project(last.id)
			if not problem:
				return
			report(problem)
	if FileAccess.file_exists(path) or FileAccess.file_exists(path+".bak") or FileAccess.file_exists(path+".pending") or FileAccess.file_exists(path+".pending.bak"):
		var problem := switch_project("")
		if problem:
			recovered = true
			report(problem + " Используйте «Сохранить текущий как…».")

	if not recovery.path:
		recovery.attach(path,doc)

func checkpoint():
	# A recovered branch can journal edits without replacing the project itself.
	if recovered and not recovery.conflict:
		return
	if not recovery.checkpoint(doc):
		if recovered:
			report("Не удалось обновить копию восстановления. Сохраните текущий проект как новый.")
		else:
			report("Не удалось записать копию для восстановления. Сохраните проект.")

func set_title(value: String):
	project_title = value
	project_button.tooltip_text = "Открыт проект «" + value + "»"
	report()

func show_projects():
	var dialog = preload("res://editor/catalog.gd").new(self)
	add_child(dialog)
	dialog.popup_centered(Vector2i(610,470))
	return dialog

func switch_project(id: String) -> String:
	var candidate := Document.new(Demo.data)
	var next_path := legacy_path
	var base := "user://"
	var title := "Общий черновик"
	if id != "":
		var meta: Dictionary = projects.metadata(id)
		if meta.is_empty():
			return "Не удалось открыть карточку проекта"
		title = meta.title
		base = projects.folder_for(id)
		next_path = base.path_join("story.json")
	var note := "Проект открыт"
	var unavailable := ""
	if id != "" or FileAccess.file_exists(next_path) or FileAccess.file_exists(next_path+".bak"):
		var problem: String = candidate.open_from(next_path)
		if problem:
			if candidate.open_from(next_path+".bak"):
				unavailable = problem + ". Проверьте файл проекта."
				candidate.nodes = {}
			candidate.saved = {}
			note = "Открыта резервная копия. Сохраните её как новый проект."
	candidate.past.clear()
	var next_recovery := Recovery.new()
	var restored := next_recovery.attach(next_path,candidate)
	if unavailable:
		if not restored:
			return unavailable
		candidate.past.clear()
		note = "Сценарий повреждён. Правки восстановлены. Сохраните как новый проект."
	elif restored:
		note = restored
	recovered = candidate.saved.is_empty() or next_recovery.conflict
	if recovery.path != next_path:
		recovery.discard()
	recovery = next_recovery
	doc = candidate
	path = next_path
	asset_root = base
	project_id = id
	set_title(title)
	if legacy_path == "user://draft.json" and DirAccess.dir_exists_absolute(projects.root):
		if not Document.Storage.write(projects.root.path_join("last.json"),{"id":id}):
			note += " Не удалось запомнить выбор."
	draw_all(note)
	graph.scroll_offset = Vector2.ZERO
	workspace.get_node("Inspector").scroll_vertical = 0
	return ""

func report(message := ""):
	dirty.text = "  • Изменено" if doc.saved != doc.nodes else ""
	info.text = "   " + short(project_title) + "   /   " + (message if message else "Соедините «+» с входом сцены или выберите цель справа.   •   Средняя кнопка — панорама")

func draw_all(message := ""):
	graph.clear_connections()
	for card in cards.values():
		graph.remove_child(card)
		card.queue_free()
	cards.clear()
	ids.clear()
	for id in doc.nodes:
		var node = doc.nodes[id]
		var card := GraphNode.new()
		card.name = "Card%d" % cards.size()
		card.title = short(doc.caption(id))
		card.tooltip_text = doc.caption(id)
		card.custom_minimum_size.x = 220
		var pos = node.get("pos", Layout.get(id, [30, 30 + 180 * cards.size()]))
		card.position_offset = Vector2(pos[0], pos[1])
		graph.add_child(card)
		cards[id] = card
		ids[card.name] = id
		card.gui_input.connect(pick.bind(id))
		card.dragged.connect(moved.bind(id))
		var snippet := label_at(card, short(node.text))
		snippet.modulate = Color("c9d7e4")
		card.set_slot(0, true, 0, Blue, false, 0, Gold)
		for edge in node.get("choices", []):
			label_at(card, short(edge.label)).modulate = Gold
			card.set_slot(card.get_child_count()-1, false, 0, Blue, true, 0, Gold)
		label_at(card, "+  Переход").modulate = Blue
		card.set_slot(card.get_child_count()-1, false, 0, Blue, true, 0, Blue)
	for id in doc.nodes:
		var edges: Array = doc.nodes[id].get("choices", [])
		for i in edges.size():
			graph.connect_node(cards[id].name, i, cards[edges[i].to].name, 0)
	inspect_scene()
	report(message)

func short(value: String) -> String:
	return value.replace("\n"," ").left(19) + ("…" if value.length() > 19 else "")

func pick(event: InputEvent, id: String):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		doc.selected = id
		workspace.get_node("Inspector").scroll_vertical = 0
		inspect_scene()

func moved(_from: Vector2, to: Vector2, id: String):
	doc.move(id, to)
	report()

func connect_cards(source, port, target, _input):
	doc.selected = ids[source]
	var count: int = doc.nodes[doc.selected].get("choices", []).size()
	doc.link(ids[target], -1 if port == count else port)
	draw_all.call_deferred()

func inspect_scene():
	doc.group = ""
	for child in pane.get_children():
		pane.remove_child(child)
		child.queue_free()
	for id in cards:
		cards[id].selected = (id == doc.selected)
	var node: Dictionary = doc.nodes[doc.selected]
	label_at(pane, "СЦЕНА    /    " + doc.selected).modulate = Gold
	var speaker := LineEdit.new()
	speaker.placeholder_text = "Кто говорит"
	speaker.text = node.get("speaker", "")
	pane.add_child(speaker)
	speaker.text_changed.connect(update.bind("speaker", -1))
	var line := TextEdit.new()
	line.custom_minimum_size.y = 125
	line.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	line.text = node.text
	pane.add_child(line)
	line.text_changed.connect(func():
		if line.get_parent() == pane:
			update(line.text, "text", -1))
	var title := LineEdit.new()
	title.name = "SceneTitle"
	title.max_length = 64
	title.placeholder_text = "Название сцены для редактора"
	title.text = node.get("title","")
	title.text_changed.connect(func(value):
		doc.edit("title",value)
		cards[doc.selected].title = short(doc.caption(doc.selected))
		cards[doc.selected].tooltip_text = doc.caption(doc.selected)
		report())
	pane.add_child(title)
	action(pane, "▶   Играть отсюда", play_selected)
	action(pane, "+ Реплики после сцены", write_lines)
	action(pane, "Постановка кадра", compose)
	action(pane, "Звук и время", open_timeline)
	var transfer = action(pane, "Перенести постановку…", transfer_dialog)
	transfer.disabled = doc.nodes.size() < 2 or (node.get("shot",{}).is_empty() and node.get("audio",{}).is_empty())
	if not node.get("shot",{}).is_empty():
		var carry := CheckBox.new()
		carry.text = "Продолжать движение"
		carry.tooltip_text = "Сохранять ход камеры и анимации при смене реплики в той же локации. Новый вход запускает кадр заново."
		carry.button_pressed = node.shot.get("continuous",false)
		carry.toggled.connect(func(enabled):
			var shot: Dictionary = node.shot.duplicate(true)
			shot.continuous = enabled
			doc.apply_shot(shot)
			report())
		pane.add_child(carry)
	var edges: Array = node.get("choices", [])
	if edges.size() == 1:
		var automatic := CheckBox.new()
		automatic.text = "Разрешить автопереход"
		automatic.button_pressed = node.get("continue",false)
		automatic.toggled.connect(func(on):
			doc.set_continue(on)
			report())
		pane.add_child(automatic)
	label_at(pane, "ПЕРЕХОДЫ   /   %d" % edges.size()).modulate = Gold
	for i in edges.size():
		var edge = edges[i]
		var field := LineEdit.new()
		field.text = edge.label
		pane.add_child(field)
		field.text_changed.connect(update.bind("label", i))
		target_row(i, edge.to)
		for key in Schema.RULES:
			for variable in edge.get(key, {}):
				rule_row(i, key, variable, edge[key][variable])
		action(pane, "+ Условие или действие", rule_dialog.bind(i))
	target_row(-1, "")
	action(pane,"Дублировать сцену",duplicate_scene)
	if doc.selected != "start":
		action(pane, "Удалить сцену", remove_scene)

func target_row(index: int, target: String):
	var row := HBoxContainer.new()
	pane.add_child(row)
	var menu := OptionButton.new()
	menu.size_flags_horizontal = SIZE_EXPAND_FILL
	menu.fit_to_longest_item = false
	menu.clip_text = true
	menu.add_item("+ Переход к…" if index < 0 else "Выбрать цель")
	for id in doc.nodes:
		menu.add_item(doc.caption(id))
		menu.set_item_metadata(menu.item_count-1,id)
		if target == id:
			menu.select(menu.item_count-1)
	menu.item_selected.connect(func(i):
		if i > 0:
			doc.link(menu.get_item_metadata(i), index)
			draw_all.call_deferred())
	row.add_child(menu)
	if index >= 0:
		action(row, "Убрать", unlink.bind(index))

func update(value: String, field: String, index: int):
	doc.edit(field, value, index)
	if field != "speaker":
		cards[doc.selected].get_child(index+1).text = short(value)
	report()

func unlink(i):
	doc.unlink(i)
	draw_all()

func remove_scene():
	if doc.remove_node():
		draw_all()
	else:
		report("Сначала уберите входящие переходы")

func undo(redo := false):
	doc.undo(redo)
	draw_all()

func add_scene():
	var pos := (graph.scroll_offset + graph.size * 0.5) / graph.zoom - Vector2(110, 75)
	while cards.values().any(func(c): return c.position_offset.distance_to(pos) < 70):
		pos += Vector2(64, 42)
	doc.add_node(pos)
	draw_all()

func blank():
	doc.replace({"start":{"text":"Новая история"}})
	draw_all("Чистая история. Вернуть предыдущую можно кнопкой «Отмена».")

func reset_demo():
	doc.replace(Demo.data)
	draw_all()

func save_doc():
	if recovered:
		report("Чтобы сохранить резервную копию, выберите «Проекты» → «Сохранить текущий как…»")
		return
	if recovery.changed_on_disk():
		report("Файл изменён извне. Используйте «Перечитать» или сохраните как новый проект.")
		return
	var error: String = doc.save_to(path)
	if not error:
		recovery.synced(doc)
	report(error if error else "Черновик сохранён на этом компьютере")

func open_doc():
	var error: String = doc.open_from(path)
	if error:
		report(error)
	else:
		recovered = false
		recovery.synced(doc)
		draw_all("Черновик открыт")

func play_selected():
	play(doc.selected)

func play(target: String):
	var problem := Schema.check(doc.nodes)
	if problem:
		report(problem)
		return
	var session = doc.preview(target)
	if not session:
		report("Путь не найден. Откройте проверку сюжета.")
		return
	start_preview(session)

func start_preview(session):
	workspace.hide()
	bar.hide()
	footer.hide()
	preview_panel = VBoxContainer.new()
	preview_panel.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(preview_panel)
	action(preview_panel, "←   Вернуться в редактор", close_preview)
	player = preload("res://main.tscn").instantiate()
	player.data = doc.nodes
	player.picture.folder = asset_root.path_join("art/")
	player.mixer.folder = asset_root.path_join("audio/")
	player.caption = "ПРЕДПРОСМОТР"
	player.slot = ""
	player.size_flags_vertical = SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	preview_panel.add_child(scroll)
	player.size_flags_horizontal = SIZE_EXPAND_FILL
	player.story = session
	scroll.add_child(player)
	player.page_changed.connect(func(): scroll.set_deferred("scroll_vertical", 0))


func close_preview():
	player.mixer.reset()
	remove_child(preview_panel)
	preview_panel.queue_free()
	player = null
	workspace.show()
	bar.show()
	footer.show()

func rule_row(index: int, field: String, key: String, value: Variant):
	var row := HBoxContainer.new()
	pane.add_child(row)
	var title := "Если %s %s %s" % [key,Schema.CONDITIONS.get(field,"="),value]
	if field == "set":
		title = "Задать %s = %s" % [key,value]
	elif field == "counter":
		title = "%s %+d [%d … %d]" % [key,value.by,value.min,value.max]
	var edit = action(row, short(title), rule_dialog.bind(index, field, key, value))
	edit.tooltip_text = title
	edit.size_flags_horizontal = SIZE_EXPAND_FILL
	edit.modulate = Blue
	action(row, "×", func():
		doc.remove_rule(index, field, key)
		inspect_scene()
		report())

func rule_dialog(index: int, field := "", key := "", value: Variant = true):
	var popup = preload("res://editor/rule.gd").new(doc,index,field,key,value)
	add_child(popup)
	popup.applied.connect(func():
		inspect_scene()
		report())
	popup.popup_centered(Vector2i(440,385))
	return popup

signal return_to_game
var previous_auto_quit := true

func _exit_tree():
	get_tree().auto_accept_quit = previous_auto_quit

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree():
		leave(true)

func leave(quit_app := false):
	if doc.nodes == doc.saved:
		finish(quit_app)
		return
	if has_node("Unsaved"):
		return
	var prompt := ConfirmationDialog.new()
	prompt.name = "Unsaved"
	prompt.dialog_text = "В черновике есть изменения. Выйти без сохранения?"
	prompt.ok_button_text = "Выйти без сохранения"
	prompt.cancel_button_text = "Остаться"
	prompt.confirmed.connect(finish.bind(quit_app))
	prompt.canceled.connect(prompt.queue_free)
	add_child(prompt)
	prompt.popup_centered()

func finish(quit_app: bool):
	recovery_timer.stop()
	recovery.discard()
	if quit_app:
		get_tree().quit()
	else:
		return_to_game.emit()

func compose():
	var dialog = preload("res://editor/composer.gd").new(doc.nodes[doc.selected].get("shot",{}),asset_root)
	add_child(dialog)
	if project_id:
		dialog.add_button("Персонажи…",true).pressed.connect(show_characters.bind(dialog))
	dialog.applied.connect(func(shot):
		doc.apply_shot(shot)
		inspect_scene()
		report("Кадр применён. Сохраните черновик, чтобы оставить изменения."))
	dialog.popup_centered(Vector2i(1010,535))

func open_timeline():
	var dialog = preload("res://editor/timeline.gd").new(doc.nodes[doc.selected],asset_root)
	add_child(dialog)
	dialog.applied.connect(func(audio,shot):
		doc.apply_timeline(audio,shot)
		inspect_scene()
		report("Шкала применена. Сохраните черновик, чтобы оставить изменения."))
	dialog.popup_centered(Vector2i(1024,555))

func check_story():
	var scan = preload("res://editor/audit.gd").new(doc.nodes)
	var dialog = preload("res://editor/report.gd").new(scan)
	add_child(dialog)
	dialog.locate.connect(locate)
	dialog.simulate.connect(func(i): start_preview(scan.replay(i)))
	dialog.popup_centered(Vector2i(890,555))

func locate(id: String):
	if not cards.has(id):
		return
	doc.selected = id
	inspect_scene()
	workspace.get_node("Inspector").scroll_vertical = 0
	graph.scroll_offset = (cards[id].position_offset + cards[id].size*.5)*graph.zoom - graph.size*.5

func navigate():
	var dialog = preload("res://editor/navigator.gd").new(doc.nodes)
	add_child(dialog)
	dialog.locate.connect(locate)
	dialog.popup_centered(Vector2i(785,485))
	return dialog

func duplicate_scene():
	var card: GraphNode = cards[doc.selected]
	var pos := card.position_offset + Vector2(0,card.size.y+40)
	while cards.values().any(func(item): return item.position_offset.distance_to(pos) < 100):
		pos += Vector2(60,140)
	var id: String = doc.duplicate_scene(pos)
	draw_all("Копия создана. Подключите к ней входящий переход.")
	locate.call_deferred(id)

func _shortcut_input(event):
	if player or not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.is_command_or_control_pressed() and not event.alt_pressed and not event.shift_pressed:
		match event.keycode:
			KEY_F: navigate()
			KEY_S: save_doc()
			_: return
		get_viewport().set_input_as_handled()

func show_characters(parent = null):
	if project_id.is_empty():
		report("Для паспортов выберите «Проекты» → «Сохранить текущий как…».")
		return null
	var dialog = preload("res://editor/characters.gd").new(self)
	if parent:
		parent.add_child(dialog)
		dialog.visibility_changed.connect(func():
			if not dialog.visible:
				parent.rebuild())
	else:
		add_child(dialog)
	dialog.popup_centered(Vector2i(992,555))
	return dialog

func show_library():
	var dialog = preload("res://editor/library.gd").new(self)
	add_child(dialog)
	dialog.popup_centered(Vector2i(850,505))
	return dialog

func write_lines():
	var dialog = preload("res://editor/writer.gd").new(self)
	add_child(dialog)
	dialog.added.connect(func(id):
		draw_all("Реплики добавлены. Вся последовательность отменяется одним действием.")
		locate.call_deferred(id))
	dialog.popup_centered(Vector2i(850,510))
	return dialog

func transfer_dialog():
	var dialog = preload("res://editor/transfer.gd").new(self)
	add_child(dialog)
	dialog.applied.connect(func(count):
		report("Изменено карточек — %d. Весь перенос можно отменить одним действием." % count))
	dialog.popup_centered(Vector2i(850,505))
	return dialog
