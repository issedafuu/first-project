extends ConfirmationDialog

const Lib = preload("res://sound/library.gd")
const Picture = preload("res://visual/picture.gd")
signal applied(audio: Dictionary, shot: Dictionary)
var audio := {}
var shot := {}
var mix := preload("res://sound/mixer.gd").new()
var picture := Picture.new()
var ruler := preload("res://editor/ruler.gd").new()
var tracks := GridContainer.new()
var effects := HBoxContainer.new()
var transport := HBoxContainer.new()
var list := OptionButton.new()
var at := SpinBox.new()
var bridge := CheckBox.new()
var clock := Label.new()
var status := Label.new()
var play_btn := Button.new()
var running := false
var pickers := {}
var gains := {}
var numbers := {}
var dirty := true

func _init(node: Dictionary, base := "user://"):
	picture.folder = base.path_join("art/")
	mix.folder = base.path_join("audio/")
	title = "Звук и время"
	ok_button_text = "Применить"
	cancel_button_text = "Отмена"
	audio = node.get("audio",{}).duplicate(true)
	shot = node.get("shot",{}).duplicate(true)
	ruler.cues = audio.get_or_add("cues",[])
	ruler.motion = shot.get("motion",{})
	confirmed.connect(commit)
	add_button("Громкость по времени…",true).pressed.connect(edit_volume)
	visibility_changed.connect(func():
		if not visible:
			mix.reset()
			queue_free())
	add_child(mix)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation",9)
	add_child(body)
	var top := HBoxContainer.new()
	body.add_child(top)
	top.add_theme_constant_override("separation",18)
	var screen := ColorRect.new()
	screen.color = Color("101520")
	screen.custom_minimum_size = Vector2(446,175)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(screen)
	screen.add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top.add_child(tracks)
	tracks.columns = 4
	tracks.add_theme_constant_override("v_separation",12)
	for key in Lib.TRACKS:
		label(tracks,Lib.TRACKS[key])
		asset_row(tracks,key)
	label(tracks,"Смена, с")
	number(tracks,"fade",0,10,.1,audio.get("fade",.8))
	body.add_child(transport)
	play_btn.text = "▶ Пуск"
	play_btn.custom_minimum_size.x = 95
	transport.add_child(play_btn)
	play_btn.pressed.connect(toggle)
	button(transport,"В начало",seek.bind(0.0))
	clock.custom_minimum_size.x = 84
	transport.add_child(clock)
	label(transport,"Шкала, с")
	number(transport,"length",2,60,1,10)
	if not ruler.motion.is_empty() and not ruler.motion.has("camera"):
		label(transport,"Старт камеры")
		number(transport,"delay",0,45,.1,ruler.motion.get("delay",0))
		label(transport,"Длительность")
		number(transport,"seconds",1,15,.1,ruler.motion.get("seconds",5))
	ruler.set_layers(shot.get("actors",[]))
	var viewport := ScrollContainer.new()
	viewport.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	viewport.custom_minimum_size.y = minf(204,ruler.custom_minimum_size.y)
	body.add_child(viewport)
	viewport.add_child(ruler)
	ruler.retimed.connect(retime)
	ruler.scrubbed.connect(seek)
	ruler.picked.connect(select)
	ruler.moved.connect(move_marker)
	body.add_child(effects)
	button(effects,"+ Звук",add_cue)
	list.fit_to_longest_item = false
	list.custom_minimum_size.x = 152
	list.clip_text = true
	list.item_selected.connect(select)
	effects.add_child(list)
	at.min_value = 0
	at.max_value = 60
	at.step = .05
	at.suffix = "с"
	at.value_changed.connect(func(value):
		if ruler.selected >= 0:
			move_marker(ruler.selected,value))
	effects.add_child(at)
	asset_row(effects,"cue")
	bridge.text = "Через стык"
	bridge.tooltip_text = "Уже начавшийся звук может доиграть на следующей карточке. Проверяйте переход в сюжетном просмотре."
	bridge.toggled.connect(toggle_bridge)
	effects.add_child(bridge)
	button(effects,"Слушать",listen)
	button(effects,"Убрать",remove_cue)
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(status)
	status.text = "Двигайте полосы камеры и слоёв. Tab на шкалу: ← → по 0,05 с, с Shift по 1 с; Home / End до границ."
	update_length()
	refresh_list(0 if ruler.cues.size() else -1)
	seek(0)

func label(row, value: String):
	var text := Label.new()
	text.text = value
	row.add_child(text)

