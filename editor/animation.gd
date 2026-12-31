extends ConfirmationDialog

const Frames = preload("res://visual/frames.gd")
signal applied(config: Dictionary)
var fields := {}
var playback := OptionButton.new()
var screen := TextureRect.new()
var preview := AtlasTexture.new()
var cursor := HSlider.new()
var play := Button.new()
var hint := Label.new()
var counter := Label.new()
var config := {}
var elapsed := 0.0

func _init(texture: Texture2D, initial: Dictionary):
	title = "Анимация слоя"
	ok_button_text = "Применить"
	cancel_button_text = "Отмена"
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation",10)
	add_child(form)
	var note := Label.new()
	note.text = "Лист %d × %d пикс.   ·   Кадры слева направо, затем сверху вниз" % [texture.get_width(),texture.get_height()]
	form.add_child(note)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",18)
	form.add_child(row)
	var backdrop := ColorRect.new()
	backdrop.color = Color("19212d")
	backdrop.custom_minimum_size = Vector2(310,248)
	row.add_child(backdrop)
	preview.atlas = texture
	preview.filter_clip = true
	screen.texture = preview
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	backdrop.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var grid := GridContainer.new()
	grid.columns = 2
	row.add_child(grid)
	for spec in [["columns","Столбцы",1,32,2],["rows","Строки",1,32,1],
			["count","Кадры",2,256,2],["fps","Кадров/с",1,60,8],["delay","Старт, с",0,60,0]]:
		var label := Label.new()
		label.text = spec[1]
		grid.add_child(label)
		var field := SpinBox.new()
		field.min_value = spec[2]
		field.max_value = spec[3]
		field.step = .05 if spec[0] == "delay" else 1.0
		field.value = initial.get(spec[0],spec[4])
		field.value_changed.connect(refresh.unbind(1))
		grid.add_child(field)
		fields[spec[0]] = field
	var title_label := Label.new()
	title_label.text = "Режим"
	grid.add_child(title_label)
	for text in ["Цикл","Туда-обратно","Один раз"]:
		playback.add_item(text)
	playback.select(Frames.MODES.find(initial.get("mode","loop")))
	playback.item_selected.connect(refresh.unbind(1))
	grid.add_child(playback)
	var controls := HBoxContainer.new()
	form.add_child(controls)
	play.custom_minimum_size.x = 100
	play.pressed.connect(toggle)
	controls.add_child(play)
	cursor.min_value = 1
	cursor.step = 1
	cursor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cursor.value_changed.connect(func(value):
		pause()
		elapsed = config.delay + (value-1)/config.fps
		show_frame(int(value)-1))
	controls.add_child(cursor)
	counter.custom_minimum_size.x = 90
	controls.add_child(counter)
	hint.custom_minimum_size = Vector2(510,45)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(hint)
	var clear := add_button("Снять анимацию",true)
	clear.disabled = initial.is_empty()
	clear.pressed.connect(func():
		applied.emit({})
		hide())
	confirmed.connect(func():
		if not get_ok_button().disabled:
			applied.emit(config.duplicate()))
	visibility_changed.connect(func():
		if not visible:
			queue_free())
	refresh()

func _ready():
	pause()

func refresh():
	pause()
	elapsed = 0
	for key in fields:
		config[key] = fields[key].value
	config.mode = Frames.MODES[playback.selected]
	var problem := ""
	if config.count > config.columns*config.rows:
		problem = "Кадров больше, чем ячеек в сетке."
	elif not Frames.valid(config):
		problem = "Первый проход вместе с задержкой должен уместиться в 60 секунд."
	elif not Frames.fits(config,Vector2i(preview.atlas.get_size())):
		problem = "Размер листа должен делиться на число столбцов и строк без остатка."
	get_ok_button().disabled = not problem.is_empty()
	play.disabled = get_ok_button().disabled
	cursor.editable = not play.disabled
	screen.visible = not play.disabled
	hint.text = problem
	counter.text = ""
	if not play.disabled:
		cursor.max_value = config.count
		show_frame(0)
		hint.text = "Кадр %d × %d пикс.   ·   Первый проход %.2f с" % [preview.region.size.x,preview.region.size.y,Frames.end(config)-config.delay]

func show_frame(i: int):
	var cell := preview.atlas.get_size()/Vector2(config.columns,config.rows)
	var column := i % int(config.columns)
	preview.region = Rect2(Vector2(column,floori(i/config.columns))*cell,cell)
	cursor.set_value_no_signal(i+1)
	counter.text = "%d / %d" % [i+1,config.count]

func pause():
	set_process(false)
	play.text = "▶ Пуск"

func toggle():
	if is_processing():
		pause()
		return
	if config.mode == "once" and elapsed >= Frames.end(config):
		elapsed = 0
	play.text = "Ⅱ Пауза"
	set_process(true)

func _process(delta):
	elapsed += delta
	show_frame(Frames.frame(config,elapsed))
	if config.mode == "once" and elapsed >= Frames.end(config):
		pause()
