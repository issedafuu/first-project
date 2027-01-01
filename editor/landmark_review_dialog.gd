extends AcceptDialog

# Temporary, read-only review of a candidate and one exact annotated reference.
# Neither an engineering score nor this dialog substitutes for author acceptance.
const Multiview = preload("res://editor/multiview.gd")
const Alignment = preload("res://editor/landmark_alignment.gd")
const MultiviewDialog = preload("res://editor/multiview_dialog.gd")
const MarkPatchDialog = preload("res://editor/mark_patch_dialog.gd")

var panel
var result_id: String
var slot: int
var selected_ref: Dictionary
var record := {}
var role_key := ""
var candidate_file := ""
var frame_size := Vector2i.ZERO
var ready_input := false
var pending_input := false
var annotations := {}
var anchors: Array = []
var anchors_frozen := false
var anchor_points_frozen := false
var report := {}
var labels: Array = []
var selected_label := ""
var reference_canvas := MultiviewDialog.ViewCanvas.new()
var candidate_canvas := MultiviewDialog.ViewCanvas.new()
var marks := ItemList.new()
var yaw := SpinBox.new()
var yaw_confirm := CheckButton.new()
var x := SpinBox.new()
var y := SpinBox.new()
var status := Label.new()
var hint := Label.new()
var anchor_toggle: Button
var freeze_button: Button
var freeze_points_button: Button
var visible_button: Button
var hidden_button: Button
var remove_button: Button
var check_button: Button
var patch_button: Button

func _init(owner_panel, candidate_id: String, role_slot: int, approved_ref: Dictionary):
	panel = owner_panel
	result_id = candidate_id
	slot = role_slot
	selected_ref = approved_ref.duplicate(true)
	title = "Сверка устойчивых меток · близкие ракурсы"
	ok_button_text = "Закрыть без изменений"
	var body := VBoxContainer.new()
	add_child(body)
	var intro := Label.new()
	intro.text = "Выберите 3–8 независимых опор. Зафиксируйте их имена и точки ДО разметки родинок и шрамов."
	intro.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	intro.tooltip_text = intro.text
	body.add_child(intro)
	var angle_bar = panel.line(body)
	panel.caption(angle_bar,"Измеренный поворот носа кандидата (− влево, + вправо)")
	yaw.min_value = -90
	yaw.max_value = 90
	yaw.step = 0
	yaw.custom_arrow_step = .5
	yaw.suffix = "°"
	yaw.tooltip_text = "Укажите наблюдаемый поворот независимо от задания; разница с эталоном не более 15°. Это не наклон рисунка."
	angle_bar.add_child(yaw)
	yaw_confirm.text = "Угол проверен"
	yaw_confirm.tooltip_text = "Подтверждаю оценку фактического ракурса; заданный в промте угол её не заменяет."
	angle_bar.add_child(yaw_confirm)
	var row = panel.line(body)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left = panel.column(row)
	panel.caption(left,"Размеченный эталон")
	left.add_child(reference_canvas)
	panel.host.action(left,"Вписать",reference_canvas.fit)
	var middle = panel.column(row)
	panel.caption(middle,"Кандидат · щёлкните для видимой метки")
	middle.add_child(candidate_canvas)
	panel.host.action(middle,"Вписать",candidate_canvas.fit)
	var right = panel.column(row,230)
	panel.caption(right,"Метки · выберите строку")
	panel.listing(right,marks,100)
	marks.size_flags_vertical = Control.SIZE_EXPAND_FILL
	marks.item_selected.connect(select_mark)
	anchor_toggle = panel.host.action(right,"Выбрать опору",toggle_anchor)
	freeze_button = panel.host.action(right,"Зафиксировать опоры (0)",freeze_anchors)
	freeze_points_button = panel.host.action(right,"Зафиксировать точки опор",freeze_anchor_points)
	var positions = panel.line(right)
	panel.caption(positions,"X")
	for spin in [x,y]:
		spin.min_value = 0
		spin.step = 0
		spin.custom_arrow_step = 1
		spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	positions.add_child(x)
	panel.caption(positions,"Y")
	positions.add_child(y)
	visible_button = panel.host.action(right,"Видима · записать X/Y",save_visible)
	hidden_button = panel.host.action(right,"Скрыта · без координат",save_hidden)
	remove_button = panel.host.action(right,"Не размечена · удалить",remove_mark)
	check_button = panel.host.action(right,"Сравнить по опорам",calculate)
	check_button.tooltip_text = "Сходство не утверждается автоматически. Диагностика не сохраняет разметку и не изменяет рисунки."
	patch_button = panel.host.action(right,"Локальная правка…",open_patch)
	patch_button.tooltip_text = "Только измеримая видимая метка. Прогноз не является автоматически безопасным местом для правки."
	for label in [status,hint]:
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		body.add_child(label)
	yaw.value_changed.connect(func(_value):
		yaw_confirm.set_pressed_no_signal(false)
		invalidate_report()
		inform("Угол изменён. Подтвердите измеренный поворот кандидата."))
	yaw_confirm.toggled.connect(func(_confirmed):
		invalidate_report()
		inform("Поворот кандидата подтверждён." if yaw_confirm.button_pressed else "Подтвердите измеренный поворот кандидата."))
	candidate_canvas.point_selected.connect(set_point)
	focus_entered.connect(recheck_input)
	visibility_changed.connect(func():
		if not visible:
			queue_free())
	if recheck_input():
		inform("Сначала зафиксируйте независимые опоры; затем разметьте кандидата. Результат не является оценкой сходства.")
	else:
		refresh_controls()

