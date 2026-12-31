extends AcceptDialog

const SurfaceMap = preload("res://editor/skin.gd")
const SurfaceDialog = preload("res://editor/skin_dialog.gd")
const Face = preload("res://editor/face.gd")
var panel
var result_id := ""
var ref := {}
var image: Image
var canvas := preload("res://editor/face_canvas.gd").new()
var display := Control.new()
var original: Texture2D
var head := {}
var opacity: HSlider
var roles: OptionButton
var hint := Label.new()
var approve: Button
var reuse: Button
var target: Button
var method: OptionButton
var keep_mouth: CheckBox
var notes: LineEdit
var marks_ok := false
var slot := 0
var surface_button: Button
var skin_map := {}

func _init(owner_panel, source: Dictionary, result := ""):
	panel = owner_panel
	result_id = result
	title = "Сверка с закреплённым портретом" if result else "Закрепить лицо в новой версии"
	ok_button_text = "Закрыть"
	var body := VBoxContainer.new()
	add_child(body)
	var bar = panel.line(body)
	if result:
		roles = OptionButton.new()
		panel.menu(bar,roles)
		roles.item_selected.connect(select_role)
	panel.host.action(bar,"Вписать",canvas.fit)
	panel.host.action(bar,"Стереть метки",clear_marks)
	surface_button = panel.host.action(bar,"Фактура кожи…" if result else "Карта кожи…",open_surface)
	panel.host.label_at(body,"Метки слева направо по экрану — оба зрачка, затем низ подбородка. Колесо — зум, ПКМ — сдвиг.")
	var row = panel.line(body)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(canvas)
	canvas.changed.connect(refresh)
	display.clip_contents = true
	display.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	display.size_flags_vertical = Control.SIZE_EXPAND_FILL
	display.custom_minimum_size = Vector2(365,270)
	display.draw.connect(draw_comparison)
	row.add_child(display)
	if result:
		opacity = HSlider.new()
		notes = LineEdit.new()
		var blend = panel.line(body)
		panel.host.action(blend,"Эталон",func(): opacity.value = 0)
		opacity.value = 50
		opacity.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opacity.value_changed.connect(func(_value): display.queue_redraw())
		blend.add_child(opacity)
		panel.host.action(blend,"Кадр",func(): opacity.value = 100)
		keep_mouth = CheckBox.new()
		keep_mouth.text = "Оставить рот из кадра"
		keep_mouth.tooltip_text = "При переносе лица ограничить область снизу. После переноса проверьте границу у носа."
		blend.add_child(keep_mouth)
		panel.field(body,notes,"Что поправить у этого героя · например, вернуть форму переносицы")
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(hint)
	var actions = panel.line(body)
	approve = panel.host.action(actions,"Сходство подтверждаю" if result else "Закрепить в черновике",confirm)
	if result:
		reuse = panel.host.action(actions,"Перенести лицо в копию",imprint)
		reuse.tooltip_text = "Для одинакового ракурса, света и мимики. Получится новый вариант на проверку."
		target = panel.host.action(actions,"Внести замечание",correction)
		method = OptionButton.new()
		for value in ["По меткам","Другой ракурс","Лицо скрыто"]:
			method.add_item(value)
		method.item_selected.connect(func(_i): refresh())
		actions.add_child(method)
		var job: Dictionary = panel.book.job_by_id(source.job)
		var first := -1
		for i in job.cast.size():
			var role: Dictionary = job.cast[i]
			if role.has("face"):
				var done: bool = source.get("checks",{}).has(str(i+1))
				if not done and first < 0:
					first = roles.item_count
				roles.add_item(("✓  " if done else "")+"№%d · %s · %s · v%d" % [i+1,role.name,role.look,role.look_revision],i+1)
		roles.select(maxi(0,first))
		select_role(roles.selected)
	else:
		ref = source.duplicate()
		image = Image.load_from_file(panel.book.folder.path_join(ref.file))
		if panel.face.get("ref") == ref:
			skin_map = panel.face.get("skin",{}).duplicate(true)
		canvas.show_image(image,panel.face.marks if panel.face.get("ref") == ref else [])
		refresh()
	visibility_changed.connect(func():
		if not visible:
			queue_free())

