extends ConfirmationDialog

const Picture = preload("res://visual/picture.gd")
const LightLayer = Picture.LightLayer
signal applied(shot: Dictionary)
var shot := {}
var light := LightLayer.DEFAULTS.duplicate()
var preview := Picture.new()
var source := OptionButton.new()
var entry := OptionButton.new()
var duration := SpinBox.new()
var controls := {}
var hint := Label.new()
var overlay := Control.new()
var playing := false

func _init(initial: Dictionary, folder: String):
	title = "Свет и переход"
	ok_button_text = "Применить"
	cancel_button_text = "Отмена"
	shot = initial.duplicate(true)
	light.merge(shot.get("light",{}),true)
	preview.folder = folder
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation",10)
	add_child(form)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",16)
	form.add_child(row)
	var stage := ColorRect.new()
	stage.color = Color("101520")
	stage.custom_minimum_size = Vector2(620,256)
	row.add_child(stage)
	stage.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_default_cursor_shape = Control.CURSOR_CROSS
	overlay.gui_input.connect(position_light)
	var grid := GridContainer.new()
	grid.columns = 2
	row.add_child(grid)
	label(grid,"Свет")
	for text in ["Выключен","Тёплый","Холодный","Мягкий"]:
		source.add_item(text)
	source.select(LightLayer.COLORS.keys().find(light.tone)+1 if shot.has("light") else 0)
	source.item_selected.connect(change_light)
	grid.add_child(source)
	for spec in [["power","Сила"],["radius","Радиус"],["shade","Края"],["pulse","Пульсация"],["x","X"],["y","Y"]]:
		var key: String = spec[0]
		label(grid,spec[1])
		var field := SpinBox.new()
		field.min_value = LightLayer.RANGES[key][0]*100
		field.max_value = LightLayer.RANGES[key][1]*100
		field.suffix = "%"
		field.value = light[key]*100
		field.value_changed.connect(adjust.bind(key))
		grid.add_child(field)
		controls[key] = field
	var bar := HBoxContainer.new()
	form.add_child(bar)
	label(bar,"Вход в кадр")
	for text in ["Сразу","Кистью","Из чёрного","Из белого"]:
		entry.add_item(text)
	var motion: Dictionary = shot.get("motion",{})
	entry.select(1 if motion.get("reveal",false) else ["","","black","white"].find(motion.get("entry","")))
	bar.add_child(entry)
	entry.item_selected.connect(transition.unbind(1))
	duration.min_value = .1
	duration.max_value = 8
	duration.step = .1
	duration.suffix = "с"
	duration.value = motion.get("entry_seconds",1.1)
	duration.editable = entry.selected != 0
	duration.value_changed.connect(transition.unbind(1))
	bar.add_child(duration)
	var test := Button.new()
	test.text = "▶ Проба"
	test.pressed.connect(play)
	bar.add_child(test)
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	form.add_child(hint)
	confirmed.connect(func(): applied.emit(shot))
	visibility_changed.connect(func():
		if not visible:
			queue_free())
	refresh()

func label(parent: Control, text: String):
	var title_label := Label.new()
	title_label.text = text
	parent.add_child(title_label)

func refresh():
	playing = false
	preview.present(shot,false)
	for field in controls.values():
		field.editable = source.selected != 0
	hint.text = "Щёлкните по кадру или перетащите источник. «Проба» показывает движение, свет и вход вместе."

func change_light(index: int):
	if index == 0:
		shot.erase("light")
	else:
		light.tone = LightLayer.COLORS.keys()[index-1]
		shot.light = light
	refresh()

func adjust(value: float,key: String):
	light[key] = value*.01
	shot.light = light
	if playing or not preview.light:
		refresh()
	else:
		preview.light.config[key] = light[key]
		preview.arrange()

func position_light(event):
	if event is InputEventMouseButton:
		if event.button_index != MOUSE_BUTTON_LEFT or not event.pressed:
			return
		if playing:
			refresh()
			return
	elif not (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		return
	if source.selected == 0:
		source.select(1)
		change_light(1)
	controls.x.value = event.position.x/overlay.size.x*100
	controls.y.value = event.position.y/overlay.size.y*100

func transition():
	var motion: Dictionary = shot.get_or_add("motion",{})
	for key in ["entry","entry_seconds","reveal"]:
		motion.erase(key)
	duration.editable = entry.selected != 0
	if duration.editable:
		motion.entry_seconds = duration.value
		if entry.selected == 1:
			motion.reveal = true
		else:
			motion.entry = "black" if entry.selected == 2 else "white"
	if motion.is_empty():
		shot.erase("motion")
	refresh()

func play():
	playing = true
	preview.present(shot)
	hint.text = "Щёлкните по кадру, чтобы вернуться к настройке."
