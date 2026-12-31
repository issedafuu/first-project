extends AcceptDialog

const P = preload("res://editor/pocherk.gd")
const Maps = preload("res://editor/pocherk_book.gd")
const Canvas = preload("res://editor/face_canvas.gd")
var panel
var standalone := false
var role: Dictionary
var slot: int
var origin: Dictionary
var frame: Image
var canvas := Canvas.new()
var guides := ItemList.new()
var hint := Label.new()
var anchor := LineEdit.new()
var name_box := LineEdit.new()
var title_box := LineEdit.new()
var kind := OptionButton.new()
var lines := []
var base := []

func _init(parent, who: Dictionary, number: int, record: Dictionary, image: Image, independent := false):
	standalone=independent
	panel=parent
	role=who
	slot=number
	origin=record
	frame=image
	title="Почерк · новая карта"
	if not standalone:
		title+=" · "+panel.label_for(panel.book.find(role.key))
	ok_button_text="Закрыть"
	var body := VBoxContainer.new()
	add_child(body)
	panel.caption(body,"1. Две опорные точки по порядку.    2. Два края детали.    3. Добавьте отрезок и повторите шаг 2.")
	var row = panel.line(body)
	row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	canvas.measure_mode=true
	row.add_child(canvas)
	canvas.show_image(frame,[])
	var fields = panel.column(row,300)
	panel.field(fields,title_box,"Название карты и ракурс")
	panel.field(fields,anchor,"Ориентир · например, центры глаз")
	anchor.text="Расстояние между зрачками"
	for field in [anchor,title_box,name_box]:
		field.max_length=64
	panel.menu(fields,kind)
	kind.add_item("Лицо")
	kind.add_item("Фигура")
	if standalone:
		kind.add_item("Вещь")
		kind.add_item("Окружение")
		kind.add_item(P.BAND)
	elif role.has("kit"):
		for i in role.kit.items.size():
			if role.wear[i].state=="Виден":
				kind.add_item("Вещь · "+role.kit.items[i].name)
				kind.set_item_metadata(kind.item_count-1,i+1)
	panel.field(fields,name_box,"Мера · например, ширина плеч")
	var controls = panel.line(fields)
	panel.host.action(controls,"+ Отрезок",add_line)
	panel.host.action(controls,"Сброс точек",reset_points)
	panel.listing(fields,guides,72)
	guides.item_selected.connect(show_line)
	panel.host.action(fields,"Убрать выбранный",remove_line)
	panel.host.action(fields,"Сохранить карту",commit)
	hint.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(hint)
	inform("Колесо меняет масштаб, правая кнопка перемещает рисунок. Сохранение карты не утверждает кадр.")
	visibility_changed.connect(func():
		if not visible:
			queue_free())

func inform(value: String):
	hint.text=value
	hint.tooltip_text=value

func reset_points():
	canvas.marks=base.duplicate(true)
	canvas.drag=-1
	canvas.queue_redraw()
	guides.deselect_all()

func show_line(i: int):
	canvas.marks=base.duplicate(true)+lines[i].points.duplicate(true)
	canvas.queue_redraw()
	name_box.text=lines[i].name
	for n in kind.item_count:
		if ((standalone or n<=1) and kind.get_item_text(n)==lines[i].kind) or (not standalone and n>1 and kind.get_item_metadata(n)==lines[i].piece):
			kind.select(n)

func remove_line():
	if not guides.is_anything_selected():
		return
	var i := guides.get_selected_items()[0]
	lines.remove_at(i)
	guides.remove_item(i)
	if not lines:
		base=[]
		canvas.fixed_count=0
		anchor.editable=true
	reset_points()

func add_line():
	if canvas.marks.size()!=4 or not P.segment(canvas.marks.slice(0,2),frame.get_size(),12.0) or not P.segment(canvas.marks.slice(2),frame.get_size()):
		inform("Отметьте четыре точки. Минимум 12 пикселей между опорами и 4 между краями детали.")
		return
	var name_text := name_box.text.strip_edges()
	if not P.label(name_text) or not P.label(anchor.text.strip_edges()) or lines.any(func(t): return t.name.to_lower()==name_text.to_lower()):
		inform("Назовите ориентир и задайте уникальное название меры.")
		return
	if lines.size()>=P.MAX_GUIDES:
		inform("До 16 мер на одной карте.")
		return
	var piece := int(kind.get_item_metadata(kind.selected)) if not standalone and kind.selected>1 else 0
	var group: String = "Вещь" if piece else kind.get_item_text(kind.selected)
	base=canvas.marks.slice(0,2).duplicate(true)
	canvas.fixed_count=2
	anchor.editable=false
	var points := canvas.marks.slice(2).duplicate(true)
	lines.append({"name":name_text,"kind":group,"piece":piece,"points":points})
	guides.add_item("%s · %s  %.3f" % [group,name_text,P.distance(points)/P.distance(base)])
	name_box.clear()
	reset_points()
	inform("Опоры закреплены. Поставьте две точки для следующей детали или сохраните карту.")

func commit():
	if not lines or not P.label(title_box.text.strip_edges()):
		inform("Назовите карту и добавьте хотя бы один отрезок.")
		return
	if canvas.marks.size()>2 and not guides.is_anything_selected():
		inform("Добавьте незавершённый отрезок или сбросьте точки.")
		return
	var map := {"version":P.VERSION,"size":[frame.get_width(),frame.get_height()],"anchor":anchor.text.strip_edges(),"base":base,"guides":lines}
	if standalone:
		if panel.set_map(title_box.text.strip_edges(),map):
			hide()
		return
	var entry := Maps.save(panel.book,origin,title_box.text,map)
	if not entry:
		inform(panel.book.error)
		return
	panel.message("Карта «%s» сохранена. Выберите её в составе кадра или в проверке." % entry.title)
	hide()
