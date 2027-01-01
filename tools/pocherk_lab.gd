extends Control

# Standalone workbench. It only opens user-selected local files and does
# not instantiate the novel editor, its catalogue, or a generation service.
const P = preload("res://editor/pocherk.gd")
const Creator = preload("res://editor/pocherk_dialog.gd")
const Review = preload("res://editor/pocherk_review.gd")
const Store = preload("res://storage.gd")
const Portable = preload("res://editor/pocherk_portable.gd")
const ACCENT := Color("f6ce89")
const MUTED := Color("b4c4d2")
var host:
	get: return self
var original_image: Image
var candidate_image: Image
var source_hash: String
var candidate_hash: String
var active := {}
var demo_points := {}
var previews := []
var filenames := []
var summary:=Label.new()
var source_angle_info: Label
var info:=Label.new()
var create:Button
var load_map:Button
var save_map:Button
var compare:Button
var prepare:Button

func line(parent):
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	parent.add_child(row)
	return row

func column(parent,width := 0):
	var box:=VBoxContainer.new()
	box.custom_minimum_size.x=width
	if not width:
		box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(box)
	return box

func caption(parent,text: String,size:=16,tint:=ACCENT) -> Label:
	var label:=Label.new()
	label.text=text
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_color",tint)
	parent.add_child(label)
	return label

func menu(parent,node:OptionButton):
	node.fit_to_longest_item=false
	node.clip_text=true
	node.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(node)

func field(parent,node:LineEdit,placeholder:String):
	node.placeholder_text=placeholder
	node.tooltip_text=placeholder
	parent.add_child(node)

func listing(parent,node:ItemList,height:int):
	node.custom_minimum_size.y=height
	node.size_flags_vertical=Control.SIZE_EXPAND_FILL
	parent.add_child(node)

func action(parent,text:String,callback:Callable) -> Button:
	var button:=Button.new()
	button.text=text
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _ready():
	var outer:=MarginContainer.new()
	add_child(outer)
	outer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	for edge in ["left","right","top","bottom"]:
		outer.add_theme_constant_override("margin_"+edge,24)
	var body=column(outer)
	body.add_theme_constant_override("separation",12)
	var top=line(body)
	caption(top,"ПОЧЕРК",30)
	var sub:=caption(top,"Сравнение рисунков",17,MUTED)
	sub.size_flags_horizontal=SIZE_EXPAND_FILL
	var demo:="res://examples/"
	if FileAccess.file_exists(demo+"first.png"):
		for example in ["Tilt","Jimmy","Oscar","Station"]:
			if not FileAccess.file_exists(demo+example+".json"):
				continue
			action(top,{"Tilt":"Наклон","Jimmy":"Джимми","Oscar":"Оскар","Station":"Остановка"}[example],example_pair.bind(demo,example))
	var row=line(body)
	row.size_flags_vertical=SIZE_EXPAND_FILL
	for i in 2:
		var box=column(row)
		var bar=line(box)
		caption(bar,["01    Образец","02    Новый кадр"][i],19).size_flags_horizontal=SIZE_EXPAND_FILL
		action(bar,"Открыть…",choose.bind(i))
		var image:=TextureRect.new()
		image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		image.size_flags_vertical=SIZE_EXPAND_FILL
		box.add_child(image)
		previews.append(image)
		var label:=caption(box,"PNG, JPG или WebP",14,MUTED)
		label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		filenames.append(label)
		if i==0:
			source_angle_info=caption(box,"Ракурс образца неизвестен",14,MUTED)
			source_angle_info.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	body.add_child(HSeparator.new())
	var controls=line(body)
	create=action(controls,"Новая карта…",create_map)
	load_map=action(controls,"Загрузить карту…",choose.bind(2))
	save_map=action(controls,"Сохранить карту…",choose.bind(3))
	summary.size_flags_horizontal=SIZE_EXPAND_FILL
	summary.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	controls.add_child(summary)
	prepare=action(controls,"Задание…",prompt_dialog)
	compare=action(controls,"Сравнить рисунки…",compare_pair)
	compare.add_theme_color_override("font_color",ACCENT)
	for button in [create,load_map,save_map,prepare,compare]:
		button.custom_minimum_size.y=40
	info.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	info.modulate=MUTED
	body.add_child(info)
	message("Откройте образец и создайте карту. Для сравнения выберите второй рисунок с близким ракурсом.")
	refresh()
	if FileAccess.file_exists(demo+"Tilt.json"):
		example_pair(demo,"Tilt")
	elif FileAccess.file_exists(demo+"Oscar.json"):
		example_pair(demo,"Oscar")

