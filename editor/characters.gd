extends AcceptDialog

const Maps = preload("res://editor/pocherk_book.gd")
const MapEditor = preload("res://editor/pocherk_dialog.gd")
const MapReview = preload("res://editor/pocherk_review.gd")
const Wardrobe = preload("res://editor/wardrobe.gd")
const WardrobeDialog = preload("res://editor/wardrobe_dialog.gd")
const SurfaceMap = preload("res://editor/skin.gd")
const SurfaceDialog = preload("res://editor/skin_dialog.gd")
const Brief = preload("res://editor/brief.gd")
var host
var book
var tabs := TabContainer.new()
var info := Label.new()
var looks := ItemList.new()
var fields := {}
var person := ""
var look_id := ""
var refs := []
var face := {}
var multiview := {}
var inspect_face: Button
var inspect_kit: Button
var inspect_landmarks: Button
var images := ItemList.new()
var view := OptionButton.new()
var preview := TextureRect.new()
var choices := OptionButton.new()
var ref_picker := ItemList.new()
var cast := []
var roles := ItemList.new()
var outfit := LineEdit.new()
var direction := LineEdit.new()
var exact_view := CheckBox.new()
var view_yaw := SpinBox.new()
var goal := LineEdit.new()
var extra_view := OptionButton.new()
var extras := []
var attachments := ItemList.new()
var output := ""
var jobs := OptionButton.new()
var results := ItemList.new()
var original := OptionButton.new()
var reference := TextureRect.new()
var candidate := TextureRect.new()
var notes := LineEdit.new()
var prompt := TextEdit.new()
var ink_version := OptionButton.new()
var ink_plan := OptionButton.new()
var ink_light := OptionButton.new()
var ink_samples := [TextureRect.new(),TextureRect.new(),TextureRect.new()]
var ink_files := ["",""]
var ink_pin: Button
var ink_button: Button
var style := OptionButton.new()
var styles := ItemList.new()
var style_text := TextEdit.new()
var sample := TextureRect.new()
var controls := HBoxContainer.new()
# Unpinned review marks are session-local; pinned decisions are restored from
# the candidate record. Neither is an automatic measurement of similarity.
# Keep unpublished correction notes isolated per candidate within this window.
var draft_notes := {}
# Candidate ID -> cast slot -> exact reviewed reference file. Session-only.
var draft_marks := {}
var reviewed_slots := {}
var review_files := []
var active_result := ""
var role_context := Label.new()
var role_progress := Label.new()
var role_mark := CheckButton.new()
var accept_button: Button
var reject_button: Button
var retry_button: Button

func _init(editor):
	host = editor
	book = Brief.new(editor.asset_root)
	title = "Персонажи   /   "+editor.project_title+"   /   "+editor.doc.caption(editor.doc.selected)
	ok_button_text = "Закрыть"
	visibility_changed.connect(func():
		if not visible:
			queue_free())
	var body := VBoxContainer.new()
	add_child(body)
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(tabs)
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(info)
	passports(page("Облики"))
	design_page(page("Стиль"))
	preparation(page("Задание"))
	review_page(page("Проверка"))
	refresh()
	if book.error:
		message(book.error)
		for page_index in tabs.get_tab_count():
			tabs.set_tab_disabled(page_index,true)
	else:
		message("Изменения паспорта сохраняются при утверждении версии. В задания личные заметки не входят.")

func message(value: String):
	info.text = value
	info.tooltip_text = value

func page(label: String):
	var row := HBoxContainer.new()
	row.name = label
	row.add_theme_constant_override("separation",16)
	tabs.add_child(row)
	return row

func column(row, width := 0):
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = width
	if not width:
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(box)
	return box

func line(parent):
	var row := HBoxContainer.new()
	parent.add_child(row)
	return row

func caption(parent, label: String):
	host.label_at(parent,label).modulate = Color("efc67d")

func menu(parent, node: OptionButton):
	node.fit_to_longest_item = false
	node.clip_text = true
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(node)

func field(parent, node: LineEdit, hint: String):
	node.placeholder_text = hint
	node.tooltip_text = hint
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(node)

func listing(parent, node: ItemList, height := 55):
	node.custom_minimum_size.y = height
	node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	node.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(node)

func picture(parent, node: TextureRect):
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.custom_minimum_size.y = 115
	node.mouse_filter = Control.MOUSE_FILTER_STOP
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.tooltip_text = "Нажмите для просмотра в полном размере"
	node.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and node.texture:
			enlarge(node.texture,node.get_window()))
	parent.add_child(node)

func enlarge(texture: Texture2D, parent_window = self):
	var dialog := AcceptDialog.new()
	dialog.title = "Оригинал · %d × %d" % [texture.get_width(),texture.get_height()]
	var body := VBoxContainer.new()
	dialog.add_child(body)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scale_bar := HSlider.new()
	scale_bar.min_value = 10
	scale_bar.max_value = 250
	scale_bar.value = 100
	body.add_child(scale_bar)
	body.add_child(scroll)
	var display := TextureRect.new()
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.texture = texture
	display.custom_minimum_size = texture.get_size()
	scroll.add_child(display)
	scale_bar.value_changed.connect(func(value): display.custom_minimum_size = texture.get_size()*value/100.0)
	parent_window.add_child(dialog)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	dialog.popup_centered_ratio(.88)

func load_image(node: TextureRect, file: String):
	node.texture = null
	if not book.intact(file):
		message("Рисунок отсутствует или изменён. Верните исходную копию "+file)
		return
	var img := Image.load_from_file(book.folder.path_join(file))
	if img and not img.is_empty():
		node.texture = ImageTexture.create_from_image(img)

func pick(callback: Callable, directory := false, parent_window = self):
	var picker := FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	if directory:
		picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
		picker.title = "Куда сохранить папку задания?"
		picker.dir_selected.connect(callback)
	else:
		picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
		picker.add_filter("*.png, *.jpg, *.jpeg, *.webp","Рисунок")
		picker.file_selected.connect(callback)
	parent_window.add_child(picker)
	picker.visibility_changed.connect(func():
		if not picker.visible:
			picker.queue_free())
	picker.popup_centered_ratio(.85)

