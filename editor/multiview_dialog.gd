extends AcceptDialog

const Multiview = preload("res://editor/multiview.gd")
const MultiviewCalibration = preload("res://editor/multiview_calibration.gd")

# All coordinates are exact pixels in a single approved source image.
class ViewCanvas extends Control:
	signal point_selected(point: Vector2)
	var artwork: Texture2D
	var marks := {}
	# Derived diagnostic rows only; never saved or painted into the source.
	var holdout_marks := {}
	var zoom := 1.0
	var shift := Vector2.ZERO

	func _init():
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_CROSS
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		custom_minimum_size = Vector2(365,270)

	func show_image(image: Image):
		artwork = ImageTexture.create_from_image(image) if image else null
		fit()

	func fit():
		zoom = 1.0
		shift = Vector2.ZERO
		queue_redraw()

	func placement() -> Transform2D:
		var dims := artwork.get_size()
		var factor := minf(size.x/dims.x,size.y/dims.y)*zoom
		return Transform2D(Vector2.RIGHT*factor,Vector2.DOWN*factor,(size-dims*factor)*0.5+shift)

	func _draw():
		draw_rect(Rect2(Vector2.ZERO,size),Color("101520"))
		if not artwork:
			return
		var tr := placement()
		draw_texture_rect(artwork,Rect2(tr.origin,artwork.get_size()*tr.x.x),false)
		# Both endpoints use the very same source-pixel transform as the artwork.
		for entry in holdout_marks.values():
			var observed := tr*Vector2(entry.observed[0],entry.observed[1])
			var predicted := tr*Vector2(entry.predicted[0],entry.predicted[1])
			draw_line(observed,predicted,Color.BLACK,4,true)
			draw_line(observed,predicted,Color("ff92d2"),2,true)
		for label in marks:
			var mark = marks[label]
			if mark == null:
				continue
			var point := tr*Vector2(mark[0],mark[1])
			draw_arc(point,5,0,TAU,24,Color.BLACK,4,true)
			draw_arc(point,5,0,TAU,24,Color("65e9db"),2,true)
			draw_string(ThemeDB.fallback_font,point+Vector2(7,-6),label,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("ffc458"))
		# Draw the prediction last so a zero-error overlap still shows both symbols.
		for entry in holdout_marks.values():
			var p := tr*Vector2(entry.predicted[0],entry.predicted[1])
			for arm in [Vector2(4,4),Vector2(4,-4)]:
				var d: Vector2 = arm
				draw_line(p-d,p+d,Color.BLACK,4,true)
				draw_line(p-d,p+d,Color("ff92d2"),2,true)

	func _gui_input(event):
		if not artwork:
			return
		if event is InputEventMouseMotion and event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			shift += event.relative
			queue_redraw()
		if not event is InputEventMouseButton or not event.pressed:
			return
		var point: Vector2 = placement().affine_inverse()*event.position
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom = clampf(zoom*(1.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8),1.0,64.0)
			shift += event.position-placement()*point
			if zoom == 1:
				shift = Vector2.ZERO
			queue_redraw()
		elif event.button_index == MOUSE_BUTTON_LEFT and Rect2(Vector2.ZERO,artwork.get_size()).has_point(point):
			point_selected.emit(point)

var panel
var draft := {}
var refs := []
var reference_picker := OptionButton.new()
var yaw := SpinBox.new()
var roll := SpinBox.new()
var active_ref := -1
var mark_list := ItemList.new()
var mark_name := LineEdit.new()
var x := SpinBox.new()
var y := SpinBox.new()
var canvas := ViewCanvas.new()
var status := Label.new()
var hint := Label.new()
var image: Image
var register_button: Button
var remove_button: Button
var visible_button: Button
var hidden_button: Button
var delete_button: Button
var apply_button: Button
var calibration_button: Button
var holdout_toggle := CheckButton.new()
var selected_label := ""

