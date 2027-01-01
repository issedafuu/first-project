extends AcceptDialog

const Multiview = preload("res://editor/multiview.gd")
const P = preload("res://editor/pocherk.gd")
const Maps = preload("res://editor/pocherk_book.gd")
const Canvas = preload("res://editor/face_canvas.gd")
const Store = preload("res://storage.gd")
const Session = preload("res://editor/pocherk_session.gd")
const Portable = preload("res://editor/pocherk_portable.gd")
const STATUS = {"outside_owner":"За пределами области владельца","displaced":"Совпадение далеко от прогноза","occluded":"Не видно (перекрыта)","out_of_frame":"За кадром (отмечено)","expected_missing":"Ожидалась, но не нарисована","unknown":"Видимость неизвестна","removed":"Снята (отмечено)","unverified":"Нет обратного совпадения","inconsistent":"Обратный поиск не совпал","section":"По краям","outside":"За границами кадра","size":"Нужна ручная сверка размера","texture":"Нет контрастного образца","weak":"Слабое совпадение","ambiguous":"Несколько совпадений","limit":"На границе поиска","anchors":"Проверьте опоры","hidden":"Другой комплект или вещь скрыта","suggested":"Подсказка","manual":"Вручную"}
var panel
var standalone := false
var shared_frame := false
var owner_hint := Label.new()
var expression := CheckBox.new()
var role: Dictionary
var slot: int
var result: Dictionary
var target: Image
var source: Image
var entry: Dictionary
var choices := OptionButton.new()
var left := Canvas.new()
var right := Canvas.new()
var status := Label.new()
var readout := Label.new()
var list := OptionButton.new()
var add_note: Button
var scan: Button
var records := {}
var anchors := []
var serial := 0
var worker := Thread.new()
var groups := []
var pairs := {}
var group_picker := OptionButton.new()
var skip: Button
var visibility_picker := OptionButton.new()
const VISIBILITY_CHOICES = ["","occluded","out_of_frame","expected_missing","removed","unknown"]
var current := 0
var angle_info: Label
var angle_detail := ""
var review_button: Button
var review_view := {}
var observed_known: CheckBox
var observed_angle: SpinBox
var angular_notes := []
var regions := {}
var owner_button: Button
var owner_apply: Button
var owner_cancel: Button
var owner_clear: Button
var owner_note_groups := {}