func passports(row):
	var side = column(row,218)
	caption(side,"Персонажи и версии")
	listing(side,looks)
	looks.item_selected.connect(show_look)
	host.action(side,"+ Персонаж",reset)
	host.action(side,"+ Облик этого героя",new_look)
	host.action(side,"Почерк · карта…",pocherk_from_ref)
	var middle = column(row)
	for pair in [["name","Имя"],["look","Облик · возраст или период"],["keep","Сохранить · черты лица, пропорции"],["change","Допустимые изменения"],["avoid","Что исключить"],["notes","Личные заметки"]]:
		caption(middle,pair[1])
		fields[pair[0]] = LineEdit.new()
		field(middle,fields[pair[0]],pair[1])
	host.action(middle,"Утвердить новую версию",approve)
	var art = column(row,310)
	caption(art,"Эталоны и эскизы")
	picture(art,preview)
	listing(art,images,75)
	images.item_selected.connect(func(i): load_image(preview,refs[i].file))
	var bar = line(art)
	menu(bar,view)
	for value in Brief.VIEWS:
		view.add_item(value)
	host.action(bar,"Добавить…",func(): pick(attach))
	host.action(art,"Закрепить лицо…",pin_face)
	host.action(art,"Ракурсы и метки…",edit_multiview)
	host.action(art,"Убрать из новой версии",func():
		if images.is_anything_selected():
			if refs[images.get_selected_items()[0]] == face.get("ref"):
				message("Сначала закрепите другой портрет в этой версии.")
				return
			var selected: Dictionary = refs[images.get_selected_items()[0]]
			if multiview.get("views",[]).any(func(item): return item.ref == selected):
				message("Сначала удалите ракурс из «Ракурсы и метки…». Старые версии сохранятся.")
				return
			refs.remove_at(images.get_selected_items()[0])
			draw_refs())

func edit_multiview():
	if refs.is_empty():
		message("Добавьте эталонные рисунки разных ракурсов.")
		return null
	var selected: int = images.get_selected_items()[0] if images.is_anything_selected() else 0
	var dialog = preload("res://editor/multiview_dialog.gd").new(self,selected)
	add_child(dialog)
	dialog.popup_centered(Vector2i(980,555))
	return dialog

func pin_face():
	if not images.is_anything_selected():
		message("Выберите рисунок, на котором видны оба глаза и подбородок.")
		return null
	var ref: Dictionary = refs[images.get_selected_items()[0]]
	if not book.intact(ref.file):
		message("Эталон отсутствует или изменён")
		return null
	var dialog = preload("res://editor/face_dialog.gd").new(self,ref)
	add_child(dialog)
	dialog.popup_centered(Vector2i(940,530))
	return dialog

func check_face():
	if not results.is_anything_selected() or inspect_face.disabled:
		message("Выберите непроверенный кадр с закреплённым портретом")
		return null
	var item: Dictionary = results.get_item_metadata(results.get_selected_items()[0])
	var dialog = preload("res://editor/face_dialog.gd").new(self,item,item.id)
	add_child(dialog)
	dialog.popup_centered(Vector2i(980,555))
	return dialog

# The diagnostic is bound to the exact selected annotated reference and
# immutable role from the selected generation result, never a fallback view.
func selected_review_ref() -> Dictionary:
	if selected_slot() <= 0:
		return {}
	var chosen: Dictionary = review_files[original.selected]
	return {"file":chosen.file,"view":chosen.view}

func check_landmarks():
	var item := current_result()
	var slot := selected_slot()
	var chosen := selected_review_ref()
	if item.is_empty() or chosen.is_empty() or slot <= 0 or not book.landmark_review_available(item.id,slot,chosen):
		message("Выберите вариант и точный размеченный ракурс этого героя.")
		return null
	# The selection/texture cache is not proof of file integrity. Check again
	# before opening; the dialog also rechecks before calculating.
	if book.landmark_review_input(item.id,slot,chosen).is_empty():
		message(book.error)
		return null
	var dialog = preload("res://editor/landmark_review_dialog.gd").new(self,item.id,slot,chosen)
	add_child(dialog)
	dialog.popup_centered(Vector2i(1050,555))
	return dialog

func reset():
	person = ""
	look_id = ""
	looks.deselect_all()
	for node in fields.values():
		node.clear()
	refs = []
	face = {}
	multiview = {}
	draw_refs()
	message("Новый персонаж. Укажите имя, облик и постоянные черты.")

func new_look():
	if not person:
		message("Сначала выберите персонажа")
		return
	look_id = ""
	fields.look.clear()
	refs = []
	face = {}
	multiview = {}
	draw_refs()
	message("Новый облик того же человека. Добавьте рисунок и уточните возрастные изменения.")

func show_look(i: int):
	var item: Dictionary = book.data.looks[i]
	person = item.character_id
	look_id = item.look_id
	refs = item.refs.duplicate(true)
	face = item.get("face",{}).duplicate(true)
	multiview = item.get("multiview",{}).duplicate(true)
	for key in fields:
		fields[key].text = item[key]
	draw_refs()
	message("Открыта версия %d. Утверждение создаст новую версию." % item.look_revision)

func draw_refs():
	images.clear()
	preview.texture = null
	for ref in refs:
		var angle := ""
		for item in multiview.get("views",[]):
			if item.ref == ref:
				angle = "%+.1f° · " % item.yaw
				break
		images.add_item(("★  " if ref == face.get("ref") else "")+angle+ref.view+"  ·  "+ref.file.left(8))
	if refs.size():
		images.select(refs.size()-1)
		load_image(preview,refs[-1].file)

func attach(path: String):
	var ref: Dictionary = book.attach(path,view.text)
	if ref.is_empty():
		message(book.error)
		return
	if ref not in refs:
		refs.append(ref)
	draw_refs()
	message("Рисунок добавлен в черновик. Утвердите версию для сохранения.")

func approve():
	var values := {}
	for key in fields:
		values[key] = fields[key].text
	var saved: Dictionary = book.approve(values,refs,person,look_id,face,multiview)
	if saved.is_empty():
		message(book.error)
		return
	refresh()
	message("Сохранено — "+label_for(saved))

func label_for(item: Dictionary) -> String:
	return ("★ " if item.has("face") else "")+"%s · %s · v%d" % [item.name,item.look,item.look_revision]

func refresh():
	fill_styles()
	looks.clear()
	choices.clear()
	for item in book.data.looks:
		looks.add_item(label_for(item))
		choices.add_item(label_for(item))
	if looks.item_count:
		looks.select(looks.item_count-1)
		show_look(looks.item_count-1)
		choices.select(choices.item_count-1)
		fill_picker(choices.selected)
	fill_jobs()

