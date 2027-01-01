extends AcceptDialog

const Canvas = preload("res://editor/face_canvas.gd")
const ALIGN := ["Линия глаз","Плечи","Локоть → манжета"]
const PARTS := ["Лицо","Одежда","Комната","Предмет","Дальний план"] + ALIGN
const Guide = preload("res://editor/guide_marks.gd")
var take_eyes := OptionButton.new()
var hint_line := Label.new()
var canvas := Canvas.new()
var part := OptionButton.new()
var value := Label.new()
var frame: Image
var guide_image: Image
var guide_canvas: Canvas
var guide_points := {}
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

static func agreement(img: Image, pair: Array, reference: Image, marks: Array) -> String:
	var values := [median(img,pair[0]),median(img,pair[1]),median(reference,marks[0]),median(reference,marks[1])]
	if values.has(-1):
		return "Нет плотной заливки"
	var delta: int = values[0]-values[1]
	var expected: int = values[2]-values[3]
	var hint := "Направление совпадает"
	if absi(expected) <= 12:
		hint = "На схеме почти один тон"
	elif absi(delta) <= 12:
		hint = "На рисунке потерян перепад"
	elif signi(delta) != signi(expected):
		hint = "Свет и тень поменялись местами"
	return "Рисунок Δ %+d   ·   Схема Δ %+d   ·   %s" % [delta,expected,hint]

# Points remain in each image's UV space. Compare lengths in units of
# frame height, and only compare framing if the aspect ratios agree.
static func same_format(frame_size: Vector2i, guide_size: Vector2i) -> bool:
	var relative := frame_size.x*float(guide_size.y)/(frame_size.y*float(guide_size.x))
	return absf(relative-1) <= .01

static func framing(frame_size: Vector2i, pair: Array, guide_size: Vector2i, marks: Array) -> Dictionary:
	var ratio := float(frame_size.x)/frame_size.y
	var ref_ratio := float(guide_size.x)/guide_size.y
	if not same_format(frame_size,guide_size):
		return {"error":"Разные пропорции кадров. Сверьте обрезку перед замером."}
	var a := Vector2(pair[0][0],pair[0][1])
	var b := Vector2(pair[1][0],pair[1][1])
	var c := Vector2(marks[0][0],marks[0][1])
	var d := Vector2(marks[1][0],marks[1][1])
	var span := (b-a)*Vector2(ratio,1)
	var reference := (d-c)*Vector2(ref_ratio,1)
	if span.length()*frame_size.y < 2 or reference.length()*guide_size.y < 2:
		return {"error":"Опоры слишком близко. Раздвиньте точки."}
	if span.dot(reference) < 0:
		return {"error":"Проверьте порядок точек и сторону тела."}
	return {"offset":(a+b-c-d)*50.0,"scale":100.0*(span.length()/reference.length()-1.0),
		"angle":rad_to_deg(reference.angle_to(span))}

static func describe_frame(result: Dictionary) -> String:
	if result.has("error"):
		return result.error
	var x: float = result.offset.x
	var y: float = result.offset.y
	return "Центр %s %.1f%%, %s %.1f%%   ·   Длина %+.1f%%   ·   Поворот %+.1f°" % [
		"влево" if x < 0 else "вправо",absf(x),"вверх" if y < 0 else "вниз",absf(y),result.scale,result.angle]

