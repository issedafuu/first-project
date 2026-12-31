extends ConfirmationDialog

const Picture = preload("res://visual/picture.gd")
const Art = preload("res://visual/art.gd")
signal applied(shot: Dictionary)
var shot := {}
var picture := Picture.new()
var form := VBoxContainer.new()
var assets := HBoxContainer.new()
var controls := HBoxContainer.new()
var status := Label.new()
var timeline := HBoxContainer.new()
var animation_button: Button
var active := -1
var sliders := {}
var file_role := ""
var overlay := Control.new()
var dragging := false
var drag_offset := Vector2.ZERO

func _init(initial: Dictionary, base := "user://"):
	picture.folder = base.path_join("art/")
	title = "Постановка кадра"
	ok_button_text = "Применить"
	cancel_button_text = "Отмена"
	shot = initial.duplicate(true)
	active = shot.get("actors", []).size()-1
	confirmed.connect(func(): applied.emit(shot))
	visibility_changed.connect(func():
		if not visible:
			queue_free())
	add_child(form)
	form.add_theme_constant_override("separation", 8)
	var frame := Control.new()
	frame.custom_minimum_size = Vector2(940,320)
	form.add_child(frame)
	frame.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.gui_input.connect(drag)
	form.add_child(assets)
	form.add_child(controls)
	form.add_child(timeline)
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	form.add_child(status)
	animation_button = add_button("Анимация слоя…",true)
	animation_button.pressed.connect(edit_animation)
	add_button("Свет и переход…",true).pressed.connect(edit_look)
	add_button("Ключи камеры…",true).pressed.connect(edit_keys)
	rebuild()

func button(row, text: String, fn: Callable):
	var btn := Button.new()
	btn.text = text
	btn.pressed.connect(fn)
	row.add_child(btn)
	return btn

func label(row, value: String):
	var name_label := Label.new()
	name_label.text = value
	row.add_child(name_label)
	return name_label

func asset_menu(role: String, title_text: String, current: String):
	label(assets, title_text)
	var menu := OptionButton.new()
	menu.fit_to_longest_item = false
	menu.custom_minimum_size.x = 155
	menu.clip_text = true
	assets.add_child(menu)
	menu.add_item("Добавить…" if role == "actors" else "Нет")
	menu.set_item_metadata(0,"")
	var all := Picture.Art.Presets.keys()
	if DirAccess.dir_exists_absolute(picture.folder):
		all.append_array(DirAccess.get_files_at(picture.folder))
	if current != "" and not all.has(current):
		all.append(current)
	for id in all:
		if Picture.legal(id,role):
			menu.add_item(Art.Presets.get(id,id))
			menu.set_item_metadata(menu.item_count-1,id)
			if id == current:
				menu.select(menu.item_count-1)
	menu.item_selected.connect(func(i): assign_asset(role,menu.get_item_metadata(i)))
	button(assets, "＋", choose_file.bind(role)).tooltip_text = "Импортировать рисунок с диска"

func assign_asset(role: String, id: String):
	if role == "actors":
		if id == "":
			return
		var actors: Array = shot.get_or_add("actors", [])
		if actors.size() >= 8:
			status.text = "В одном кадре допускается до восьми персонажей"
			return
		active = actors.size()
		actors.append({"asset":id, "x":.5, "y":.93, "height":.68})
	elif id == "":
		shot.erase(role)
	else:
		shot[role] = id
	rebuild()

func choose_file(role: String):
	file_role = role
	var picker := FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.add_filter("*.png, *.jpg, *.jpeg, *.webp","Рисунки")
	add_child(picker)
	picker.file_selected.connect(import_file)
	picker.visibility_changed.connect(func():
		if not picker.visible:
			picker.queue_free())
	picker.popup_centered_ratio(.8)

func import_file(path: String):
	var media := preload("res://editor/media.gd").new()
	var id := media.import_art(path,picture.folder)
	if id.is_empty():
		status.text = media.error
		return
	assign_asset(file_role,id)

func rebuild():
	for row in [assets,controls,timeline]:
		for child in row.get_children():
			row.remove_child(child)
			child.queue_free()
	sliders.clear()
	asset_menu("back", "Фон", shot.get("back",""))
	asset_menu("actors", "Герой", "")
	asset_menu("front", "Передний план", shot.get("front",""))
	button(assets,"Очистить",clear_shot)
	if active >= 0:
		var list := OptionButton.new()
		list.fit_to_longest_item = false
		list.custom_minimum_size.x = 145
		list.clip_text = true
		for i in shot.actors.size():
			var id = shot.actors[i].asset
			list.add_item("%d. %s" % [i+1,Art.Presets.get(id,id)])
		list.select(active)
		list.item_selected.connect(select_actor)
		controls.add_child(list)
		for key in ["x","y","height"]:
			label(controls, {"x":"X", "y":"Y", "height":"Рост"}[key])
			var slider := HSlider.new()
			slider.custom_minimum_size.x = 95
			slider.min_value = 5 if key == "height" else 0
			slider.max_value = 200 if key == "height" else 100
			slider.value = shot.actors[active].get(key, {"x":.5,"y":.92,"height":.65}[key])*100
			slider.value_changed.connect(adjust.bind(key))
			controls.add_child(slider)
			sliders[key] = slider
		button(controls,"Назад",reorder.bind(-1)).disabled = active == 0
		button(controls,"Вперёд",reorder.bind(1)).disabled = active == shot.actors.size()-1
		button(controls,"Отразить",mirror)
		button(controls,"Убрать",remove_actor)
	animation_button.disabled = active < 0 or shot.actors[active].asset in Art.Presets
	animation_button.tooltip_text = "Добавьте свой лист кадров как героя" if animation_button.disabled else "Настроить сетку, скорость и повтор"
	camera_controls()
	picture.present(shot,false)
	status.text = "Перетащите героя мышью. Нумерация идёт от дальнего плана к ближнему."
	if not picture.issues.is_empty():
		status.text = "Не найдено: " + ", ".join(picture.issues)

