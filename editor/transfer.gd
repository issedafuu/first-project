extends ConfirmationDialog

signal applied(count: int)
var doc
var origin: String
var revision: int
var playback := OptionButton.new()
var picture := CheckBox.new()
var sound := CheckBox.new()
var search := LineEdit.new()
var cards := ItemList.new()
var chosen := {}
var summary := Label.new()
var replace := CheckBox.new()
var detail := Label.new()
var chain := []

func _init(host):
	doc = host.doc
	origin = doc.selected
	revision = doc.revision
	chain = doc.linear_followers()
	title = "Перенести постановку из «"+doc.caption(origin)+"»"
	dialog_hide_on_ok = false
	ok_button_text = "Применить"
	cancel_button_text = "Отмена"
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",8)
	add_child(body)
	var top := HBoxContainer.new()
	body.add_child(top)
	playback.add_item("Продолжить кадр")
	playback.add_item("Повторить с начала")
	playback.item_selected.connect(func(_i): refresh())
	top.add_child(playback)
	picture.text = "Кадр и свет"
	picture.button_pressed = not doc.nodes[origin].get("shot",{}).is_empty()
	picture.disabled = not picture.button_pressed
	picture.toggled.connect(func(_on): refresh())
	top.add_child(picture)
	sound.text = "Звук"
	sound.disabled = doc.nodes[origin].get("audio",{}).is_empty()
	sound.button_pressed = not sound.disabled and picture.disabled
	sound.toggled.connect(func(_on): refresh())
	top.add_child(sound)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.custom_minimum_size = Vector2(740,50)
	body.add_child(detail)
	var tools := HBoxContainer.new()
	body.add_child(tools)
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.placeholder_text = "Название, ID, герой или текст"
	search.clear_button_enabled = true
	search.text_changed.connect(func(_value): fill())
	tools.add_child(search)
	var auto_button = host.action(tools,"Цепочка до развилки",select_chain)
	auto_button.disabled = chain.is_empty()
	auto_button.tooltip_text = "Заменить выбор следующими карточками до первого выбора или общего входа"
	host.action(tools,"Снять выбор",func():
		chosen.clear()
		fill())
	cards.select_mode = ItemList.SELECT_TOGGLE
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards.custom_minimum_size.y = 215
	cards.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cards.multi_selected.connect(mark)
	body.add_child(cards)
	body.add_child(summary)
	replace.text = "Разрешить замену существующих настроек в выбранных карточках"
	replace.toggled.connect(func(_on): refresh(false))
	body.add_child(replace)
	confirmed.connect(commit)
	visibility_changed.connect(func():
		if not visible:
			queue_free())
	fill()

func fill():
	cards.clear()
	var query := search.text.strip_edges().to_lower()
	for id in doc.nodes:
		if id == origin:
			continue
		var node: Dictionary = doc.nodes[id]
		var line: String = doc.caption(id)+"   "+node.get("speaker","")+"   "+node.text.replace("\n"," ")
		if query and not line.to_lower().contains(query):
			continue
		var fields := []
		if node.has("shot"):
			fields.append("кадр")
		if node.has("audio"):
			fields.append("звук")
		var title_text := ("["+" + ".join(fields)+"]   " if fields else "")+line
		var i := cards.add_item(title_text)
		cards.set_item_metadata(i,id)
		cards.set_item_tooltip(i,title_text)
		if chosen.has(id):
			cards.select(i,false)
	refresh()

func select_chain():
	search.text = ""
	chosen.clear()
	for id in chain:
		chosen[id] = true
	fill()

func mark(i: int, enabled: bool):
	var id: String = cards.get_item_metadata(i)
	if enabled:
		chosen[id] = true
	else:
		chosen.erase(id)
	refresh()

func refresh(reset := true):
	if reset:
		replace.set_pressed_no_signal(false)
	var full := playback.selected == 1
	var source: Dictionary = doc.presentation(doc.nodes[origin],full)
	sound.disabled = source.get("audio",{}).is_empty()
	detail.text = "Вход, камера и анимация начнутся заново. При переносе звука заменятся и разовые эффекты." if full else "Продолжить движение без нового входа. Фоновый звук сохраняет итоговую громкость. Разовые звуки остаются на своих репликах."
	if picture.disabled and sound.disabled:
		detail.text = "Нет кадра или фоновой дорожки. Для разовых звуков выберите «Повторить с начала»."
	var changes: Dictionary = doc.transfer_plan(chosen.keys(),full,picture.button_pressed,sound.button_pressed and not sound.disabled)
	var occupied := 0
	for id in changes:
		for field in changes[id]:
			if not doc.nodes[id].get(field,{}).is_empty():
				occupied += 1
				break
	replace.visible = occupied > 0
	var hidden := chosen.size()-cards.get_selected_items().size()
	summary.text = "Выбрано %d   ·   Скрыто фильтром %d   ·   Изменится %d   ·   С заменой %d" % [chosen.size(),hidden,changes.size(),occupied]
	get_ok_button().disabled = changes.is_empty() or (occupied > 0 and not replace.button_pressed)

func commit():
	if doc.selected != origin or doc.revision != revision:
		summary.text = "Сценарий изменился. Откройте перенос заново."
		get_ok_button().disabled = true
		return
	refresh(false)
	if get_ok_button().disabled:
		return
	var count: int = doc.transfer_presentation(chosen.keys(),playback.selected == 1,picture.button_pressed,sound.button_pressed and not sound.disabled)
	if count:
		applied.emit(count)
		hide()