func inform(value: String):
	status.text = value
	status.tooltip_text = value

func recheck_input() -> bool:
	var data: Dictionary = panel.book.landmark_review_input(result_id,slot,selected_ref)
	if data.is_empty() or not data.reference is Image or not data.frame is Image:
		ready_input = false
		pending_input = false
		reference_canvas.show_image(null)
		candidate_canvas.show_image(null)
		invalidate_report()
		inform(panel.book.error if not panel.book.error.is_empty() else "Точный эталон или кандидат недоступен.")
		return false
	var actual: Dictionary = data.record
	var size_now: Vector2i = data.frame.get_size()
	var file_now: String = data.item.file
	if not record.is_empty() and (actual != record or candidate_file != file_now or frame_size != size_now):
		ready_input = false
		pending_input = false
		reference_canvas.show_image(null)
		candidate_canvas.show_image(null)
		invalidate_report()
		inform("Исходник или кандидат изменён. Закройте сверку и откройте её снова.")
		return false
	var first := record.is_empty()
	if first:
		record = actual.duplicate(true)
		role_key = data.get("role",{}).get("key","")
		candidate_file = file_now
		frame_size = size_now
		labels = record.marks.keys()
		labels.sort()
		x.max_value = frame_size.x-1
		y.max_value = frame_size.y-1
		if not labels.is_empty():
			selected_label = labels[0]
	if not ready_input:
		reference_canvas.show_image(data.reference)
		candidate_canvas.show_image(data.frame)
		reference_canvas.marks = record.marks.duplicate(true)
		candidate_canvas.marks = annotations.duplicate(true)
	ready_input = true
	pending_input = data.item.state == "pending"
	refresh_labels()
	refresh_controls()
	return true

func refresh_labels():
	marks.clear()
	for label in labels:
		var state := "не размечена"
		if annotations.has(label):
			state = "скрыта" if annotations[label] == null else "видима"
		var text: String = label + (" · опора" if label in anchors else "") + " · " + state
		var help: String = "Эталон: " + ("скрыта" if record.marks[label] == null else str(record.marks[label]))
		if label in anchors:
			help += " · независимая опора; не оценивается"
			if anchor_points_frozen:
				help += " · координаты зафиксированы"
		elif report.get("marks",{}).has(label):
			var entry: Dictionary = report.marks[label]
			var reason := mark_status(entry.get("status",""))
			if entry.get("status") == "ok":
				reason = "ош. %.3f" % float(entry.error)
				help += " · ошибка в долях длины базы опор"
				help += " · от прогноза по экрану X %+.1f%%, Y %+.1f%% базы (вправо, вниз)" % entry.offset_pct
			text += " · " + reason
			help += " · " + reason
		var i := marks.add_item(text)
		marks.set_item_metadata(i,label)
		marks.set_item_tooltip(i,help)
		if label == selected_label:
			marks.select(i)