func _init(owner, selected_ref: int):
	panel = owner
	refs = panel.refs.duplicate(true)
	draft = panel.multiview.duplicate(true)
	title = "Многовидовой эталон · ракурсы и устойчивые метки"
	ok_button_text = "Закрыть без изменений"
	var body := VBoxContainer.new()
	add_child(body)
	var bar = panel.line(body)
	panel.menu(bar,reference_picker)
	register_button = panel.host.action(bar,"Записать ракурс",register_view)
	remove_button = panel.host.action(bar,"Убрать ракурс",remove_view)
	var angles = panel.line(body)
	panel.caption(angles,"Нос: − влево, + вправо")
	yaw.min_value = -90
	yaw.max_value = 90
	yaw.step = 0
	yaw.custom_arrow_step = 0.5
	yaw.suffix = "°"
	yaw.tooltip_text = "Поворот лица влево или вправо по экрану. Не наклон рисунка."
	angles.add_child(yaw)
	panel.caption(angles,"Наклон: + по часовой")
	roll.min_value = -30
	roll.max_value = 30
	roll.step = 0
	roll.custom_arrow_step = 0.5
	roll.suffix = "°"
	roll.tooltip_text = "Наклон лица в плоскости рисунка, + по часовой стрелке. Укажите его независимо от меток. Это не наклон вперёд/назад и не исправление перспективы."
	angles.add_child(roll)
	panel.host.action(angles,"Сброс углов",reset_angles)
	panel.host.label_at(body,"Одинаковые названия меток в разных ракурсах. Скрытую точку отмечайте явно, без координат.")
	var row = panel.line(body)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(canvas)
	canvas.point_selected.connect(set_point)
	var right = panel.column(row,300)
	panel.caption(right,"Метки выбранного ракурса")
	panel.listing(right,mark_list,85)
	mark_list.item_selected.connect(select_mark)
	var mark_actions = panel.line(right)
	panel.host.action(mark_actions,"+ Новая метка",new_mark)
	delete_button = panel.host.action(mark_actions,"Удалить",delete_mark)
	panel.field(right,mark_name,"Имя метки · например, родинка у виска")
	mark_name.max_length = 80
	var coords = panel.line(right)
	panel.host.label_at(coords,"X")
	coords.add_child(x)
	panel.host.label_at(coords,"Y")
	coords.add_child(y)
	for spin in [x,y]:
		spin.min_value = 0
		spin.step = 0.1
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var save_actions = panel.line(right)
	visible_button = panel.host.action(save_actions,"Видима · сохранить",save_mark.bind(false))
	hidden_button = panel.host.action(save_actions,"Скрыта · сохранить",save_mark.bind(true))
	panel.host.action(right,"Вписать рисунок",canvas.fit)
	panel.host.label_at(right,"ЛКМ — координаты · колесо — зум · ПКМ — сдвиг")
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(status)
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(hint)
	var final_actions = panel.line(body)
	calibration_button = panel.host.action(final_actions,"Калибровка…",open_calibration)
	calibration_button.tooltip_text = "Приближённая проверка геометрии по одноимённым устойчивым меткам. Не оценка сходства."
	holdout_toggle.text = "Проверить этот ракурс"
	holdout_toggle.tooltip_text = "Исключить выбранный ракурс из расчёта меток и сравнить прогноз с отмеченными координатами."
	final_actions.add_child(holdout_toggle)
	holdout_toggle.toggled.connect(func(_enabled): refresh_overlay())
	yaw.value_changed.connect(func(_value): angles_changed())
	roll.value_changed.connect(func(_value): angles_changed())
	focus_entered.connect(func():
		if holdout_toggle.button_pressed:
			refresh_overlay())
	apply_button = panel.host.action(final_actions,"Сохранить в черновике облика",apply)
	apply_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reference_picker.item_selected.connect(func(index): select_reference(index))
	fill_refs(selected_ref)
	visibility_changed.connect(func():
		if not visible:
			queue_free())

func inform(text: String):
	status.text = text
	status.tooltip_text = text

func view_for(ref: Dictionary) -> Dictionary:
	for item in draft.get("views",[]):
		if item.ref == ref:
			return item
	return {}

func selected_view() -> Dictionary:
	return view_for(refs[active_ref]) if active_ref >= 0 and active_ref < refs.size() else {}

func angles_pending() -> bool:
	var item := selected_view()
	return float(item.get("yaw",0)) != yaw.value or float(item.get("roll",0)) != roll.value

func angles_changed():
	if angles_pending():
		inform("Углы изменены. Запишите ракурс или сбросьте углы.")
	else:
		inform("Углы совпадают с записанными значениями.")
	refresh_overlay()

