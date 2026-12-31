extends AcceptDialog

const P = preload("res://editor/pocherk.gd")
const Maps = preload("res://editor/pocherk_book.gd")
const Canvas = preload("res://editor/face_canvas.gd")
const Store = preload("res://storage.gd")
const STATUS = {"section":"По краям","outside":"За границами кадра","size":"Нужна ручная сверка размера","texture":"Нет контрастного образца","weak":"Слабое совпадение","ambiguous":"Несколько совпадений","limit":"На границе поиска","anchors":"Проверьте опоры","hidden":"Другой комплект или вещь скрыта","suggested":"Подсказка","manual":"Вручную"}
var panel
var standalone := false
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

func _init(parent, who: Dictionary, number: int, item: Dictionary, image: Image, entries: Array, independent := false):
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
		panel.host.action(bar,"Скопировать отчёт",copy_report)
	else:
		panel.host.action(bar,"Экспорт карты…",func(): panel.pick(export_map,true,self))
	panel.host.action(bar,"Сбросить опоры",clear_anchors)
	var row = panel.line(body)
	row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	for canvas in [left,right]:
		canvas.measure_mode=true
		row.add_child(canvas)
	left.read_only=true
	right.show_image(target,[])
	right.changed.connect(marked)
	var controls = panel.line(body)
	panel.menu(controls,list)
	list.item_selected.connect(show_line)
	scan=panel.host.action(controls,"Найти детали",scan_all)
	panel.host.action(controls,"Задать вручную",manual)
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
	choices.select(index)
	entry=choices.get_item_metadata(index)
	list.clear()
	source=null
	left.artwork=null
	left.queue_redraw()
	if standalone:
		source=panel.original_image
	elif Maps.intact(panel.book,entry):
		source=Image.load_from_file(panel.book.folder.path_join(entry.file))
	if source:
		left.show_image(source,entry.map.base)
		for line in entry.map.guides:
			list.add_item(line.name)
	clear_anchors()

func clear_anchors():
	serial+=1
	anchors=[]
	records={}
	right.fixed_count=0
	right.marks=[]
	right.drag=-1
	right.read_only=false
	right.guide=[]
	right.queue_redraw()
	status.text="Справа повторите опоры по порядку · "+entry.map.anchor
	status.tooltip_text=status.text
	scan.disabled=true
	add_note.disabled=true
	if source:
		show_line(0)
	else:
		inform("Источник изменился. Верните исходный файл.")

func active(i: int) -> bool:
	return source!=null and i>=0 and i<list.item_count and (standalone or Maps.enabled(entry,entry.map.guides[i],role))

func marked():
	if not source:
		return
	if anchors.is_empty():
		if right.marks.size()==2:
			if not P.segment(right.marks,target.get_size(),12.0):
				inform("Опоры слишком близко. Раздвиньте их минимум на 12 пикселей.")
				return
			anchors=right.marks.duplicate(true)
			right.fixed_count=2
			right.drag=-1
			scan.disabled=false
			show_line(list.selected)
		return
	var i := list.selected
	if not active(i):
		return
	if right.marks.size()==4 and P.segment(right.marks.slice(2),target.get_size()):
		records[i]={"status":"manual","points":right.marks.slice(2).duplicate(true)}
	else:
		records.erase(i)
	describe(i)

func show_line(i: int):
	if not source or i<0:
		return
	list.select(i)
	var line: Dictionary = entry.map.guides[i]
	left.marks=entry.map.base+line.points
	left.queue_redraw()
	right.guide=[]
	right.drag=-1
	right.read_only=not anchors.is_empty() and not active(i)
	if anchors:
		right.marks=anchors.duplicate(true)
		if active(i):
			right.guide=P.project(entry.map.base,anchors,line.points)
			right.marks.append_array(records.get(i,{}).get("points",[]).duplicate(true))
	right.queue_redraw()
	describe(i)

