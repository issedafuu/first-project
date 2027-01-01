extends AcceptDialog

const Ink = preload("res://editor/ink.gd")
const Proof = preload("res://editor/ink_proof.gd")

var panel
var entry: Dictionary
var job: Dictionary
var controls := []
var metrics := []
var advice := Label.new()
var worker := Thread.new()
var error := Label.new()
var probes := {}
var guide_probes := {}
var frame: Image
var measure_button: Button
var plane_button: Button
var regions := {}
var patches := {}
var patch_button: Button

func _init(owner_panel, candidate: Dictionary):
	panel = owner_panel
	entry = candidate
	job = panel.current_job()
	var label_text: String = Ink.Style.definition.title if job.style_preset == Ink.Style.ID else Ink.TITLE
	title = "%s · v%d · %s" % [label_text,job.ink.version,Ink.PLANS[int(job.ink.plan)]]
	title += " · "+Ink.LIGHT_LABELS[int(job.ink.get("exposure",0))]
	dialog_hide_on_ok = false
	var pending: bool = entry.state == "pending"
	ok_button_text = "Сохранить сверку" if pending else "Закрыть"
	if pending:
		add_cancel_button("Отмена")
	confirmed.connect(commit)
	visibility_changed.connect(func():
		if not visible:
			queue_free())
	var body := VBoxContainer.new()
	add_child(body)
	var columns = panel.line(body)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var files: Array = panel.book.data.ink_editions[int(job.ink.version)-1].duplicate()
	files.insert(1,entry.file)
	var pictures := []
	for i in files.size():
		var col = panel.column(columns)
		panel.caption(col,["Пространство","Кандидат","Перо","Диалог"][i])
		var sample := TextureRect.new()
		panel.picture(col,sample)
		sample.custom_minimum_size.y = 235
		var status := Label.new()
		status.text = "Замер…"
		status.add_theme_font_size_override("font_size",13)
		col.add_child(status)
		metrics.append(status)
		panel.load_image(sample,files[i])
		if sample.texture:
			pictures.append(sample.texture.get_image())
	advice.custom_minimum_size.x = 780
	advice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(advice)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation",10)
	body.add_child(grid)
	var saved: Array = entry.get("ink_check",{}).get("marks",[])
	for i in Ink.CHECKS.size():
		var label := Label.new()
		label.text = Ink.CHECKS[i]
		label.add_theme_font_size_override("font_size",14)
		grid.add_child(label)
		var menu := OptionButton.new()
		menu.add_item("Сверить…")
		menu.add_item("Совпадает")
		menu.add_item("Исправить")
		if i >= 2:
			menu.add_item("Не видно")
		if saved:
			menu.select(Ink.VALUES.find(saved[i]))
		menu.disabled = not pending
		grid.add_child(menu)
		controls.append(menu)
	error.custom_minimum_size.x = 780
	error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	error.modulate = Color("efbd83")
	body.add_child(error)
	if pictures.size() != files.size():
		error.text = "Один из рисунков недоступен. Восстановите точную копию."
		get_ok_button().disabled = pending
		for label in metrics:
			label.text = "—"
		return
	frame = pictures[1]
	regions = entry.get("ink_check",{}).get("regions",{}).duplicate(true)
	probes = entry.get("ink_check",{}).get("probes",{}).duplicate(true)
	guide_probes = entry.get("ink_check",{}).get("guide_probes",{}).duplicate(true)
	measure_button = add_button("Свет и поза · %d" % probes.size(),true,"probe")
	plane_button = add_button("Планы · %d" % regions.size(),true,"planes")
	if job.style_preset == Ink.Style.ID:
		patches = entry.get("ink_check",{}).get("patches",{}).duplicate(true)
		patch_button = add_button("Штрих лица · %d" % patches.size(),true,"patches")
	custom_action.connect(func(action):
		if action == "patches":
			open_planes(true)
		elif action == "planes":
			open_planes()
		elif action == "probe":
			open_probe())
	advice.text = "Подсказки по тону и резкости. Нажмите на рисунок для увеличения."
	if worker.start(compute.bind(pictures)) != OK:
		advice.text = "Замер недоступен. Сверьте рисунок вручную."

func open_planes(local_samples := false):
	var window := preload("res://editor/ink_planes.gd").new(panel,frame,patches if local_samples else regions,job.ink,entry.state != "pending",title,local_samples)
	add_child(window)
	window.confirmed.connect(func():
		if entry.state != "pending":
			return
		if local_samples:
			patches = window.sheet.boxes.duplicate(true)
			patch_button.text = "Штрих лица · %d" % patches.size()
		else:
			regions = window.sheet.boxes.duplicate(true)
			plane_button.text = "Планы · %d" % regions.size())
	window.popup_centered(Vector2i(984,552))
	return window

func open_probe():
	var eyes := {}
	var guide := ""
	for ref in job.files:
		if ref.get("reference_role") == "ink_light":
			guide = ref.file
			eyes = ref.get("eyes",{})
	var probe := Ink.Probe.new(panel,frame,probes,entry.state != "pending",guide,guide_probes,eyes)
	add_child(probe)
	probe.confirmed.connect(func():
		probes = probe.points.duplicate(true)
		guide_probes = probe.guide_points.duplicate(true)
		measure_button.text = "Свет и поза · %d" % probes.size())
	probe.popup_centered(Vector2i(984,552))
	return probe

static func compute(images: Array) -> Array:
	return images.map(Proof.measure)

func display(values: Array):
	for i in values.size():
		metrics[i].text = Proof.describe(values[i])
	var hints := Proof.hints(values[1],values[0],values[2],int(job.ink.get("exposure",0)),int(job.ink.plan))
	if job.style_preset == Ink.Style.ID and hints.is_empty():
		advice.text = "Сверьте веко, щёку и волосы с «Пером», профиль и разные лица с «Диалогом». Нажмите на рисунок для увеличения."
		return
	advice.text = " ".join(hints) if hints else "Сверьте рисунок вручную. В «Планах» можно сравнить участки внутри кадра."

func _process(_delta):
	if worker.is_started() and not worker.is_alive():
		display(worker.wait_to_finish())
		set_process(false)

func _exit_tree():
	if worker.is_started():
		worker.wait_to_finish()

func commit():
	if entry.state == "pending":
		var marks := controls.map(func(menu): return Ink.VALUES[menu.selected])
		if not panel.book.confirm_ink(entry.id,marks,probes,guide_probes,regions,patches):
			error.text = panel.book.error
			return
		panel.fill_results()
		for i in panel.results.item_count:
			if panel.results.get_item_metadata(i).id == entry.id:
				panel.show_result(i)
				break
		panel.message("Сверка записана. Отмеченные исправления войдут в повторное задание." if "fix" in marks else "Сверка рисовки записана для этого кадра.")
	hide()