func reset_angles():
	var item := selected_view()
	yaw.set_value_no_signal(item.get("yaw",0))
	roll.set_value_no_signal(item.get("roll",0))
	inform("Углы сброшены к записанным значениям.")
	refresh_overlay()

func fill_refs(index: int):
	reference_picker.clear()
	for ref in refs:
		var item := view_for(ref)
		var label: String = ref.view+" · "+ref.file.left(8)
		if not item.is_empty():
			label = "%+.1f° · " % item.yaw + label
			if float(item.get("roll",0)) != 0.0:
				label = "Наклон %+.1f° · " % item.roll + label
		reference_picker.add_item(label)
	if refs.size():
		select_reference(clampi(index,0,refs.size()-1),true)

func select_reference(index: int, force := false):
	if not force and active_ref >= 0 and angles_pending():
		reference_picker.select(active_ref)
		inform("Запишите ракурс или сбросьте углы перед сменой рисунка.")
		return
	active_ref = index
	reference_picker.select(index)
	var ref: Dictionary = refs[index]
	image = Image.load_from_file(panel.book.folder.path_join(ref.file)) if panel.book.intact(ref.file) else null
	if image and image.is_empty():
		image = null
	canvas.show_image(image)
	var item := selected_view()
	yaw.set_value_no_signal(item.get("yaw",0))
	roll.set_value_no_signal(item.get("roll",0))
	if image:
		x.max_value = image.get_width()-1
		y.max_value = image.get_height()-1
	inform("Выберите поворот и независимый наклон, затем запишите ракурс." if image else "Точный исходник отсутствует или изменён.")
	refresh_marks()

func refresh_marks():
	var item := selected_view()
	mark_list.clear()
	canvas.marks = item.get("marks",{}).duplicate(true)
	canvas.queue_redraw()
	for label in canvas.marks:
		var mark = canvas.marks[label]
		var i := mark_list.add_item(label+(" · скрыта" if mark == null else " · %.1f, %.1f" % [mark[0],mark[1]]))
		mark_list.set_item_metadata(i,label)
	new_mark()
	var enabled := image != null and not item.is_empty()
	register_button.disabled = image == null
	remove_button.disabled = item.is_empty()
	visible_button.disabled = not enabled
	hidden_button.disabled = not enabled
	delete_button.disabled = not enabled
	apply_button.disabled = not Multiview.valid(draft,refs) and not draft.is_empty()
	refresh_calibration_button()
	refresh_overlay()

func refresh_overlay():
	canvas.holdout_marks.clear()
	canvas.queue_redraw()
	var item := selected_view()
	var enabled := holdout_toggle.button_pressed
	var rows := {}
	var summary := "Записано ракурсов: %d / 8. Метки и углы вводит автор; это не автоматическое сходство." % draft.get("views",[]).size()
	var detail := summary
	if enabled:
		if item.is_empty() or image == null:
			summary = "Проверка недоступна: нужен записанный ракурс и точный исходник."
		elif angles_pending():
			summary = "Проверка недоступна: сначала запишите изменённый угол или сбросьте углы."
		elif not draft.has("calibration"):
			summary = "Проверка недоступна: выберите две метки базы в «Калибровка…»."
		elif not Multiview.valid(draft,refs) or not panel.book.multiview_images_intact(draft):
			summary = "Проверка недоступна: отсутствует или изменён исходник, либо неверен его размер."
		else:
			var report: Dictionary = MultiviewCalibration.holdout(draft,item.ref)
			if report.get("status") != "ok":
				summary = "Проверка недоступна: база скрыта, коротка или не вертикальна после заданного наклона."
			else:
				rows = report.get("marks",{})
				for label in rows:
					var entry: Dictionary = rows[label]
					if entry.get("status") == "ok" and item.marks.get(label) != null:
						canvas.holdout_marks[label] = entry.duplicate(true)
				summary = "Без этого ракурса: %d прогнозов · круг — факт, крест — прогноз · ошибка / база." % canvas.holdout_marks.size()
				if canvas.holdout_marks.is_empty():
					summary = "Нет оцениваемых меток: см. причины в списке. Нужны другие ракурсы."
		detail = summary + "\nБирюзовый круг — наблюдение, розовый крест — прогноз.\nВыбранный ракурс исключён из расчёта; его база нужна только для регистрации.\nНаклон задаётся независимо; поворот в плоскости не исправляет перспективу или мимику.\nЭто геометрическая проверка, не оценка узнаваемости."
	for i in mark_list.item_count:
		var label: String = mark_list.get_item_metadata(i)
		var mark = item.marks[label]
		var caption := label+(" · скрыта" if mark == null else " · %.1f, %.1f" % [mark[0],mark[1]])
		var tooltip := caption
		if enabled and MultiviewCalibration.valid_anchors(draft.get("calibration")):
			if label in [draft.calibration.origin,draft.calibration.scale]:
				caption += " · база"
				tooltip += " · регистрация, не оценивается"
			elif mark == null:
				tooltip += " · скрыта, не оценивается"
			elif rows.has(label):
				var entry: Dictionary = rows[label]
				var caption_status: String = {"insufficient":"мало точек","unstable":"неустойчиво","inconsistent":"не согласуется","out_of_bounds":"прогноз вне рисунка","hidden":"скрыта"}.get(entry.get("status"),"не оценено")
				if entry.get("status") == "ok":
					caption_status = "ош. %.3f" % float(entry.error)
					tooltip += " · прогноз %.1f, %.1f · ошибка %.3f длины базы" % [entry.predicted[0],entry.predicted[1],entry.error]
				else:
					tooltip += " · " + caption_status
				caption += " · " + caption_status
				tooltip += " · других наблюдений: %d" % int(entry.get("samples",0))
		mark_list.set_item_text(i,caption)
		mark_list.set_item_tooltip(i,tooltip)
	hint.text = summary
	hint.tooltip_text = detail