func _init(parent, who: Dictionary, number: int, item: Dictionary, image: Image, entries: Array, independent := false, cast_size := 1):
	shared_frame = not independent and cast_size > 1
	standalone=independent
	panel=parent
	role=who
	slot=number
	result=item
	target=image
	title="Почерк · сравнение"
	if not standalone:
		title+=" · №%d · %s" % [slot,panel.label_for(panel.book.find(role.key))]
	ok_button_text="Закрыть"
	var body := VBoxContainer.new()
	add_child(body)
	var bar = panel.line(body)
	panel.menu(bar,choices)
	for record in entries:
		var desc: String = record.title
		if not standalone:
			desc+=" · "+record.id.left(6)
		if not standalone and record.source:
			desc+=" · герой №%d" % record.slot
		choices.add_item(desc)
		choices.set_item_metadata(choices.item_count-1,record)
	choices.item_selected.connect(select_map)
	if standalone:
		if panel.demo_points:
			panel.host.action(bar,"Показать пример",demo)
	else:
		panel.host.action(bar,"Экспорт карты…",func(): panel.pick(export_map,true,self))
	var session := MenuButton.new()
	session.text="Сверка"
	bar.add_child(session)
	var menu := session.get_popup()
	for label in ["Сохранить разметку…","Открыть разметку…","Скопировать отчёт"]:
		menu.add_item(label)
	menu.id_pressed.connect(func(id):
		if id==2:
			copy_report()
		else:
			pick_session(id==0))
	panel.menu(bar,group_picker)
	group_picker.item_selected.connect(select_group)
	panel.host.action(bar,"Сбросить опору",clear_anchors)
	var angle_row = panel.line(body)
	angle_info=Label.new()
	angle_info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	angle_info.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	angle_row.add_child(angle_info)
	observed_known=CheckBox.new()
	observed_known.text="Наблюдаемый поворот"
	observed_known.tooltip_text="Отметьте фактический угол на готовом рисунке, не угол задания. Нос вправо по экрану: +. Нос влево: −. Наблюдаемый угол сохраняется с этой парой рисунков."
	angle_row.add_child(observed_known)
	observed_angle=SpinBox.new()
	observed_angle.min_value=-90
	observed_angle.max_value=90
	observed_angle.step=0.0
	observed_angle.custom_arrow_step=0.5
	observed_angle.suffix="°"
	observed_angle.editable=false
	observed_angle.tooltip_text=observed_known.tooltip_text
	angle_row.add_child(observed_angle)
	observed_known.toggled.connect(func(on):
		observed_angle.editable=on
		angle_changed())
	observed_angle.value_changed.connect(func(_value):
		if observed_known.button_pressed:
			angle_changed())
	var owner_row = panel.line(body)
	owner_button=panel.host.action(owner_row,"Область опоры…",begin_region)
	owner_button.tooltip_text="Ограничьте поиск выделенной частью нужного героя на втором рисунке. Область не устанавливается автоматически."
	owner_apply=panel.host.action(owner_row,"Применить",apply_region)
	owner_cancel=panel.host.action(owner_row,"Отмена",cancel_region)
	owner_clear=panel.host.action(owner_row,"Очистить область",clear_region)
	review_button=panel.host.action(owner_row,"Эталон",open_review_view)
	review_button.visible=false
	owner_hint.visible=shared_frame
	owner_hint.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	owner_hint.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	owner_row.add_child(owner_hint)
	expression.text="Мимика"
	expression.tooltip_text="Отметьте намеренное изменение выражения. Длина останется в отчёте без предложения исправить пропорцию."
	owner_row.add_child(expression)
	expression.toggled.connect(mark_expression)
	var row = panel.line(body)
	row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	for canvas in [left,right]:
		canvas.measure_mode=true
		row.add_child(canvas)
	left.read_only=true
	right.show_image(target,[])
	right.changed.connect(marked)
	right.owner_changed.connect(region_drafted)
	var controls = panel.line(body)
	panel.menu(controls,list)
	list.item_selected.connect(show_line)
	scan=panel.host.action(controls,"Найти детали",scan_all)
	panel.host.action(controls,"Вручную",manual)
	skip=panel.host.action(controls,"Не видно",toggle_hidden)
	skip.tooltip_text="Исключить закрытую деталь из поиска и измерений этого рисунка"
	skip.hide() # legacy API; the explicit observation selector replaces the button.
	controls.add_child(visibility_picker)
	for value in VISIBILITY_CHOICES:
		visibility_picker.add_item("Сверять" if value=="" else STATUS[value])
	visibility_picker.tooltip_text="Ручное наблюдение этой детали на готовом рисунке, не результат поиска."
	visibility_picker.item_selected.connect(func(index): set_visibility(VISIBILITY_CHOICES[index]))
	add_note=panel.host.action(controls,"В замечания",correction)
	add_note.visible=not standalone
	for label in [status,readout]:
		label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		body.add_child(label)
	select_map(0)
	visibility_changed.connect(func():
		if not visible:
			serial+=1
			queue_free())

func inform(value: String):
	readout.text=value
	readout.tooltip_text=value

func select_map(index: int):
	cancel_scan()
	choices.select(index)
	entry=choices.get_item_metadata(index)
	refresh_angle_info()
	list.clear()
	group_picker.clear()
	groups=P.frames(entry.map)
	angular_notes.clear()
	pairs={}
	regions={}
	right.end_owner_edit()
	right.set_owner_region([])
	anchors=[]
	records={}
	source=null
	left.artwork=null
	left.queue_redraw()
	right.marks=[]
	right.guide=[]
	right.drag=-1
	right.read_only=true
	right.queue_redraw()
	scan.disabled=true
	update_region_controls()
	if standalone:
		source=panel.original_image
	elif Maps.intact(panel.book,entry):
		source=Image.load_from_file(panel.book.folder.path_join(entry.file))
	if not source:
		scan.disabled=true
		skip.disabled=true
		visibility_picker.disabled=true
		status.text=""
		inform("Источник изменился. Верните исходный файл карты.")
		return
	left.show_image(source,[])
	for frame in groups:
		group_picker.add_item(frame.anchor)
	group_picker.visible=groups.size()>1
	for line in entry.map.guides:
		list.add_item(line.name)
	var first:=0
	for i in list.item_count:
		if active(i):
			first=i
			break
	show_line(first)


