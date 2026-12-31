extends "res://reader/stage.gd"

const Demo = preload("res://demo.json")

func _init():
	data = Demo.data
	caption = "П Е Р Р О Н     /     0 5 : 1 7"
	slot = "user://perron.save"

func verify_release():
	preload("res://reader/diagnostic.gd").run(self)

func add_tools(row: HBoxContainer):
	var edit := Button.new()
	edit.text = "Редактор"
	edit.pressed.connect(open_editor)
	row.add_child(edit)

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
