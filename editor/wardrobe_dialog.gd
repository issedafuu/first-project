extends AcceptDialog

const Kit = preload("res://editor/wardrobe.gd")
const Measure = preload("res://editor/wardrobe_scale.gd")
const ANSWERS = ["pending","ok","issue"]
signal assigned(kit: Dictionary, wear: Array)
signal reviewed
var panel
var role: Dictionary
var slot: int
var result: Dictionary
var picker: OptionButton
var restore: Button
var title_field: LineEdit
var pieces := ItemList.new()
var preview := TextureRect.new()
var kind: OptionButton
var side: OptionButton
var part_name: LineEdit
var detail: LineEdit
var state: OptionButton
var note: LineEdit
var status := Label.new()
var description: Label
var answer: OptionButton
var scale_button: Button
var items := []
var wear := []
var decisions := []
var current := -1

func _init(parent, person: Dictionary, number: int, candidate := {}):
	panel = parent
	role = person
	slot = number
	result = candidate
	var look: Dictionary = panel.book.find(role.key)
	title = "Гардероб · №%d · %s" % [slot,panel.label_for(look)]
	ok_button_text = "Закрыть"
	var body := VBoxContainer.new()
	add_child(body)
	var row = panel.line(body)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var left = panel.column(row,300)
	var right = panel.column(row)
	if result.is_empty():
		picker = OptionButton.new()
		title_field = LineEdit.new()
		kind = OptionButton.new()
		side = OptionButton.new()
		part_name = LineEdit.new()
		detail = LineEdit.new()
		state = OptionButton.new()
		note = LineEdit.new()
		panel.caption(left,"Комплекты этого облика")
		panel.menu(left,picker)
		picker.add_item("Новый комплект")
		var active := 0
		for kit in panel.book.data.get("wardrobe",[]):
			if kit.look_id == look.look_id:
				var index := picker.item_count
				picker.add_item(kit.title+" · "+kit.id.left(6))
				picker.set_item_metadata(index,kit)
				if kit.id == role.get("kit",{}).get("id"):
					active = index
		picker.item_selected.connect(load_kit)
		var last := Kit.last_outfit(panel.book.data.jobs,look.look_id)
		if last:
			restore = panel.host.action(left,"Как в прошлом задании",func():
				for index in range(1,picker.item_count):
					if picker.get_item_metadata(index).id == last.id:
						load_kit(index)
						wear = last.wear.duplicate(true)
						rebuild(0)
						inform("Восстановлены вещи из задания %s. Проверьте видимость в новом ракурсе." % last.job.left(6))
						break)
			restore.tooltip_text = "Заменить черновик. Сцена %s · задание %s" % [last.scene,last.job.left(6)]
		panel.field(left,title_field,"Название комплекта")
		title_field.max_length = 64
		panel.listing(left,pieces,80)
		var bar = panel.line(left)
		panel.host.action(bar,"+ Предмет",add_part)
		panel.host.action(bar,"Убрать",remove_part)
		panel.host.action(left,"Снять привязку к роли",func():
			assigned.emit({},[])
			hide())
		panel.caption(right,"Постоянные признаки · стороны по телу героя")
		var selectors = panel.line(right)
		options(selectors,kind,Kit.TYPES)
		options(selectors,side,Kit.SIDES)
		panel.field(right,part_name,"Предмет · например, часы")
		panel.field(right,detail,"Что сохранить · форма, материал, застёжка")
		part_name.max_length = 48
		detail.max_length = 200
		part_name.text_changed.connect(func(value): pieces.set_item_text(current,value if value else "Новый предмет"))
		var images = panel.line(right)
		panel.host.action(images,"Образец без лица…",func(): panel.pick(attach,false,self))
		panel.host.action(images,"Убрать образец",func():
			items[current].file = ""
			preview.texture = null)
		panel.picture(right,preview)
		panel.caption(right,"Только в этом кадре")
		var states = panel.line(right)
		options(states,state,Kit.STATES)
		state.size_flags_stretch_ratio = 0.6
		panel.field(states,note,"Состояние или видимая часть")
		note.max_length = 140
		panel.host.action(right,"Сохранить комплект и применить",commit)
		load_kit(active)
		inform("Изменения вещей сохраняются отдельно от старого комплекта. При выборе другого черновик сбросится.")
	else:
		description = Label.new()
		answer = OptionButton.new()
		title += " · "+role.kit.title
		items = role.kit.items
		wear = role.wear
		decisions = result.get("wardrobe_checks",{}).get(str(slot),{}).get("decisions",[]).duplicate()
		if decisions.is_empty():
			decisions.resize(items.size())
			decisions.fill("pending")
		panel.caption(left,"Проверьте каждый предмет")
		panel.listing(left,pieces)
		panel.picture(left,preview)
		panel.caption(right,"Кандидат · нажмите для увеличения")
		var frame := TextureRect.new()
		panel.picture(right,frame)
		panel.load_image(frame,result.file)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.custom_minimum_size.y = 68
		description.clip_text = true
		right.add_child(description)
		var bar = panel.line(right)
		options(bar,answer,["Не проверено","Соответствует","Нужно исправить"])
		answer.item_selected.connect(decide)
		panel.host.action(bar,"Следующий",func(): select_part((current+1)%items.size()))
		var controls = panel.line(right)
		scale_button = panel.host.action(controls,"Сравнить размер…",compare_size)
		panel.host.action(controls,"Сохранить проверку",commit)
		rebuild(0)
		inform("Проверьте сторону и видимость. Отмеченные ошибки войдут в задание «Исправление…».")
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(status)
	pieces.item_selected.connect(select_part)
	visibility_changed.connect(func():
		if not visible:
			queue_free())