func needs_owner(n: int) -> bool:
	return shared_frame and not regions.has(n)

func role_scope() -> String:
	if standalone:
		return ""
	return JSON.stringify([result.get("job",""),result.id,slot,role.key,role.get("kit",{}).get("id",""),entry.id]).sha256_text()

func update_region_controls():
	if shared_frame:
		var action := "Обведите только этого героя для поиска и замечаний." if needs_owner(current) else "Сверьте сторону и принадлежность детали вручную."
		owner_hint.text="№%d · %s" % [slot,action]
		owner_hint.tooltip_text=owner_hint.text
	var editing: bool=right.owner_editing
	owner_button.visible=not editing
	owner_button.disabled=source==null
	owner_button.text="Область опоры ✓" if regions.has(current) else "Область опоры…"
	owner_apply.visible=editing
	owner_apply.disabled=not editing or not P.valid_region(right.owner_draft,target.get_size())
	owner_cancel.visible=editing
	owner_clear.visible=editing or regions.has(current)
	owner_clear.text="Сброс контура" if editing else "Очистить область"

func region_drafted():
	update_region_controls()

func begin_region():
	if not source or right.owner_editing:
		return
	cancel_scan()
	right.begin_owner_edit()
	expression.hide()
	visibility_picker.disabled=true
	scan.disabled=true
	add_note.disabled=true
	update_region_controls()
	inform("Справа обведите 3–8 вершинами выпуклую область нужного героя. Не включайте соседнего героя или перекрывающие предметы.")

func cancel_region():
	right.end_owner_edit()
	scan.disabled=not has_active_anchors()
	show_line(list.selected)

func apply_region():
	if not right.owner_editing or not P.valid_region(right.owner_draft,target.get_size()):
		inform("Нужен выпуклый многоугольник из 3–8 разных точек в пределах рисунка.")
		return
	var polygon: Array=right.owner_draft.duplicate(true)
	right.end_owner_edit()
	set_region(polygon)

func clear_region():
	if not source:
		return
	if right.owner_editing:
		right.clear_owner_draft()
	else:
		set_region([])

func set_region(polygon: Array):
	if not source or (not polygon.is_empty() and not P.valid_region(polygon,target.get_size())):
		return
	var previous: Array=regions.get(current,[])
	if previous==polygon:
		show_line(list.selected)
		return
	if polygon.is_empty():
		regions.erase(current)
	else:
		regions[current]=polygon.duplicate(true)
	if pairs.has(current) and not P.region_segment(polygon,pairs[current]):
		pairs.erase(current)
	for i in list.item_count:
		if group_id(i)==current and not Session.is_visibility(records.get(i,{}).get("status")):
			records.erase(i)
	cancel_scan()
	# Prior generated recommendations may refer to a now-excluded region.
	# Keep author text and prevent subsequent angular rollback of stale snapshots.
	angular_notes.clear()
	show_line(list.selected)
	if owner_note_groups.has(current):
		inform("Область изменена. Проверьте прежние замечания по этой опоре вручную; текст не изменён.")
	else:
		inform("Область изменена. Измерения этой опоры сброшены; повторите поиск.")

func select_group(index: int):
	var first: int = -1
	for i in list.item_count:
		if group_id(i)==index:
			if first<0:
				first=i
			if active(i):
				first=i
				break
	if first>=0:
		show_line(first)

func group_id(i: int) -> int:
	return P.frame_index(entry.map.guides[i])

func observed_yaw():
	return observed_angle.value if observed_known.button_pressed else null

func source_yaw():
	return entry.get("angle",{}).get("yaw")

func face_compatibility() -> String:
	return Portable.compatibility(source_yaw(),observed_yaw())

func angle_excluded(i:int) -> bool:
	return i>=0 and i<list.item_count and entry.map.guides[i].kind=="Лицо" and not Portable.face_compatible(source_yaw(),observed_yaw())

