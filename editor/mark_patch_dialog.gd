extends AcceptDialog

# Explicit, bounded local artwork correction. The diagnosis is not a skin map;
# only the author can confirm the entire chosen area and clean donor.
const MarkPatch = preload("res://editor/mark_patch.gd")
const Face = preload("res://editor/face.gd")
const MultiviewDialog = preload("res://editor/multiview_dialog.gd")

signal copied(id: String)

var panel
var result_id: String
var slot: int
var selected_ref: Dictionary
var label: String
var observed: Array
var predicted: Array
var source: Array = []
var target: Array = []
var donor: Array = []
var quad: Array = []
var candidate_file := ""
var record := {}
var frame_size := Vector2i.ZERO
var image: Image
var ready_input := false
var preview: Image
var preview_plan := {}
var original_canvas := MultiviewDialog.ViewCanvas.new()
var preview_canvas := MultiviewDialog.ViewCanvas.new()
var placement_mode := OptionButton.new()
var radius := SpinBox.new()
var confirm := CheckBox.new()
var status := Label.new()
var setup := Label.new()
var preview_button: Button
var copy_button: Button
var clear_quad_button: Button

func _init(owner_panel, candidate_id: String, role_slot: int, approved_ref: Dictionary, mark_label: String, observed_point: Array, predicted_point: Array):
	panel = owner_panel
	result_id = candidate_id
	slot = role_slot
	selected_ref = approved_ref.duplicate(true)
	label = mark_label
	observed = observed_point.duplicate(true)
	predicted = predicted_point.duplicate(true)
	if Face.coordinates(observed):
		source = [roundi(observed[0]),roundi(observed[1])]
	title = "Локальная правка видимой метки · "+label
	ok_button_text = "Закрыть без изменений"
	var body := VBoxContainer.new()
	add_child(body)
	panel.host.label_at(body,"Крест — лишь прогноз. Выберите новое место вручную на той же видимой поверхности кожи.")
	var row = panel.line(body)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left = panel.column(row)
	panel.caption(left,"Исходный кандидат · щёлкните для выбора")
	left.add_child(original_canvas)
	panel.host.action(left,"Вписать",original_canvas.fit)
	var middle = panel.column(row)
	panel.caption(middle,"Предпросмотр копии · не меняет оригинал")
	middle.add_child(preview_canvas)
	panel.host.action(middle,"Вписать",preview_canvas.fit)
	var right = panel.column(row,230)
	panel.caption(right,"1 · Новая точка на коже")
	panel.caption(right,"2 · Чистый участок-донор")
	panel.caption(right,"3 · Граница кожи (4 угла)")
	for name_text in ["Новое место","Чистый донор","Угол зоны по часовой"]:
		placement_mode.add_item(name_text)
	panel.menu(right,placement_mode)
	placement_mode.select(0)
	clear_quad_button = panel.host.action(right,"Стереть границу",clear_quad)
	panel.caption(right,"Радиус участка, px")
	radius.min_value = 3
	radius.max_value = 32
	radius.step = 1
	radius.value = 6
	right.add_child(radius)
	setup.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	right.add_child(setup)
	preview_button = panel.host.action(right,"Показать предпросмотр",preview_patch)
	var bottom = panel.line(body)
	confirm.text = "Донор чист; вся зона — кожа без контура, волос, глаз и теней"
	confirm.tooltip_text = "Вся область должна быть видимой кожей без волос, контура, глаз, теней и чужих меток. Проверьте исходную точку и края исправления на предпросмотре."
	bottom.add_child(confirm)
	copy_button = panel.host.action(bottom,"Создать копию на проверке",save_patch)
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(status)
	original_canvas.point_selected.connect(set_point)
	original_canvas.draw.connect(draw_geometry)
	radius.value_changed.connect(func(_value): changed_plan())
	confirm.toggled.connect(func(_value): refresh_controls())
	focus_entered.connect(recheck_input)
	visibility_changed.connect(func():
		if not visible:
			queue_free())
	if recheck_input():
		inform("Выберите вручную новое место, донора и четыре угла видимой кожи по часовой стрелке.")

func inform(value: String):
	status.text = value
	status.tooltip_text = value

func valid_source(dims: Vector2i) -> bool:
	return Face.coordinates(source) and Face.coordinates(predicted) and source[0]>=0 and source[1]>=0 and source[0]<dims.x and source[1]<dims.y and predicted[0]>=0 and predicted[1]>=0 and predicted[0]<dims.x and predicted[1]<dims.y