func inform(text: String):
	hint.text = text
	hint.tooltip_text = text

func select_role(index: int):
	slot = roles.get_item_id(index)
	var pair: Dictionary = panel.book.face_input(result_id,slot)
	head = {}
	original = null
	notes.clear()
	method.select(0)
	keep_mouth.button_pressed = false
	if pair.is_empty():
		surface_button.disabled = true
		approve.disabled = true
		reuse.disabled = true
		keep_mouth.disabled = true
		target.disabled = true
		method.disabled = true
		canvas.artwork = null
		canvas.queue_redraw()
		display.queue_redraw()
		inform(panel.book.error)
		return
	target.disabled = false
	method.disabled = false
	head = pair.face
	original = ImageTexture.create_from_image(pair.portrait)
	image = pair.frame
	var proof: Dictionary = pair.item.get("checks",{}).get(str(slot),{})
	method.select(["matched","manual","hidden"].find(proof.get("status","matched")))
	var points: Array = proof.get("marks",[])
	if points.is_empty() and pair.item.get("slot") == slot and pair.item.has("marks"):
		points = pair.item.marks
	canvas.show_image(image,points)
	opacity.value = 50
	refresh()

func clear_marks():
	canvas.marks.clear()
	canvas.drag = -1
	canvas.queue_redraw()
	refresh()

func refresh():
	display.queue_redraw()
	if not canvas.artwork:
		return
	marks_ok = Face.valid_marks(Face.record(image,canvas.marks))
	var manual := method != null and method.selected != 0
	if result_id:
		surface_button.disabled = head.get("skin",{}).get("zones",{}).is_empty() or method.selected == 2
		surface_button.tooltip_text = "Для переноса разметьте видимые участки в карте кожи эталона."
	else:
		surface_button.disabled = not marks_ok
	approve.disabled = not (marks_ok or manual)
	if reuse:
		reuse.disabled = not marks_ok or manual
		keep_mouth.disabled = reuse.disabled
	if manual and method.selected == 1:
		inform("Сравните профиль или частично видимое лицо вручную. Проверьте нос, челюсть и возраст.")
		approve.text = "Сверено вручную"
		return
	if manual:
		inform("Подтвердите, только если лицо скрыто, например герой стоит спиной.")
		approve.text = "Подтвердить скрытое лицо"
		return
	if result_id:
		approve.text = "Сходство подтверждаю"
	if canvas.marks.size() < 3:
		inform(["1 / 3   Зрачок слева на рисунке","2 / 3   Зрачок справа на рисунке","3 / 3   Нижняя точка подбородка"][canvas.marks.size()])
	elif not marks_ok:
		inform("Проверьте порядок и расстояние между метками. Для профиля используйте ручное сравнение.")
	elif result_id:
		var difference := Face.chin(canvas.marks)-Face.chin(head.marks)
		inform("Глаза совмещены. Сдвиг подбородка в расстояниях между глазами   X %+.2f   Y %+.2f. Сравните контуры ползунком." % [difference.x,difference.y])
	else:
		inform("Справа портрет для генерации. Проверьте, что в рамке только одно лицо.")

func display_texture(texture: Texture2D, marks: Array, alpha: float):
	var zoom := minf(display.size.x/3.0,display.size.y/3.5)
	var view := Transform2D(Vector2.RIGHT*zoom,Vector2.DOWN*zoom,display.size*Vector2(0.5,0.42))
	display.draw_set_transform_matrix(view*Face.basis(marks).affine_inverse())
	display.draw_texture(texture,Vector2.ZERO,Color(1,1,1,alpha))
	display.draw_set_transform_matrix(Transform2D.IDENTITY)