func refresh_angle_info():
	var observed=observed_yaw()
	var observed_text: String="%+.1f°" % observed if observed!=null else "не указан"
	if standalone:
		var angle:Dictionary=entry.get("angle",{})
		var source_label: String="Ракурс эталона не записан"
		if angle.get("yaw")!=null:
			source_label=("Эталон %+.1f°" if angle.get("kind")=="reference" else "Наблюдаемый поворот эталона %+.1f°") % angle.yaw
		angle_info.text="%s · наблюдаем: %s" % [source_label,observed_text]
	else:
		var requested=Maps.requested_yaw(role)
		angle_info.text="%s · запрошен: %s · наблюдаем: %s" % [Maps.angle_label(entry), "%+.1f°" % requested if requested!=null else "не указан", observed_text]
	angle_info.tooltip_text=angle_info.text+" · Наблюдаемый угол сохраняется в разметке сверки."
	match face_compatibility():
		"incompatible":
			angle_info.text+=" · лицо исключено"
			angle_info.tooltip_text+=" Ракурсы лица несовместимы; меры других групп остаются доступными."
		"unverified":
			angle_info.text+=" · ракурс не подтверждён"
			angle_info.tooltip_text+=" Сходство ракурсов требует ручной проверки."
	angle_detail=Multiview.review_reason(source_yaw(),observed)
	review_view={}
	if not standalone and observed!=null:
		var choice:=Multiview.review_view(panel.book,role.key,observed)
		review_view=choice.view
		angle_detail=(angle_detail+" "+choice.note).strip_edges()
	review_button.visible=not review_view.is_empty()
	if review_button.visible:
		review_button.text="Эталон %+.1f°" % review_view.yaw
		review_button.tooltip_text="Открыть рисунок этой версии облика отдельно. Карта и разметка останутся прежними."
	angle_info.tooltip_text+=" "+angle_detail

func open_review_view():
	if standalone or review_view.is_empty():
		return
	if not panel.book.multiview_view_intact(review_view):
		refresh_angle_info()
		inform("Эталон недоступен. "+angle_detail)
		return
	var image:=Image.load_from_file(panel.book.folder.path_join(review_view.ref.file))
	if image and not image.is_empty():
		panel.enlarge(ImageTexture.create_from_image(image),self)

func active(i: int) -> bool:
	return source!=null and i>=0 and i<list.item_count and not angle_excluded(i) and (standalone or Maps.enabled(entry,entry.map.guides[i],role,observed_yaw(),false))

# Only a matching role and kit may carry wardrobe observations, even if the
# item was intentionally removed or hidden in the brief. Missing is actionable
# only for an expected, active detail.
func visibility_allowed(i:int) -> bool:
	if not source or i<0 or i>=list.item_count:
		return false
	if active(i):
		return true
	if angle_excluded(i):
		return standalone or Maps.owns(entry,entry.map.guides[i],role)
	if standalone:
		return false
	var line: Dictionary=entry.map.guides[i]
	var piece:=int(line.get("piece",0))-1
	return line.kind=="Вещь" and role.key==entry.key and role.get("kit",{}).get("id")==entry.kit and piece>=0 and piece<role.get("wear",[]).size()

func intended_visibility(i:int) -> String:
	if standalone or i<0 or i>=list.item_count or entry.map.guides[i].kind!="Вещь" or not visibility_allowed(i):
		return ""
	return " · по заданию: "+str(role.wear[int(entry.map.guides[i].piece)-1].state)

func angle_changed():
	refresh_angle_info()
	if not source:
		return
	cancel_scan()
	# The author may correct the observed angle. Face measurements and
	# automatic hints established under the previous declaration are stale;
	# other groups and independently annotated anchor positions remain.
	for i in list.item_count:
		if entry.map.guides[i].kind=="Лицо":
			records.erase(i)
	# A complete, byte-for-byte unchanged notes snapshot is the only safe
	# automatic rollback. Otherwise keep the author's text and flag it for
	# inspection; never remove a matching substring from an edited note.
	var had_edited := false
	for i in range(angular_notes.size()-1,-1,-1):
		var snapshot: Dictionary=angular_notes[i]
		if not standalone and panel.current_result().get("id")==result.id and panel.notes.text==snapshot.after:
			panel.notes.text=snapshot.before
		else:
			had_edited=true
			break
	angular_notes.clear()
	show_line(list.selected)
	if had_edited:
		inform("Угол уточнён. Проверьте прежние замечания о лице вручную.")

func cancel_scan():
	serial+=1
	scan.disabled=not has_active_anchors()
	add_note.disabled=true