func design_page(row):
	var left = column(row,360)
	caption(left,"Стиль проекта · версии")
	listing(left,styles)
	styles.item_selected.connect(show_style)
	caption(left,"Палитра, линии, фактура, свет, пропорции")
	style_text.placeholder_text = "Укажите особенности общей рисовки"
	style_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	style_text.custom_minimum_size.y = 120
	left.add_child(style_text)
	host.action(left,"Утвердить версию с рисунком…",func(): pick(save_style))
	var right = column(row)
	picture(right,sample)
	caption(right,"Тушь · Город и линия")
	menu(right,ink_version)
	ink_version.item_selected.connect(switch_ink)
	var pair = line(right)
	pair.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for i in 2:
		var col = column(pair)
		host.action(col,["1 · Пространство…","2 · Перо…"][i],pick_ink.bind(i))
		picture(col,ink_samples[i])
	var third = column(pair)
	caption(third,"3 · Диалог")
	picture(third,ink_samples[2])
	third.hide()
	var actions = line(right)
	host.action(actions,"Почерк героев · 1",pin_character_ink).tooltip_text = "Закрепить три одобренных образца и правила рисовки. Прежние версии сохранятся."
	ink_pin = host.action(actions,"Закрепить свою пару",pin_ink)
	ink_pin.tooltip_text = "Для новых заданий Studio приложит оба файла. Они войдут в копию для соавтора. Для читателя сохраняется только готовая иллюстрация."
	for plan in Brief.Ink.PLANS:
		ink_plan.add_item(plan)
	for label in Brief.Ink.LIGHT_LABELS:
		ink_light.add_item(label)
	ink_light.tooltip_text = "Тон кадра. Сторону и высоту источника задайте на 3D-площадке."

func pick_ink(i: int):
	pick(set_ink_sample.bind(i))

func set_ink_sample(path: String, i: int):
	var img := Image.load_from_file(path)
	if not img or img.is_empty():
		message("Не удалось открыть образец")
		return
	ink_files[i] = path
	ink_samples[i].texture = ImageTexture.create_from_image(img)
	ink_pin.disabled = ink_files.has("")

func pin_character_ink():
	if not book.pin_character_ink():
		message(book.error)
		return
	fill_styles()
	message("Почерк героев · 1 закреплён. Три образца войдут в новые задания.")

func pin_ink():
	if not book.pin_ink(ink_files[0],ink_files[1]):
		message(book.error)
		return
	fill_styles()
	message("Оба образца закреплены. Укажите крупность на вкладке «Задание».")

func switch_ink(index: int):
	var ok: bool = book.set_ink(index)
	fill_styles()
	if not ok:
		message(book.error)
	else:
		message("Закреплена тушь v%d" % index if index else "Закрепление снято. История заданий сохранена.")

func fill_ink():
	var active := int(book.data.get("ink_active",0))
	ink_version.clear()
	ink_version.add_item("Свободный выбор стиля")
	for i in book.data.get("ink_editions",[]).size():
		var title_text := "Почерк героев · 1" if Brief.Ink.Style.matches(book.data.ink_editions[i]) else "Тушь"
		ink_version.add_item("Закреплено · %s · v%d" % [title_text,i+1])
	ink_version.select(active)
	ink_plan.visible = active > 0
	ink_light.visible = active > 0
	style.disabled = active > 0
	if active:
		style.add_item(ink_version.get_item_text(active))
		style.select(style.item_count-1)
	ink_pin.disabled = true
	var anchored := active > 0 and Brief.Ink.Style.matches(book.data.ink_editions[active-1])
	ink_samples[2].get_parent().visible = anchored
	ink_samples[2].texture = null
	if anchored:
		load_image(ink_samples[2],book.data.ink_editions[active-1][2])
	for i in 2:
		ink_samples[i].texture = null
		ink_files[i] = ""
		if active:
			var file: String = book.data.ink_editions[active-1][i]
			load_image(ink_samples[i],file)
			if ink_samples[i].texture:
				ink_files[i] = book.folder.path_join(file)

func save_style(path: String):
	if not book.add_style(style_text.text,path):
		message(book.error)
		return
	fill_styles()
	if style.disabled:
		message("Версия сохранена. Для выбора версии снимите закрепление туши.")
		return
	style.select(book.data.styles.size())
	message("Стиль сохранён. Выберите версию в задании.")

func show_style(i: int):
	style_text.text = book.data.styles[i].text
	load_image(sample,book.data.styles[i].file)

func uses_graphite() -> bool:
	return style.selected >= 0 and style.get_item_metadata(style.selected) == Brief.GRAPHITE_ID

func fill_styles():
	var keep_graphite := uses_graphite()
	var previous := -1 if style.disabled else style.selected
	style.clear()
	styles.clear()
	style.add_item("Без общего стиля")
	for item in book.data.styles:
		var title_text := "Стиль v%d · %s" % [item.revision,item.text.get_slice("\n",0).left(30)]
		styles.add_item(title_text)
		style.add_item(title_text)
	if styles.item_count:
		styles.select(styles.item_count-1)
		show_style(styles.item_count-1)
	# Keep indices 0..N identical to historical style revisions.
	style.add_item(Brief.GRAPHITE_NAME)
	var preset_index := style.item_count-1
	style.set_item_metadata(preset_index,Brief.GRAPHITE_ID)
	style.get_popup().set_item_tooltip(preset_index,Brief.GRAPHITE_PROMPT)
	if keep_graphite:
		style.select(preset_index)
	else:
		style.select(previous if previous >= 0 else book.data.styles.size())
	fill_ink()

func preparation(row):
	var left = column(row)
	caption(left,"Персонаж и версия")
	menu(left,choices)
	choices.item_selected.connect(fill_picker)
	caption(left,"Эталоны для кадра · Ctrl для нескольких")
	listing(left,ref_picker)
	ref_picker.select_mode = ItemList.SELECT_MULTI
	field(left,outfit,"Одежда, причёска и аксессуары")
	field(left,direction,"Место в кадре, ракурс, поза и эмоция")
	var angle_row = line(left)
	exact_view.text = "Указать угол носа"
	exact_view.tooltip_text = "По экрану: минус влево, плюс вправо. Для выбора многовидового эталона; проекция имеет приоритет."
	angle_row.add_child(exact_view)
	view_yaw.min_value = -90
	view_yaw.max_value = 90
	view_yaw.step = 0.5
	view_yaw.suffix = "°"
	view_yaw.editable = false
	view_yaw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	angle_row.add_child(view_yaw)
	exact_view.toggled.connect(func(enabled): view_yaw.editable = enabled)
	host.action(left,"Добавить в кадр",add_role)
	host.action(left,"3D-площадка…",open_blocking)
	var right = column(row)
	caption(right,"Состав кадра")
	listing(right,roles)
	var role_actions = line(right)
	host.action(role_actions,"Ракурс лица…",open_projection)
	host.action(role_actions,"Гардероб…",open_wardrobe)
	host.action(role_actions,"Почерк…",choose_map)
	host.action(role_actions,"Убрать",func(): remove_entry(roles,cast))
	var bar = line(right)
	menu(bar,extra_view)
	for label in ["Композиция","Стиль","Стык"]:
		extra_view.add_item(label)
	host.action(bar,"Приложить…",func(): pick(add_extra))
	listing(right,attachments,40)
	host.action(right,"Убрать вложение",func(): remove_entry(attachments,extras))
	var design = line(right)
	menu(design,style)
	menu(design,ink_plan)
	menu(design,ink_light)
	field(right,goal,"Что нарисовать · свет, действие, монтаж")
	host.action(right,"Подготовить генерацию…",prepare_export)
	host.action(right,"Открыть последнюю папку",func():
		if output:
			OS.shell_open(ProjectSettings.globalize_path(output))
		else:
			message("Сначала сохраните задание в этой сессии"))

