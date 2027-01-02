extends AcceptDialog

const Model = preload("res://editor/blocking.gd")
const Renderer = preload("res://editor/blocking_render.gd")
const Brief = preload("res://editor/brief.gd")
const FRAMING_KEYS = ["orbit","elevation","roll","fov","distance","aim_x","aim_y","aim_z"]
const PRIMARY_LIGHT = ["azimuth","altitude","power"]
var master_view := {}
var return_view_button: Button
var eye_button: Button
var following_eyes := false
var panel
var scene: String
var state: Dictionary
var selected := 0
var preview := TextureRect.new()
var info := Label.new()
var status := ""
var hover_position := Vector2(-1,-1)
var actor_list := OptionButton.new()
var binding := OptionButton.new()
var palette := OptionButton.new()
var poses := OptionButton.new()
var sets := OptionButton.new()
var sliders := {}
var numbers := {}
var previous := {}
var undo: Button
var pending := false
var settle := Timer.new()
var worker := Thread.new()
const Volume = preload("res://editor/volume.gd")
var relief := CheckBox.new()
var fabrics := OptionButton.new()
var garments := OptionButton.new()
var volume_mode := OptionButton.new()
var light_phase := HSlider.new()
var phase_box := VBoxContainer.new()
var phase_label: Label
var other_light := {}
var showing_a := false
var swap_button: Button
var sample: Volume
var revision := 0
var geometry := {}