func has_active_anchors() -> bool:
	for i in list.item_count:
		if active(i) and pairs.has(group_id(i)) and not needs_owner(group_id(i)):
			return true
	return false

func clear_anchors():
	if not source:
		return
	pairs.erase(current)
	for i in list.item_count:
		if group_id(i)==current and not Session.is_visibility(records.get(i,{}).get("status")):
			records.erase(i)
	cancel_scan()
	show_line(list.selected)

func marked():
	if not source or right.owner_editing:
		return
	if anchors.is_empty():
		if right.marks.size()==2:
			if not P.segment(right.marks,target.get_size(),12.0):
				inform("Раздвиньте точки ориентира минимум на 12 пикселей.")
				return
			if not P.region_segment(regions.get(current,[]),right.marks):
				show_line(list.selected)
				inform("Обе точки опоры должны лежать в отмеченной области владельца.")
				return
			cancel_scan()
			pairs[current]=right.marks.duplicate(true)
			scan.disabled=not has_active_anchors()
			show_line(list.selected)
		return
	var i := list.selected
	if not active(i) or right.read_only:
		return
	cancel_scan()
	if right.marks.size()==4 and P.segment(right.marks.slice(2),target.get_size()):
		if not P.region_segment(regions.get(current,[]),right.marks.slice(2)):
			records.erase(i)
			show_line(i)
			inform("Края детали должны лежать в области владельца.")
			return
		var expressive:bool=records.get(i,{}).get("expression",false)
		records[i]={"status":"manual","points":right.marks.slice(2).duplicate(true)}
		if expressive:
			records[i].expression=true
	else:
		records.erase(i)
	refresh_labels()
	describe(i)

func mark_expression(on:bool):
	var i:=list.selected
	if i<0 or right.owner_editing or not active(i) or entry.map.guides[i].kind!="Лицо" or records.get(i,{}).get("status")!="manual":
		return
	if on:
		records[i].expression=true
	else:
		records[i].erase("expression")
	refresh_labels()
	describe(i)
	if owner_note_groups.has(current):
		inform("Мимика уточнена. Проверьте прежние замечания вручную.")

func line_status(i:int) -> String:
	var record: Dictionary=records.get(i,{})
	if visibility_allowed(i) and Session.is_visibility(record.get("status")):
		return STATUS[record.status]+(" · Мимика" if record.get("expression",false) else "")+" (вручную)"+intended_visibility(i)+(" · Несовместимый ракурс лица" if angle_excluded(i) else "")
	if not active(i):
		if angle_excluded(i):
			return "Несовместимый ракурс лица"
		return STATUS.hidden+intended_visibility(i)
	if record:
		return STATUS[record.status]+(" · Мимика" if record.get("expression",false) else "")
	return "Не измерено" if pairs.has(group_id(i)) else "Нужны опоры"

func refresh_labels():
	for i in list.item_count:
		list.set_item_text(i,entry.map.guides[i].name+" · "+line_status(i))
	for n in groups.size():
		group_picker.set_item_text(n,("✓ " if pairs.has(n) else "○ ")+groups[n].anchor+(" · область" if regions.has(n) else ""))

func show_line(i: int):
	if not source or i<0:
		return
	list.select(i)
	current=group_id(i)
	var cancelled_edit: bool=right.owner_editing
	right.end_owner_edit()
	if cancelled_edit:
		scan.disabled=not has_active_anchors()
	right.set_owner_region(regions.get(current,[]))
	update_region_controls()
	group_picker.select(current)
	anchors=pairs.get(current,[])
	var line: Dictionary = entry.map.guides[i]
	var base: Array=groups[current].base
	left.marks=base+line.points
	left.queue_redraw()
	right.guide=[]
	right.drag=-1
	right.fixed_count=anchors.size()
	right.marks=anchors.duplicate(true)
	var state = records.get(i,{}).get("status")
	var omitted: bool=Session.is_visibility(state)
	right.read_only=not active(i) or omitted
	skip.disabled=not active(i)
	skip.text="Вернуть" if omitted else "Не видно"
	visibility_picker.disabled=not visibility_allowed(i)
	visibility_picker.set_item_disabled(VISIBILITY_CHOICES.find("expected_missing"),not active(i))
	visibility_picker.select(VISIBILITY_CHOICES.find(state) if omitted else 0)
	if anchors and not right.read_only:
		right.guide=P.project(base,anchors,line.points)
		right.marks.append_array(records.get(i,{}).get("points",[]).duplicate(true))
	right.queue_redraw()
	refresh_labels()
	describe(i)