func update_role_label(i: int):
	var role: Dictionary = cast[i]
	var text := label_for(book.find(role.key))
	if role.has("kit"):
		text += " · "+role.kit.title
	if role.has("pocherk"):
		text += " · Почерк · "+Maps.for_id(book.data,role.pocherk).title
	text += " · "+role.direction+" · "+role.outfit
	if role.has("turn"):
		text += " · %d° / %d°" % [role.turn.yaw,role.turn.pitch]
	elif role.has("view_yaw"):
		text += " · %+.1f°" % role.view_yaw
	roles.set_item_text(i,text)
	roles.set_item_tooltip(i,text)

func pocherk_from_ref():
	if not looks.is_anything_selected() or not images.is_anything_selected() or not look_id:
		message("Выберите сохранённую версию и её эталон.")
		return null
	var look: Dictionary=book.data.looks[looks.get_selected_items()[0]]
	var ref: Dictionary=refs[images.get_selected_items()[0]]
	if ref not in look.refs or not book.intact(ref.file):
		message("Выберите исходный рисунок утверждённой версии.")
		return null
	var role := {"key":Brief.key(look)}
	var origin := {"key":role.key,"source":"","slot":0,"kit":"","file":ref.file,"angle":Maps.source_angle(look,ref.file)}
	return show_map_dialog(MapEditor.new(self,role,0,origin,Image.load_from_file(book.folder.path_join(ref.file))))

func map_options(key: String, exclude := "") -> Array:
	var entries := []
	for entry in book.data.get("pocherk",[]):
		if entry.key==key and entry.file!=exclude and not Maps.retired(book.data,entry):
			entries.push_front(entry)
	return entries

func show_map_dialog(dialog):
	add_child(dialog)
	dialog.popup_centered(Vector2i(962,530))
	return dialog

func pocherk_from_result(compare_mode := false):
	var item:=current_result()
	var slot:=selected_slot()
	if not item or slot<=0 or not book.intact(item.file):
		message("Выберите рисунок и эталон нужного героя.")
		return null
	var role: Dictionary=current_job().cast[slot-1]
	var image := Image.load_from_file(book.folder.path_join(item.file))
	if not image or image.is_empty():
		message("Не удалось открыть рисунок.")
		return null
	if compare_mode:
		var entries:=map_options(role.key,item.file)
		# Compare to the map actually used for this shot before newer maps.
		for n in entries.size():
			if entries[n].id==role.get("pocherk"):
				entries.push_front(entries.pop_at(n))
				break
		if entries.is_empty():
			message("Сначала создайте карту этого облика на другом рисунке или эталоне.")
			return null
		return show_map_dialog(MapReview.new(self,role,slot,item,image,entries,false,current_job().cast.size()))
	if item.state=="rejected":
		message("Для карты нужен исходник без отметки об отказе.")
		return null
	var origin := {"key":role.key,"source":item.id,"slot":slot,"kit":role.get("kit",{}).get("id",""),"file":item.file,"angle":Maps.result_angle(role)}
	return show_map_dialog(MapEditor.new(self,role,slot,origin,image))

func choose_map():
	if cast.is_empty() or (not roles.is_anything_selected() and cast.size()!=1):
		message("Выберите героя в составе кадра.")
		return null
	var i: int = roles.get_selected_items()[0] if roles.is_anything_selected() else 0
	var role: Dictionary=cast[i]
	var options:=map_options(role.key)
	if not options and not role.has("pocherk"):
		message("Откройте «Облики» или «Проверка» и создайте карту «Почерк» для этой версии.")
		return null
	var dialog:=ConfirmationDialog.new()
	dialog.title="Почерк · №%d · %s" % [i+1,label_for(book.find(role.key))]
	dialog.ok_button_text="Применить"
	dialog.cancel_button_text="Отмена"
	var body:=VBoxContainer.new()
	dialog.add_child(body)
	var picker:=OptionButton.new()
	menu(body,picker)
	picker.add_item("Без карты")
	for entry in options:
		var tag := "Эталон" if not entry.source else "Кадр · №%d" % entry.slot
		picker.add_item("%s · %s · %s · %s" % [entry.title,tag,entry.id.left(6),Maps.angle_label(entry)])
		picker.set_item_tooltip(picker.item_count-1,picker.get_item_text(picker.item_count-1))
		if entry.id==role.get("pocherk"):
			picker.select(picker.item_count-1)
	var text:=TextEdit.new()
	text.editable=false
	text.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	text.size_flags_vertical=Control.SIZE_EXPAND_FILL
	body.add_child(text)
	var preview_map:=func(n):
		text.text="Задание без измерений."
		if n:
			var entry: Dictionary = options[n-1]
			var instruction := Maps.instruction(entry,role,i+1)
			var incompatible := not Maps.face_compatible(entry,Maps.requested_yaw(role))
			text.text=Maps.angle_label(entry)+"\n"
			if incompatible and entry.map.guides.any(func(line): return line.kind=="Лицо"):
				text.text+="Ракурс лица несовместим. Меры лица исключены; фигура и видимые вещи этого комплекта могут остаться.\n"
			text.text+=instruction if instruction else "Нет применимых мер. Выберите другую карту или продолжите без карты."
		dialog.get_ok_button().disabled=n!=0 and not Maps.instruction(options[n-1],role,i+1)
	picker.item_selected.connect(preview_map)
	preview_map.call(picker.selected)
	dialog.confirmed.connect(func():
		if picker.selected:
			if not Maps.instruction(options[picker.selected-1],role,i+1):
				return
			role.pocherk=options[picker.selected-1].id
		else:
			role.erase("pocherk")
		update_role_label(i))
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered(Vector2i(625,295))
	return dialog

