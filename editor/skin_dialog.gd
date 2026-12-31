extends AcceptDialog

const SurfaceMap = preload("res://editor/skin.gd")
const Spots = preload("res://editor/spot_alignment.gd")
const Canvas = preload("res://editor/face_canvas.gd")
signal applied(settings: Dictionary)
signal copied(id: String)
enum Purpose { SETUP, GUIDE, PATCH }
var purpose: int
var face: Dictionary
var portrait: Image
var target: Image
var panel
var role := 0
var candidate := ""
var left := Canvas.new()
var right := Canvas.new()
var zones := {}
var zone: OptionButton
var turn := {}
var fields := {}
var status := Label.new()
var apply_button: Button
var strength: HSlider
var redraw := Timer.new()
var zone_key := ""
var show_patch := false
var anchor_marks := {}
var spot_button: Button

func _init(host_panel, operation: int, anchor: Dictionary, source: Image, initial: Dictionary, pair := {}):
	panel = host_panel
	purpose = operation
	face = anchor
	portrait = source
	turn = initial.duplicate(true)
	zones = face.get("skin",{}).get("zones",{}).duplicate(true)
	title = ["Карта кожи · портрет в анфас","Ракурс портрета для генерации","Восстановить фактуру на видимой коже"][purpose]
	ok_button_text = "Закрыть"
	var body := VBoxContainer.new()
	add_child(body)
	var bar = panel.line(body)
	if purpose != Purpose.GUIDE:
		zone = OptionButton.new()
		panel.menu(bar,zone)
		for key in SurfaceMap.ZONES:
			if purpose == Purpose.SETUP or zones.has(key):
				zone.add_item(key)
				zone.set_item_metadata(zone.item_count-1,key)
		zone.item_selected.connect(switch_zone)
		panel.host.action(bar,"Стереть рамку",erase_zone)
	panel.host.action(bar,"Вписать",fit)
	if purpose != Purpose.PATCH:
		for angle in [-75,-40,0,40,75]:
			panel.host.action(bar,str(angle)+"°",angle_to.bind(angle))
		if purpose == Purpose.GUIDE:
			panel.host.action(bar,"Без проекции",remove_projection)
	else:
		role = pair.slot
		target = pair.frame
		candidate = pair.id
		panel.host.action(bar,"Проба на кадре",preview_patch)
	panel.host.label_at(body,"Слева поставьте 4 точки по часовой стрелке от верхнего левого угла. Колесо — масштаб, ПКМ — сдвиг." if purpose != Purpose.GUIDE else "Слева оригинал, справа проекция для генерации. Незнакомая сторона головы останется пустой.")
	var row = panel.line(body)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	row.add_child(right)
	left.zone_mode = true
	left.read_only = purpose == Purpose.GUIDE
	right.zone_mode = true
	right.read_only = true
	left.show_image(target if purpose == Purpose.PATCH else source,[])
	left.changed.connect(change_points)
	add_child(redraw)
	redraw.one_shot = true
	redraw.timeout.connect(render_view)
	if purpose == Purpose.PATCH:
		var lower = panel.line(body)
		anchor_marks = SurfaceMap.Face.record(target,pair.marks)
		turn = pair.turn
		var suggest_button: Button = panel.host.action(lower,"По меткам лица",suggest_zone)
		suggest_button.disabled = not SurfaceMap.Face.valid_marks(anchor_marks) or absf(turn.yaw)>55
		suggest_button.tooltip_text = "Для поворота до 55° укажите оба зрачка и подбородок при сверке лица."
		spot_button = panel.host.action(lower,"По родинкам",suggest_zone.bind(true))
		spot_button.disabled = suggest_button.disabled
		spot_button.tooltip_text = "Уточнить рамку по 2–6 видимым тёмным точкам на обоих рисунках. Нужны оба зрачка и подбородок. Это подгонка, а не оценка сходства."
		panel.host.label_at(lower,"Сила переноса")
		strength = HSlider.new()
		strength.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		strength.min_value = 1
		strength.value = 100
		strength.value_changed.connect(func(_value): change_points())
		lower.add_child(strength)
	else:
		var controls = panel.line(body)
		field(controls,"yaw","Поворот",-90,90,1)
		field(controls,"pitch","Наклон",-25,25,1)
		if purpose == Purpose.SETUP:
			var shape = panel.line(body)
			for key in SurfaceMap.SHAPE:
				var spec: Array = SurfaceMap.SHAPE[key]
				field(shape,key,{"width":"Ширина","jaw":"Челюсть","nose":"Нос"}[key],spec[0],spec[1],0.01)
	var footer = panel.line(body)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	footer.add_child(status)
	apply_button = panel.host.action(footer,["Сохранить в черновике","Добавить в задание","Создать копию"][purpose],commit)
	if purpose != Purpose.GUIDE:
		switch_zone(0)
	else:
		inform("Укажите направление носа на экране. Положительные значения — вправо и вниз.")
	if purpose != Purpose.PATCH:
		render_view()
	visibility_changed.connect(func():
		if not visible:
			queue_free())