func register_view():
	if image == null or active_ref < 0:
		return
	var ref: Dictionary = refs[active_ref]
	if not panel.book.intact(ref.file):
		inform("Точный исходник отсутствует или изменён.")
		return
	if not Multiview.valid_roll(roll.value):
		inform("Наклон допустим только от −30° до +30°.")
		return
	var current := selected_view()
	if not current.is_empty() and current.size != [image.get_width(),image.get_height()]:
		inform("Размер исходника не совпадает с записанным ракурсом. Верните точный рисунок или удалите ракурс.")
		return
	var updated := draft.duplicate(true)
	if updated.is_empty():
		updated = {"version":1,"views":[]}
	var entry := {"ref":ref.duplicate(true),"yaw":yaw.value,"size":[image.get_width(),image.get_height()],"marks":current.get("marks",{}).duplicate(true)}
	if roll.value != 0.0:
		entry.roll = roll.value
	if current.is_empty():
		updated.views.append(entry)
	else:
		for i in updated.views.size():
			if updated.views[i].ref == ref:
				updated.views[i] = entry
				break
	if not Multiview.valid(updated,refs):
		inform("Нельзя повторять угол или исходный файл. Допустимо не более восьми ракурсов.")
		return
	draft = updated
	fill_refs(active_ref)
	inform("Ракурс записан. Теперь разметьте видимые или скрытые точки.")

func remove_view():
	var item := selected_view()
	if item.is_empty():
		return
	var updated := draft.duplicate(true)
	updated.views.erase(item)
	if not baseline_labels_present(updated):
		inform("Удаление уберёт последнюю метку базы. Сначала измените или явно удалите калибровку.")
		return
	draft = {} if updated.views.is_empty() else updated
	fill_refs(active_ref)
	inform("Ракурс удалён из черновика. Старые утверждённые версии не изменятся.")

func new_mark():
	selected_label = ""
	mark_list.deselect_all()
	mark_name.clear()
	x.value = 0
	y.value = 0

func select_mark(index: int):
	selected_label = mark_list.get_item_metadata(index)
	mark_name.text = selected_label
	var point = selected_view().marks[selected_label]
	if point != null:
		x.value = point[0]
		y.value = point[1]
	else:
		x.value = 0
		y.value = 0

func set_point(point: Vector2):
	if selected_view().is_empty():
		inform("Сначала запишите ракурс.")
		return
	x.value = point.x
	y.value = point.y
	inform("Координаты поставлены. Сохраните видимую метку.")