func open_wardrobe():
	if cast.is_empty() or (not roles.is_anything_selected() and cast.size() != 1):
		message("Выберите героя в составе кадра")
		return null
	var i: int = roles.get_selected_items()[0] if roles.is_anything_selected() else 0
	var role: Dictionary = cast[i]
	var dialog := WardrobeDialog.new(self,role,i+1)
	dialog.assigned.connect(func(kit,wear):
		if kit:
			role.kit = kit
			role.wear = wear
		else:
			role.erase("kit")
			role.erase("wear")
		update_role_label(i)
		message("Комплект применён к роли" if kit else "Привязка снята. Комплект сохранён в гардеробе."))
	add_child(dialog)
	dialog.popup_centered(Vector2i(890,510))
	return dialog

func open_projection():
	if cast.is_empty() or (not roles.is_anything_selected() and cast.size() != 1):
		message("Выберите героя в составе кадра")
		return null
	var i: int = roles.get_selected_items()[0] if roles.is_anything_selected() else 0
	var role: Dictionary = cast[i]
	var look: Dictionary = book.find(role.key)
	if not look.has("face") or not book.intact(look.face.ref.file):
		message("Нужен закреплённый портрет с доступным оригиналом в анфас")
		return null
	var portrait := Image.load_from_file(book.folder.path_join(look.face.ref.file))
	var pose: Dictionary = role.get("turn",SurfaceMap.compose(look.face,SurfaceMap.pose(0)))
	var dialog := SurfaceDialog.new(self,SurfaceDialog.Purpose.GUIDE,look.face,portrait,pose)
	dialog.applied.connect(func(turn):
		if turn:
			role.turn = turn
		else:
			role.erase("turn")
		update_role_label(i)
		message("Проекция войдёт в задание вместе с оригиналом" if turn else "Проекция убрана"))
	add_child(dialog)
	dialog.popup_centered(Vector2i(956,530))
	return dialog

func open_blocking():
	var stage = preload("res://editor/blocking_dialog.gd").new(self)
	add_child(stage)
	stage.popup_centered(Vector2i(992,562))
	return stage

func clear_stage():
	for i in range(cast.size()-1,-1,-1):
		if cast[i].get("from_stage",false):
			cast.remove_at(i)
			roles.remove_item(i)
	for i in range(extras.size()-1,-1,-1):
		if extras[i].has("figures"):
			extras.remove_at(i)
			attachments.remove_item(i)

func receive_stage(ref: Dictionary, state: Dictionary):
	var outfits := {}
	for role in cast:
		if role.get("from_stage",false):
			var settings := {}
			for field in ["kit","wear","pocherk"]:
				if role.has(field):
					settings[field]=role[field]
			if settings:
				outfits[role.key]=settings
	clear_stage()
	var model = preload("res://editor/blocking.gd")
	ref.figures = []
	if model.fields(state.get("view"),model.VIEW):
		ref.lighting = model.light_snapshot(state)
	if state.get("relief",false):
		ref.relief = true
	for a in state.actors:
		var color: String = model.COLORS[int(a.color)]
		var figure := {"color":color,"key":a.key}
		if a.has("fabric"):
			figure.fabric = a.fabric.duplicate(true)
		ref.figures.append(figure)
		if not a.key or cast.any(func(role): return role.key == a.key):
			continue
		var look: Dictionary = book.find(a.key)
		cast.append({"key":a.key,"refs":look.refs.duplicate(true),"outfit":"",
			"direction":"По приложенной 3D-постановке","from_stage":true})
		var text := label_for(look)+" · 3D"
		var has_surface: bool = look.get("face",{}).has("skin")
		var has_views: bool = not look.get("multiview",{}).is_empty()
		if has_surface or has_views:
			var angle := SurfaceMap.stage_pose(state,a)
			if angle:
				if has_surface:
					cast.back().turn = SurfaceMap.compose(look.face,angle)
					text += " · проекция"
				elif has_views:
					# A real annotated view does not require a frontal skin mesh.
					cast.back().view_yaw = angle.yaw
					text += " · ракурс %+.1f°" % angle.yaw
		roles.set_item_tooltip(roles.add_item(text),text)
		if outfits.has(a.key):
			cast.back().merge(outfits[a.key])
			update_role_label(cast.size()-1)
	extras.append(ref)
	attachments.add_item("Композиция · 3D-площадка")
	message("Постановка приложена. Проверьте состав кадра и укажите задачу генерации.")

func fill_picker(i: int):
	ref_picker.clear()
	var look: Dictionary = book.data.looks[i]
	for ref in look.refs:
		var j := ref_picker.add_item(("★ Лицо всегда в задании · " if ref == look.get("face",{}).get("ref") else "")+ref.view+"  ·  "+ref.file.left(8))
		ref_picker.select(j,false)

func add_role():
	if choices.selected < 0 or (not ref_picker.is_anything_selected() and not book.data.looks[choices.selected].has("face")) or not direction.text.strip_edges():
		message("Выберите облик, эталоны и задайте ракурс и положение")
		return
	var look: Dictionary = book.data.looks[choices.selected]
	var selected := []
	for i in ref_picker.get_selected_items():
		selected.append(look.refs[i])
	var role := {"key":Brief.key(look),"refs":selected,"outfit":outfit.text,"direction":direction.text}
	if exact_view.button_pressed:
		role.view_yaw = view_yaw.value
	cast.append(role)
	var title_text := label_for(look)+" · "+direction.text+" · "+outfit.text
	if role.has("view_yaw"):
		title_text += " · %+.1f°" % role.view_yaw
	exact_view.button_pressed = false
	view_yaw.value = 0
	roles.set_item_tooltip(roles.add_item(title_text),title_text)
	outfit.clear()
	direction.clear()

func add_extra(path: String):
	var ref: Dictionary = book.attach(path,extra_view.text)
	if ref.is_empty():
		message(book.error)
		return
	extras.append(ref)
	attachments.add_item(ref.view+" · "+path.get_file())

func remove_entry(list: ItemList, entries: Array):
	if list.is_anything_selected():
		var i := list.get_selected_items()[0]
		if list == attachments and entries[i].has("figures"):
			clear_stage()
			return
		entries.remove_at(i)
		list.remove_item(i)

func prepare_export():
	var missing := PackedStringArray()
	for role in cast:
		var look: Dictionary = book.find(role.key)
		if look and not look.has("face"):
			missing.append(label_for(look))
	if missing.is_empty():
		pick(export_task,true)
		return
	var prompt_box := ConfirmationDialog.new()
	prompt_box.title = "Есть роли без закреплённого лица"
	prompt_box.dialog_text = "Для этих ролей нет обязательного портрета.\n"+", ".join(missing).left(62)+"\n\nВ «Обликах» закрепите лицо и добавьте новую версию в кадр."
	prompt_box.ok_button_text = "Продолжить без закрепления"
	prompt_box.cancel_button_text = "Назад"
	add_child(prompt_box)
	prompt_box.confirmed.connect(func(): pick.call_deferred(export_task,true))
	prompt_box.visibility_changed.connect(func():
		if not prompt_box.visible:
			prompt_box.queue_free())
	prompt_box.popup_centered()