func inform(text: String):
	status.text = text
	status.tooltip_text = text

func options(parent, menu: OptionButton, labels: Array):
	panel.menu(parent,menu)
	for label in labels:
		menu.add_item(label)

func load_kit(index: int):
	picker.select(index)
	current = -1
	if index == 0:
		items = []
		wear = []
		title_field.clear()
		add_part()
	else:
		var kit: Dictionary = picker.get_item_metadata(index)
		title_field.text = kit.title
		items = kit.items.duplicate(true)
		wear = role.wear.duplicate(true) if kit.id == role.get("kit",{}).get("id") else Kit.fresh_wear(kit)
		rebuild(0)

func store_part():
	if current < 0 or not result.is_empty():
		return
	items[current].merge({"type":kind.get_item_text(kind.selected),"side":side.get_item_text(side.selected),
		"name":part_name.text.strip_edges(),"detail":detail.text.strip_edges()},true)
	wear[current] = {"state":state.get_item_text(state.selected),"note":note.text.strip_edges()}

func add_part():
	if items.size() >= Kit.LIMIT:
		inform("В комплект помещается до %d предметов" % Kit.LIMIT)
		return
	store_part()
	items.append({"name":"","detail":"","file":"","type":Kit.TYPES[0],"side":Kit.SIDES[0]})
	wear.append({"state":Kit.STATES[0],"note":""})
	rebuild(items.size()-1)

func remove_part():
	items.remove_at(current)
	wear.remove_at(current)
	var previous := current
	current = -1
	if items.is_empty():
		add_part()
	else:
		rebuild(mini(previous,items.size()-1))

func attach(path: String):
	var ref: Dictionary = panel.book.attach(path,"Деталь")
	if ref.is_empty():
		inform(panel.book.error)
		return
	items[current].file = ref.file
	panel.load_image(preview,ref.file)

func label_at(i: int) -> String:
	var name_text: String = items[i].name
	if result.is_empty():
		return name_text if name_text else "Новый предмет"
	return ["○ ","✓ ","! "][ANSWERS.find(decisions[i])]+name_text+" · "+wear[i].state

func rebuild(index: int):
	pieces.clear()
	for i in items.size():
		pieces.add_item(label_at(i))
	current = -1
	select_part(index)

func select_part(i: int):
	store_part()
	current = i
	pieces.select(i)
	pieces.ensure_current_is_visible()
	var part: Dictionary = items[i]
	preview.texture = null
	if part.file and (result.is_empty() or Kit.visible_file(role,i)):
		panel.load_image(preview,part.file)
	if not result.is_empty():
		scale_button.disabled = wear[i].state != "Виден"
		scale_button.tooltip_text = "Для полностью видимой вещи в двух рисунках с одинаковым комплектом"
		description.text = Kit.directions(role,i)
		description.tooltip_text = description.text
		answer.set_item_text(1,{"Скрыт":"Скрыт как задано","Снят":"Отсутствует как задано"}.get(wear[i].state,"Соответствует"))
		answer.select(ANSWERS.find(decisions[i]))
		return
	kind.select(Kit.TYPES.find(part.type))
	side.select(Kit.SIDES.find(part.side))
	part_name.text = part.name
	detail.text = part.detail
	state.select(Kit.STATES.find(wear[i].state))
	note.text = wear[i].note

func compare_size():
	if scale_button.disabled:
		return null
	var options := Measure.alternatives(panel.book.data,result,role.kit.id,current)
	if options.is_empty():
		inform("Нужен ещё один рисунок с тем же комплектом и полностью видимой вещью.")
		return null
	if not panel.book.intact(result.file):
		inform("Верните исходный файл текущего кадра.")
		return null
	var frame := Image.load_from_file(panel.book.folder.path_join(result.file))
	if not frame or frame.is_empty():
		inform("Невозможно открыть текущий кадр.")
		return null
	var dialog := Measure.new(panel,role,slot,current,frame,options)
	dialog.requested.connect(func(patch):
		var id: String = panel.book.resize_accessory(result.id,slot,patch)
		if not id:
			dialog.readout.text = panel.book.error
			return
		dialog.hide()
		hide()
		panel.fill_results()
		panel.message("Создана отдельная копия. Проверьте ткань, лица и вещи заново."))
	add_child(dialog)
	dialog.popup_centered(Vector2i(960,550))
	return dialog

func decide(i: int):
	decisions[current] = ANSWERS[i]
	pieces.set_item_text(current,label_at(current))

func commit():
	if not result.is_empty():
		if not panel.book.confirm_kit(result.id,slot,decisions):
			inform(panel.book.error)
			return
		reviewed.emit()
	else:
		store_part()
		for i in wear.size():
			if wear[i].state == "Частично виден" and not wear[i].note:
				select_part(i)
				inform("Укажите видимую часть предмета")
				return
		var kit: Dictionary = panel.book.add_kit(role.key,title_field.text.strip_edges(),items)
		if kit.is_empty():
			inform(panel.book.error)
			return
		assigned.emit(kit,wear.duplicate(true))
	hide()
