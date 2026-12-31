extends VBoxContainer

const Story = preload("res://story.gd")
var data: Dictionary
var caption := ""
var story
var box := preload("res://visual/dialogue.gd").new()
var picture := preload("res://visual/picture.gd").new()

var mixer := preload("res://sound/mixer.gd").new()

const Profile = preload("res://reader/profile.gd")
const ReaderMenu = preload("res://reader/menu.gd")
var profile
var autosave := false
var automatic_path := {}
var menu
var menu_return_focus: WeakRef
var app_in_background := false
var discard_resume_delta := false
var reading_time := 0.0
var reveal_progress := 0.0
var line: Label
var scroll: ScrollContainer
var restore_motion := false

func _ready():
	var checking := "--verify-build" in OS.get_cmdline_user_args() and get_tree().current_scene == self
	if checking:
		var path := "user://verify-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()]
		if DirAccess.make_dir_absolute(path) != OK:
			get_tree().quit(1)
			return
		slot = path.path_join("check.save")
	profile = Profile.new(slot)
	# Restore before refresh() starts any track or zero-time cue.
	mixer.silence(profile.settings.get("muted",false))
	autosave = autosave or get_tree().current_scene == self
	add_child(mixer)
	picture.reuse_limit = 16*1024*1024
	picture.custom_minimum_size.y = 325
	picture.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(picture)
	alignment = BoxContainer.ALIGNMENT_CENTER
	if slot.is_empty():
		add_child(box)
	else:
		scroll = ScrollContainer.new()
		scroll.follow_focus = true
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		box.size_flags_horizontal = SIZE_EXPAND_FILL
		scroll.add_child(box)
		add_child(scroll)
		box.minimum_size_changed.connect(fit_dialogue)
		resized.connect(fit_dialogue)
	if story == null:
		restart()
	else:
		refresh()

	if checking:
		verify_release()

func restart():
	var problem := preload("res://validate.gd").check(data)
	if not problem.is_empty():
		var error_label := Label.new()
		error_label.text = problem
		box.add_child(error_label)
		return
	mixer.reset()
	story = Story.new(data)
	refresh()

signal page_changed

func refresh(advancing := false, restored := false):
	if not advancing:
		automatic_path.clear()
	mixer.enter(story.nodes[story.current].get("audio",{}),restored,advancing)
	for item in box.get_children():
		box.remove_child(item)
		item.queue_free()
	picture.present(story.nodes[story.current].get("shot", {}), true, advancing)
	box.custom_minimum_size.y = 205 if picture.visible else 0
	var chapter := Label.new()
	chapter.text = caption if picture.issues.is_empty() else "Нет рисунка: " + str(picture.issues[0]).left(32)
	if not mixer.missing.is_empty():
		chapter.text = "Нет звука: " + str(mixer.missing[0]).left(32)
	chapter.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	chapter.modulate = Color("eabf85")
	box.add_child(chapter)
	line = Label.new()
	line.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ReaderMenu.style_line(line,profile.settings)
	line.text = story.nodes[story.current].text
	if story.nodes[story.current].has("speaker"):
		line.text = story.nodes[story.current].speaker + "\n" + line.text
	if story.status() == "blocked":
		line.text += "\nНет доступного перехода из " + story.current
	box.add_child(line)
	var options: Array = story.options()
	if options.is_empty():
		button("Начать заново", restart)
	for i in options.size():
		button(options[i].label, advance.bind(i))
	box.get_child(2).grab_focus()
	if not slot.is_empty():
		var row := HBoxContainer.new()
		box.add_child(row)
		for entry in [["Меню",open_menu],["История",open_menu.bind(1)],["F5   Сохранить", quick_save], ["F9   Загрузить", quick_load]]:
			var control := Button.new()
			control.text = entry[0]
			control.pressed.connect(entry[1])
			row.add_child(control)
		notice = Label.new()
		notice.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		notice.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(notice)
		var sound := Button.new()
		sound.text = "Включить звук" if mixer.muted else "Без звука"
		sound.pressed.connect(func():
			mixer.silence(not mixer.muted)
			sound.text = "Включить звук" if mixer.muted else "Без звука"
			var updated: Dictionary = profile.settings.duplicate()
			updated.muted = mixer.muted
			if not profile.configure(updated):
				notice.text = "Настройка звука изменена только до выхода")
		row.add_child(sound)
		add_tools(row)
		fit_dialogue()
		scroll.set_deferred("scroll_vertical",0)
	apply_reading()
	page_changed.emit()

func button(title: String, action: Callable):
	var control := Button.new()
	control.text = title
	control.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	control.custom_minimum_size.y = 54
	control.add_theme_font_size_override("font_size", 18)
	for key in ["normal","hover","pressed","focus"]:
		var shape := StyleBoxFlat.new()
		shape.set_corner_radius_all(7)
		shape.bg_color = Color("22293e") if key == "normal" else Color("35384b")
		if key == "focus":
			shape.draw_center = false
			shape.set_border_width_all(1)
			shape.border_color = Color("eabf85")
		shape.content_margin_left = 12
		shape.content_margin_right = 12
		control.add_theme_stylebox_override(key, shape)
	control.pressed.connect(action)
	box.add_child(control)

func advance(index: int, automatic := false):
	var previous: String = story.current
	if story.choose(index):
		if automatic:
			automatic_path[previous] = true
		else:
			automatic_path.clear()
		refresh(true)
		if autosave and not slot.is_empty() and not profile.write_slot(0,"После выбора",story):
			notice.text = "Автозапись не удалась"

const Storage = preload("res://storage.gd")
var slot := ""
var notice: Label

func quick_save():
	notice.text = "Сохранено" if Storage.write(slot, story.snapshot()) else "Не удалось записать файл"