func export_task(parent: String):
	var graphite := uses_graphite()
	var job: Dictionary = book.build(host.project_id,host.doc.selected,goal.text,cast,extras,0 if graphite or style.disabled else style.selected,graphite,ink_plan.selected,ink_light.selected)
	if job.is_empty():
		message(book.error)
		return
	var path: String = book.export_job(parent,job)
	if not path:
		message(book.error)
		return
	output = path
	fill_jobs()
	tabs.current_tab = 3
	message("Папка создана. Передайте промт и сами рисунки в ChatGPT.  "+path)

func review_page(row):
	var left = column(row,315)
	caption(left,"Задание · сцена и цель")
	menu(left,jobs)
	jobs.item_selected.connect(show_job)
	prompt.editable = false
	prompt.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	prompt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(prompt)
	host.action(left,"Копировать промт",func():
		if prompt.text:
			DisplayServer.clipboard_set(prompt.text)
			message("Промт скопирован. Приложите эталоны отдельно."))
	host.action(left,"Импортировать результат…",func():
		if jobs.selected >= 0:
			pick(submit)
		else:
			message("Сначала создайте задание"))
	var map_actions = line(left)
	host.action(map_actions,"Почерк · карта…",pocherk_from_result)
	host.action(map_actions,"Сравнить…",pocherk_from_result.bind(true))
	ink_button = host.action(left,"Сверить тушь…",inspect_ink)
	listing(left,results)
	results.item_selected.connect(show_result)
	var right = column(row)
	caption(right,"Эталон слева · кандидат справа · нажмите для увеличения")
	var views = line(right)
	menu(views,original)
	host.action(views,"Совместить",compare).tooltip_text = "Наложение только для близких ракурсов; итоговое решение принимает автор."
	inspect_face = host.action(views,"Сверить лица…",check_face)
	inspect_face.disabled = true
	inspect_kit = host.action(views,"Вещи…",check_kit)
	inspect_kit.disabled = true
	original.item_selected.connect(show_reference)
	role_context.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	right.add_child(role_context)
	var check = line(right)
	role_mark.text = "Лицо сверено"
	role_mark.tooltip_text = "Ручная отметка для этого варианта и выбранного эталона; сохраняется в открытом окне до решения. Не является измерением сходства."
	role_mark.toggled.connect(mark_role)
	check.add_child(role_mark)
	role_progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	role_progress.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	check.add_child(role_progress)
	host.action(check,"След. герой",next_role)
	inspect_landmarks = host.action(check,"Сверить метки…",check_landmarks)
	inspect_landmarks.disabled = true
	inspect_landmarks.tooltip_text = "Диагностика близких ракурсов по явно выбранным независимым ориентирам. Не подтверждает лицо автоматически."
	var pair = line(right)
	pair.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture(pair,reference)
	picture(pair,candidate)
	field(right,notes,"Замечания для повторной генерации")
	notes.tooltip_text = "До решения черновик замечаний доступен в этом окне отдельно для каждого варианта."
	right.add_child(controls)
	accept_button = host.action(controls,"Принять в библиотеку",request_accept)
	reject_button = host.action(controls,"Отклонить",decide.bind(false))
	retry_button = host.action(controls,"Исправление…",func(): pick(retry_job,true))

func inspect_ink():
	if ink_button.disabled or not current_job().has("ink"):
		return null
	var dialog := preload("res://editor/ink_dialog.gd").new(self,current_result())
	add_child(dialog)
	dialog.popup_centered(Vector2i(992,562))
	return dialog

func check_kit():
	if inspect_kit.disabled:
		return null
	var slot := selected_slot()
	var item := current_result()
	var dialog := WardrobeDialog.new(self,current_job().cast[slot-1],slot,item)
	dialog.reviewed.connect(func():
		for record in book.data.results:
			if record.id == item.id:
				results.set_item_metadata(results.get_selected_items()[0],record)
				break
		update_review_controls()
		message("Проверка вещей сохранена. Ошибки можно передать через «Исправление…»."))
	add_child(dialog)
	dialog.popup_centered(Vector2i(914,520))
	return dialog

func current_job() -> Dictionary:
	return book.data.jobs[jobs.selected] if jobs.selected >= 0 and jobs.selected < book.data.jobs.size() else {}

func current_result() -> Dictionary:
	return results.get_item_metadata(results.get_selected_items()[0]) if results.is_anything_selected() else {}

func selected_slot() -> int:
	if original.selected < 0 or original.selected >= review_files.size():
		return 0
	return int(review_files[original.selected].slot)

func fill_jobs():
	jobs.clear()
	for job in book.data.jobs:
		jobs.add_item(job.scene+" · "+job.id.left(6)+" · "+job.goal)
	if jobs.item_count:
		jobs.select(jobs.item_count-1)
		show_job(jobs.selected)
	else:
		original.clear()
		review_files.clear()
		reference.texture = null
		prompt.clear()
		fill_results()

func show_job(i: int):
	stash_notes()
	jobs.select(i)
	results.clear()
	candidate.texture = null
	reviewed_slots.clear()
	active_result = ""
	var job: Dictionary = book.data.jobs[i]
	prompt.text = job.prompt
	original.clear()
	reference.texture = null
	# Compare against the exact approved revision from the job, including
	# approved reference angles that were not sent to the generator.
	review_files = job.files.duplicate(true)
	for n in job.cast.size():
		var look: Dictionary = book.find(job.cast[n].key)
		for ref in look.refs:
			if not review_files.any(func(f): return int(f.slot) == n+1 and f.file == ref.file and f.view == ref.view):
				review_files.append({"file":ref.file,"view":ref.view,"slot":n+1,"name":"доп. эталон"})
	var first_person := -1
	for ref in review_files:
		var slot := int(ref.slot)
		var title_text: String = "Общее · "+ref.view+" · "+ref.name
		if slot > 0:
			var role: Dictionary = job.cast[slot-1]
			var look: Dictionary = book.find(role.key)
			title_text = "%d · %s · %s · %s" % [slot,label_for(look),ref.view,ref.name]
			if ref.get("reference_role") == Wardrobe.TAG:
				title_text = "Предмет · "+role.kit.items[int(ref.piece)-1].name+" · "+title_text
			if ref.get("reference_role") == "surface_projection":
				title_text = "Проекция кожи · "+title_text
			if role.get("face") == ref.file:
				title_text = "★ Главный портрет · "+title_text
			if first_person < 0:
				first_person = original.item_count
		original.add_item(title_text)
	if original.item_count:
		show_reference(maxi(0,first_person))
	fill_results()