func measurement(i:int) -> Dictionary:
	if not active(i) or not pairs.has(group_id(i)) or not records.get(i,{}).has("points"):
		return {}
	var n:=group_id(i)
	return P.diagnostic(groups[n].base,pairs[n],entry.map.guides[i].points,records[i].points,source.get_size(),target.get_size())

func framing_text(m:Dictionary) -> String:
	if not m.framing:
		return "Разные форматы · положение в кадре не сравнивается"
	var shift: Array = m.framing.offset_pct
	return "Центр опоры в кадре X %+.1f%% · Y %+.1f%% · масштаб ×%.2f" % [shift[0],shift[1],m.framing.scale]

func measure_text(m:Dictionary) -> String:
	if not m.independent:
		return "Мера совпадает с опорой. Для проверки пропорции выберите другую опору."
	var info:="Размер %.3f → %.3f (%+.1f%%)" % [m.before,m.after,m.change]
	if not m.size_resolved:
		info+=" · в пределах ±1 пикс."
	info+=" · центр относительно опоры (%+.1f%%, %+.1f%%)" % [m.offset[0],m.offset[1]]
	return info

func describe(i: int):
	expression.visible=active(i) and entry.map.guides[i].kind=="Лицо" and records.get(i,{}).get("status")=="manual"
	expression.set_pressed_no_signal(records.get(i,{}).get("expression",false))
	add_note.disabled=true
	var label := line_status(i)
	status.text="Ориентир · "+groups[current].anchor
	if not anchors:
		status.text+=" · повторите точки 1 и 2 справа"
	status.tooltip_text=status.text
	if right.read_only:
		inform(label+". "+angle_detail if angle_excluded(i) else label+". Эта деталь исключена из поиска.")
		if active(i) and records.get(i,{}).get("status")=="expected_missing":
			inform(label+". Проверьте, должна ли деталь быть видна с этого ракурса; размер не измерен.")
			add_note.disabled=standalone or result.state!="pending"
			add_note.tooltip_text="Добавить условное замечание об отсутствии, без вымышленного размера."
	elif not anchors:
		inform("Бирюзовый отрезок слева — ориентир. Жёлтый — выбранная мера.")
	elif not records.get(i,{}).has("points"):
		inform(label+". Укажите два края вручную или запустите поиск.")
	else:
		var m:=measurement(i)
		if m.is_empty():
			inform(label+" · Нужны опоры и края детали.")
			return
		inform(label+" · "+measure_text(m))
		add_note.disabled=standalone or result.state!="pending" or records[i].status!="manual"
		add_note.tooltip_text="Для замечания поставьте или уточните точки вручную."
		status.text+=" · "+framing_text(m)
		status.tooltip_text=status.text+" · X вправо, Y вниз. Пунктир показывает прогноз. Другая обрезка тоже сдвигает опору."
		if not m.independent or expression.button_pressed:
			add_note.disabled=true
			add_note.tooltip_text="Для поправки нужна независимая мера при сопоставимой мимике."

	if needs_owner(current):
		add_note.disabled=true
		add_note.tooltip_text="Проверьте владельца. Обведите область выбранной роли."

func manual():
	if right.owner_editing or not active(list.selected) or not anchors or right.read_only:
		return
	cancel_scan()
	records.erase(list.selected)
	show_line(list.selected)

func set_visibility(value: String):
	var i:=list.selected
	if right.owner_editing or not visibility_allowed(i) or (value!="" and not Session.is_visibility(value)) or (value=="expected_missing" and not active(i)):
		if i>=0:
			visibility_picker.select(VISIBILITY_CHOICES.find(records[i].status) if Session.is_visibility(records.get(i,{}).get("status")) else 0)
		return
	cancel_scan()
	if value=="":
		if Session.is_visibility(records.get(i,{}).get("status")):
			records.erase(i)
	else:
		records[i]={"status":value}
	show_line(i)
	if owner_note_groups.has(current):
		inform("Видимость уточнена. Проверьте прежние замечания по этой опоре вручную; текст не изменён.")