func save_mark(hidden: bool):
	var item := selected_view()
	var label := mark_name.text.strip_edges()
	if item.is_empty() or image == null or label.is_empty():
		inform("Запишите ракурс и введите имя метки.")
		return
	var marks: Dictionary = item.marks.duplicate(true)
	if not selected_label.is_empty() and selected_label != label:
		if marks.has(label):
			inform("Такая метка уже существует в этом ракурсе.")
			return
		marks.erase(selected_label)
	marks[label] = null if hidden else [x.value,y.value]
	var updated := draft.duplicate(true)
	for view in updated.views:
		if view.ref == item.ref:
			view.marks = marks
	if not baseline_labels_present(updated):
		inform("Переименование уберёт последнюю метку базы. Сначала измените или явно удалите калибровку.")
		return
	if not Multiview.valid(updated,refs):
		inform("Недопустимая метка или превышен лимит 64 меток на ракурс.")
		return
	draft = updated
	refresh_marks()
	inform("Метка сохранена как скрытая." if hidden else "Видимая метка сохранена в точных координатах.")

func delete_mark():
	if selected_label.is_empty() or selected_view().is_empty():
		return
	var updated := draft.duplicate(true)
	for item in updated.views:
		if item.ref == selected_view().ref:
			item.marks.erase(selected_label)
	if not baseline_labels_present(updated):
		inform("Удаление уберёт последнюю метку базы. Сначала измените или явно удалите калибровку.")
		return
	draft = updated
	refresh_marks()

func apply():
	if angles_pending():
		inform("Углы изменены. Нажмите «Записать ракурс» или сбросьте углы перед сохранением.")
		return
	if not draft.is_empty() and not Multiview.valid(draft,refs):
		inform("Проверьте ракурсы перед сохранением.")
		return
	for item in draft.get("views",[]):
		if item.ref not in panel.refs or not panel.book.intact(item.ref.file):
			inform("Верните точный исходник или удалите его ракурс из черновика.")
			return
	if not draft.is_empty() and not panel.book.multiview_images_intact(draft):
		inform("Размер исходника не совпадает с записанным ракурсом. Верните точный рисунок.")
		return
	panel.multiview = draft.duplicate(true)
	panel.draw_refs()
	panel.message("Многовидовой эталон в черновике. Утвердите новую версию облика.")
	hide()


func calibration_labels(data: Dictionary) -> Array:
	var distinct := {}
	for item in data.get("views",[]):
		for label in item.marks:
			distinct[label] = true
	var labels := distinct.keys()
	labels.sort()
	return labels

func baseline_labels_present(data: Dictionary) -> bool:
	if not data.has("calibration"):
		return true
	var labels := calibration_labels(data)
	return data.calibration.origin in labels and data.calibration.scale in labels

func refresh_calibration_button():
	calibration_button.text = "Калибровка ✓…" if draft.has("calibration") else "Калибровка…"
	calibration_button.disabled = calibration_labels(draft).size() < 2 and not draft.has("calibration")

func set_calibration(origin: String, scale: String) -> bool:
	var updated := draft.duplicate(true)
	updated.calibration = {"origin":origin,"scale":scale}
	if not Multiview.valid(updated,refs):
		inform("Выберите две разные существующие метки.")
		return false
	draft = updated
	refresh_calibration_button()
	refresh_overlay()
	inform("База калибровки записана в черновике. Утверждение облика остаётся ручным.")
	return true

func remove_calibration():
	draft.erase("calibration")
	refresh_calibration_button()
	refresh_overlay()
	inform("Калибровка удалена из черновика. Старые утверждённые версии сохранены.")