func button(row, value: String, fn: Callable):
	var control := Button.new()
	control.text = value
	control.pressed.connect(fn)
	row.add_child(control)

func number(row, key: String, low: float, high: float, increment: float, value: float):
	var field := SpinBox.new()
	field.min_value = low
	field.max_value = high
	field.step = increment
	field.value = value
	field.value_changed.connect(change_number.bind(key))
	row.add_child(field)
	numbers[key] = field

func retime(value: float):
	if numbers.has("delay"):
		numbers.delay.set_value_no_signal(ruler.motion.get("delay",0))
		numbers.seconds.set_value_no_signal(ruler.motion.get("seconds",5))
	update_length()
	seek(value)

func change_number(value: float, key: String):
	if key == "length":
		ruler.duration = value
	elif key == "fade":
		audio.fade = value
	else:
		ruler.motion[key] = value
	update_length()
	seek(minf(ruler.cursor,ruler.duration))

func update_length():
	var end := 2.0
	for actor in shot.get("actors",[]):
		if actor.has("animation"):
			end = maxf(end,ceil(Picture.Frames.end(actor.animation)))
	for track in Lib.TRACKS:
		var curve: Array = item(track).get("curve",[])
		if curve:
			end = maxf(end,ceil(curve.back().at))
	for cue in ruler.cues:
		end = maxf(end,ceil(cue.at+1))
	if not ruler.motion.is_empty():
		if ruler.motion.has("camera"):
			end = maxf(end,ceil(ruler.motion.camera.back().at))
		else:
			end = maxf(end,ceil(ruler.motion.get("delay",0)+ruler.motion.get("seconds",5)))
		end = maxf(end,ceil(ruler.motion.get("entry_seconds",1.1)))
	ruler.duration = clampf(maxf(end,ruler.duration),2,60)
	numbers.length.set_value_no_signal(ruler.duration)
	ruler.queue_redraw()

func asset_row(row, key: String):
	var menu := OptionButton.new()
	menu.custom_minimum_size.x = 164
	menu.fit_to_longest_item = false
	menu.clip_text = true
	menu.item_selected.connect(func(i): assign_clip(menu.get_item_metadata(i),key))
	row.add_child(menu)
	pickers[key] = menu
	button(row,"＋",choose_file.bind(key))
	var slider := HSlider.new()
	slider.custom_minimum_size.x = 106
	slider.value_changed.connect(adjust_gain.bind(key))
	row.add_child(slider)
	gains[key] = slider
	refresh_picker(key)

func item(key: String) -> Dictionary:
	if key == "cue":
		return ruler.cues[ruler.selected] if ruler.selected >= 0 else {}
	return audio.get(key,{})

func refresh_picker(key: String):
	var menu: OptionButton = pickers[key]
	var current: String = item(key).get("clip","")
	menu.clear()
	var choices := {"":"Нет"}
	if key == "cue":
		choices = Lib.EFFECTS.duplicate()
	elif key != "music":
		choices.merge(Lib.BEDS)
	if DirAccess.dir_exists_absolute(mix.folder):
		for file in DirAccess.get_files_at(mix.folder):
			if Lib.path_ok(file):
				choices[file] = file
	if current != "" and not choices.has(current):
		choices[current] = "Нет файла: " + current
	for id in choices:
		menu.add_item(choices[id])
		menu.set_item_metadata(menu.item_count-1,id)
		if current == id:
			menu.select(menu.item_count-1)
	menu.disabled = key == "cue" and ruler.selected < 0
	gains[key].editable = current != ""
	gains[key].set_value_no_signal(item(key).get("gain",.65)*100)

func assign_clip(id: String, key: String):
	if key == "cue" and ruler.selected < 0:
		add_cue()
		if ruler.selected < 0:
			return
	if id == "":
		audio.erase(key)
	elif key == "cue":
		item(key).clip = id
		update_cue_label(ruler.selected)
	else:
		var track := item(key)
		track.clip = id
		track.gain = track.get("gain",.65)
		audio[key] = track
	refresh_picker(key)
	seek(ruler.cursor)

func choose_file(key: String):
	stop()
	var picker := FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.add_filter("*.ogg, *.mp3, *.wav","Ogg Vorbis, MP3, WAV")
	add_child(picker)
	picker.file_selected.connect(func(path):
		var id := Lib.import_file(path,mix.folder)
		if id == "":
			status.text = "Не удалось импортировать звук"
			return
		assign_clip(id,key)
		for track in pickers:
			refresh_picker(track)
		status.text = "Импортирован " + id)
	picker.visibility_changed.connect(func():
		if not picker.visible:
			picker.queue_free())
	picker.popup_centered_ratio(.8)