func toggle_hidden():
	var i:=list.selected
	if right.owner_editing or not active(i):
		return
	cancel_scan()
	if records.get(i,{}).get("status")=="occluded":
		records.erase(i)
	else:
		records[i]={"status":"occluded"}
	show_line(i)

func _exit_tree():
	if worker.is_started():
		worker.wait_to_finish()

func scan_all():
	if not source or right.owner_editing or pairs.is_empty() or scan.disabled:
		return
	serial+=1
	var run := serial
	scan.disabled=true
	for i in list.item_count:
		var n:=group_id(i)
		if not active(i) or needs_owner(n) or not pairs.has(n) or (records.get(i,{}).get("status")=="manual" or Session.is_visibility(records.get(i,{}).get("status"))):
			continue
		inform("Поиск · %d / %d" % [i+1,list.item_count])
		await get_tree().process_frame
		if serial!=run or not visible:
			return
		# A cancelled pass still owns its worker until the read finishes.
		# Never apply its output to a different map or revised landmarks.
		while worker.is_started():
			await get_tree().process_frame
			if serial!=run or not visible:
				return
		var search:=P.search.bind(source,target,groups[n].base,pairs[n],entry.map.guides[i],regions.get(n,[]).duplicate(true))
		var answer:Dictionary
		if worker.start(search)==OK:
			while worker.is_alive():
				await get_tree().process_frame
			answer=worker.wait_to_finish()
		else:
			answer=search.call()
		if serial!=run or not visible:
			return
		records[i]=answer
		list.set_item_text(i,entry.map.guides[i].name+" · "+line_status(i))
	scan.disabled=false
	show_line(list.selected)

func correction():
	var i:=list.selected
	if standalone or needs_owner(current) or right.owner_editing or add_note.disabled or not active(i) or panel.current_result().get("id")!=result.id:
		return
	var text: String
	if records.get(i,{}).get("status")=="expected_missing":
		text="№%d · %s. Деталь ожидалась, но не нарисована (ручное наблюдение). Восстанови только если она действительно видима с этого ракурса и предусмотрена заданием; размер не измерен." % [slot,entry.map.guides[i].name]
	else:
		var m:=measurement(i)
		if m.is_empty():
			return
		text="№%d · %s. При том же ракурсе сохрани размер %.3f от ориентира «%s»." % [slot,entry.map.guides[i].name,m.before,groups[current].anchor]
		if m.range_1px[0]<=0 and m.range_1px[1]>=0:
			text+=" Замер %.3f совместим с образцом при точности разметки ±1 пикс. Не меняй размер по этой разнице." % m.after
		else:
			text+=" Сейчас %.3f." % m.after
	if not panel.notes.text.contains(text):
		var before: String=panel.notes.text
		panel.notes.text=(before+" "+text).strip_edges()
		owner_note_groups[current]=true
		if entry.map.guides[i].kind=="Лицо":
			angular_notes.append({"before":before,"after":panel.notes.text})
	inform("Добавлено в замечания. Проверьте текст перед экспортом исправления.")

func demo():
	if standalone and panel.demo_points:
		cancel_scan()
		for n in panel.demo_points:
			if P.region_segment(regions.get(n,[]),panel.demo_points[n]):
				pairs[n]=panel.demo_points[n].duplicate(true)
		scan.disabled=not has_active_anchors()
		show_line(0)
		await scan_all()

func report() -> String:
	if not pairs and not records and not regions and observed_yaw()==null:
		return ""
	var lines:=PackedStringArray(["Почерк · "+entry.title])
	if not standalone:
		lines.append("Роль №%d · %s" % [slot,panel.label_for(panel.book.find(role.key))])
	if shared_frame:
		lines.append("Несколько героев. Проверьте владельца каждого признака и его сторону вручную.")
	lines.append(angle_info.text)
	if not angle_detail.is_empty():
		lines.append(angle_detail)
	for n in groups.size():
		lines.append("Ориентир · "+groups[n].anchor+(" · область владельца задана" if regions.has(n) else " · без области владельца"))
		for i in list.item_count:
			if group_id(i)!=n:
				continue
			var info:String="%s · %s" % [entry.map.guides[i].name,line_status(i)]
			if active(i) and records.get(i,{}).has("points"):
				var m:=measurement(i)
				if not m.is_empty():
					info+=" · "+framing_text(m)+" · "+measure_text(m)
			lines.append(info)
	return "\n".join(lines)