func calibration_text() -> String:
	if angles_pending():
		return "Сначала запишите изменённые углы или сбросьте их."
	if not draft.has("calibration"):
		return "База не выбрана. Запишите верхнюю и нижнюю метки, чтобы получить диагностическую оценку."
	# Report derived only from currently annotated and intact author sources.
	# Do not estimate using a stale source's coordinates.
	if not Multiview.valid(draft,refs) or not panel.book.multiview_images_intact(draft):
		return "Оценка недоступна: отсутствует или изменён исходник, либо неверен его размер. Верните точный файл."
	var report: Dictionary = MultiviewCalibration.estimate(draft)
	var lines := PackedStringArray(["База: %s → %s" % [draft.calibration.origin,draft.calibration.scale],
		"Пригодных ракурсов: %d · отвергнуто: %d" % [report.get("usable_views",0),report.get("rejected_views",0)],
		"RMS по всем использованным ракурсам и X/Y/Z — в единицах длины базы; это грубая модель, не оценка узнаваемости.",
		"Скрытые и неразмеченные точки не считаются наблюдениями и не дорисовываются.",
		"Заданный автором наклон в плоскости учитывается до проверки вертикальности базы. Это не поправка перспективы или мимики."])
	for item in draft.views:
		if MultiviewCalibration.view_basis(item,draft.calibration).is_empty():
			var reason := "база короче 12 px или отклоняется от вертикали больше допустимого после заданного наклона"
			if item.marks.get(draft.calibration.origin) == null or item.marks.get(draft.calibration.scale) == null:
				reason = "нет двух видимых опорных меток"
			lines.append("Ракурс %+.1f°, наклон %+.1f°: %s." % [item.yaw,float(item.get("roll",0)),reason])
	lines.append("")
	var marks: Dictionary = report.get("marks",{})
	var labels := marks.keys()
	labels.sort()
	var captions := {"ok":"согласуется","insufficient":"недостаточно наблюдений","unstable":"неустойчиво","inconsistent":"не согласуется"}
	for label in labels:
		var entry: Dictionary = marks[label]
		var line_text := "%s · %s · точек: %d" % [label,captions.get(entry.get("status",""),"не оценено"),entry.get("samples",0)]
		if entry.has("rms") and (entry.rms is float or entry.rms is int) and is_finite(float(entry.rms)):
			line_text += " · RMS %.3f" % entry.rms
		if entry.get("status") == "ok" and entry.has("point"):
			line_text += " · XYZ %.3f, %.3f, %.3f" % entry.point
			if entry.get("cross_checked",int(entry.get("samples",0)) >= 3):
				line_text += " · 3+ наблюдения / избыточность"
			elif int(entry.get("samples",0)) == 2:
				line_text += " · по двум ракурсам, не проверено третьим"
			else:
				line_text += " · угловой избыточности недостаточно"
		lines.append(line_text)
	if marks.is_empty():
		lines.append("Пока нет оценённых меток. Проверьте видимость базы и добавьте другие ракурсы.")
	return "\n".join(lines)

func open_calibration():
	var dialog := AcceptDialog.new()
	dialog.title = "База многовидовой калибровки · диагностика"
	dialog.ok_button_text = "Закрыть"
	var body := VBoxContainer.new()
	dialog.add_child(body)
	panel.host.label_at(body,"Выберите два устойчивых ориентира на одной центральной линии лица.")
	panel.host.label_at(body,"Например, верх переносицы и низ подбородка. Не используйте меняющуюся мимику.")
	var labels := calibration_labels(draft)
	var origin := OptionButton.new()
	var scale := OptionButton.new()
	panel.caption(body,"Верхняя метка · начало")
	panel.menu(body,origin)
	panel.caption(body,"Нижняя метка · единица масштаба")
	panel.menu(body,scale)
	for label in labels:
		origin.add_item(label)
		scale.add_item(label)
	if labels.size():
		origin.select(maxi(0,labels.find(draft.get("calibration",{}).get("origin",""))))
		scale.select(maxi(0,labels.find(draft.get("calibration",{}).get("scale",""))) if draft.has("calibration") else mini(1,labels.size()-1))
	var report := TextEdit.new()
	report.editable = false
	report.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	report.size_flags_vertical = Control.SIZE_EXPAND_FILL
	report.custom_minimum_size.y = 175
	body.add_child(report)
	report.text = calibration_text()
	var actions = panel.line(body)
	var save = panel.host.action(actions,"Записать базу и оценить",func():
		if origin.selected < 0 or scale.selected < 0 or not set_calibration(origin.text,scale.text):
			report.text = "Выберите две разные существующие метки. База не изменена."
			return
		report.text = calibration_text())
	save.disabled = labels.size() < 2
	panel.host.action(actions,"Удалить базу",func():
		remove_calibration()
		report.text = calibration_text())
	add_child(dialog)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	dialog.popup_centered(Vector2i(700,435))
	return dialog
