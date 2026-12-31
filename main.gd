extends VBoxContainer

const Story = preload("res://story.gd")
const Demo = preload("res://demo.json")
var data: Dictionary = Demo.data
var caption := "П Е Р Р О Н     /     0 5 : 1 7"
var story
var box := preload("res://visual/dialogue.gd").new()
var picture := preload("res://visual/picture.gd").new()

var mixer := preload("res://sound/mixer.gd").new()

func _ready():
	add_child(mixer)
	picture.custom_minimum_size.y = 325
	picture.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(picture)
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(box)
	if story == null:
		restart()
	else:
		refresh()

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
	mixer.enter(story.nodes[story.current].get("audio",{}),restored)
	for item in box.get_children():
		box.remove_child(item)
		item.queue_free()
	picture.present(story.nodes[story.current].get("shot", {}), true, advancing)
	box.custom_minimum_size.y = 205 if picture.visible else 0
	var chapter := Label.new()
	chapter.text = caption if picture.issues.is_empty() else "Нет рисунка: " + str(picture.issues[0]).left(32)
	if not mixer.missing.is_empty():
		chapter.text = "Нет звука: " + str(mixer.missing[0]).left(32)
	chapter.modulate = Color("eabf85")
	box.add_child(chapter)
	var line := Label.new()
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_size_override("font_size", 23)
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
		for entry in [["F5   Сохранить", quick_save], ["F9   Загрузить", quick_load]]:
			var control := Button.new()
			control.text = entry[0]
			control.pressed.connect(entry[1])
			row.add_child(control)
		notice = Label.new()
		notice.size_flags_horizontal = SIZE_EXPAND_FILL
		row.add_child(notice)
		var sound := Button.new()
		sound.text = "Включить звук" if mixer.muted else "Без звука"
		sound.pressed.connect(func():
			mixer.silence(not mixer.muted)
			sound.text = "Включить звук" if mixer.muted else "Без звука")
		row.add_child(sound)
		var edit := Button.new()
		edit.text = "Редактор"
		edit.pressed.connect(open_editor)
		row.add_child(edit)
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

func advance(index: int):
	if story.choose(index):
		refresh(true)

const Storage = preload("res://storage.gd")
var slot := "user://perron.save"
var notice: Label

func quick_save():
	notice.text = "Сохранено" if Storage.write(slot, story.snapshot()) else "Не удалось записать файл"

func quick_load():
	if story.restore(Storage.read(slot)):
		mixer.reset()
		refresh(false,true)
		picture.skip()
		notice.text = "Загружено"
	elif story.restore(Storage.read(slot + ".bak")):
		mixer.reset()
		refresh(false,true)
		picture.skip()
		notice.text = "Загружена предыдущая копия"
	else:
		notice.text = "Нет подходящего сохранения"

func _unhandled_key_input(event):
	if not is_visible_in_tree() or not story or not event.pressed or event.echo:
		return
	if event.keycode == KEY_K and picture.fx:
		picture.skip()
		get_viewport().set_input_as_handled()
		return
	if slot.is_empty():
		return
	match event.keycode:
		KEY_F5: quick_save()
		KEY_F9: quick_load()
		_: return
	get_viewport().set_input_as_handled()

func open_editor(draft_path := "user://draft.json"):
	var editor = load("res://editor/editor.tscn").instantiate()
	editor.path = draft_path
	mixer.pause_all(true)
	editor.return_to_game.connect(func():
		editor.queue_free()
		mixer.pause_all(false)
		show()
		box.get_child(2).grab_focus())
	hide()
	get_parent().add_child(editor)
	return editor