func show_reference(i: int):
	original.select(i)
	if i < 0 or i >= review_files.size():
		reference.texture = null
	else:
		load_image(reference,review_files[i].file)
	update_review_controls()

func stash_notes():
	if not active_result.is_empty() and notes.editable:
		draft_notes[active_result] = notes.text

func fill_results():
	stash_notes()
	inspect_face.disabled = true
	inspect_landmarks.disabled = true
	results.clear()
	candidate.texture = null
	active_result = ""
	reviewed_slots.clear()
	notes.clear()
	notes.editable = false
	var job := current_job()
	if not job.is_empty():
		for item in book.data.results:
			if item.job == job.id:
				var state: String = {"pending":"На проверке","accepted":"Принят","rejected":"Отклонён"}[item.state]
				var i := results.add_item(state+(" · копия" if item.has("parent") else "")+" · "+item.id.left(8))
				results.set_item_metadata(i,item)
	if results.item_count:
		results.select(results.item_count-1)
		show_result(results.item_count-1)
	else:
		update_review_controls()

func show_result(i: int):
	stash_notes()
	results.select(i)
	var item: Dictionary = results.get_item_metadata(i)
	if item.id != active_result:
		reviewed_slots.clear()
		active_result = item.id
		for checked in item.get("checks",{}):
			reviewed_slots[int(checked)] = true
	notes.editable = item.state == "pending"
	notes.text = draft_notes.get(item.id,item.notes) if notes.editable else item.notes
	if not notes.editable:
		draft_notes.erase(item.id)
		draft_marks.erase(item.id)
	load_image(candidate,item.file)
	if item.state == "accepted":
		message("В библиотеке проекта — "+Brief.asset(item))
	update_review_controls()

# Only restore manual decisions for this pending candidate and the precise
# reference actually inspected. A different surviving angle cannot substitute
# for a missing reference. Pinned checks remain in the identity book.
func restore_manual_marks(job: Dictionary, item: Dictionary):
	if item.get("state","") != "pending":
		return
	var marks: Dictionary = draft_marks.get(item.id,{})
	var candidate_ok: bool = candidate.texture != null and (marks.is_empty() or book.intact(item.file))
	if not candidate_ok:
		marks.clear()
		candidate.texture = null
	for n in range(1,job.cast.size()+1):
		if job.cast[n-1].has("face"):
			continue
		reviewed_slots.erase(n)
		if marks.has(n):
			var file: String = marks[n]
			if review_files.any(func(ref): return int(ref.slot) == n and ref.file == file) and book.intact(file):
				reviewed_slots[n] = true
			else:
				marks.erase(n)
	if marks.is_empty():
		draft_marks.erase(item.id)

func update_review_controls():
	var job := current_job()
	var item := current_result()
	var pending: bool = item.get("state","") == "pending"
	restore_manual_marks(job,item)
	var slot := selected_slot()
	var total: int = job.get("cast",[]).size()
	var done := 0
	var hidden := 0
	var kits_left := 0
	var proofs: Dictionary = item.get("checks",{})
	for n in range(1,total+1):
		if not Wardrobe.ready(item,n,job.cast[n-1]):
			kits_left += 1
		if reviewed_slots.get(n,false):
			done += 1
			if proofs.get(str(n),{}).get("status") == "hidden":
				hidden += 1
	role_context.text = "Общий материал · не подтверждает лицо"
	if slot > 0:
		var look: Dictionary = book.find(job.cast[slot-1].key)
		role_context.text = "%s · сохранить: %s" % [label_for(look),look.keep]
		if look.avoid:
			role_context.text += " · исключить: "+look.avoid
	role_context.tooltip_text = role_context.text
	if slot > 0:
		var status: String = proofs.get(str(slot),{}).get("status","")
		var decision: String = {"matched":"Сверено по меткам","manual":"Сверено вручную","hidden":"Лицо скрыто — сходство не оценивалось"}.get(status, "")
		if decision:
			role_context.tooltip_text += "\n"+decision
		if status != "hidden" and book.find(job.cast[slot-1].key).get("face",{}).has("skin"):
			role_context.tooltip_text += "\nСверьте видимые отметины кожи; перекрытые участки не оценивайте."
	var pinned: bool = slot > 0 and job.cast[slot-1].has("face")
	inspect_face.disabled = not pending or candidate.texture == null or not job.get("cast",[]).any(func(role): return role.has("face"))
	inspect_landmarks.disabled = item.is_empty() or slot <= 0 or slot > total or not book.landmark_review_available(item.id,slot,selected_review_ref())
	var has_kit: bool = slot > 0 and job.cast[slot-1].has("kit")
	inspect_kit.visible = job.get("cast",[]).any(func(role): return role.has("kit"))
	inspect_kit.disabled = not has_kit or not pending or candidate.texture == null
	inspect_kit.text = "Вещи ✓" if has_kit and Wardrobe.ready(item,slot,job.cast[slot-1]) else "Вещи…"
	inspect_kit.tooltip_text = "Выберите эталон героя и сверьте вещи отдельно от лица"
	role_mark.visible = not pinned
	role_mark.disabled = pinned or (slot > 0 and review_files[original.selected].get("reference_role") == Wardrobe.TAG) or not (pending and slot > 0 and reference.texture != null and candidate.texture != null)
	role_mark.set_pressed_no_signal(reviewed_slots.get(slot,false))
	role_progress.text = "Сверено: %d / %d" % [done,total] if pending else "Выберите вариант на проверке"
	if pending and hidden > 0:
		role_progress.text = "Решения: %d / %d · скрыто: %d" % [done,total,hidden]
	role_progress.tooltip_text = "Отметьте лицо каждого героя отдельно. Скрытое лицо — отдельное решение, не подтверждение сходства. Одежду, позу, свет и композицию оцените самостоятельно."
	if pending and kits_left:
		role_progress.text += " · комплекты к сверке: %d" % kits_left
		role_progress.tooltip_text = "Сверьте одежду и аксессуары каждого героя через «Вещи…»"
	accept_button.disabled = kits_left > 0 or not (pending and total > 0 and done == total and candidate.texture != null)
	accept_button.tooltip_text = "Сначала отметьте, что внешность каждого героя сверена. Это ручная проверка, не автоматическая оценка сходства."
	if kits_left:
		accept_button.tooltip_text = "Подтвердите каждую вещь через «Вещи…»"
	ink_button.visible = job.has("ink")
	ink_button.disabled = item.is_empty()
	var matched := Brief.Ink.ready(item,job)
	ink_button.text = "Тушь сверена · открыть…" if matched else "Сверить тушь…"
	if pending and not matched:
		accept_button.disabled = true
		accept_button.tooltip_text = "Сначала сверьте тушь и устраните замечания"
	reject_button.disabled = not pending
	retry_button.disabled = job.is_empty()

