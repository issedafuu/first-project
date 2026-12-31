extends AcceptDialog

const Accessory = preload("res://editor/accessory_patch.gd")
signal requested(patch: Dictionary)
var copy: Button
var current_role: Dictionary
var index_in_kit: int
const Canvas = preload("res://editor/face_canvas.gd")
var left := Canvas.new()
var right := Canvas.new()
var choices := OptionButton.new()
var readout := Label.new()
var book

# The first segment is a stable local comparison length (e.g. eye spacing).
# Using a ratio cancels uniform scale only. Perspective is not corrected.
static func ratio(points: Array) -> float:
	if points.size() != 4:
		return 0.0
	var a := Vector2(points[0][0],points[0][1]).distance_to(Vector2(points[1][0],points[1][1]))
	var b := Vector2(points[2][0],points[2][1]).distance_to(Vector2(points[3][0],points[3][1]))
	return b/a if minf(a,b) >= 2.0 else 0.0

static func alternatives(data: Dictionary, result: Dictionary, kit_id: String, piece: int) -> Array:
	var available := {}
	for job in data.jobs:
		for role in job.cast:
			if role.get("kit",{}).get("id") == kit_id and role.wear[piece].state == "Виден":
				available.get_or_add(job.id,[]).append({"slot":role.slot,"scene":job.scene})
	var options := []
	for i in range(data.results.size()-1,-1,-1):
		var other: Dictionary = data.results[i]
		if other.file == result.file or other.state == "rejected":
			continue
		for entry in available.get(other.job,[]):
			var status := "Принят" if other.state == "accepted" else "На проверке"
			var label := "%s · №%d · %s · %s" % [entry.scene,entry.slot,status,other.id.left(6)]
			options.append({"label":label,"file":other.file})
	return options

func _init(panel, role: Dictionary, slot: int, piece: int, frame: Image, options: Array):
	book = panel.book
	current_role = role
	index_in_kit = piece
	title = "Размер · "+role.kit.items[piece].name
	ok_button_text = "Закрыть"
	var body := VBoxContainer.new()
	add_child(body)
	panel.caption(body,"На каждом рисунке отметьте две точки ориентира (например, центры глаз), затем два края вещи.")
	panel.caption(body,"Сравнивайте близкие ракурсы. Колесо меняет масштаб, правая кнопка перемещает рисунок.")
	var row = panel.line(body)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for canvas in [left,right]:
		var column = panel.column(row)
		if canvas == left:
			panel.menu(column,choices)
			for option in options:
				choices.add_item(option.label)
				choices.set_item_metadata(choices.item_count-1,option.file)
			choices.item_selected.connect(show_other)
		else:
			panel.caption(column,"Текущий кадр · герой №%d" % slot)
			right.show_image(frame,[])
		canvas.measure_mode = true
		canvas.changed.connect(update_ratio)
		column.add_child(canvas)
		panel.host.action(column,"Сбросить точки",clear_canvas.bind(canvas))
	body.add_child(readout)
	if Accessory.eligible(role,piece):
		copy = panel.host.action(body,"Круглый предмет · посмотреть правку в копии…",preview)
		copy.tooltip_text = "Точки 3 и 4 — концы диаметра. Нужна свободная ткань вокруг всей окружности."
	show_other(0)
	visibility_changed.connect(func():
		if not visible:
			queue_free())

func clear_canvas(canvas):
	canvas.marks.clear()
	canvas.drag = -1
	canvas.queue_redraw()
	update_ratio()

func show_other(index: int):
	var file: String = choices.get_item_metadata(index)
	left.artwork = null
	clear_canvas(left)
	if book.intact(file):
		var img := Image.load_from_file(book.folder.path_join(file))
		if img and not img.is_empty():
			left.show_image(img,[])
	update_ratio()

func geometry() -> Dictionary:
	if not left.artwork or not ratio(left.marks) or not ratio(right.marks):
		return {}
	var a := Vector2(right.marks[2][0],right.marks[2][1])
	var b := Vector2(right.marks[3][0],right.marks[3][1])
	var center := (a+b)*0.5
	var dims := right.artwork.get_size()
	var p := {"version":1,"size":[int(dims.x),int(dims.y)],"piece":index_in_kit+1,
		"center":[roundi(center.x),roundi(center.y)],"diameter":roundi(a.distance_to(b)),
		"target":roundi(a.distance_to(b)*ratio(left.marks)/ratio(right.marks))}
	for i in 2:
		if center.distance_to(Vector2(right.marks[i][0],right.marks[i][1])) <= p.diameter+2:
			return {}
	return p if Accessory.valid(p,current_role) else {}

func preview():
	var p := geometry()
	if not p or not book.intact(choices.get_item_metadata(choices.selected)):
		readout.text = "Проверьте точки и исходник. Диаметр 10–192 пикс., изменение до 25%, нужен отступ от края."
		return
	var before := right.artwork.get_image()
	var after := Accessory.render(before,p,current_role)
	if not after:
		readout.text = "Нет видимой правки или рисунок в этой области прозрачен."
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "До и после · диаметр %d → %d пикс." % [p.diameter,p.target]
	dialog.ok_button_text = "Создать копию на проверку"
	dialog.cancel_button_text = "Отмена"
	var body := VBoxContainer.new()
	dialog.add_child(body)
	var pair := HBoxContainer.new()
	body.add_child(pair)
	var radius := int(p.diameter)+2
	var rect := Rect2i(Vector2i(p.center[0],p.center[1])-Vector2i.ONE*radius,Vector2i.ONE*(2*radius+1))
	for image in [before,after]:
		var texture := TextureRect.new()
		texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		texture.custom_minimum_size = Vector2(330,330)
		texture.texture = ImageTexture.create_from_image(image.get_region(rect))
		pair.add_child(texture)
	var warning := Label.new()
	warning.text = "Проверьте края и ткань. Отмените, если в области есть лицо, рука или шов."
	body.add_child(warning)
	dialog.confirmed.connect(func(): requested.emit(p))
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered()
	return dialog

func update_ratio():
	if copy:
		copy.disabled = not left.artwork or not ratio(left.marks) or not ratio(right.marks)
	if not left.artwork:
		readout.text = "Файл сравнения отсутствует или изменён. Верните исходник."
		return
	var before := ratio(left.marks)
	var after := ratio(right.marks)
	if before and after:
		readout.text = "Размер вещи / ориентир     %.3f → %.3f     Изменение на рисунке  %+.1f %%" % [before,after,100*(after/before-1)]
	elif (left.marks.size()==4 and not before) or (right.marks.size()==4 and not after):
		readout.text = "Отрезок короче двух пикселей. Раздвиньте точки."
	else:
		readout.text = "Бирюзовый отрезок — ориентир. Жёлтый — размер вещи. Слева %d/4, справа %d/4." % [left.marks.size(),right.marks.size()]