func mark_status(value: String) -> String:
	return {"hidden":"скрыта, не оценивается","missing":"нет наблюдения","visibility_mismatch":"видимость различна, не оценивается","out_of_bounds":"прогноз вне рисунка"}.get(value,"не оценивается")

func all_anchor_points() -> bool:
	return anchors_frozen and anchors.size() >= 3 and anchors.all(func(label): return annotations.get(label) != null)

func refresh_controls():
	var selected := ready_input and selected_label in labels
	var reference_visible := selected and record.marks.get(selected_label) != null
	anchor_toggle.disabled = anchors_frozen or not reference_visible
	anchor_toggle.text = "Убрать из опор" if selected_label in anchors else "Выбрать опору"
	freeze_button.disabled = not ready_input or anchors_frozen or anchors.size() < 3 or anchors.size() > 8
	freeze_button.text = "Опоры зафиксированы (%d)" % anchors.size() if anchors_frozen else "Зафиксировать опоры (%d)" % anchors.size()
	freeze_points_button.disabled = not ready_input or anchor_points_frozen or not all_anchor_points()
	freeze_points_button.text = "Точки опор зафиксированы" if anchor_points_frozen else "Зафиксировать точки опор"
	var editable_mark := selected and anchors_frozen and ((selected_label in anchors) != anchor_points_frozen)
	for button in [visible_button,hidden_button,remove_button]:
		button.disabled = not editable_mark
	x.editable = editable_mark
	y.editable = editable_mark
	yaw.editable = ready_input
	yaw_confirm.disabled = not ready_input
	check_button.disabled = not (ready_input and anchors_frozen and anchor_points_frozen and yaw_confirm.button_pressed)
	patch_button.disabled = not (pending_input and selected and selected_label not in anchors and report.get("status") == "ok" and report.get("marks",{}).get(selected_label,{}).get("status") == "ok" and annotations.get(selected_label) != null and reference_visible)

func invalidate_report():
	report.clear()
	candidate_canvas.holdout_marks.clear()
	candidate_canvas.queue_redraw()
	hint.text = "Нет измерения · круг — наблюдение, крест — прогноз."
	hint.tooltip_text = hint.text
	refresh_labels()
	refresh_controls()

func select_mark(index: int):
	if index < 0 or index >= marks.item_count:
		return
	selected_label = marks.get_item_metadata(index)
	var point = annotations.get(selected_label)
	x.set_value_no_signal(point[0] if point != null else 0)
	y.set_value_no_signal(point[1] if point != null else 0)
	refresh_controls()

func toggle_anchor():
	if anchor_toggle.disabled:
		return
	if selected_label in anchors:
		anchors.erase(selected_label)
	elif anchors.size() < 8:
		anchors.append(selected_label)
	else:
		inform("Допустимо не более восьми независимых опор.")
		return
	invalidate_report()

func freeze_anchors():
	if freeze_button.disabled:
		return
	anchors_frozen = true
	invalidate_report()
	inform("Имена опор зафиксированы. Разметьте только их видимые точки в кандидате, затем зафиксируйте координаты.")

func freeze_anchor_points():
	if freeze_points_button.disabled:
		return
	anchor_points_frozen = true
	invalidate_report()
	inform("Координаты опор зафиксированы до закрытия окна. Теперь разметьте отличительные признаки.")

func save_visible():
	if visible_button.disabled:
		return
	record_point(Vector2(x.value,y.value))

func set_point(point: Vector2):
	if visible_button.disabled:
		inform("Эта метка сейчас не редактируется. Сначала зафиксируйте имена, затем точки независимых опор.")
		return
	x.set_value_no_signal(point.x)
	y.set_value_no_signal(point.y)
	record_point(point)

func record_point(point: Vector2):
	if visible_button.disabled:
		return
	if not point.is_finite() or not Rect2(Vector2.ZERO,Vector2(frame_size)).has_point(point):
		inform("Точка должна лежать внутри исходного рисунка кандидата.")
		return
	annotations[selected_label] = [point.x,point.y]
	after_annotation()

