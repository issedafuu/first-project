extends AcceptDialog

const Profile = preload("res://reader/profile.gd")
const GOLD = Color("efbd83")
var stage
var tabs := TabContainer.new()
var rows := []
var title_input := LineEdit.new()
var status := Label.new()
var prefs := {}
var transcript := RichTextLabel.new()

func _init(owner_stage, page: int):
	stage = owner_stage
	title = "Меню чтения"
	ok_button_text = "К игре"
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	add_child(body)
	tabs.custom_minimum_size = Vector2(835,430)
	body.add_child(tabs)
	build_slots(section("Сохранения"))
	build_log(section("История"))
	build_options(section("Чтение"))
	tabs.current_tab = page
	body.add_child(status)
	status.modulate = GOLD
	status.text = "F5 и F9 используют отдельную быструю запись."
	tabs.tab_changed.connect(func(_i):
		status.text = ""
		focus_history.call_deferred())
	visibility_changed.connect(func():
		if visible:
			focus_history.call_deferred()
		else:
			stage.close_menu()
			queue_free())

# Wait for the popup to take focus before focusing its active history tab.
func focus_history():
	if visible and tabs.current_tab == 1 and transcript.is_visible_in_tree():
		transcript.grab_focus()

func section(heading: String):
	var page := VBoxContainer.new()
	page.name = heading
	page.add_theme_constant_override("separation",10)
	tabs.add_child(page)
	return page

func button(row, text: String, callback: Callable):
	var control := Button.new()
	control.text = text
	control.pressed.connect(callback)
	row.add_child(control)
	return control

func label(row, text: String):
	var control := Label.new()
	control.text = text
	row.add_child(control)
	return control

func build_slots(page):
	title_input.placeholder_text = "Название новой записи"
	title_input.max_length = 48
	page.add_child(title_input)
	for i in Profile.SLOTS+1:
		var row := HBoxContainer.new()
		page.add_child(row)
		var number = label(row,"Авто" if i == 0 else "%02d" % i)
		number.modulate = GOLD
		number.custom_minimum_size.x = 62
		var text = label(row,"")
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if i != 0:
			button(row,"Записать",ask.bind(i))
		var read = button(row,"Загрузить",restore.bind(i))
		rows.append([text,read])
		update_row(i)

func update_row(i):
	rows[i][0].text = stage.profile.describe(i)
	rows[i][1].disabled = not stage.profile.occupied(i)

func ask(i: int):
	if not stage.profile.occupied(i):
		write(i)
		return
	var prompt := ConfirmationDialog.new()
	prompt.dialog_text = "Заменить запись № %d? Предыдущая останется резервной копией." % i
	prompt.ok_button_text = "Заменить"
	prompt.cancel_button_text = "Отмена"
	prompt.confirmed.connect(write.bind(i))
	prompt.confirmed.connect(prompt.queue_free)
	prompt.canceled.connect(prompt.queue_free)
	add_child(prompt)
	prompt.popup_centered()

func write(i: int):
	var text := title_input.text.strip_edges()
	if text.is_empty():
		text = stage.story.nodes[stage.story.current].text.replace("\n"," ").left(34)
	if stage.profile.write_slot(i,text,stage.story):
		update_row(i)
		status.text = "Запись № %d сохранена" % i
		title_input.clear()
	else:
		status.text = "Не удалось сохранить прохождение"

func restore(i: int):
	if stage.load_path(stage.profile.file(i)):
		hide()
	else:
		status.text = "Запись несовместима или повреждена. Текущее прохождение сохранено в памяти."

func build_log(page):
	transcript.focus_mode = Control.FOCUS_ALL
	transcript.scroll_following = true
	transcript.size_flags_vertical = Control.SIZE_EXPAND_FILL
	transcript.add_theme_font_size_override("normal_font_size",int(stage.profile.settings.size))
	page.add_child(transcript)
	for entry in Profile.transcript(stage.story):
		if entry.who != "":
			transcript.push_color(GOLD)
			transcript.add_text(entry.who+"\n")
			transcript.pop()
		transcript.add_text(entry.line+"\n")
		if entry.answer != "":
			transcript.push_color(Color("92d6d3"))
			transcript.add_text("›  "+entry.answer+"\n\n")
			transcript.pop()

func build_options(page):
	prefs = stage.profile.settings.duplicate()
	var sample = label(page,"На перроне осталась одна перчатка.\nПоезд тронулся.")
	sample.modulate = GOLD
	for key in ["size","spacing"]:
		var row := HBoxContainer.new()
		page.add_child(row)
		label(row,"Размер текста" if key == "size" else "Интервал строк").custom_minimum_size.x = 200
		var slider := HSlider.new()
		slider.min_value = 18 if key == "size" else 0
		slider.max_value = 32 if key == "size" else 14
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(slider)
		slider.value_changed.connect(func(value):
			prefs[key] = int(value)
			style_line(sample,prefs))
		slider.value = prefs[key]
	style_line(sample,prefs)
	var speed := OptionButton.new()
	for rate in [0,20,40,65]:
		speed.add_item("Текст сразу" if rate == 0 else "%d знаков в секунду" % rate,rate)
		if prefs.speed == rate:
			speed.select(speed.item_count-1)
	speed.item_selected.connect(func(i): prefs.speed = speed.get_item_id(i))
	page.add_child(speed)
	for key in ["still","auto"]:
		var toggle := CheckBox.new()
		toggle.text = "Без движения камеры и эффектов кадра" if key == "still" else "Автопереход на репликах, отмеченных автором"
		toggle.button_pressed = prefs[key]
		toggle.toggled.connect(func(on): prefs[key] = on)
		page.add_child(toggle)
	button(page,"Применить",apply_settings)
	label(page,"Esc — меню   ·   H — история   ·   1–9 — ответ   ·   Пробел — показать реплику целиком")
	label(page,"Колесо или Page Up / Page Down — прокрутка. Автопереход ждёт прокрутки до конца длинной реплики.")

static func style_line(line: Label, settings: Dictionary):
	line.add_theme_font_size_override("font_size",int(settings.size))
	line.add_theme_constant_override("line_spacing",int(settings.spacing))

func apply_settings():
	var previous: Dictionary = stage.profile.settings
	if stage.profile.configure(prefs):
		stage.apply_reading(previous)
		status.text = "Настройки сохранены"
	else:
		status.text = "Не удалось записать настройки"