func recheck_input() -> bool:
	var data: Dictionary = panel.book.landmark_review_input(result_id,slot,selected_ref)
	if data.is_empty() or not data.frame is Image or data.item.state != "pending" or data.record.marks.get(label) == null or not valid_source(data.frame.get_size()):
		ready_input = false
		original_canvas.show_image(null)
		invalidate_preview()
		inform(panel.book.error if not panel.book.error.is_empty() else "Нужны неизменные исходники, видимая отметина и вариант на проверке.")
		return false
	if not record.is_empty() and (data.record != record or candidate_file != data.item.file or frame_size != data.frame.get_size()):
		ready_input = false
		original_canvas.show_image(null)
		invalidate_preview()
		inform("Исходник изменился. Откройте сверку заново.")
		return false
	if record.is_empty():
		record = data.record.duplicate(true)
		candidate_file = data.item.file
		frame_size = data.frame.get_size()
	image = data.frame
	if not ready_input:
		original_canvas.show_image(image)
		original_canvas.holdout_marks[label] = {"observed":source.duplicate(),"predicted":predicted.duplicate()}
	ready_input = true
	refresh_controls()
	return true

func plan() -> Dictionary:
	return {"version":1,"ref":selected_ref.duplicate(true),"label":label,"size":[frame_size.x,frame_size.y],"source":source.duplicate(),"target":target.duplicate(),"donor":donor.duplicate(),"radius":int(radius.value),"quad":quad.duplicate(true)}

func refresh_controls():
	var complete := ready_input and target.size()==2 and donor.size()==2 and quad.size()==4
	placement_mode.disabled = not ready_input
	radius.editable = ready_input
	clear_quad_button.disabled = not ready_input or quad.is_empty()
	preview_button.disabled = not complete
	var verified := ready_input and preview != null and preview_plan == plan()
	confirm.disabled = not verified
	copy_button.disabled = not (verified and confirm.button_pressed)
	setup.text = "Место: %s\nДонор: %s\nГраница: %d / 4" % [str(target) if target.size()==2 else "—",str(donor) if donor.size()==2 else "—",quad.size()]
	setup.tooltip_text = setup.text
	original_canvas.queue_redraw()

func invalidate_preview():
	preview = null
	preview_plan.clear()
	preview_canvas.show_image(null)
	confirm.set_pressed_no_signal(false)
	refresh_controls()

func changed_plan():
	invalidate_preview()
	inform("План изменён; требуется новый предпросмотр.")

func clear_quad():
	if not ready_input:
		return
	quad.clear()
	placement_mode.select(2)
	changed_plan()

func set_point(point: Vector2):
	if not ready_input or not point.is_finite() or not Rect2(Vector2.ZERO,Vector2(frame_size)).has_point(point):
		return
	var pixel := [roundi(point.x),roundi(point.y)]
	if pixel[0]>=frame_size.x or pixel[1]>=frame_size.y:
		inform("Выберите точку внутри исходного рисунка.")
		return
	match placement_mode.selected:
		0:
			target = pixel
			placement_mode.select(1 if donor.is_empty() else 0)
		1:
			donor = pixel
			placement_mode.select(2 if quad.size()<4 else 1)
		2:
			if quad.size()>=4:
				inform("Чтобы изменить границу, сначала сотрите её.")
				return
			quad.append(pixel)
	changed_plan()

func draw_geometry():
	if not original_canvas.artwork or not ready_input:
		return
	var tr := original_canvas.placement()
	for pair in [[source,Color("65e9db")],[target,Color("a6ef90")],[donor,Color("ffc458")]]:
		if pair[0].size()!=2:
			continue
		var p: Vector2 = tr*Vector2(pair[0][0],pair[0][1])
		var display_radius := maxf(2.0,float(radius.value)*tr.x.x)
		original_canvas.draw_arc(p,display_radius,0,TAU,32,Color.BLACK,4,true)
		original_canvas.draw_arc(p,display_radius,0,TAU,32,pair[1],2,true)
	var boundary := PackedVector2Array()
	for p in quad:
		boundary.append(tr*Vector2(p[0],p[1]))
	if boundary.size()==4:
		boundary.append(boundary[0])
	if boundary.size()>1:
		original_canvas.draw_polyline(boundary,Color.BLACK,4,true)
		original_canvas.draw_polyline(boundary,Color("a6ef90"),2,true)

func preview_patch():
	if not recheck_input() or preview_button.disabled:
		return
	invalidate_preview()
	var patch := plan()
	if not MarkPatch.valid_patch(patch):
		inform("Участки должны быть раздельны, близки и полностью внутри выпуклой границы кожи.")
		return
	var rendered := MarkPatch.render(image,patch)
	if rendered == null:
		inform("Правка невозможна или не меняет пиксели. Проверьте донор, свет и радиус.")
		return
	preview = rendered
	preview_plan = patch
	preview_canvas.show_image(preview)
	refresh_controls()
	inform("Сравните изображение, штрих и края. Подтвердите область только после визуальной проверки.")

func save_patch():
	if not recheck_input() or copy_button.disabled:
		return
	var patch := plan()
	if preview_plan != patch or not MarkPatch.valid_patch(patch):
		invalidate_preview()
		return
	var id: String = panel.book.move_landmark(result_id,slot,patch)
	if id.is_empty():
		invalidate_preview()
		inform(panel.book.error)
		return
	copied.emit(id)
	hide()