func mark_role(checked: bool):
	var slot := selected_slot()
	if role_mark.disabled or slot <= 0:
		update_review_controls()
		return
	var item := current_result()
	var marks: Dictionary = draft_marks.get(item.id,{})
	if checked:
		var file: String = review_files[original.selected].file
		if not book.intact(file) or not book.intact(item.file):
			message("Эталон или кандидат изменён. Верните точный файл и проверьте снова.")
			marks.erase(slot)
		else:
			marks[slot] = file
	else:
		marks.erase(slot)
	draft_marks[item.id] = marks
	update_review_controls()

func next_role():
	var job := current_job()
	if job.is_empty():
		return
	var current := selected_slot()
	for step in range(1,job.cast.size()+1):
		var slot: int = (current+step-1) % job.cast.size()+1
		if reviewed_slots.get(slot,false) and Wardrobe.ready(current_result(),slot,job.cast[slot-1]):
			continue
		for i in review_files.size():
			if int(review_files[i].slot) == slot and book.intact(review_files[i].file):
				show_reference(i)
				return

func request_accept():
	update_review_controls()
	if accept_button.disabled:
		message(accept_button.tooltip_text)
		return
	decide(true)

func submit(path: String):
	if not book.submit(book.data.jobs[jobs.selected].id,path):
		message(book.error)
		return
	fill_results()
	message("Проверьте лицо, позу, одежду и композицию перед приёмкой.")

func decide(accept: bool):
	if not results.is_anything_selected():
		message("Выберите результат")
		return
	var i := results.get_selected_items()[0]
	var item: Dictionary = results.get_item_metadata(i)
	if not book.review(item.id,accept,notes.text):
		message(book.error)
		return
	draft_notes.erase(item.id)
	draft_marks.erase(item.id)
	notes.editable = false
	fill_results()
	results.select(i)
	show_result(i)
	message("В библиотеке — "+Brief.asset(item) if accept else "Вариант отклонён. Можно создать задание на исправление.")

func retry_job(parent: String):
	if jobs.selected < 0:
		message("Выберите задание")
		return
	var job: Dictionary = book.data.jobs[jobs.selected].duplicate(true)
	job.id = Brief.uid()
	job.project = host.project_id
	var fix: String = job.get("wardrobe_correction","")
	if fix.begins_with(Wardrobe.FIX) and job.prompt.ends_with(fix):
		job.prompt = job.prompt.trim_suffix(fix)
	else:
		fix = ""
	job.erase("wardrobe_correction")
	var ink_fix: String = job.get("ink_correction","")
	if ink_fix.begins_with(Brief.Ink.FIX):
		job.prompt = job.prompt.trim_suffix(ink_fix)
	job.erase("ink_correction")
	ink_fix = ""
	if results.is_anything_selected():
		var source: Dictionary = results.get_item_metadata(results.get_selected_items()[0])
		while job.files.size() and job.files[-1].view == "Исправляемый кадр":
			var old: Dictionary = job.files.pop_back()
			job.prompt = job.prompt.replace("\n"+old.name+" — "+old.view,"")
		var lines := PackedStringArray([job.prompt])
		book.append_file(job,lines,{"file":source.file,"view":"Исправляемый кадр"},0)
		job.prompt = "\n".join(lines)
		fix = Wardrobe.corrections(source,job)
		ink_fix = Brief.Ink.corrections(source,job.get("style_preset") == Brief.Ink.Style.ID)
	if notes.text.strip_edges():
		job.prompt += "\nИсправить — "+notes.text.strip_edges()
	if ink_fix:
		job.ink_correction = ink_fix
		job.prompt += ink_fix
	if fix:
		job.wardrobe_correction = fix
		job.prompt += fix
	var path: String = book.export_job(parent,job)
	if not path:
		message(book.error)
		return
	output = path
	fill_jobs()
	message("Новая копия задания с теми же эталонами — "+path)

# Both images start fitted to a shared frame. Drag only the candidate.
func compare():
	if not reference.texture or not candidate.texture:
		message("Выберите эталон и результат для сравнения")
		return null
	var dialog := AcceptDialog.new()
	dialog.title = "Совмещение · мышь или стрелки · Shift: шаг 10"
	var body := VBoxContainer.new()
	dialog.add_child(body)
	var frame := ColorRect.new()
	frame.color = Color("101520")
	frame.focus_mode = Control.FOCUS_ALL
	frame.tooltip_text = "Перетащите рисунок или выберите область клавишей Tab. Стрелки: 1 пиксель; Shift + стрелки: 10."
	frame.clip_contents = true
	frame.custom_minimum_size = Vector2(760,350)
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(frame)
	var base := TextureRect.new()
	var top := TextureRect.new()
	for layer in [base,top]:
		layer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.texture = reference.texture
	top.texture = candidate.texture
	frame.gui_input.connect(func(event):
		if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			top.position += event.relative
		elif event is InputEventKey and event.pressed and frame.has_focus():
			if event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
				return
			var step := 10 if event.shift_pressed else 1
			match event.keycode:
				KEY_LEFT: top.position.x -= step
				KEY_RIGHT: top.position.x += step
				KEY_UP: top.position.y -= step
				KEY_DOWN: top.position.y += step
				_: return
			frame.accept_event())
	var row = line(body)
	caption(row,"Видимость")
	var opacity := HSlider.new()
	opacity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opacity.value_changed.connect(func(value): top.modulate.a = value/100.0)
	opacity.value = 50
	row.add_child(opacity)
	caption(row,"Масштаб")
	var zoom := HSlider.new()
	zoom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zoom.max_value = 300
	zoom.min_value = 10
	zoom.value_changed.connect(func(value):
		top.pivot_offset = top.size/2
		top.scale = Vector2.ONE*value/100.0)
	zoom.value = 100
	row.add_child(zoom)
	var blink = host.action(row,"Скрыть верх",func(): pass)
	blink.toggle_mode = true
	blink.tooltip_text = "Быстро переключайтесь между эталоном и наложением, не теряя масштаб и совмещение."
	blink.toggled.connect(func(hidden): top.visible = not hidden)
	host.action(row,"Сброс",func():
		blink.button_pressed = false
		top.position = Vector2.ZERO
		zoom.value = 100
		opacity.value = 50)
	add_child(dialog)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	dialog.popup_centered(Vector2i(928,516))
	return dialog
