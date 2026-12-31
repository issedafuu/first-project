extends ConfirmationDialog

const Lib = preload("res://sound/library.gd")
signal applied(config: Dictionary)
var audio := {}
var track := OptionButton.new()
var plot := preload("res://editor/curve_plot.gd").new()
var mixer := preload("res://sound/mixer.gd").new()
var at := SpinBox.new()
var gain := SpinBox.new()
var remove: Button
var start: Button
var hint := Label.new()
var running := false
var clock := Label.new()
var key := ""

func _init(initial: Dictionary, seconds: float, folder: String):
	title = "Громкость по времени"
	audio = initial.duplicate(true)
	ok_button_text = "Применить"
	cancel_button_text = "Отмена"
	mixer.folder = folder
	add_child(mixer)
	var form := VBoxContainer.new()
	form.add_theme_constant_override("separation",10)
	add_child(form)
	for name in Lib.TRACKS:
		if audio.has(name):
			var i := track.item_count
			track.add_item(Lib.TRACKS[name] + "   ·   " + audio[name].clip)
			track.set_item_metadata(i,name)
	track.fit_to_longest_item = false
	track.clip_text = true
	track.item_selected.connect(select_track)
	form.add_child(track)
	plot.duration = seconds
	plot.picked.connect(select_key)
	plot.edited.connect(edit)
	form.add_child(plot)
	var row := HBoxContainer.new()
	form.add_child(row)
	start = button(row,"▶ Слушать",toggle)
	button(row,"В начало",rewind)
	clock.custom_minimum_size.x = 82
	row.add_child(clock)
	at.max_value = seconds
	at.step = .05
	at.suffix = "с"
	at.value_changed.connect(func(value): edit(value,gain.value/100.0,plot.selected))
	row.add_child(at)
	gain.suffix = "%"
	gain.value_changed.connect(func(value): edit(at.value,value/100.0,plot.selected))
	row.add_child(gain)
	button(row,"+ Точка",insert)
	remove = button(row,"Убрать",erase)
	hint.custom_minimum_size = Vector2(670,48)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(hint)
	confirmed.connect(commit)
	visibility_changed.connect(func():
		if not visible:
			stop()
			queue_free())
	select_track(0)

func button(row: Control, text: String, action: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.pressed.connect(action)
	row.add_child(btn)
	return btn

func select_track(index: int):
	stop()
	key = track.get_item_metadata(index)
	plot.points = audio[key].get_or_add("curve",[])
	select_key(0 if plot.points else -1)

func select_key(index: int):
	stop()
	plot.selected = index
	at.editable = index >= 0
	gain.editable = index >= 0
	remove.disabled = index < 0
	if index >= 0:
		plot.cursor = plot.points[index].at
		at.set_value_no_signal(plot.cursor)
		gain.set_value_no_signal(plot.points[index].gain*100)
	else:
		plot.cursor = 0
		at.set_value_no_signal(0)
		gain.set_value_no_signal(100)
	hint.text = "Щёлкните для добавления, перетащите для изменения. 100% соответствует ползунку дорожки. Проба воспроизводит весь микс."
	update_clock()

func edit(time: float, value: float, index: int):
	stop()
	var points: Array = plot.points
	time = clampf(snappedf(time,.05),0,plot.duration)
	value = clampf(snappedf(value,.01),0,1)
	if index < 0:
		index = 0
		while index < points.size() and points[index].at < time-.00001:
			index += 1
		if index == points.size() or not is_equal_approx(points[index].at,time):
			if points.size() >= 32:
				plot.selected = -1
				select_key(-1)
				hint.text = "На дорожке уже 32 точки. Выберите существующую."
				return
			points.insert(index,{"at":time,"gain":value})
	var low: float = points[index-1].at+.05 if index > 0 else 0
	var high: float = points[index+1].at-.05 if index+1 < points.size() else plot.duration
	if high < low:
		time = points[index].at
	else:
		time = clampf(time,low,high)
	points[index] = {"at":time,"gain":value}
	select_key(index)

func insert():
	edit(plot.cursor,Lib.level(plot.points,plot.cursor),-1)

func erase():
	if plot.selected >= 0:
		plot.points.remove_at(plot.selected)
		select_key(mini(plot.selected,plot.points.size()-1))

func commit():
	for name in Lib.TRACKS:
		if audio.has(name) and audio[name].get("curve",[]).is_empty():
			audio[name].erase("curve")
	if not Lib.check(audio):
		applied.emit(audio)

func update_clock():
	clock.text = "%.2f с" % plot.cursor
	plot.queue_redraw()

func stop():
	running = false
	mixer.reset()
	start.text = "▶ Слушать"

func rewind():
	stop()
	plot.cursor = 0
	update_clock()

func toggle():
	if running:
		stop()
		return
	if plot.cursor >= plot.duration:
		plot.cursor = 0
	mixer.audition(audio,plot.cursor)
	if mixer.missing:
		hint.text = "Нет звука: " + ", ".join(mixer.missing)
	running = true
	start.text = "Ⅱ Пауза"

func _process(delta):
	if not running:
		return
	var step := minf(plot.duration-plot.cursor,delta)
	plot.cursor += step
	mixer._process(step)
	mixer.set_process(false)
	update_clock()
	if plot.cursor >= plot.duration:
		stop()