func save_hidden():
	if hidden_button.disabled:
		return
	annotations[selected_label] = null
	after_annotation()

func remove_mark():
	if remove_button.disabled:
		return
	annotations.erase(selected_label)
	after_annotation()

func after_annotation():
	candidate_canvas.marks = annotations.duplicate(true)
	invalidate_report()
	inform("Разметка изменена; повторите измерение после проверки угла и опор.")

func calculate():
	if not recheck_input() or check_button.disabled:
		return
	invalidate_report()
	var candidate := {"size":[frame_size.x,frame_size.y],"yaw":yaw.value,"marks":annotations.duplicate(true)}
	report = Alignment.compare(record,candidate,anchors.duplicate())
	if report.get("status") != "ok":
		var reason: String = {"invalid":"Некорректная разметка","angle_mismatch":"Ракурсы несопоставимы","insufficient":"Недостаточно видимых опор","degenerate":"Опоры слишком близки или вырождены","inconsistent":"Опоры не согласуются"}.get(report.get("status"),"Оценка неприменима")
		inform(reason + ". Геометрическая оценка не выставлена.")
		status.tooltip_text += " " + str({"invalid_records":"Проверьте размеры, углы и точки.","incompatible_yaw":"Разные стороны или разница поворота больше 15°.","not_enough_anchors":"Нужны минимум три независимые опоры.","anchor_missing_or_hidden":"Все опоры должны быть видимы в обоих рисунках.","anchor_baseline":"Расстояние между опорами недостаточно.","anchor_triangle":"Опоры лежат на одной линии или слишком близки к ней.","reflected_anchors":"Опоры имеют противоположную ориентацию; отражение запрещено.","anchor_fit":"Нестабильное совмещение.","anchor_residual":"Остаток совмещения превышает допустимый порог."}.get(report.get("reason",""),"Проверьте опоры."))
		if report.status == "angle_mismatch":
			var choice := Multiview.review_view(panel.book,role_key,yaw.value)
			hint.text = Multiview.review_reason(record.yaw,yaw.value)+" "+choice.note
			hint.tooltip_text = hint.text
		if report.has("anchor_rms"):
			hint.text = "Остаток опор RMS %.3f · максимум %.3f. Сходство не оценивается." % [report.anchor_rms,report.anchor_max]
			hint.tooltip_text = hint.text
		refresh_labels()
		return
	for label in report.marks:
		var entry: Dictionary = report.marks[label]
		if entry.get("status") == "ok" and label not in anchors:
			candidate_canvas.holdout_marks[label] = entry.duplicate(true)
	candidate_canvas.queue_redraw()
	var count: int = candidate_canvas.holdout_marks.size()
	inform("Измерено меток: %d · опоры RMS %.3f / макс. %.3f · это не оценка сходства." % [count,report.anchor_rms,report.anchor_max] if count > 0 else "Опоры совмещены, но нет измеримых отличительных меток. Свидетельства сходства нет.")
	hint.text = "База %.2f px · ошибка / база · круг — наблюдение, крест — прогноз." % report.basis_px
	hint.tooltip_text = hint.text + " Скрытые, отсутствующие или несовместимые метки не получают числа."
	refresh_labels()
	refresh_controls()

func open_patch():
	if not recheck_input() or patch_button.disabled:
		return null
	var row: Dictionary = report.marks[selected_label]
	var dialog = MarkPatchDialog.new(panel,result_id,slot,selected_ref,selected_label,row.observed,row.predicted)
	dialog.copied.connect(finish_patch)
	add_child(dialog)
	dialog.popup_centered(Vector2i(1050,615))
	return dialog

func finish_patch(id: String):
	panel.fill_results()
	for i in panel.results.item_count:
		if panel.results.get_item_metadata(i).id == id:
			panel.results.select(i)
			panel.show_result(i)
			break
	panel.message("Новая локальная копия на проверке. Исходник сохранён. Проверьте края, метку и сходство вручную.")
	hide()