func _init(panel, image: Image, saved: Dictionary, locked: bool, guide: String, anchors: Dictionary, eyes := {}):
	title = "Объём · свет и совмещение"
	frame = image
	points = saved.duplicate(true)
	readonly = locked
	guide_points = anchors.duplicate(true)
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
	panel.host.action(top,"Вписать",fit)
	if not readonly:
		panel.host.action(top,"Очистить пару",clear_pair)
	if guide and panel.book.intact(guide):
		guide_image = Image.load_from_file(panel.book.folder.path_join(guide))
	hint_line.modulate = Color("efc67d")
	body.add_child(hint_line)
	if not guide_image:
		for key in ALIGN:
			part.set_item_disabled(PARTS.find(key),true)
	if guide_image and not readonly:
		take_eyes.add_item("Веки со схемы…")
		for color in eyes:
			if eyes[color].size()==2:
				take_eyes.add_item(color)
				take_eyes.set_item_metadata(take_eyes.item_count-1,eyes[color])
		take_eyes.item_selected.connect(use_eyes)
		panel.menu(top,take_eyes)
	if guide_image:
		panel.caption(body,"Слева рисунок, справа схема. Отметьте одни и те же места в том же порядке.")
	elif guide:
		panel.caption(body,"Схема недоступна. Восстановите исходный файл.")
	var row = panel.line(body)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(canvas)
	if guide_image:
		guide_canvas = Canvas.new()
		row.add_child(guide_canvas)
		guide_canvas.measure_mode = true
		guide_canvas.read_only = readonly
		guide_canvas.show_image(guide_image,[])
		guide_canvas.changed.connect(changed)
	value.custom_minimum_size.x = 760
	body.add_child(value)
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	canvas.measure_mode = true
	canvas.read_only = readonly
	canvas.changed.connect(changed)
	canvas.show_image(frame,[])
	select_part(0)

func use_eyes(i: int):
	if i>0 and not readonly and guide_canvas:
		guide_points[ALIGN[0]] = Guide.pair(take_eyes.get_item_metadata(i))
		take_eyes.select(0)
		select_part(PARTS.find(ALIGN[0]))

func fit():
	canvas.fit()
	if guide_canvas:
		guide_canvas.fit()

func clear_pair():
	points.erase(PARTS[part.selected])
	guide_points.erase(PARTS[part.selected])
	select_part(part.selected)

func select_part(i: int):
	part.select(i)
	take_eyes.visible = PARTS[i] == ALIGN[0] and take_eyes.item_count > 1
	var hint := "1 — свет    2 — тень"
	if PARTS[i] in ALIGN:
		hint = "1 — локоть    2 — манжета" if PARTS[i] == ALIGN[2] else "Обе опоры слева направо по экрану"
	if PARTS[i] in ALIGN:
		hint += "    ·    Розовый пунктир — цель"
	hint_line.text = hint+"    ·    Колесо — масштаб    ПКМ — сдвиг"
	restore(canvas,frame,points.get(PARTS[i],[]))
	if guide_canvas:
		restore(guide_canvas,guide_image,guide_points.get(PARTS[i],[]))
	changed()

static func restore(view: Canvas, img: Image, pair: Array):
	view.drag = -1
	view.marks = []
	for p in pair:
		view.marks.append([p[0]*img.get_width(),p[1]*img.get_height()])
	view.queue_redraw()

func record(view: Canvas, img: Image, dest: Dictionary):
	if view.marks.size() < 2:
		return
	view.marks.resize(2)
	var pair := []
	for p in view.marks:
		pair.append([float(p[0])/img.get_width(),float(p[1])/img.get_height()])
	dest[PARTS[part.selected]] = pair

func changed():
	var key: String = PARTS[part.selected]
	record(canvas,frame,points)
	if guide_canvas:
		record(guide_canvas,guide_image,guide_points)
	canvas.guide = []
	if key in ALIGN and guide_image and guide_points.has(key):
		if same_format(frame.get_size(),guide_image.get_size()):
			for p in guide_points[key]:
				canvas.guide.append([p[0]*frame.get_width(),p[1]*frame.get_height()])
	canvas.queue_redraw()
	if key in ALIGN:
		if guide_canvas and points.has(key) and guide_points.has(key):
			value.text = describe_frame(framing(frame.get_size(),points[key],guide_image.get_size(),guide_points[key]))
		else:
			value.text = "Нужны две видимые опоры на каждом изображении. Не отмечайте скрытые точки."
	elif not points.has(key):
		value.text = "Нет пары" if readonly else "Поставьте точку %d на рисунке. Сравнение по медиане участка 5 × 5." % (1+canvas.marks.size())
	elif guide_canvas and guide_points.has(key):
		value.text = agreement(frame,points[key],guide_image,guide_points[key])
	else:
		value.text = compare(frame,points[key])
