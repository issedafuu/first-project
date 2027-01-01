extends AcceptDialog

const Proof = preload("res://editor/ink_proof.gd")
const NAMES := ["Ближний край","Лицо или жест","Дальний план"]
const COLORS := [Color("ffbb55"),Color("57edd2"),Color("bfacff")]

# Reuse zoom, pan, clipping and the texture transform of the point probe.
class Sheet extends "res://editor/face_canvas.gd":
	var keys := Proof.ROLES
	var boxes := {}
	var active := "near"
	var anchor := Vector2.ZERO
	var drawing := false
	var preview := Rect2()

	func _draw():
		super()
		if not artwork:
			return
		var place := placement()
		var dims := artwork.get_size()
		for i in keys.size():
			var key: String = keys[i]
			var rect := Rect2()
			if drawing and active == key:
				rect = preview
			elif boxes.has(key):
				var r: Array = boxes[key]
				rect = Rect2(r[0],r[1],r[2]-r[0],r[3]-r[1])
			if not rect.has_area():
				continue
			rect = Rect2(place*(rect.position*dims),rect.size*dims*place.x.x)
			draw_rect(rect,Color.BLACK,false,4)
			draw_rect(rect,COLORS[i],false,2 if active == key else 1)
			draw_rect(Rect2(rect.position,Vector2(18,19)),COLORS[i])
			draw_string(ThemeDB.fallback_font,rect.position+Vector2(4,15),str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color.BLACK)

	func _gui_input(event):
		if not artwork:
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if read_only:
				return
			var uv: Vector2 = (placement().affine_inverse()*event.position)/artwork.get_size()
			if event.pressed:
				if Rect2(0,0,1,1).has_point(uv):
					anchor = uv
					drawing = true
					preview = Rect2()
			elif drawing:
				drawing = false
				var limit := uv.clamp(Vector2.ZERO,Vector2.ONE)
				var start := anchor.min(limit)
				var end := anchor.max(limit)
				if start.x < end.x and start.y < end.y:
					boxes[active] = [start.x,start.y,end.x,end.y]
					changed.emit()
			queue_redraw()
		elif drawing and event is InputEventMouseMotion:
			var uv: Vector2 = (placement().affine_inverse()*event.position)/artwork.get_size()
			preview = Rect2(anchor,uv.clamp(Vector2.ZERO,Vector2.ONE)-anchor).abs()
			queue_redraw()
		elif not drawing:
			super(event)

var samples := false
var names := NAMES
var help := Label.new()
var sheet := Sheet.new()
var rows := []
var notes := Label.new()
var erase := Button.new()
var worker := Thread.new()
var page: Image
var pending := false
var plan: int
var exposure: int
var stats := {}

func _init(panel, image: Image, saved: Dictionary, ink: Dictionary, readonly: bool, heading: String, local_samples := false):
	samples = local_samples
	if samples:
		names = Proof.PATCH_LABELS
		sheet.keys = Proof.PATCHES
		sheet.active = sheet.keys.front()
	title = ("Штрих лица · " if samples else "Почерк по планам · ")+heading
	plan = int(ink.plan)
	exposure = int(ink.get("exposure",0))
	ok_button_text = "Закрыть" if readonly else "Применить области"
	if not readonly:
		add_cancel_button("Отмена")
	visibility_changed.connect(func():
		if not visible:
			queue_free())
	var body := VBoxContainer.new()
	add_child(body)
	var top = panel.line(body)
	var roles := OptionButton.new()
	for i in names.size():
		roles.add_item("%d · %s" % [i+1,names[i]])
	roles.item_selected.connect(select_role)
	top.add_child(roles)
	erase.text = "Убрать область"
	erase.visible = not readonly
	erase.pressed.connect(clear_active)
	top.add_child(erase)
	var fit := Button.new()
	fit.text = "Вписать"
	fit.pressed.connect(sheet.fit)
	top.add_child(fit)
	help.text = "Колесо — масштаб, правая кнопка — сдвиг."
	if not readonly:
		help.text = "Протяните рамку. "+help.text+" Даль можно пропустить."
	if samples:
		help.text = ("Протяните рамку. " if not readonly else "")+Proof.PATCH_HELP[0]
	body.add_child(help)
	var row = panel.line(body)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_child(sheet)
	sheet.read_only = readonly
	sheet.boxes = saved.duplicate(true)
	sheet.show_image(image,[])
	sheet.changed.connect(refresh)
	var side = panel.column(row,300)
	for i in names.size():
		var label := Label.new()
		label.modulate = COLORS[i]
		label.add_theme_font_size_override("font_size",15)
		side.add_child(label)
		rows.append(label)
	notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes.add_theme_font_size_override("font_size",14)
	side.add_child(notes)
	refresh(image)

