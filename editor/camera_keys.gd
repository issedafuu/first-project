extends ConfirmationDialog

const Picture = preload("res://visual/picture.gd")
const Camera = Picture.Camera
signal applied(keys: Array)
var keys: Array
var preview := Picture.new()
var overlay := Control.new()
var list := OptionButton.new()
var ease := OptionButton.new()
var fields := {}
var cursor := HSlider.new()
var clock := Label.new()
var hint := Label.new()
var play: Button
var remove: Button
var selected := 0
var running := false
var time := 0.0

func _init(initial: Dictionary, folder: String):
	title = "Ключевые кадры камеры"
	ok_button_text = "Применить"
	cancel_button_text = "Отмена"
	var shot := initial.duplicate(true)
	var motion: Dictionary = shot.get_or_add("motion",{})
	var simple := not motion.has("camera")
	keys = Camera.from_simple(motion) if simple else motion.camera
	motion.camera = keys
	# Keep the composition visible at t=0 while framing, even with a fade.
	motion.erase("entry")
	motion.erase("reveal")
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",10)
	add_child(body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	body.add_child(row)
	var stage := ColorRect.new()
	stage.color = Color("101520")
	stage.custom_minimum_size = Vector2(625,275)
	row.add_child(stage)
	preview.folder = folder
	stage.add_child(preview)
	preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_default_cursor_shape = Control.CURSOR_DRAG
	overlay.gui_input.connect(pan)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 225
	row.add_child(side)
	list.item_selected.connect(select)
	side.add_child(list)
	var grid := GridContainer.new()
	grid.columns = 2
	side.add_child(grid)
	for spec in [["at","Время, с",0,60,.05],["zoom","Зум",1,1.65,.01],["x","Сдвиг X",-1,1,.01],["y","Сдвиг Y",-1,1,.01]]:
		var label := Label.new()
		label.text = spec[1]
		grid.add_child(label)
		var field := SpinBox.new()
		field.min_value = spec[2]
		field.max_value = spec[3]
		field.step = spec[4]
		field.value_changed.connect(adjust.bind(spec[0]))
		grid.add_child(field)
		fields[spec[0]] = field
	for text in ["Плавно к следующему","Равномерно","Удерживать до смены"]:
		ease.add_item(text)
	ease.item_selected.connect(change_ease)
	side.add_child(ease)
	remove = button(side,"Убрать ключ",erase)
	var transport := HBoxContainer.new()
	body.add_child(transport)
	play = button(transport,"▶ Проба",toggle)
	play.custom_minimum_size.x = 100
	button(transport,"В начало",seek.bind(0.0))
	clock.custom_minimum_size.x = 78
	transport.add_child(clock)
	cursor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cursor.step = .05
	cursor.value_changed.connect(seek)
	transport.add_child(cursor)
	button(transport,"+ Ключ здесь",insert)
	hint.custom_minimum_size = Vector2(790,45)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(hint)
	preview.present(shot)
	select(0)
	var clear := add_button("Вернуть простую камеру",true)
	clear.disabled = simple
	clear.pressed.connect(func():
		applied.emit([])
		hide())
	confirmed.connect(func(): applied.emit(keys.duplicate(true)))
	visibility_changed.connect(func():
		if not visible:
			queue_free())

func _ready():
	preview.set_process(false)
	draw_time()

func button(row: Control, text: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.pressed.connect(action)
	row.add_child(btn)
	return btn

func select(index: int):
	selected = index
	list.clear()
	for i in keys.size():
		list.add_item("Ключ %d   ·   %.2f с" % [i+1,keys[i].at])
	list.select(index)
	remove.disabled = index == 0 or keys.size() <= 2
	fields.at.editable = index != 0
	ease.disabled = index == keys.size()-1
	ease.select(Camera.MODES.find(keys[index].get("ease","smooth")))
	for key in fields:
		fields[key].set_value_no_signal(keys[index][key])
	cursor.max_value = minf(60,maxf(10,ceil(keys.back().at+2)))
	seek(keys[index].at)
	hint.text = "При зуме больше 1 перетаскивайте кадр. Переместите курсор и добавьте ключ, чтобы задать новое положение."

func adjust(value: float, key: String):
	if key == "at":
		Camera.retime(keys,selected,value)
		select(selected)
	else:
		keys[selected][key] = value
		seek(keys[selected].at)

func change_ease(index: int):
	keys[selected].ease = Camera.MODES[index]
	seek(keys[selected].at)

func pan(event):
	if not event is InputEventMouseMotion or not event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		return
	var extra: float = keys[selected].zoom-1
	if extra <= 0:
		hint.text = "Увеличьте зум, чтобы освободить место для движения."
		return
	var change: Vector2 = event.relative*2/overlay.size/extra
	fields.x.value += change.x
	fields.y.value += change.y

func draw_time():
	preview.elapsed = time
	preview.life_time = time
	preview.arrange()
	cursor.set_value_no_signal(time)
	clock.text = "%.2f с" % time

func seek(value: float):
	running = false
	play.text = "▶ Проба"
	time = value
	draw_time()

func toggle():
	if running:
		seek(time)
	else:
		if time >= keys.back().at:
			seek(0)
		play.text = "Ⅱ Пауза"
		running = true

func _process(delta):
	if running:
		time = minf(keys.back().at,time+delta)
		draw_time()
		if time >= keys.back().at:
			seek(time)

func insert():
	seek(snappedf(time,.05))
	if keys.size() >= Camera.LIMIT:
		hint.text = "Допускается до 32 ключей"
		return
	var index := 0
	for key in keys:
		if absf(key.at-time) < .049999:
			select(index)
			hint.text = "Здесь уже есть ключ. Измените его или отступите на 0,05 с."
			return
		if key.at > time:
			break
		index += 1
	var pose := Camera.sample(keys,time)
	var extra := pose.x-1.0
	var key := {"at":time,"zoom":clampf(pose.x,1,1.65),"x":0.0,"y":0.0,"ease":keys[index-1].get("ease","smooth")}
	if extra > .00001:
		key.x = clampf(pose.y/extra,-1,1)
		key.y = clampf(pose.z/extra,-1,1)
	keys.insert(index,key)
	select(index)

func erase():
	if selected > 0 and keys.size() > 2:
		keys.remove_at(selected)
		select(selected-1)