func message(text:String):
	info.text=text
	info.tooltip_text=text

func refresh():
	create.disabled=not original_image
	load_map.disabled=create.disabled
	save_map.disabled=not active
	prepare.disabled=not active
	compare.disabled=not active or not candidate_image or candidate_hash==source_hash
	summary.text=("%s · %d мер" % [active.title,active.map.guides.size()]) if active else "Без карты"
	summary.tooltip_text=summary.text
	source_angle_info.text=source_angle_label()
	source_angle_info.tooltip_text=source_angle_info.text

func source_angle_label() -> String:
	var angle: Dictionary=active.get("angle",{})
	if angle.is_empty():
		return "Ракурс образца неизвестен"
	return ("Ракурс эталона" if angle.kind=="reference" else "Наблюдаемый ракурс образца") + " %+.1f°" % angle.yaw

func choose(i:int):
	var picker:=FileDialog.new()
	picker.access=FileDialog.ACCESS_FILESYSTEM
	picker.file_mode=FileDialog.FILE_MODE_SAVE_FILE if i==3 else FileDialog.FILE_MODE_OPEN_FILE
	if i<2:
		picker.add_filter("*.png, *.jpg, *.jpeg, *.webp","Рисунок")
		picker.file_selected.connect(open_image.bind(i))
	else:
		picker.add_filter("*.json","Карта")
		if i==3:
			picker.current_file="Pocherk-"+source_hash.left(8)+".json"
		picker.file_selected.connect(write_map if i==3 else read_map)
	picker.visibility_changed.connect(func():
		if not picker.visible:
			picker.queue_free())
	add_child(picker)
	picker.popup_centered_ratio(0.8)

func open_image(path:String,i:int) -> bool:
	var digest:=FileAccess.get_sha256(path)
	var image:=Image.load_from_file(path) if digest else null
	if not image or image.is_empty() or digest!=FileAccess.get_sha256(path):
		message("Проверьте файл рисунка.")
		return false
	demo_points={}
	if i==0:
		if source_hash!=digest:
			active={}
		source_hash=digest
		original_image=image
	else:
		candidate_hash=digest
		candidate_image=image
	previews[i].texture=ImageTexture.create_from_image(image)
	filenames[i].text="%s   ·   %d × %d" % [path.get_file(),image.get_width(),image.get_height()]
	message("Дважды выбран один рисунок." if source_hash==candidate_hash else "Для каждой пары выберите ориентир, который хорошо виден на обоих рисунках.")
	refresh()
	return true

func set_map(title:String,map:Dictionary,angle:Dictionary={}) -> bool:
	if not original_image or not P.valid(map,original_image.get_size()) or not P.label(title):
		message("Проверьте название, размеры и точки карты.")
		return false
	var envelope:=Portable.pack(map,source_hash,angle,title)
	var parsed:=Portable.unpack(envelope,source_hash,original_image.get_size())
	if parsed.is_empty() or (not angle.is_empty() and parsed.angle.is_empty()):
		message("Проверьте подписанный ракурс образца.")
		return false
	demo_points={}
	active={"title":title,"map":map.duplicate(true)}
	if not parsed.angle.is_empty():
		active.angle=parsed.angle.duplicate(true)
	refresh()
	message("Ориентиров в карте · %d. Сохраните её перед сменой образца." % P.frames(map).size())
	return true

