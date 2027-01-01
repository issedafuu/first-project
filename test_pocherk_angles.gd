extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Projects = preload("res://editor/projects.gd")
const Maps = preload("res://editor/pocherk_book.gd")
const SurfaceMap = preload("res://editor/skin.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for f in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(f)) == OK)
	for d in DirAccess.get_directories_at(folder):
		clean(folder.path_join(d))
	assert(DirAccess.remove_absolute(folder) == OK)

func sample(folder: String, n: int) -> String:
	var image := Image.create_empty(320,256,false,Image.FORMAT_RGBA8)
	image.fill(Color.BLACK)
	image.fill_rect(Rect2i(105+n,135,40,40),Color.WHITE)
	image.fill_rect(Rect2i(100+n,40,24,16),Color.WHITE)
	var path := folder.path_join(str(n)+".png")
	assert(image.save_png(path)==OK)
	return path

func measurements(with_item := false) -> Dictionary:
	var lines := [{"kind":"Лицо","name":"Ширина глаза","piece":0,"points":[[100,48],[124,48]],"frame":0},
		{"kind":"Фигура","name":"Ширина плеч","piece":0,"points":[[80,120],[232,120]],"frame":1}]
	if with_item:
		lines.append({"kind":"Вещь","name":"Диаметр значка","piece":1,"points":[[110,155],[150,155]],"frame":1})
	return {"version":2,"size":[320,256],"frames":[{"anchor":"Глаза","base":[[80,80],[180,80]]},{"anchor":"Воротник","base":[[120,85],[160,85]]}],"guides":lines}

func run():
	var temp := "user://pocherk-angles-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var nodes := {"start":{"text":"X"}}
	var id := projects.create("Тест",nodes)
	var editor=preload("res://editor/editor.tscn").instantiate()
	editor.path=temp+"/draft.json"
	editor.projects=projects
	root.add_child(editor)
	assert(editor.switch_project(id)=="")
	var panel=editor.show_characters()
	var book: RefCounted=panel.book
	var right = book.attach(sample(temp,0),"Три четверти")
	var unsigned = book.attach(sample(temp,1),"Поза")
	var record := {"ref":right,"yaw":25,"size":[320,256],"marks":{"Шрам":[105,45]}}
	var look = book.approve({"name":"Герой","look":"Взрослый","keep":"Глаза"},[right,unsigned],"","",{},{"version":1,"views":[record]})
	assert(look,book.error)
	var key := Brief.key(look)
	var origin := {"key":key,"source":"","kit":"","slot":0,"file":right.file}
	assert(Maps.source_angle(look,right.file)=={"kind":"reference","yaw":25})
	assert(Maps.source_angle(look,unsigned.file)=={"kind":"unknown"})
	assert(Maps.requested_yaw({"turn":SurfaceMap.pose(-60.5,0)})==-60.5)
	assert(Maps.requested_yaw({"direction":"Профиль"})==null)

	# Old entries remain readable and produce exactly their historical text.
	var legacy := origin.duplicate(true)
	legacy.merge({"id":Brief.uid(),"title":"Старая карта","map":measurements()})
	var next = book.data.duplicate(true)
	next.get_or_add("pocherk",[]).append(legacy)
	assert(book.save(next),book.error)
	var role := {"key":key,"direction":"Три четверти","outfit":"","view_yaw":-25,"pocherk":legacy.id}
	var historical := "Пропорции героя №1 при близком ракурсе. За единицу принято «Глаза». Ширина глаза ≈ 0.240. За единицу принято «Воротник». Ширина плеч ≈ 3.800. При смене позы учитывай перспективу и перекрытия. Не рисуй разметку и числа."
	assert(Maps.instruction(legacy,role,1)==historical)
	var old_job = book.build(id,"start","X",[role])
	assert(old_job and historical in old_job.prompt.split("\n"),book.error)
	assert(book.export_job(temp,old_job),book.error)

	origin.angle=Maps.source_angle(look,right.file)
	var automatic := origin.duplicate(true)
	automatic.erase("angle")
	var signed := Maps.save(book,automatic,"Подписанный эталон",measurements())
	assert(signed and signed.angle==origin.angle,book.error)
	assert(not Maps.angle_label(signed).is_empty())
	assert(Maps.face_compatible(signed,10) and Maps.face_compatible(signed,40))
	assert(not Maps.face_compatible(signed,40.5) and not Maps.face_compatible(signed,-25))
	assert(Maps.face_compatible(signed,null))
	# New known incompatible view suppresses face only, never torso.
	role.pocherk=signed.id
	var job = book.build(id,"start","X",[role])
	assert(job and not job.prompt.contains("Ширина глаза ≈") and job.prompt.contains("Ширина плеч ≈"),book.error)
	assert(book.export_job(temp,job),book.error)
	var face_only := measurements()
	face_only.guides.pop_back()
	face_only.frames.pop_back()
	panel.refresh()
	panel.looks.select(0)
	panel.show_look(0)
	panel.images.select(0)
	var dialog=panel.pocherk_from_ref()
	await process_frame
	await process_frame
	assert(dialog.origin.angle==origin.angle)
	assert(dialog.size.x<=1070 and dialog.size.y<=590)
	dialog.title_box.text="Только лицо"
	dialog.anchor.text="Глаза"
	dialog.canvas.marks=[[80,80],[180,80],[100,48],[124,48]]
	dialog.name_box.text="Ширина глаза"
	dialog.add_line()
	dialog.commit()
	await process_frame
	var face_map: Dictionary=book.data.pocherk.back()
	assert(face_map.angle==origin.angle)
	var face_role := role.duplicate(true)
	face_role.pocherk=face_map.id
	assert(book.build(id,"start","X",[face_role]).is_empty())
	role.view_yaw=40
	job=book.build(id,"start","X",[role])
	assert(job and job.prompt.contains("Ширина глаза ≈") and job.prompt.contains("Ширина плеч ≈"),book.error)
	assert(book.export_job(temp,job),book.error)
	role.erase("view_yaw")
	assert(book.build(id,"start","X",[role]).prompt.contains("Ширина глаза ≈"))

	# Unknown signed source is usable by explicit manual map choice, but must
	# not be forged as a signed MultiView reference.
	var uorigin := origin.duplicate(true)
	uorigin.file=unsigned.file
	uorigin.angle=Maps.source_angle(look,unsigned.file)
	var unknown := Maps.save(book,uorigin,"Без угла",measurements())
	assert(unknown,book.error)
	assert(Maps.face_compatible(unknown,-80))
	for bad in [{"kind":"reference","yaw":24},{"kind":"reference","yaw":true},{"kind":"unknown"},
			{"kind":"reference","yaw":25,"requested":25},{"kind":"observed","yaw":25,"requested":25}]:
		next=book.data.duplicate(true)
		for entry in next.pocherk:
			if entry.id==signed.id:
				entry.angle=bad
		assert(not Brief.valid(next),str(bad))
	next=book.data.duplicate(true)
	for entry in next.pocherk:
		if entry.id==unknown.id:
			entry.angle={"kind":"reference","yaw":25}
	assert(not Brief.valid(next))

	# Candidate request and observed yaw are separate. A map from a source
	# which missed its requested angle must remain valid in the book.
	var kit = book.add_kit(key,"Пальто",[{"name":"Значок","type":"Аксессуар","detail":"Белый","side":"Слева у героя","file":""}])
	assert(kit,book.error)
	role.merge({"view_yaw":25,"kit":kit,"wear":Brief.Wardrobe.fresh_wear(kit)},true)
	role.erase("pocherk")
	var source_job = book.build(id,"start","X",[role])
	assert(source_job and book.export_job(temp,source_job),book.error)
	var candidate = book.submit(source_job.id,sample(temp,3))
	assert(candidate,book.error)
	var source: Dictionary=book.data.results.back()
	var source_origin := {"key":key,"source":candidate,"slot":1,"kit":kit.id,"file":source.file}
	source_origin.angle=Maps.result_angle(source_job.cast[0],65)
	assert(source_origin.angle=={"kind":"observed","yaw":65,"requested":25})
	assert(Maps.result_angle(source_job.cast[0])=={"kind":"unknown","requested":25})
	panel.fill_jobs()
	panel.tabs.current_tab=3
	dialog=panel.pocherk_from_result()
	await process_frame
	await process_frame
	assert(dialog and not dialog.observed.button_pressed and not dialog.observed_yaw.editable)
	assert(dialog.size.x<=1070 and dialog.size.y<=590)
	dialog.observed.button_pressed=true
	dialog.observed_yaw.value=65
	dialog.title_box.text="Наблюдаемые 65°"
	dialog.anchor.text="Глаза"
	dialog.canvas.marks=[[80,80],[180,80],[100,48],[124,48]]
	dialog.name_box.text="Ширина глаза"
	dialog.add_line()
	dialog.new_group()
	dialog.anchor.text="Воротник"
	dialog.canvas.marks=[[120,85],[160,85],[80,120],[232,120]]
	dialog.kind.select(1)
	dialog.name_box.text="Ширина плеч"
	dialog.add_line()
	dialog.canvas.marks.append_array([[110,155],[150,155]])
	dialog.kind.select(2)
	dialog.name_box.text="Диаметр значка"
	dialog.add_line()
	dialog.commit()
	await process_frame
	var observed: Dictionary=book.data.pocherk.back()
	assert(observed.angle.kind=="observed" and observed.angle.yaw==65 and observed.angle.requested==25)
	assert(observed,book.error)
	assert(book.data.results.back().state=="pending")
	assert(not book.review(candidate,true,""),"Нельзя принять автоматически")
	# Source geometry compatibility uses the observation, not the request.
	role.pocherk=observed.id
	var face_line: Dictionary=observed.map.guides[0]
	assert(not Maps.enabled(observed,face_line,role))
	assert(Maps.enabled(observed,face_line,role,65,false))
	assert(Maps.enabled(observed,face_line,role,null,false))
	job=book.build(id,"start","X",[role])
	assert(job and not job.prompt.contains("Ширина глаза ≈") and job.prompt.contains("Ширина плеч ≈") and job.prompt.contains("Диаметр значка ≈"),book.error)
	assert(book.export_job(temp,job),book.error)
	role.view_yaw=70
	job=book.build(id,"start","X",[role])
	assert(job and job.prompt.contains("Ширина глаза ≈"),book.error)
	assert(book.export_job(temp,job),book.error)
	# Actual candidate review must not treat a requested +70° as observed.
	panel.fill_jobs()
	panel.submit(sample(temp,4))
	var comparison=panel.pocherk_from_result(true)
	await process_frame
	await process_frame
	assert(comparison and comparison.entry.id==observed.id)
	assert(comparison.size.x<=1070 and comparison.size.y<=590)
	assert(comparison.observed_yaw()==null and comparison.active(0))
	assert(comparison.review_view.is_empty() and not comparison.review_button.visible)
	assert(comparison.angle_info.tooltip_text.contains("Нужен наблюдаемый угол"))
	comparison.observed_angle.value=65
	comparison.observed_known.button_pressed=true
	assert(comparison.active(0) and comparison.active(1) and comparison.active(2))
	comparison.right.marks=[[80,80],[180,80]]
	comparison.marked()
	comparison.manual()
	comparison.right.marks.append_array([[100,48],[124,48]])
	comparison.marked()
	assert(comparison.records[0].status=="manual" and not comparison.add_note.disabled)
	panel.notes.text="Авторский текст."
	comparison.correction()
	assert(panel.notes.text.contains("Ширина глаза"))
	comparison.observed_angle.value=-65
	assert(not comparison.active(0) and comparison.active(1) and comparison.active(2))
	assert(not comparison.records.has(0) and comparison.right.read_only and comparison.add_note.disabled)
	assert(comparison.line_status(0)=="Несовместимый ракурс лица" and panel.notes.text=="Авторский текст.")
	assert(comparison.report().contains("Несовместимый ракурс лица"))
	comparison.observed_angle.value=65
	comparison.manual()
	comparison.right.marks.append_array([[100,48],[124,48]])
	comparison.marked()
	comparison.correction()
	panel.notes.text+=" Дополнение автора."
	var authored: String=panel.notes.text
	comparison.observed_angle.value=-65
	assert(panel.notes.text==authored and comparison.readout.text.contains("вручную"))
	assert(comparison.report().contains("разные стороны") and not comparison.review_button.visible)
	comparison.observed_angle.value=25
	assert(comparison.review_button.visible and comparison.review_view==record)
	assert(comparison.report().contains("40.00°") and comparison.report().contains("Три четверти +25.0°"))
	assert(not comparison.active(0) and comparison.entry.id==observed.id)
	var count_before: int=comparison.get_child_count()
	comparison.review_button.pressed.emit()
	await process_frame
	var preview=comparison.get_child(-1)
	assert(preview is AcceptDialog and preview.visible and comparison.get_child_count()==count_before+1)
	preview.hide()
	assert(panel.notes.text==authored and comparison.source_yaw()==65)
	# File removed after selection. Do not display a stale reference.
	await process_frame
	var original_path: String=book.folder.path_join(right.file)
	assert(DirAccess.rename_absolute(original_path,original_path+".hold")==OK)
	comparison.review_button.pressed.emit()
	assert(not comparison.review_button.visible and comparison.report().contains("изменён"))
	assert(DirAccess.rename_absolute(original_path+".hold",original_path)==OK)
	comparison.observed_known.button_pressed=false
	assert(not comparison.review_button.visible and comparison.review_view.is_empty())
	comparison.hide()
	await process_frame
	role.wear[0].state="Снят"
	job=book.build(id,"start","X",[role])
	assert(job and job.prompt.contains("Ширина плеч ≈") and not job.prompt.contains("Диаметр значка ≈"),book.error)
	assert(book.export_job(temp,job),book.error)
	for bad in [{"kind":"observed","yaw":65,"requested":65},{"kind":"observed","yaw":91,"requested":25},
			{"kind":"unknown","requested":null},{"kind":"reference","yaw":65},{"kind":"observed","yaw":65,"requested":25,"extra":0}]:
		next=book.data.duplicate(true)
		for entry in next.pocherk:
			if entry.id==observed.id:
				entry.angle=bad
		assert(not Brief.valid(next),str(bad))
	next=book.data.duplicate(true)
	for entry in next.pocherk:
		if entry.id==observed.id:
			entry.angle.yaw=60
	assert(not book.save(next),"Карты неизменяемы")
	# Stored historical prompts remain exact and all metadata survives handoff.
	assert(Brief.valid(book.data))
	var reopened = Brief.new(projects.folder_for(id))
	assert(not reopened.recovered and reopened.data.jobs[0].prompt==old_job.prompt)
	var handoff := projects.send(temp,"Копия",nodes,projects.folder_for(id))
	assert(handoff,projects.error)
	var other := projects.receive(handoff+"/project.json")
	assert(other,projects.error)
	var restored := Brief.new(projects.folder_for(other))
	assert(not restored.recovered and restored.data.pocherk==reopened.data.pocherk)
	assert(restored.data.jobs[0].prompt==old_job.prompt and restored.data.results.back().state=="pending")
	var again = restored.build(other,"start","X",[role])
	assert(again and again.prompt==job.prompt,restored.error)
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS pocherk angles")
	quit()