func quick_load():
	if not load_path(slot):
		notice.text = "Нет подходящего сохранения"

func load_path(path: String) -> bool:
	if slot.is_empty() or path.is_empty():
		return false
	for suffix in ["",".bak"]:
		if story.restore(Storage.read(path+suffix)):
			mixer.reset()
			mixer.pause_all(app_in_background or menu != null)
			refresh(false,true)
			picture.skip()
			restore_motion = false
			notice.text = "Загружено" if suffix == "" else "Загружена предыдущая копия"
			return true
	return false

func fit_dialogue():
	if scroll:
		var available := size.y - (picture.custom_minimum_size.y+4 if picture.visible else 0.0)
		scroll.custom_minimum_size.y = minf(box.get_combined_minimum_size().y, maxf(120,available))

func apply_reading(previous: Dictionary = {}):
	ReaderMenu.style_line(line,profile.settings)
	if previous.is_empty():
		# A fresh page starts its own reveal and auto-advance clocks.
		reveal_progress = 0.0
		reading_time = 0.0
		line.visible_characters = 0 if profile.settings.speed > 0 else -1
	else:
		if profile.settings.speed == 0:
			line.visible_characters = -1
		if profile.settings.auto and not previous.auto:
			reading_time = 0.0
	if profile.settings.still:
		picture.skip()
	set_process(line.visible_characters >= 0 or auto_allowed())

func auto_allowed() -> bool:
	var node = story.nodes[story.current]
	return profile.settings.auto and not automatic_path.has(story.current) and node.get("continue",false) and node.get("choices",[]).size() == 1 and story.options().size() == 1

func _notification(what):
	# The editor owns its preview clock; only the full reader follows app focus.
	if slot.is_empty():
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and not app_in_background:
		app_in_background = true
		if not menu:
			pause_scene()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and app_in_background:
		app_in_background = false
		discard_resume_delta = true
		if not menu:
			resume_scene()

func _process(delta):
	if app_in_background:
		return
	if discard_resume_delta:
		discard_resume_delta = false
		return
	if not is_visible_in_tree() or menu or not line:
		return
	reading_time += delta
	var count := line.get_total_character_count()
	var speed: float = profile.settings.speed
	if speed > 0 and line.visible_characters >= 0:
		reveal_progress += delta*speed
		line.visible_characters = int(reveal_progress)
		if line.visible_characters < count:
			return
		line.visible_characters = -1
	if not auto_allowed():
		set_process(false)
	elif scroll and line.size.x > 1.0 and scroll.get_v_scroll_bar().is_visible_in_tree() \
			and line.get_global_rect().end.y > scroll.get_global_rect().end.y + 1.0:
		# A new Label is one pixel wide before the dialogue container lays it out.
		# Leave the normal two-second pause once the end of the passage comes into view.
		# The footer may be lower than the text; reading it isn't a prerequisite.
		reading_time = minf(reading_time, count/15.0)
	elif reading_time >= 2.0 + count/15.0:
		advance(0,true)

func pause_scene():
	mixer.pause_all(true)
	restore_motion = picture.is_processing()
	picture.set_process(false)

func resume_scene():
	mixer.pause_all(false)
	picture.set_process(restore_motion and not picture.stopped)

func open_menu(page := 0):
	if menu or slot.is_empty():
		return
	var focused := get_viewport().gui_get_focus_owner()
	menu_return_focus = weakref(focused) if focused != null and box.is_ancestor_of(focused) else null
	if not app_in_background:
		pause_scene()
	menu = ReaderMenu.new(self,page)
	add_child(menu)
	menu.popup_centered(Vector2i(890,540))

func close_menu():
	menu = null
	if not app_in_background:
		resume_scene()
	var previous: Control = menu_return_focus.get_ref() if menu_return_focus != null else null
	menu_return_focus = null
	# A successful restore replaces the entire dialogue, sometimes before old nodes are freed.
	if previous != null and box.is_ancestor_of(previous) and previous.is_visible_in_tree() \
			and previous.focus_mode != Control.FOCUS_NONE and not (previous is BaseButton and previous.disabled):
		previous.grab_focus()
		return
	for choice in box.get_children():
		if choice is Button and not choice.disabled and choice.is_visible_in_tree() and choice.focus_mode != Control.FOCUS_NONE:
			choice.grab_focus()
			break

func _input(event):
	# Page keys move the reading viewport, not keyboard focus or the story.
	if event is InputEventKey and event.pressed and event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN] \
			and not event.is_command_or_control_pressed() and not event.alt_pressed and not event.shift_pressed \
			and is_visible_in_tree() and not menu and scroll and scroll.get_v_scroll_bar().is_visible_in_tree():
		var bar := scroll.get_v_scroll_bar()
		var step := maxi(1, int(bar.page) - line.get_line_height())
		scroll.scroll_vertical += step if event.keycode == KEY_PAGEDOWN else -step
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE and is_visible_in_tree() and not menu and line and line.visible_characters >= 0:
		line.visible_characters = -1
		get_viewport().set_input_as_handled()

func _unhandled_key_input(event):
	if menu or not is_visible_in_tree() or not story or not event.pressed or event.echo:
		return
	if event.keycode == KEY_K and picture.fx:
		picture.skip()
		get_viewport().set_input_as_handled()
		return
	if slot.is_empty():
		return
	match event.keycode:
		KEY_ESCAPE: open_menu()
		KEY_H: open_menu(1)
		KEY_F5: quick_save()
		KEY_F9: quick_load()
		_:
			if event.keycode < KEY_1 or event.keycode > KEY_9:
				return
			advance(event.keycode-KEY_1)
	get_viewport().set_input_as_handled()

func add_tools(_row: HBoxContainer):
	pass

func verify_release():
	get_tree().quit(1)
