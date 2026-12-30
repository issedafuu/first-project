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
var graph := GraphEdit.new()
var pane := VBoxContainer.new()
var info := Label.new()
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
	add_theme_constant_override("separation", 10)
	add_child(bar)
	label_at(bar, "   СЦЕНАРИЙ   ").modulate = Gold
	action(bar, "+ Сцена", add_scene)
	action(bar, "Отмена", undo)
	action(bar, "Повтор", undo.bind(true))
	action(bar, "Сохранить", save_doc)
	action(bar, "Открыть", open_doc)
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
	scroll.custom_minimum_size.x = 320
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	workspace.add_child(scroll)
	pane.custom_minimum_size.x = 292
	pane.add_theme_constant_override("separation", 10)
	scroll.add_child(pane)
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(info)
	draw_all()
	graph.scroll_offset = Vector2.ZERO

func report(message := ""):
	dirty.text = "  • Изменено" if doc.saved != doc.nodes else ""
	info.text = "   " + (message if message else "Соедините «+» с входом сцены или выберите цель справа.   •   Средняя кнопка — панорама")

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
		card.title = id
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
	line.text_changed.connect(func(): update(line.text, "text", -1))
	action(pane, "▶   Играть отсюда", play_selected)
	var edges: Array = node.get("choices", [])
	label_at(pane, "ПЕРЕХОДЫ   /   %d" % edges.size()).modulate = Gold
	for i in edges.size():
		var edge = edges[i]
		var field := LineEdit.new()
		field.text = edge.label
		pane.add_child(field)
		field.text_changed.connect(update.bind("label", i))
		target_row(i, edge.to)
		for key in ["if","set"]:
			for variable in edge.get(key, {}):
				var prefix := "Если" if key == "if" else "Задать"
				label_at(pane, "%s  %s = %s" % [prefix,variable,edge[key][variable]]).modulate = Blue
	target_row(-1, "")
	if doc.selected != "start":
		action(pane, "Удалить сцену", remove_scene)

func target_row(index: int, target: String):
	var row := HBoxContainer.new()
	pane.add_child(row)
	var menu := OptionButton.new()
	menu.size_flags_horizontal = SIZE_EXPAND_FILL
	menu.add_item("+ Переход к…" if index < 0 else "Выбрать цель")
	for id in doc.nodes:
		menu.add_item(id)
		if target == id:
			menu.select(menu.item_count-1)
	menu.item_selected.connect(func(i):
		if i > 0:
			doc.link(menu.get_item_text(i), index)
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
	var error: String = doc.save_to(path)
	report(error if error else "Черновик сохранён на этом компьютере")

func open_doc():
	var error: String = doc.open_from(path)
	if error:
		report(error)
	else:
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
		report("Не найден путь к сцене за 512 шагов. Проверьте связи и условия.")
		return
	workspace.hide()
	bar.hide()
	info.hide()
	preview_panel = VBoxContainer.new()
	preview_panel.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(preview_panel)
	action(preview_panel, "←   Вернуться в редактор", close_preview)
	player = preload("res://main.tscn").instantiate()
	player.data = doc.nodes
	player.caption = "ПРЕДПРОСМОТР"
	player.slot = ""
	player.size_flags_vertical = SIZE_EXPAND_FILL
	preview_panel.add_child(player)
	player.story = session
	player.refresh()

func close_preview():
	remove_child(preview_panel)
	preview_panel.queue_free()
	player = null
	workspace.show()
	bar.show()
	info.show()