func draw_comparison():
	display.draw_rect(Rect2(Vector2.ZERO,display.size),Color("101520"))
	if original:
		display_texture(original,head.marks,1.0)
		if marks_ok and canvas.artwork and method.selected == 0:
			display_texture(canvas.artwork,canvas.marks,opacity.value/100.0)
	elif marks_ok and not result_id:
		var rect := Face.crop_rect(image,Face.record(image,canvas.marks))
		var scale_factor := minf(display.size.x/rect.size.x,display.size.y/rect.size.y)
		var dims := Vector2(rect.size)*scale_factor
		display.draw_texture_rect_region(canvas.artwork,Rect2((display.size-dims)/2,dims),rect)

func confirm():
	if approve.disabled:
		return
	if not result_id:
		panel.face = Face.record(image,canvas.marks)
		panel.face.ref = ref
		if not skin_map.is_empty():
			panel.face.skin = skin_map.duplicate(true)
		panel.draw_refs()
		panel.message("Лицо закреплено в черновике. Утвердите новую версию для сохранения.")
		hide()
		return
	if not panel.book.confirm_face(result_id,slot,canvas.marks,["matched","manual","hidden"][method.selected]):
		inform(panel.book.error)
		return
	finish(result_id,"Решение по герою сохранено. Проверьте остальных перед приёмкой.")

func imprint():
	if reuse.disabled:
		return
	var id: String = panel.book.imprint_face(result_id,slot,canvas.marks,keep_mouth.button_pressed)
	if id:
		finish(id,"Новая копия на проверке. Проверьте края, освещение и выражение. Оригинал сохранён.")
	else:
		inform(panel.book.error)

func finish(id: String, text: String):
	var draft: String = panel.notes.text
	var reviewed: Dictionary = panel.reviewed_slots.duplicate()
	panel.fill_results()
	for i in panel.results.item_count:
		if panel.results.get_item_metadata(i).id == id:
			panel.results.select(i)
			panel.show_result(i)
			break
	if id == result_id:
		panel.notes.text = draft
		panel.reviewed_slots.merge(reviewed)
		panel.update_review_controls()
	panel.message(text)
	hide()

func correction():
	var problem := notes.text.strip_edges()
	if not problem:
		inform("Опишите, что именно изменить в лице.")
		return
	var job: Dictionary = panel.book.data.jobs[panel.jobs.selected]
	var file: String = job.cast[slot-1].face
	for f in job.files:
		if f.slot == slot and f.file == file:
			var text := "Исправь только лицо №%d по портрету %s. %s. Сохрани остальных героев, позу, фон, свет и кадрирование." % [slot,f.name,problem]
			panel.notes.text = (panel.notes.text+" "+text).strip_edges()
			panel.message("Замечание добавлено. Нажмите «Исправление…» для нового задания с прежними эталонами.")
			hide()
			return

func open_surface():
	if surface_button.disabled:
		return null
	var dialog
	if result_id:
		var pair: Dictionary = panel.book.face_input(result_id,slot)
		if pair.is_empty():
			inform(panel.book.error)
			return null
		dialog = SurfaceDialog.new(panel,SurfaceDialog.Purpose.PATCH,head,pair.portrait,{},{"slot":slot,"id":result_id,"frame":image,"marks":canvas.marks if marks_ok else [],"turn":pair.role.get("turn",SurfaceMap.compose(head,SurfaceMap.pose(0)))})
		dialog.copied.connect(func(id): finish(id,"Фактура перенесена в копию. Сверьте результат перед приёмкой."))
	else:
		var draft := Face.record(image,canvas.marks)
		draft.skin = skin_map
		dialog = SurfaceDialog.new(panel,SurfaceDialog.Purpose.SETUP,draft,image,skin_map.get("shape",SurfaceMap.pose(35)))
		dialog.applied.connect(func(value):
			skin_map = value
			inform("Карта готова. Нажмите «Закрепить в черновике» и утвердите версию."))
	add_child(dialog)
	dialog.popup_centered(Vector2i(956,530))
	return dialog
