extends CenterContainer

const Story = preload("res://story.gd")
const Demo = preload("res://demo.json")
var data: Dictionary = Demo.data
var caption := "П Е Р Р О Н     /     0 5 : 1 7"
var story
var box := VBoxContainer.new()

func _ready():
	box.custom_minimum_size.x = 760
	box.add_theme_constant_override("separation", 18)
	add_child(box)
	restart()

func restart():
	var problem := preload("res://validate.gd").check(data)
	if not problem.is_empty():
		var error_label := Label.new()
		error_label.text = problem
		box.add_child(error_label)
		return
	story = Story.new(data)
	refresh()

signal page_changed

func refresh():
	for item in box.get_children():
		box.remove_child(item)
		item.queue_free()
	var chapter := Label.new()
	chapter.text = caption
	chapter.modulate = Color("eabf85")
	box.add_child(chapter)
	var line := Label.new()
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.add_theme_font_size_override("font_size", 28)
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
		row.add_child(notice)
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
	control.add_theme_font_size_override("font_size", 20)
	control.pressed.connect(action)
	box.add_child(control)

func advance(index: int):
	if story.choose(index):
		refresh()

const Storage = preload("res://storage.gd")
var slot := "user://perron.save"
var notice: Label

func quick_save():
	notice.text = "Сохранено" if Storage.write(slot, story.snapshot()) else "Не удалось записать файл"

func quick_load():
	if story.restore(Storage.read(slot)):
		refresh()
		notice.text = "Загружено"
	elif story.restore(Storage.read(slot + ".bak")):
		refresh()
		notice.text = "Загружена предыдущая копия"
	else:
		notice.text = "Нет подходящего сохранения"

func _unhandled_key_input(event):
	if not is_visible_in_tree() or not story or not event.pressed or event.echo or slot.is_empty():
		return
	match event.keycode:
		KEY_F5: quick_save()
		KEY_F9: quick_load()
		_: return
	get_viewport().set_input_as_handled()

func open_editor(draft_path := "user://draft.json"):
	var editor = load("res://editor/editor.tscn").instantiate()
	editor.path = draft_path
	editor.return_to_game.connect(func():
		editor.queue_free()
		show()
		box.get_child(2).grab_focus())
	hide()
	get_parent().add_child(editor)
	return editor