func select_role(index: int):
	sheet.drawing = false
	sheet.active = sheet.keys[index]
	if samples:
		help.text = Proof.PATCH_HELP[index]
	erase.disabled = not sheet.boxes.has(sheet.active)
	sheet.queue_redraw()

func clear_active():
	if not sheet.read_only:
		sheet.boxes.erase(sheet.active)
		sheet.queue_redraw()
		refresh()

# At most one outstanding copy. Rapid edits coalesce to the latest selection.
static func compute(image: Image, cached: Image, regions: Dictionary, local_samples: bool) -> Array:
	if local_samples:
		var frame := cached if cached else image.duplicate() as Image
		if not cached:
			frame.clear_mipmaps()
			frame.convert(Image.FORMAT_RGBA8)
		return [frame,Proof.patches(frame,regions)]
	var copy := cached if cached else Proof.page_copy(image)
	return [copy,Proof.planes(copy,regions)]

func refresh(image: Image = null):
	erase.disabled = not sheet.boxes.has(sheet.active)
	notes.text = "Замер…"
	for i in rows.size():
		rows[i].text = "%d · %s\n%s" % [i+1,names[i],"…" if sheet.boxes.has(sheet.keys[i]) else "—"]
	if worker.is_started():
		pending = true
		return
	pending = false
	if worker.start(compute.bind(image,page,sheet.boxes.duplicate(true),samples)) != OK:
		notes.text = "Замер недоступен. Закройте и заново откройте окно."
		return
	set_process(true)

func _process(_delta):
	if not worker.is_started() or worker.is_alive():
		return
	var result: Array = worker.wait_to_finish()
	page = result[0]
	set_process(false)
	if pending:
		refresh()
		return
	stats = result[1]
	for i in rows.size():
		var key: String = sheet.keys[i]
		if not sheet.boxes.has(key):
			continue
		if samples:
			rows[i].text = "%d · %s\n%s" % [i+1,names[i],Proof.patch_feedback(key,stats.get(key,{}))]
			continue
		var text := "Мало данных. Расширьте рамку."
		if stats.has(key):
			text = "Тушь %.1f%% · границы %.1f%%" % [stats[key].black,stats[key].edges]
		rows[i].text = "%d · %s\n%s" % [i+1,names[i],text]
	if samples:
		var warnings := Proof.patch_warnings(stats)
		notes.text = "\n".join(warnings) if warnings else "Сверьте глаза и линию носа вручную. Невидимые места пропускайте."
		return
	var hints := Proof.plane_hints(stats,plan,exposure)
	if not stats.has("far") or stats.size() < 2:
		notes.text = "Сравнение пропущено. Даль отмечайте, только если она видна."
	elif plan >= 2 and not stats.has("focus"):
		notes.text = "На крупном плане и в детали сравниваем фон только с лицом или жестом."
	else:
		notes.text = "\n".join(hints) if hints else "Сверьте рисунок вручную. Доля границ показывает частоту резких перепадов тона."

func _exit_tree():
	if worker.is_started():
		worker.wait_to_finish()