func inform(text: String):
	status.text = text
	status.tooltip_text = text

func field(parent, key: String, text: String, low: float, high: float, step: float):
	panel.host.label_at(parent,text)
	var n := SpinBox.new()
	n.min_value = low
	n.max_value = high
	n.step = step
	n.value = turn.get(key,1)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.value_changed.connect(func(value):
		turn[key] = value
		redraw.start(0.13))
	parent.add_child(n)
	fields[key] = n

func angle_to(degrees: int):
	fields.yaw.value = degrees

func render_view():
	var image := SurfaceMap.render(portrait,face,turn,384)
	if image:
		right.show_image(image,[])

func fit():
	left.fit()
	right.fit()

func switch_zone(index: int):
	zone.select(index)
	zone_key = zone.get_item_metadata(index)
	left.drag = -1
	left.marks = zones.get(zone_key,[]).duplicate(true) if purpose == Purpose.SETUP else []
	left.queue_redraw()
	show_patch = false
	if purpose == Purpose.PATCH:
		right.show_image(portrait,zones[zone_key])
	change_points()

func suggest_zone(by_spots := false):
	var proposal := SurfaceMap.suggest(portrait,face,turn,zones[zone_key],anchor_marks)
	if proposal.is_empty():
		inform("Подсказка ненадёжна: скрытая/неполная фактура или сильное отличие меток. Сверьте участок и, если виден, разметьте вручную.")
		return
	var message := "Приблизительные границы по ракурсу задания. Сверьте все углы и откройте пробу."
	if by_spots:
		var fit := Spots.match(portrait,zones[zone_key],target,proposal)
		if fit.is_empty():
			inform("Нет однозначной группы точек. Рамка сохранена как была. Проверьте участок вручную.")
			return
		proposal = fit.quad
		message = "Сдвиг по %d точкам на %d, %d пикс. Сверьте рамку. Совпадение точек после подгонки не оценивает сходство." % [fit.count,fit.shift.x,fit.shift.y]
	left.marks = proposal
	left.drag = -1
	left.queue_redraw()
	change_points()
	inform(message)

func erase_zone():
	left.marks.clear()
	left.drag = -1
	left.queue_redraw()
	change_points()

func change_points():
	var is_patch := purpose == Purpose.PATCH
	var dims := target.get_size() if is_patch else portrait.get_size()
	var valid := SurfaceMap.valid_quad(left.marks,dims)
	if is_patch and show_patch:
		show_patch = false
		right.show_image(portrait,zones[zone_key])
	apply_button.disabled = not valid and (is_patch or not left.marks.is_empty())
	if not is_patch:
		if valid:
			zones[zone_key] = left.marks.duplicate(true)
		elif left.marks.is_empty():
			zones.erase(zone_key)
		zone.set_item_text(zone.selected,("✓ " if zones.has(zone_key) else "")+zone_key)
		zone.disabled = apply_button.disabled
	if valid:
		inform("Сверьте границы с эталоном справа. Проба покажет изменённый участок." if is_patch else "Участок сохранён в окне. Можно разметить следующий.")
	elif left.marks.is_empty():
		inform("Справа исходная рамка. Укажите её видимые углы на кадре." if is_patch else "Выделите только кожу без волос, глаз и фона. Разметка участков необязательна.")
	else:
		inform("Отметьте угол %d из 4" % (left.marks.size()+1) if left.marks.size()<4 else "Рамка должна быть выпуклой, без пересечений. Переместите метки.")

func preview_patch():
	if apply_button.disabled:
		inform("Сначала отметьте соответствующий участок на кадре")
		return
	if show_patch:
		change_points()
		return
	var image := SurfaceMap.transfer(portrait,zones[zone_key],target,left.marks,strength.value/100.0)
	if not image:
		inform("Изменений не видно. Проверьте рамки.")
		return
	show_patch = true
	right.show_image(image,[])
	right.zoom = left.zoom
	right.shift = left.shift
	inform("Справа проба. Снова нажмите «Проба на кадре» для возврата к эталону.")

func remove_projection():
	applied.emit({})
	hide()

func commit():
	if apply_button.disabled:
		return
	match purpose:
		Purpose.SETUP:
			applied.emit({"shape":turn.duplicate(),"zones":zones.duplicate(true)})
		Purpose.GUIDE:
			applied.emit(SurfaceMap.compose(face,turn))
		Purpose.PATCH:
			var id: String = panel.book.transfer_skin(candidate,role,zone_key,left.marks,strength.value/100.0)
			if not id:
				inform(panel.book.error)
				return
			copied.emit(id)
	hide()
