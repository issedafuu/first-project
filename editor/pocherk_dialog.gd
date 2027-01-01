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
var groups := []
var picker := OptionButton.new()
var current := -1
var add_button: Button
var observed: CheckBox
var observed_yaw: SpinBox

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
	if not standalone:
		if slot>0:
			observed=CheckBox.new()
			observed_yaw=SpinBox.new()
			var angle_row = panel.line(body)
			observed.text="Наблюдаемый поворот носа по экрану"
			observed.tooltip_text="Отметьте только вручную оценённый поворот на этом рисунке. Минус — нос влево, плюс — вправо. Запрошенный ракурс не считается наблюдением."
			angle_row.add_child(observed)
			observed_yaw.min_value=-90
			observed_yaw.max_value=90
			observed_yaw.step=0.5
			observed_yaw.suffix="°"
			observed_yaw.editable=false
			observed_yaw.tooltip_text=observed.tooltip_text
			angle_row.add_child(observed_yaw)
			observed.toggled.connect(func(enabled): observed_yaw.editable=enabled)
			var requested = Maps.requested_yaw(role)
			panel.caption(angle_row,"Задано: %+.1f° (не наблюдение)" % requested if requested!=null else "Заданный угол неизвестен")
		else:
			panel.caption(body,Maps.angle_label(origin))
	var row = panel.line(body)
	row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	canvas.measure_mode=true
	row.add_child(canvas)
	canvas.show_image(frame,[])
	var fields = panel.column(row,300)
	panel.field(fields,title_box,"Название карты и ракурс")
	var switcher = panel.line(fields)
	panel.menu(switcher,picker)
	picker.item_selected.connect(switch_group)
	panel.host.action(switcher,"+ Опора",new_group)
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
	add_button=panel.host.action(controls,"+ Отрезок",add_line)
	panel.host.action(controls,"Сброс точек",reset_points)
	panel.listing(fields,guides,72)
	guides.item_selected.connect(show_line)
	panel.host.action(fields,"Убрать выбранный",remove_line)
	panel.host.action(fields,"Сохранить карту",commit)
	hint.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(hint)
	rebuild_picker()
	inform("Колесо меняет масштаб, правая кнопка перемещает рисунок. Сохранение карты не утверждает кадр.")
	visibility_changed.connect(func():
		if not visible:
			queue_free())

func inform(value: String):
	hint.text=value
	hint.tooltip_text=value

func rebuild_picker():
	picker.clear()
	for group in groups:
		picker.add_item(group.anchor)
	if current<0:
		picker.add_item("Новая опора")
		picker.select(picker.item_count-1)
	else:
		picker.select(current)

func switch_group(index: int):
	current = index if index<groups.size() else -1
	base = groups[current].base if current>=0 else []
	anchor.text = groups[current].anchor if current>=0 else ""
	anchor.editable = current<0
	canvas.fixed_count = base.size()
	rebuild_picker()
	reset_points()

func new_group():
	if groups.size()>=P.MAX_FRAMES or current<0:
		inform("Сначала добавьте меру для этой опоры. На карте до %d опор." % P.MAX_FRAMES)
		return
	switch_group(-1)
	anchor.grab_focus()
	inform("Назовите ориентир, например «Края воротника». Поставьте две опоры и два края детали.")

func reset_points():
	canvas.marks=base.duplicate(true)
	canvas.drag=-1
	canvas.queue_redraw()
	guides.deselect_all()
	name_box.clear()
	add_button.text="+ Отрезок"

func show_line(i: int):
	switch_group(int(lines[i].frame))
	guides.select(i)
	canvas.marks=base.duplicate(true)+lines[i].points.duplicate(true)
	canvas.queue_redraw()
	name_box.text=lines[i].name
	add_button.text="Обновить"
	for n in kind.item_count:
		if ((standalone or n<=1) and kind.get_item_text(n)==lines[i].kind) or (not standalone and n>1 and kind.get_item_metadata(n)==lines[i].piece):
			kind.select(n)

