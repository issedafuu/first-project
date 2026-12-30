extends CenterContainer

const Story = preload("res://story.gd")
const Demo = preload("res://demo.json")
var story
var box := VBoxContainer.new()

func _ready():
	box.custom_minimum_size.x = 760
	box.add_theme_constant_override("separation", 18)
	add_child(box)
	restart()

func restart():
	var problem := preload("res://validate.gd").check(Demo.data)
	if not problem.is_empty():
		var error_label := Label.new()
		error_label.text = problem
		box.add_child(error_label)
		return
	story = Story.new(Demo.data)
	refresh()

func refresh():
	for item in box.get_children():
		box.remove_child(item)
		item.queue_free()
	var chapter := Label.new()
	chapter.text = "П Е Р Р О Н     /     0 5 : 1 7"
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

func button(title: String, action: Callable):
	var control := Button.new()
	control.text = title
	control.custom_minimum_size.y = 54
	control.add_theme_font_size_override("font_size", 20)
	control.pressed.connect(action)
	box.add_child(control)

func advance(index: int):
	if story.choose(index):
		refresh()