func describe(i: int):
	var line: Dictionary=entry.map.guides[i]
	var current: Dictionary=records.get(i,{})
	var label: String=STATUS.get(current.get("status",""),"Не измерено") if active(i) else STATUS.hidden
	list.set_item_text(i,line.name+" · "+label)
	add_note.disabled=true
	if not anchors:
		inform("Бирюзовый отрезок слева — ориентир. Жёлтый — выбранная мера. Сравнивайте близкие ракурсы.")
		return
	status.text="Розовый пунктир — прогноз. Жёлтый — измерение. Проверяйте подсказки вручную."
	status.tooltip_text=status.text
	if not current.has("points"):
		inform(label+(". Укажите два края вручную или запустите поиск." if active(i) else ""))
		return
	var m:=P.compare(entry.map.base,anchors,line.points,current.points)
	inform("%s · %.3f → %.3f (%+.1f %%) · сдвиг центра в %% опоры (%+.1f, %+.1f)" % [label,m.before,m.after,m.change,m.offset[0],m.offset[1]])
	add_note.disabled=standalone or result.state!="pending" or current.status!="manual"
	add_note.tooltip_text="Поставьте или уточните точки вручную, чтобы добавить пожелание к исправлению."

func manual():
	if not active(list.selected) or not anchors:
		return
	serial+=1
	scan.disabled=false
	records.erase(list.selected)
	show_line(list.selected)

func scan_all():
	if not source or not anchors or scan.disabled:
		return
	serial+=1
	var run := serial
	scan.disabled=true
	for i in list.item_count:
		if active(i) and records.get(i,{}).get("status")!="manual":
			inform("Поиск · %d / %d" % [i+1,list.item_count])
			await get_tree().process_frame
			if serial!=run or not visible:
				return
			if records.get(i,{}).get("status")!="manual":
				var line: Dictionary=entry.map.guides[i]
				records[i]=P.search(source,target,entry.map.base,anchors,line)
				list.set_item_text(i,line.name+" · "+STATUS[records[i].status])
	scan.disabled=false
	show_line(list.selected)

func correction():
	var i:=list.selected
	if add_note.disabled or not active(i) or panel.current_result().get("id")!=result.id:
		return
	var line: Dictionary=entry.map.guides[i]
	var m:=P.compare(entry.map.base,anchors,line.points,records[i].points)
	var text: String="№%d · %s. При том же ракурсе сохрани размер %.3f от ориентира «%s»." % [slot,line.name,m.before,entry.map.anchor]
	if absf(m.change)>1.0:
		text+=" Сейчас %.3f." % m.after
	if not panel.notes.text.contains(text):
		panel.notes.text=(panel.notes.text+" "+text).strip_edges()
	inform("Добавлено в замечания. Проверьте текст перед экспортом исправления.")

func demo():
	if standalone and panel.demo_points:
		clear_anchors()
		right.marks=panel.demo_points.duplicate(true)
		marked()
		await scan_all()

func report() -> String:
	if not anchors:
		return ""
	var lines:=PackedStringArray(["Почерк · "+entry.title,"Ориентир · "+entry.map.anchor])
	for i in list.item_count:
		var line:Dictionary=entry.map.guides[i]
		var current:Dictionary=records.get(i,{})
		var label:String=STATUS.get(current.get("status",""),"Не измерено") if active(i) else STATUS.hidden
		var info:String="%s · %s" % [line.name,label]
		if current.has("points"):
			var m:=P.compare(entry.map.base,anchors,line.points,current.points)
			info+=" · %.3f → %.3f (%+.1f %%) · сдвиг центра в %% опоры (%+.1f, %+.1f)" % [m.before,m.after,m.change,m.offset[0],m.offset[1]]
		lines.append(info)
	return "\n".join(lines)

func copy_report():
	var value:=report()
	if not value:
		inform("Сначала отметьте ориентир на втором рисунке.")
		return
	DisplayServer.clipboard_set(value)
	inform("Отчёт скопирован. Подсказки требуют ручной проверки.")

func export_map(folder: String):
	if not source or not Maps.intact(panel.book,entry):
		inform("Нет исходного рисунка карты.")
		return
	var path := folder.path_join("Pocherk-"+entry.id.left(12)+".json")
	if FileAccess.file_exists(path) or FileAccess.file_exists(path+".tmp") or not Store.write(path,{"sha256":entry.file.get_basename(),"map":entry.map}):
		inform("Выберите доступную папку без одноимённого файла.")
		return
	inform("Сохранена разметка без изображений · "+path)