func remove_line():
	if not guides.is_anything_selected():
		return
	var i := guides.get_selected_items()[0]
	var group_id := int(lines[i].frame)
	lines.remove_at(i)
	guides.remove_item(i)
	if not lines.any(func(t): return t.frame==group_id):
		groups.remove_at(group_id)
		for line in lines:
			if line.frame>group_id:
				line.frame-=1
	switch_group(mini(group_id,groups.size()-1))

func draft() -> Dictionary:
	var piece := int(kind.get_item_metadata(kind.selected)) if not standalone and kind.selected>1 else 0
	var group: String = "Вещь" if piece else kind.get_item_text(kind.selected)
	return {"name":name_box.text.strip_edges(),"kind":group,"piece":piece,"points":canvas.marks.slice(2).duplicate(true),"frame":current}

func add_line():
	if canvas.marks.size()!=4 or not P.segment(canvas.marks.slice(0,2),frame.get_size(),12.0) or not P.segment(canvas.marks.slice(2),frame.get_size()):
		inform("Отметьте четыре точки. Минимум 12 пикселей между опорами и 4 между краями детали.")
		return
	var title_text := anchor.text.strip_edges()
	var editing := guides.get_selected_items()[0] if guides.is_anything_selected() else -1
	var line := draft()
	if not P.label(line.name) or not P.label(title_text):
		inform("Назовите ориентир и меру.")
		return
	for i in lines.size():
		if i!=editing and lines[i].name.to_lower()==line.name.to_lower():
			inform("Задайте уникальное название меры.")
			return
	if editing<0 and lines.size()>=P.MAX_GUIDES:
		inform("До 16 мер на одной карте.")
		return
	if current<0:
		if groups.any(func(group): return group.anchor.to_lower()==title_text.to_lower()):
			inform("Опора с таким названием уже есть. Выберите её в списке или задайте новое название.")
			return
		base=canvas.marks.slice(0,2).duplicate(true)
		current=groups.size()
		groups.append({"base":base,"anchor":title_text})
		line.frame=current
		canvas.fixed_count=2
		anchor.editable=false
		rebuild_picker()
	var caption := "%s · %s  %.3f" % [line.kind,line.name,P.distance(line.points)/P.distance(base)]
	if editing<0:
		lines.append(line)
		editing=guides.add_item(caption)
	else:
		lines[editing]=line
		guides.set_item_text(editing,caption)
	guides.set_item_tooltip(editing,caption+" · "+title_text)
	reset_points()
	inform("Мера сохранена в черновике. Для другой части рисунка нажмите «+ Опора».")

func commit():
	if not lines or not P.label(title_box.text.strip_edges()):
		inform("Назовите карту и добавьте хотя бы один отрезок.")
		return
	var editing := guides.is_anything_selected()
	if (editing and draft()!=lines[guides.get_selected_items()[0]]) or (not editing and canvas.marks.size()>base.size()):
		inform("Добавьте или обновите отрезок либо сбросьте точки.")
		return
	var map := {"version":P.VERSION,"size":[frame.get_width(),frame.get_height()],"frames":groups,"guides":lines}
	if groups.size()==1:
		map = {"version":1,"size":map.size,"anchor":groups[0].anchor,"base":groups[0].base,"guides":lines.duplicate(true)}
		for line in map.guides:
			line.erase("frame")
	if standalone:
		if panel.set_map(title_box.text.strip_edges(),map):
			hide()
		return
	if slot>0:
		origin.angle=Maps.result_angle(role,observed_yaw.value if observed.button_pressed else null)
	var entry := Maps.save(panel.book,origin,title_box.text,map)
	if not entry:
		inform(panel.book.error)
		return
	panel.message("Карта «%s» сохранена. Выберите её в составе кадра или в проверке." % entry.title)
	hide()