func adjust(value: float, key: String):
	stop_preview()
	shot.actors[active][key] = value/100.0
	picture.arrange()

func drag(event):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = false
		if event.pressed and picture.fx:
			stop_preview()
			return
		if event.pressed:
			for i in range(shot.get("actors",[]).size()-1,-1,-1):
				var actor = shot.actors[i]
				for item in picture.items:
					var sprite = item.sprite
					if is_same(item.placement, actor) and sprite.get_rect().has_point(sprite.get_transform().affine_inverse() * event.position):
						drag_offset = Vector2(actor.get("x",.5),actor.get("y",.92)) - event.position/overlay.size
						select_actor(i)
						dragging = true
						return
	elif event is InputEventMouseMotion and dragging and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var where: Vector2 = event.position/overlay.size + drag_offset
		sliders.x.value = where.x*100
		sliders.y.value = where.y*100

func select_actor(index: int):
	active = index
	rebuild()

func reorder(step: int):
	var actor = shot.actors.pop_at(active)
	active += step
	shot.actors.insert(active, actor)
	rebuild()

func mirror():
	var actor = shot.actors[active]
	actor.flip = not actor.get("flip",false)
	rebuild()

func remove_actor():
	shot.actors.remove_at(active)
	active = mini(active,shot.actors.size()-1)
	if active < 0:
		shot.erase("actors")
	rebuild()

func clear_shot():
	shot = {}
	active = -1
	rebuild()

func camera_controls():
	var user: Dictionary = shot.get("motion", {})
	for key in ["zoom","pan","seconds"]:
		label(timeline,{"zoom":"Зум","pan":"Панорама","seconds":"Сек."}[key])
		var field := SpinBox.new()
		field.min_value = Picture.Ranges[key][0]
		field.max_value = Picture.Ranges[key][1]
		field.step = .5 if key == "seconds" else .01
		field.value = user.get(key, Picture.Defaults[key])
		field.editable = not user.has("camera")
		if not field.editable:
			field.tooltip_text = "Используются ключевые кадры камеры"
		field.value_changed.connect(change_camera.bind(key))
		timeline.add_child(field)
	for key in ["life","reveal"]:
		var toggle := CheckBox.new()
		toggle.text = "Детали" if key == "life" else "Кисть"
		toggle.button_pressed = user.get(key,false)
		toggle.toggled.connect(change_camera.bind(key))
		timeline.add_child(toggle)
	button(timeline,"▶ Проба",preview_motion)

func change_camera(value: Variant, key: String):
	stop_preview()
	shot.get_or_add("motion",{})[key] = value
	if key == "reveal" and value:
		shot.motion.erase("entry")

func preview_motion():
	if shot.is_empty() or picture.items.is_empty():
		status.text = "Добавьте рисунок для пробы"
		return
	picture.present(shot)
	status.text = "Щёлкните по кадру, чтобы вернуться к расстановке"

func stop_preview():
	if picture.fx:
		picture.present(shot,false)
		status.text = "Расстановка героев"


func edit_animation():
	stop_preview()
	var actor: Dictionary = shot.actors[active]
	if not picture.cache.has(actor.asset):
		status.text = "Сначала восстановите файл " + actor.asset
		return
	var dialog = preload("res://editor/animation.gd").new(picture.cache[actor.asset],actor.get("animation",{}))
	dialog.applied.connect(func(config):
		if config.is_empty():
			actor.erase("animation")
		else:
			actor.animation = config
		rebuild())
	add_child(dialog)
	dialog.popup_centered(Vector2i(640,465))
	return dialog

func edit_look():
	stop_preview()
	if picture.items.is_empty():
		status.text = "Сначала добавьте рисунок"
		return
	var dialog = preload("res://editor/look.gd").new(shot,picture.folder)
	dialog.applied.connect(func(value):
		shot = value
		rebuild())
	add_child(dialog)
	dialog.popup_centered(Vector2i(956,422))
	return dialog

func edit_keys():
	stop_preview()
	if picture.items.is_empty():
		status.text = "Сначала добавьте рисунок"
		return
	var dialog = preload("res://editor/camera_keys.gd").new(shot,picture.folder)
	dialog.applied.connect(func(keys):
		var motion: Dictionary = shot.get_or_add("motion",{})
		if keys:
			motion.camera = keys
		else:
			motion.erase("camera")
			if motion.is_empty():
				shot.erase("motion")
		rebuild())
	add_child(dialog)
	dialog.popup_centered(Vector2i(956,458))
	return dialog