func copy_report():
	var value:=report()
	if not value:
		inform("Сначала отметьте ориентир на втором рисунке.")
		return
	DisplayServer.clipboard_set(value)
	inform("Отчёт скопирован. Подсказки требуют ручной проверки.")

func source_id() -> String:
	return panel.source_hash if standalone else entry.file.get_basename()

func target_id() -> String:
	return panel.candidate_hash if standalone else result.file.get_basename()

func pick_session(save_file: bool):
	if not source:
		return
	var picker:=FileDialog.new()
	picker.access=FileDialog.ACCESS_FILESYSTEM
	picker.file_mode=FileDialog.FILE_MODE_SAVE_FILE if save_file else FileDialog.FILE_MODE_OPEN_FILE
	picker.add_filter("*.json","Разметка сверки")
	if save_file:
		picker.current_file="Check-"+target_id().left(8)+".json"
	picker.file_selected.connect(save_session if save_file else load_session)
	picker.visibility_changed.connect(func():
		if not picker.visible:
			picker.queue_free())
	add_child(picker)
	picker.popup_centered_ratio(0.85)

func save_session(path:String):
	if not source or right.owner_editing or (not pairs and not records and not regions and observed_yaw()==null):
		inform("Сначала отметьте ориентир, видимость детали или наблюдаемый угол.")
		return
	if not path.to_lower().ends_with(".json"):
		path+=".json"
	var packed:=Session.pack(entry.map,source_id(),target_id(),pairs,records,regions,observed_yaw())
	if not standalone:
		packed.role_scope=role_scope()
	if FileAccess.file_exists(path) or FileAccess.file_exists(path+".tmp") or not Store.write(path,packed):
		inform("Выберите свободное имя в доступной папке.")
		return
	inform("Сохранены опоры, области, ручные наблюдения и угол (если указан). Поиск можно повторить.")

func load_session(path:String):
	if not source:
		return
	var restored:=Session.unpack(Store.read(path),entry.map,source_id(),target_id(),target.get_size())
	if not restored:
		inform("Нужна разметка именно этой карты и пары рисунков.")
		return
	if not standalone and restored.has("role_scope") and restored.role_scope!=role_scope():
		inform("Разметка относится к другой роли, карте или заданию. Текущие точки сохранены.")
		return
	var unbound := shared_frame and not restored.has("role_scope")
	cancel_scan()
	pairs=restored.pairs
	var changed_regions: bool=regions!=restored.regions
	var saved_yaw = restored.get("observed_yaw")
	var changed_angle: bool=observed_yaw()!=saved_yaw
	# Restore without emitting callbacks that erase loaded face records or
	# remove existing author notes. Old sessions deliberately reset to unknown.
	observed_known.set_pressed_no_signal(saved_yaw!=null)
	observed_angle.set_value_no_signal(saved_yaw if saved_yaw!=null else 0)
	observed_angle.editable=saved_yaw!=null
	refresh_angle_info()
	if changed_regions or changed_angle:
		angular_notes.clear()
	regions={} if unbound else restored.regions
	records=restored.records
	for i in records.keys():
		if not active(i) and (not visibility_allowed(i) or not Session.is_visibility(records[i].get("status")) or (records[i].status=="expected_missing" and not angle_excluded(i))):
			records.erase(i)
	scan.disabled=not has_active_anchors()
	show_line(list.selected)
	if unbound:
		inform("Старая разметка без номера роли. Сверьте точки и видимость вручную, заново обведите владельца.")
	elif (changed_regions or changed_angle) and not owner_note_groups.is_empty():
		inform("Область или ракурс изменены при загрузке. Проверьте прежние замечания вручную.")

func export_map(folder: String):
	if not source or not Maps.intact(panel.book,entry):
		inform("Нет исходного рисунка карты.")
		return
	var path := folder.path_join("Pocherk-"+entry.id.left(12)+".json")
	var packed := Portable.pack(entry.map,entry.file.get_basename(),entry.get("angle",{}))
	if packed.is_empty():
		inform("Ракурс эталона повреждён. Проверьте карту.")
		return
	if FileAccess.file_exists(path) or FileAccess.file_exists(path+".tmp") or not Store.write(path,packed):
		inform("Выберите доступную папку без одноимённого файла.")
		return
	inform("Сохранена разметка без изображений · "+path)