func write_map(path:String):
	if not path.to_lower().ends_with(".json"):
		path+=".json"
	var packed := Portable.pack(active.map,source_hash,active.get("angle",{}),active.title) if active else {}
	if packed.is_empty() or FileAccess.file_exists(path) or FileAccess.file_exists(path+".tmp") or not Store.write(path,packed):
		message("Выберите новую папку или свободное имя файла.")
		return
	message("Сохранена карта без рисунков · "+path)

func read_map(path:String):
	var data:=Portable.unpack(Store.read(path),source_hash,original_image.get_size()) if original_image else {}
	if data.is_empty():
		message("Карта повреждена или размечен другой исходный файл.")
		return
	set_map(data.get("title",path.get_file().get_basename().left(64)),data.map,data.angle)

func example_pair(folder:String,example:String):
	var target_file: String={"Tilt":"tilt.png","Station":"third.png"}.get(example,"second.png")
	if not open_image(folder+"first.png",0) or not open_image(folder+target_file,1):
		return
	var metadata=Store.read(folder+example+".json")
	if not metadata is Dictionary or metadata.get("target")!=candidate_hash or metadata.get("sha256")!=source_hash:
		message("Проверьте рисунки примера.")
		return
	var parsed:=Portable.unpack(metadata,source_hash,original_image.get_size())
	if parsed.is_empty() or not parsed.get("title") is String or not set_map(parsed.title,parsed.map,parsed.angle):
		return
	var groups:=P.frames(active.map)
	for i in groups.size():
		var points=metadata.get("anchors")
		if points is Dictionary:
			points=points.get(groups[i].anchor)
		elif groups.size()!=1:
			points=null
		if not P.segment(points,candidate_image.get_size(),12.0):
			demo_points={}
			return
		demo_points[i]=points
	message("Нажмите «Сравнить рисунки…» → «Показать пример». Ориентиры уже размечены вручную.")

func create_map():
	if not original_image:
		return null
	var dialog:=Creator.new(self,{},0,{},original_image,true)
	add_child(dialog)
	dialog.popup_centered(Vector2i(962,530))
	return dialog

func compare_pair():
	if compare.disabled:
		return null
	var dialog:=Review.new(self,{},0,{},candidate_image,[active],true)
	add_child(dialog)
	dialog.popup_centered(Vector2i(980,540))
	return dialog

func prompt_dialog():
	if not active:
		return null
	var dialog:=AcceptDialog.new()
	dialog.title="Почерк · задание для генерации"
	dialog.ok_button_text="Закрыть"
	var body:=VBoxContainer.new()
	dialog.add_child(body)
	caption(body,"Назовите объект на рисунке и оставьте только нужные меры.")
	var subject:=LineEdit.new()
	subject.text=active.title
	subject.max_length=64
	body.add_child(subject)
	var rows:=ItemList.new()
	rows.select_mode=ItemList.SELECT_MULTI
	listing(body,rows,105)
	for item in active.map.guides:
		var i:=rows.add_item(item.kind+" · "+item.name)
		rows.select(i,false)
	var output:=TextEdit.new()
	output.editable=false
	output.wrap_mode=TextEdit.LINE_WRAPPING_BOUNDARY
	output.custom_minimum_size.y=148
	body.add_child(output)
	var refresh_note:=func():
		var selected := Array(rows.get_selected_items())
		output.text=P.reference_note(active.map,subject.text.strip_edges(),selected)
		if not output.text.is_empty() and not active.get("angle",{}).is_empty():
			for i in selected:
				if active.map.guides[i].kind=="Лицо":
					output.text+="\n"+source_angle_label()+". Используй меры лица только при близком видимом ракурсе; фактический угол нового кадра проверь отдельно."
					break
	rows.multi_selected.connect(func(_i,_on): refresh_note.call())
	subject.text_changed.connect(func(_t): refresh_note.call())
	refresh_note.call()
	action(body,"Копировать текст",func():
		if output.text:
			DisplayServer.clipboard_set(output.text)
			message("Текст скопирован. Приложите исходный рисунок отдельно.")
			dialog.hide())
	caption(body,"Ctrl меняет выбор отдельных строк. Изображение остаётся на компьютере.",14,MUTED)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	add_child(dialog)
	dialog.popup_centered(Vector2i(706,505))
	return dialog