func _init(parent):
	panel = parent
	scene = panel.host.doc.selected
	state = panel.book.data.get("stages",{}).get(scene,Model.fresh()).duplicate(true)
	title = "3D-площадка   /   "+panel.host.doc.caption(scene)
	ok_button_text = "Закрыть без сохранения"
	visibility_changed.connect(func():
		if not visible:
			queue_free())
	var body := VBoxContainer.new()
	add_child(body)
	var row = panel.line(body)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left = panel.column(row,576)
	var top = panel.line(left)
	options(top,sets,Model.SETS)
	panel.host.action(top,"Применить шаблон",func(): apply_set(sets.selected))
	var borrow = panel.host.action(top,"Из карточки…",choose_stage)
	borrow.disabled = saved_scenes().is_empty()
	borrow.tooltip_text = "Скопировать сохранённую 3D-постановку другой карточки этого проекта"
	undo = panel.host.action(top,"Вернуть",restore)
	preview.custom_minimum_size = Vector2(576,324)
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview.mouse_filter = Control.MOUSE_FILTER_STOP
	preview.mouse_default_cursor_shape = Control.CURSOR_MOVE
	preview.gui_input.connect(orbit)
	preview.mouse_exited.connect(end_inspection)
	left.add_child(preview)
	panel.host.label_at(left,"ЛКМ — поворот камеры    ·    Колесо — приближение")
	var frame = panel.line(left)
	panel.host.action(frame,"Общий план",wide)
	panel.host.action(frame,"Лицо",focus.bind(false))
	eye_button = panel.host.action(frame,"Глаза",toggle_eyes)
	eye_button.toggle_mode = true
	eye_button.tooltip_text = "Совместить глаза и удерживать их в кадре при правке фигуры. Нажмите ещё раз или измените камеру, чтобы отпустить."
	panel.host.action(frame,"¾",face_angle.bind(45.0))
	panel.host.action(frame,"Профиль",face_angle.bind(90.0))
	return_view_button = panel.host.action(frame,"Вернуть ракурс",return_view)
	return_view_button.tooltip_text = "Восстановить камеру, которая была до первого крупного плана"
	var actors = panel.line(left)
	panel.menu(actors,actor_list)
	actor_list.item_selected.connect(select_actor)
	panel.host.action(actors,"+ Фигура",add_actor)
	panel.host.action(actors,"Убрать",remove_actor)
	var right = panel.column(row)
	var names := ["Без паспорта"]
	for look in panel.book.data.looks:
		names.append(panel.label_for(look))
	options(right,binding,names)
	binding.item_selected.connect(bind_look)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.custom_minimum_size.x = 345
	right.add_child(tabs)
	var figure = page(tabs,"Фигура")
	options(figure,palette,Model.COLORS)
	palette.item_selected.connect(change_color)
	options(figure,poses,Model.POSES)
	poses.item_selected.connect(set_pose)
	var joints = page(tabs,"Суставы")
	for key in Model.BODY:
		control(figure if key in ["x","z","height","turn","bend","head","nod"] else joints,key,Model.BODY[key])
	var face = page(tabs,"Лицо")
	var hint: Label = panel.host.label_at(face,"Только форма манекена; сверяйте с паспортом.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for key in Model.FACE:
		control(face,key,Model.FACE[key])
	panel.host.action(face,"Взять форму этого облика",reuse_face)
	panel.host.action(face,"Сбросить форму",reset_face)
	var fabric = page(tabs,"Ткань")
	options(fabric,fabrics,Model.FABRICS)
	fabrics.item_selected.connect(set_fabric)
	options(fabric,garments,Model.GARMENTS)
	garments.item_selected.connect(set_garment)
	for key in Model.CUT:
		control(fabric,key,Model.CUT[key])
	panel.host.action(fabric,"Показать натяжение",display_mode.bind(4))
	panel.host.action(fabric,"Вернуться к свету",display_mode.bind(1))
	var fabric_hint: Label = panel.host.label_at(fabric,"Синий — сжатие, красный — растяжение вдоль кроя. Серый — вне сетки. Наведите мышь для замера. Крой на схеме уточняйте по гардеробу.")
	fabric_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var camera = page(tabs,"Камера")
	for key in FRAMING_KEYS:
		control(camera,key,Model.VIEW[key])
	light_controls(page(tabs,"Свет"))
	var actions = panel.line(body)
	panel.host.action(actions,"Сохранить постановку",save_stage)
	panel.host.action(actions,"Экспорт PNG…",choose_folder)
	panel.host.action(actions,"Сохранить и добавить в задание",send)
	info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(info)
	add_child(settle)
	settle.one_shot = true
	settle.timeout.connect(func(): pending = true)
	recover_phase()
	sync()
	message("Сохраняется одна постановка на карточку. В задание попадут PNG и привязанные облики.")

func light_controls(light):
	relief.text = "Излом света · рельеф и глубина"
	relief.tooltip_text = "Скулы и веки, контактные тени, штрих в сжатой ткани и дальние планы. Для новых заданий тушью."
	light.add_child(relief)
	relief.toggled.connect(toggle_relief)
	var modes = panel.line(light)
	panel.host.label_at(modes,"Просмотр и PNG")
	options(modes,volume_mode,Volume.MODES)
	volume_mode.item_selected.connect(func(_i): request_preview())
	var help: Label = panel.host.label_at(light,"«Тон и тени» · наведите на кадр")
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var compare = panel.line(light)
	var pin: Button = panel.host.action(compare,"Запомнить A",remember_light)
	pin.tooltip_text = "Оставить копию света для сравнения до смены постановки. В проект попадёт только свет с экрана."
	swap_button = panel.host.action(compare,"Свет B → A",swap_light)
	swap_button.tooltip_text = "Переключать варианты освещения при той же камере, позе и форме. Правки сохраняются в видимом варианте."
	swap_button.disabled = true
	var scenarios := HFlowContainer.new()
	light.add_child(scenarios)
	for i in Model.SCENARIOS.size():
		panel.host.action(scenarios,Model.SCENARIOS[i],set_scenario.bind(i))
	var sources := TabContainer.new()
	light.add_child(sources)
	var first = panel.column(sources)
	first.name = "I и пол"
	var second = panel.column(sources)
	second.name = "II"
	var single = panel.column(sources)
	single.name = "Один источник"
	for key in PRIMARY_LIGHT:
		control(first,key,Model.VIEW[key],true)
	for key in ["radius","bounce","ambient"]:
		control(first,key,Model.LIGHT[key],true)
	panel.caption(second,"Яркость 0 выключает источник")
	for key in ["azimuth2","altitude2","power2","radius2"]:
		control(second,key,Model.LIGHT[key],true)
	panel.host.action(single,"Сбросить свет",reset_light)
	for i in Volume.LIGHTS.size():
		panel.host.action(single,Volume.LIGHTS[i],set_key.bind(i))
	light.add_child(phase_box)
	phase_label = panel.host.label_at(phase_box,"")
	light_phase.max_value = 1.0
	light_phase.step = .01
	light_phase.tooltip_text = "Переместите фары вручную. Сохранится освещение выбранного момента."
	light_phase.value_changed.connect(func(value): set_scenario(2,value))
	phase_box.add_child(light_phase)
	phase_box.hide()

func message(value: String):
	status = value
	preview.tooltip_text = ""
	info.text = value
	info.tooltip_text = value

func options(parent, menu: OptionButton, labels: Array):
	panel.menu(parent,menu)
	for text in labels:
		menu.add_item(text)

func page(tabs, text: String):
	var scroll := ScrollContainer.new()
	scroll.name = text
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(scroll)
	return panel.column(scroll)

func control(parent, key: String, spec: Array,compact := false):
	var row = panel.line(parent)
	var caption: Label = panel.host.label_at(row,spec[0])
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	numbers[key] = panel.host.label_at(row,"")
	var slider := HSlider.new()
	slider.min_value = spec[1]
	slider.max_value = spec[2]
	slider.step = spec[3]
	slider.value_changed.connect(change.bind(key))
	sliders[key] = slider
	if compact:
		caption.custom_minimum_size.x = 143
		caption.size_flags_horizontal = Control.SIZE_FILL
		numbers[key].custom_minimum_size.x = 44
		numbers[key].horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(slider)
		row.move_child(slider,1)
	else:
		parent.add_child(slider)

func set_control(key: String,value: float):
	sliders[key].set_value_no_signal(value)
	numbers[key].text = str(snappedf(value,.01))

func sync_lights():
	for key in PRIMARY_LIGHT:
		set_control(key,state.view[key])
	for key in Model.LIGHT:
		set_control(key,state.get("light",{}).get(key,Model.LIGHT[key][4]))

func sync():
	sync_lights()
	relief.set_pressed_no_signal(state.get("relief",false))
	eye_button.set_pressed_no_signal(following_eyes)
	sets.select(state.set_id)
	undo.disabled = previous.is_empty()
	return_view_button.disabled = master_view.is_empty()
	actor_list.clear()
	for i in state.actors.size():
		var a: Dictionary = state.actors[i]
		var name_text: String = panel.book.find(a.key).get("name","Манекен")
		actor_list.add_item("%d · %s · %s" % [i+1,Model.COLORS[int(a.color)],name_text])
	actor_list.select(selected)
	var current: Dictionary = state.actors[selected]
	binding.select(0)
	for i in panel.book.data.looks.size():
		if Brief.key(panel.book.data.looks[i]) == current.key:
			binding.select(i+1)
	palette.select(current.color)
	poses.select(current.pose)
	sliders.stride.editable = current.pose != 2
	fabrics.select(current.get("fabric",{}).get("material",0))
	garments.disabled = not current.has("fabric")
	garments.select(current.get("fabric",{}).get("garment",0))
	for key in sliders:
		if key in PRIMARY_LIGHT or key in Model.LIGHT:
			continue
		if key in Model.CUT:
			sliders[key].editable = current.has("fabric")
			set_control(key,current.get("fabric",{}).get(key,Model.CUT[key][4]))
			continue
		var value = Model.face_value(current,key) if key in Model.FACE else (state.view[key] if key in Model.VIEW else current[key])
		set_control(key,value)
	request_preview()

func change(value: float, key: String):
	var target: Dictionary = state.view if key in Model.VIEW else state.actors[selected]
	if key in Model.LIGHT:
		target = state.get_or_add("light",Model.defaults(Model.LIGHT))
		volume_mode.select(1)
	if key in Model.LIGHT or key in PRIMARY_LIGHT:
		phase_box.hide()
	if key in Model.CUT:
		if not target.has("fabric"):
			return
		target = target.fabric
	if key in Model.FACE:
		target = target.get_or_add("face",Model.defaults(Model.FACE))
	target[key] = value
	if key in FRAMING_KEYS:
		following_eyes = false
		eye_button.set_pressed_no_signal(false)
	elif following_eyes and (key in Model.FACE or key in ["height","x","z","turn","bend","head","nod","stride"]):
		refresh_eyes()
		sync()
		return
	numbers[key].text = str(snappedf(value,0.01))
	request_preview()

func toggle_relief(enabled: bool):
	if enabled:
		state["relief"] = true
	else:
		state.erase("relief")
	relief.set_pressed_no_signal(enabled)
	display_mode(1)

func set_garment(i: int):
	var actor: Dictionary = state.actors[selected]
	if not actor.has("fabric"):
		return
	if i:
		actor.fabric.garment = i
	else:
		actor.fabric.erase("garment")
	sync()

func set_fabric(i: int):
	var actor: Dictionary = state.actors[selected]
	if i == 0:
		actor.erase("fabric")
	else:
		actor.get_or_add("fabric",Model.fabric_settings(i)).material = i
	if volume_mode.selected == 4 and i == 0:
		volume_mode.select(1)
	sync()

func display_mode(i: int):
	volume_mode.select(i)
	request_preview()

func set_key(i: int):
	var key: Array = Volume.KEYS[i]
	state.view.merge({"azimuth":key[0],"altitude":key[1],"power":key[2]},true)
	reset_extras()

func reset_light():
	for key in PRIMARY_LIGHT:
		state.view[key] = Model.VIEW[key][4]
	reset_extras()

func reset_extras():
	state.erase("light")
	phase_box.hide()
	sync_lights()
	display_mode(1)

func show_phase(phase: float):
	phase_box.visible = phase >= 0
	if not phase_box.visible:
		return
	light_phase.set_value_no_signal(phase)
	phase_label.text = "Проезд фар · вручную · %d%%" % roundi(light_phase.value*100)

func set_scenario(i: int,phase := .5):
	show_phase(clampf(phase,0,1) if i == 2 else -1.0)
	Model.set_light(state,i,light_phase.value if i == 2 else .5)
	sync_lights()
	display_mode(1)

# Recover the scrubber only when the stored lamps match a complete stop.
# Project files contain the actual lights, never the transient comparison UI.
func recover_phase():
	phase_box.hide()
	if not state.has("light"):
		return
	var current := Model.light_snapshot(state)
	var candidate := {"view":{}}
	for step in 101:
		Model.set_light(candidate,2,step*.01)
		if candidate.light.azimuth2 != current.azimuth2:
			continue
		var rig := Model.light_snapshot(candidate)
		if rig.keys().all(func(k): return is_equal_approx(rig[k],current[k])):
			show_phase(step*.01)
			return

# Store only the lamps. Moving a joint or changing the camera while comparing
# must affect both variants, and neither one belongs to the stage's undo slot.
func light_variant() -> Dictionary:
	var saved := {"primary":{}}
	for key in PRIMARY_LIGHT:
		saved.primary[key] = state.view[key]
	if state.has("light"):
		saved.light = state.light.duplicate()
	if phase_box.visible:
		saved.phase = light_phase.value
	return saved

func remember_light():
	other_light = light_variant()
	showing_a = false
	swap_button.text = "Свет B → A"
	swap_button.disabled = false
	message("Свет A запомнен. Измените свет B и переключайте варианты без смены камеры.")

func swap_light():
	if other_light.is_empty():
		return
	var selected_light := other_light
	other_light = light_variant()
	showing_a = not showing_a
	swap_button.text = "Свет A → B" if showing_a else "Свет B → A"
	state.view.merge(selected_light.primary,true)
	if selected_light.has("light"):
		state.light = selected_light.light
	else:
		state.erase("light")
	show_phase(selected_light.get("phase",-1.0))
	sync_lights()
	display_mode(1)
	message("Показан свет %s. При сохранении в постановку попадёт этот вариант." % ("A" if showing_a else "B"))

func clear_comparison():
	if not other_light.is_empty():
		message("При смене постановки сравнение света сброшено.")
	other_light.clear()
	showing_a = false
	swap_button.text = "Свет B → A"
	swap_button.disabled = true
	phase_box.hide()

func end_inspection():
	hover_position = Vector2(-1,-1)
	message(status)

func inspect_preview():
	if not sample or hover_position.x < 0:
		return
	var dims := Vector2(sample.width,sample.height)
	var factor := minf(preview.size.x/dims.x,preview.size.y/dims.y)
	if factor > 0:
		var point := (hover_position-preview.size*.5)/factor+dims*.5
		var detail := sample.inspect(Vector2i(point.floor()),volume_mode.selected == 4)
		info.text = detail if detail else status
		preview.tooltip_text = detail
		info.tooltip_text = info.text

func orbit(event):
	if event is InputEventMouseMotion and not event.button_mask:
		hover_position = event.position
		inspect_preview()
		return
	var view: Dictionary = state.view
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		view.orbit = wrapf(view.orbit-event.relative.x*0.4,-180,180)
		view.elevation = clampf(view.elevation+event.relative.y*0.4,-90,90)
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		view.distance = clampf(view.distance*(0.9 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1),0.35,12)
	else:
		return
	hover_position = event.position
	following_eyes = false
	sync()

func select_actor(i: int):
	following_eyes = false
	selected = i
	sync()

func apply_set(i: int):
	clear_comparison()
	master_view.clear()
	previous = state
	state = Model.preset(i)
	select_actor(0)

func saved_scenes() -> Dictionary:
	var sources := {}
	for id in panel.book.data.get("stages",{}):
		if id != scene and panel.host.doc.nodes.has(id):
			sources[id] = panel.host.doc.nodes[id]
	return sources

func choose_stage():
	var picker = preload("res://editor/navigator.gd").new(saved_scenes())
	picker.title = "Взять копию 3D-постановки"
	picker.ok_button_text = "Взять копию"
	picker.category.hide()
	picker.note.hide()
	picker.locate.connect(copy_stage)
	add_child(picker)
	picker.popup_centered(Vector2i(780,440))
	return picker

func copy_stage(id: String):
	if not saved_scenes().has(id):
		return
	clear_comparison()
	master_view.clear()
	previous = state
	state = panel.book.data.stages[id].duplicate(true)
	recover_phase()
	select_actor(0)
	message("Копия из «"+panel.host.doc.caption(id)+"». Сохраните изменения для текущей карточки.")

func restore():
	if not previous.is_empty():
		clear_comparison()
		master_view.clear()
		state = previous
		previous = {}
		recover_phase()
		select_actor(0)

func wide():
	following_eyes = false
	master_view.clear()
	var original := Model.defaults(Model.VIEW)
	for key in FRAMING_KEYS:
		state.view[key] = original[key]
	sync()

func return_view():
	if not master_view.is_empty():
		following_eyes = false
		state.view.merge(master_view,true)
		master_view.clear()
		sync()

func toggle_eyes():
	if eye_button.button_pressed:
		focus(true)
	else:
		following_eyes = false

func refresh_eyes():
	if following_eyes:
		Model.focus(state,selected,true)

func remember_view():
	if master_view.is_empty():
		for key in FRAMING_KEYS:
			master_view[key] = state.view[key]

func focus(eyes: bool):
	remember_view()
	following_eyes = eyes
	Model.focus(state,selected,eyes)
	sync()

func face_angle(angle: float):
	remember_view()
	following_eyes = false
	Model.focus(state,selected,false,angle)
	sync()

func reset_face():
	state.actors[selected].erase("face")
	refresh_eyes()
	sync()

# Reuse only from exactly the same approved look revision. In case of
# competing authored shapes, never select one silently.
func reuse_face() -> bool:
	var current: Dictionary = state.actors[selected]
	if current.key.is_empty():
		message("Привяжите утверждённый облик, чтобы найти его форму")
		return false
	var variants := []
	for saved: Dictionary in panel.book.data.get("stages",{}).values():
		for other: Dictionary in saved.actors:
			if other.key == current.key and other.has("face") and not variants.has(other.face):
				variants.append(other.face)
	if variants.size() != 1:
		message("Нет сохранённой формы этого облика" if variants.is_empty() else "Найдены разные формы этого облика; возьмите копию нужной карточки")
		return false
	current.face = variants[0].duplicate(true)
	refresh_eyes()
	sync()
	message("Форма скопирована из сохранённой фигуры того же облика")
	return true

func add_actor():
	if state.actors.size() >= Model.MAX_ACTORS:
		message("В кадре уже шесть фигур")
		return
	var colors := []
	var xs := []
	for a in state.actors:
		colors.append(int(a.color))
		xs.append(a.x)
	var actor := Model.actor(state.actors.size())
	for i in Model.MAX_ACTORS:
		if i not in colors:
			actor.color = i
			break
	for i in Model.MAX_ACTORS:
		var x = Model.actor(i).x
		if x not in xs:
			actor.x = x
			break
	state.actors.append(actor)
	select_actor(state.actors.size()-1)

func remove_actor():
	if state.actors.size() == 1:
		message("Оставьте хотя бы одну фигуру")
		return
	previous = state.duplicate(true)
	state.actors.remove_at(selected)
	select_actor(maxi(0,selected-1))

func bind_look(i: int):
	var current: Dictionary = state.actors[selected]
	var next := Brief.key(panel.book.data.looks[i-1]) if i else ""
	if not current.key.is_empty() and current.key != next and current.has("face"):
		current.erase("face")
		message("Облик изменён: форма манекена сброшена")
	current.key = next
	refresh_eyes()
	sync()

func change_color(i: int):
	for a in state.actors:
		if a.color == i:
			a.color = state.actors[selected].color
			break
	state.actors[selected].color = i
	sync()

func set_pose(i: int):
	Model.pose(state.actors[selected],i)
	refresh_eyes()
	sync()

# One render at a time. Dragging only replaces the pending snapshot.
static func draw_preview(snapshot: Dictionary, size_px: int, display: int, cache := {}, serial := 0) -> Dictionary:
	# The solver and head mesh are independent of the light and camera.
	# Keep only the previous pose, and copy the outer table before mutation.
	var meshes := {}
	if cache.get("desk") == (snapshot.set_id == 2) and cache.get("actors") == snapshot.actors and cache.get("relief") == snapshot.get("relief",false):
		meshes = cache.panels.duplicate()
	var volume := Volume.new()
	var image := volume.study(snapshot,size_px,display,meshes) if display else volume.render(snapshot,size_px,meshes)
	return {"image":image,"sample":volume if display in [1,4] else null,"serial":serial,
		"cache":{"desk":snapshot.set_id == 2,"actors":snapshot.actors.duplicate(true),"relief":snapshot.get("relief",false),"panels":volume.panels}}

func install(result: Dictionary):
	geometry = result.cache
	# A second pass at final quality may already be queued. Only a change
	# of pose, light, view or mode invalidates the first preview.
	if result.serial != revision:
		return
	preview.texture = ImageTexture.create_from_image(result.image)
	sample = result.get("sample")
	inspect_preview()

func request_preview():
	revision += 1
	sample = null
	message(status)
	pending = true
	if is_inside_tree():
		settle.start(0.18)

func _process(_delta):
	if worker.is_started():
		if worker.is_alive():
			return
		install(worker.wait_to_finish())
	if pending and visible:
		pending = false
		var size_px := 640 if settle.is_stopped() else 320
		var task := draw_preview.bind(state.duplicate(true),size_px,volume_mode.selected,geometry,revision)
		if worker.start(task) != OK:
			install(task.call())

func _exit_tree():
	if worker.is_started():
		worker.wait_to_finish()

func save_stage() -> bool:
	var next: Dictionary = panel.book.data.duplicate(true)
	next.get_or_add("stages",{})[scene] = state.duplicate(true)
	if not panel.book.save(next):
		message(panel.book.error)
		return false
	message("Постановка сохранена для этой карточки")
	return true

func choose_folder():
	var dialog := FileDialog.new()
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	dialog.title = "Папка для PNG 1280 × 720"
	dialog.dir_selected.connect(export_png)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered(Vector2i(760,460))

func export_png(folder: String, display := -1) -> String:
	var path := folder.path_join("Stage-"+Brief.uid().left(12)+".png")
	if not DirAccess.dir_exists_absolute(folder) or FileAccess.file_exists(path) or draw_preview(state,1280,volume_mode.selected if display < 0 else display,geometry).image.save_png(path) != OK:
		message("Не удалось записать PNG. Выберите другую папку.")
		return ""
	message("Кадр сохранён   "+path)
	return path

func send():
	if not save_stage():
		return
	var path := export_png("user://",0)
	if not path:
		return
	var ref: Dictionary = panel.book.attach(path,"Композиция")
	DirAccess.remove_absolute(path)
	if ref.is_empty():
		message(panel.book.error)
		return
	if panel.book.data.get("ink_active",0):
		var pass_result := draw_preview(state,640,1,geometry)
		var guide: Dictionary = panel.book.save_image(pass_result.image)
		if guide.is_empty():
			message(panel.book.error)
			return
		ref.light_guide = guide.file
		if state.get("relief",false):
			var visible_eyes: Dictionary = pass_result.sample.visible_eyes()
			if visible_eyes:
				ref.eyes = visible_eyes
	panel.receive_stage(ref,state)
	hide()