func adjust_gain(value: float,key: String):
	if item(key).is_empty():
		return
	item(key).gain = value*.01
	if key == "cue":
		seek(ruler.cursor)
	elif mix.channels.has(key):
		mix.ramp(mix.channels[key],value*.01,0)

func add_cue():
	if ruler.cues.size() >= 32:
		status.text = "В сцене уже 32 эффекта"
		return
	ruler.cues.append({"clip":"cloth","gain":.65,"at":snappedf(ruler.cursor,.05)})
	refresh_list(ruler.cues.size()-1)
	update_length()
	seek(ruler.cursor)

func remove_cue():
	if ruler.selected >= 0:
		ruler.cues.remove_at(ruler.selected)
		refresh_list(mini(ruler.selected,ruler.cues.size()-1))
		seek(ruler.cursor)

func update_cue_label(index: int):
	list.set_item_text(index,ruler.cue_label(index,true))
	list.get_popup().set_item_tooltip(index,ruler.cue_label(index))
	if ruler.selected == index:
		list.tooltip_text = ruler.cue_label(index)

func refresh_list(index: int):
	list.clear()
	for i in ruler.cues.size():
		list.add_item("")
		update_cue_label(i)
	select(index)

func toggle_bridge(enabled: bool):
	if ruler.selected < 0:
		return
	var cue := item("cue")
	if enabled:
		cue.bridge = true
	else:
		cue.erase("bridge")
	update_cue_label(ruler.selected)
	ruler.queue_redraw()

func select(index: int):
	ruler.selected = index
	at.editable = index >= 0
	bridge.disabled = index < 0
	bridge.set_pressed_no_signal(item("cue").get("bridge",false))
	list.select(index)
	list.tooltip_text = ruler.cue_label(index) if index >= 0 else ""
	refresh_picker("cue")
	if index >= 0:
		at.set_value_no_signal(ruler.cues[index].at)
		seek(ruler.cues[index].at)
	ruler.queue_redraw()

func move_marker(index: int, value: float):
	ruler.cues[index].at = value
	update_cue_label(index)
	at.set_value_no_signal(value)
	update_length()
	seek(value)

func listen():
	if ruler.selected >= 0:
		seek(ruler.cursor)
		mix.pause_all(false)
		mix.trigger(item("cue"))
		mix.set_process(true)
		show_missing()

func stop():
	running = false
	play_btn.text = "▶ Пуск"
	mix.pause_all(true)

func show_missing():
	if mix.missing.is_empty() and status.text.begins_with("Звук недоступен"):
		status.text = ""
	if not mix.missing.is_empty():
		status.text = "Звук недоступен: " + ", ".join(mix.missing)

func seek(value: float):
	stop()
	mix.reset()
	dirty = true
	ruler.cursor = value
	if picture.items.is_empty():
		picture.present(shot)
	picture.set_process(false)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.elapsed = value
	picture.life_time = value
	picture.arrange()
	refresh_clock()

func refresh_clock():
	clock.text = "%.2f с" % ruler.cursor
	ruler.queue_redraw()

func toggle():
	if running:
		stop()
		return
	if ruler.cursor >= ruler.duration:
		seek(0)
	if dirty:
		mix.audition(audio,ruler.cursor)
		dirty = false
	else:
		mix.pause_all(false)
	running = true
	play_btn.text = "Ⅱ Пауза"
	show_missing()

func _process(delta):
	if not running:
		return
	var step := minf(delta,ruler.duration-ruler.cursor)
	ruler.cursor += step
	picture._process(step)
	mix._process(step)
	mix.set_process(false)
	refresh_clock()
	show_missing()
	if ruler.cursor >= ruler.duration:
		stop()

func commit():
	if ruler.cues.is_empty():
		audio.erase("cues")
	if audio.size() == 1 and audio.has("fade"):
		audio.clear()
	applied.emit(audio,shot)

func edit_volume():
	stop()
	if not Lib.TRACKS.keys().any(func(track): return audio.has(track)):
		status.text = "Сначала выберите музыку или фоновый звук"
		return
	var dialog = preload("res://editor/automation.gd").new(audio,ruler.duration,mix.folder)
	add_child(dialog)
	dialog.applied.connect(func(config):
		audio = config
		ruler.cues = audio.get_or_add("cues",[])
		update_length()
		seek(ruler.cursor))
	dialog.popup_centered(Vector2i(785,455))
	return dialog
