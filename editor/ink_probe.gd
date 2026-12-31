extends AcceptDialog

const Canvas = preload("res://editor/face_canvas.gd")
const PARTS := ["Лицо","Одежда","Комната","Предмет","Дальний план"]
var canvas := Canvas.new()
var part := OptionButton.new()
var value := Label.new()
var frame: Image
var points := {}
var readonly := false

# Coordinates are stored as fractions of the candidate, never as window pixels.
static func valid(data) -> bool:
	if not data is Dictionary or data.size() > PARTS.size():
		return false
	for key in data:
		var pair = data[key]
		if key not in PARTS or not pair is Array or pair.size() != 2:
			return false
		for point in pair:
			if not point is Array or point.size() != 2:
				return false
			for c in point:
				if typeof(c) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(c) or c < 0 or c >= 1:
					return false
	return true

static func median(img: Image, point: Array) -> int:
	var pixels := PackedInt32Array()
	var center := Vector2i(point[0]*img.get_width(),point[1]*img.get_height())
	var bounds := Rect2i(Vector2i.ZERO,img.get_size())
	var area := Rect2i(center-Vector2i(2,2),Vector2i(5,5)).intersection(bounds)
	for y in range(area.position.y,area.end.y):
		for x in range(area.position.x,area.end.x):
			var color := img.get_pixel(x,y)
			if color.a >= .95:
				pixels.append(roundi(color.get_luminance()*255))
	if pixels.is_empty():
		return -1
	pixels.sort()
	return pixels[pixels.size()/2]

static func compare(img: Image, pair: Array) -> String:
	var lit := median(img,pair[0])
	var dark := median(img,pair[1])
	if mini(lit,dark) < 0:
		return "Нет плотной заливки. Перенесите точки с прозрачной области."
	var delta := lit-dark
	var hint := "Свет читается"
	if delta < -12:
		hint = "Тень светлее света. Проверьте направление и порядок точек"
	elif delta <= 12:
		hint = "Почти один тон. Проверьте поворот формы"
	return "%d → %d  ·  Δ %+d  ·  %s" % [lit,dark,delta,hint]

func _init(panel, image: Image, saved: Dictionary, locked: bool, guide: String):
	title = "Объём · две точки на одном материале"
	frame = image
	points = saved.duplicate(true)
	readonly = locked
	ok_button_text = "Закрыть" if readonly else "Вернуть замеры в сверку"
	if not readonly:
		add_cancel_button("Отмена")
	visibility_changed.connect(func():
		if not visible:
			queue_free())
	var body := VBoxContainer.new()
	add_child(body)
	var top = panel.line(body)
	panel.menu(top,part)
	for text in PARTS:
		part.add_item(text)
	part.item_selected.connect(select_part)
	panel.host.action(top,"Вписать",canvas.fit)
	if not readonly:
		panel.host.action(top,"Очистить пару",clear_pair)
	panel.caption(body,"1 — свет    2 — тень    Колесо — масштаб    ПКМ — сдвиг")
	var row = panel.line(body)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(canvas)
	if guide:
		var thumb := TextureRect.new()
		panel.picture(row,thumb)
		thumb.size_flags_stretch_ratio = .5
		panel.load_image(thumb,guide)
	value.custom_minimum_size.x = 760
	body.add_child(value)
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	canvas.measure_mode = true
	canvas.read_only = readonly
	canvas.changed.connect(changed)
	canvas.show_image(frame,[])
	select_part(0)

func clear_pair():
	points.erase(PARTS[part.selected])
	select_part(part.selected)

func select_part(i: int):
	canvas.drag = -1
	canvas.marks = []
	for p in points.get(PARTS[i],[]):
		canvas.marks.append([p[0]*frame.get_width(),p[1]*frame.get_height()])
	canvas.queue_redraw()
	changed()

func changed():
	canvas.marks.resize(mini(2,canvas.marks.size()))
	if canvas.marks.size() < 2:
		value.text = "Нет пары" if readonly else "Поставьте точку %d. Сравнение по медиане участка 5 × 5." % (1+canvas.marks.size())
		return
	var pair := []
	for p in canvas.marks:
		pair.append([float(p[0])/frame.get_width(),float(p[1])/frame.get_height()])
	points[PARTS[part.selected]] = pair
	value.text = compare(frame,pair)
