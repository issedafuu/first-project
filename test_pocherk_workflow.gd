extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Projects = preload("res://editor/projects.gd")
const Maps = preload("res://editor/pocherk_book.gd")
const P = preload("res://editor/pocherk.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for f in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(f)) == OK)
	for d in DirAccess.get_directories_at(folder):
		clean(folder.path_join(d))
	assert(DirAccess.remove_absolute(folder) == OK)

func sample(folder: String, n: int) -> String:
	var image:=Image.create_empty(320,256,false,Image.FORMAT_RGBA8)
	image.fill(Color.BLACK)
	image.fill_rect(Rect2i(105+n,135,40,40),Color.WHITE)
	image.fill_rect(Rect2i(100+n,40,24,16),Color.WHITE)
	var path:=folder.path_join(str(n)+".png")
	assert(image.save_png(path)==OK)
	return path

func run():
	var temp := "user://pocherk-test-"+Brief.uid()
	var projects:=Projects.new(temp+"/projects")
	var nodes:={"start":{"text":"X"}}
	var id:=projects.create("Тест",nodes)
	var editor=preload("res://editor/editor.tscn").instantiate()
	editor.path=temp+"/draft.json"
	editor.projects=projects
	root.add_child(editor)
	assert(editor.switch_project(id)=="")
	var panel=editor.show_characters()
	var book: RefCounted=panel.book
	var ref:Dictionary=book.attach(sample(temp,0),"Анфас")
	var fields:={"name":"Герой","look":"Взрослый","keep":"Глаза"}
	var look:Dictionary=book.approve(fields,[ref])
	var revision:Dictionary=book.approve(fields,[ref],look.character_id,look.look_id)
	fields.look="Школа"
	var young:Dictionary=book.approve(fields,[ref],look.character_id)
	var key:=Brief.key(look)
	panel.refresh()
	panel.looks.select(0)
	panel.show_look(0)
	var dialog=panel.pocherk_from_ref()
	await process_frame
	await process_frame
	assert(dialog.size.x<=1070 and dialog.size.y<=590)
	dialog.title_box.text="Анфас"
	dialog.canvas.marks=[[80,80],[180,80],[100,48],[124,48]]
	dialog.name_box.text="Ширина глаза"
	dialog.add_line()
	assert(dialog.canvas.fixed_count==2)
	dialog.commit()
	await process_frame
	assert(book.data.pocherk.size()==1,book.error)
	var first:Dictionary=book.data.pocherk[0]
	var kit:Dictionary=book.add_kit(key,"Пальто",[{"name":"Значок","type":"Аксессуар","detail":"Белый","side":"Слева у героя","file":""}])
	var role:={"key":key,"direction":"Анфас","outfit":"","kit":kit,"wear":Brief.Wardrobe.fresh_wear(kit),"pocherk":first.id}
	var job:Dictionary=book.build(id,"start","X",[role])
	assert(job and job.prompt.contains("Ширина глаза ≈ 0.240"),book.error)
	assert(book.export_job(temp,job),book.error)
	panel.fill_jobs()
	panel.tabs.current_tab=3
	panel.submit(sample(temp,5))
	var source: Dictionary=panel.current_result()
	dialog=panel.pocherk_from_result()
	dialog.title_box.text="Пальто"
	dialog.anchor.text="Швы кармана"
	dialog.canvas.marks=[[85,80],[185,80],[110,155],[150,155]]
	dialog.name_box.text="Диаметр значка"
	dialog.kind.select(2)
	dialog.add_line()
	dialog.new_group()
	dialog.anchor.text="Края воротника"
	dialog.canvas.marks=[[120,85],[160,85],[80,120],[232,120]]
	dialog.kind.select(1)
	dialog.name_box.text="Ширина плеч"
	dialog.add_line()
	dialog.commit()
	await process_frame
	assert(book.data.pocherk.size()==2,book.error)
	var entry:Dictionary=book.data.pocherk.back()
	assert(entry.source==source.id and entry.map.version==2)
	role.pocherk=entry.id
	assert(not panel.map_options(Brief.key(revision)))
	assert(not panel.map_options(Brief.key(young)))
	for other in [young,revision]:
		var wrong:={"key":Brief.key(other),"direction":"Анфас","outfit":"","pocherk":entry.id}
		assert(book.build(id,"start","X",[wrong]).is_empty())
	var altered:Dictionary=book.data.duplicate(true)
	altered.pocherk[1].slot=99
	assert(not Brief.valid(altered))
	altered=book.data.duplicate(true)
	altered.pocherk[1].map.guides[0].piece=2
	assert(not Brief.valid(altered))
	altered=book.data.duplicate(true)
	altered.pocherk[1].title="Перезаписано"
	assert(not book.save(altered))
	var hidden:=role.duplicate(true)
	hidden.wear[0].state="Снят"
	var without:Dictionary=book.build(id,"start","X",[hidden])
	assert(without.prompt.contains("Ширина плеч") and not without.prompt.contains("Диаметр значка"))
	assert(without.prompt.contains("Края воротника") and not without.prompt.contains("Швы кармана"))
	panel.tabs.current_tab=2
	panel.choices.select(0)
	panel.fill_picker(0)
	panel.direction.text="Анфас"
	panel.add_role()
	panel.cast[0].merge(role,true)
	panel.update_role_label(0)
	var chooser=panel.choose_map()
	chooser.confirmed.emit()
	chooser.hide()
	assert(panel.cast[0].pocherk==entry.id)
	panel.goal.text="Дальше"
	panel.export_task(temp)
	await process_frame
	var next:Dictionary=book.data.jobs.back()
	assert(next.id!=job.id and next.prompt.contains("предмет №1.1, Диаметр значка ≈ 0.400"),book.error)
	assert(next.files.size()==job.files.size() and next.files[0].file!=source.file)
	altered=book.data.duplicate(true)
	altered.jobs.back().prompt="Только кадр"
	assert(not Brief.valid(altered))
	var origin:={"key":key,"source":source.id,"slot":1,"kit":kit.id,"file":source.file}
	var newer:=Maps.save(book,origin,"Дополнительная карта",entry.map)
	assert(newer and panel.map_options(key)[0].id==newer.id)
	panel.submit(sample(temp,12))
	var review=panel.pocherk_from_result(true)
	await process_frame
	await process_frame
	assert(review.size.x<=1070 and review.size.y<=590)
	assert(review.entry.id==entry.id)
	review.right.marks=[[92,80],[192,80]]
	review.marked()
	assert(not review.scan.disabled)
	await review.scan_all()
	assert(review.records[0].status=="suggested",str(review.records))
	assert(review.add_note.disabled and not review.records.has(1))
	review.select_group(1)
	assert(not review.anchors)
	review.right.marks=[[127,85],[167,85]]
	review.marked()
	review.toggle_hidden()
	review.select_group(0)
	assert(review.anchors==[[92,80],[192,80]])
	review.manual()
	review.right.marks.append_array([[117,155],[161,155]])
	review.marked()
	assert(review.records[0].status=="manual")
	await review.scan_all()
	assert(review.records[0].status=="manual")
	review.correction()
	assert(panel.notes.text.contains("Диаметр значка") and panel.notes.text.contains("0.440"))
	assert(review.records[1].status=="occluded")
	review.save_session(temp+"/check.json")
	review.clear_anchors()
	assert(review.pairs.size()==1 and review.records.size()==1)
	review.load_session(temp+"/check.json")
	assert(review.records[0].status=="manual" and review.records[1].status=="occluded")
	assert(review.pairs.size()==2 and review.report().contains("Не видно"))
	review.export_map(temp)
	var exported:Dictionary=Projects.Storage.read(temp+"/Pocherk-"+entry.id.left(12)+".json")
	assert(exported.sha256==source.file.get_basename() and P.valid(exported.map,Vector2i(320,256)))
	review.select_map(1)
	assert(review.records.is_empty() and not review.anchors and review.add_note.disabled)
	review.hide()
	await process_frame
	assert(not book.data.results.back().has("checks") and not book.data.results.back().has("wardrobe_checks"))
	var handoff:=projects.send(temp,"Копия",nodes,projects.folder_for(id))
	assert(handoff,projects.error)
	var other:=projects.receive(handoff+"/project.json")
	assert(other,projects.error)
	var restored:=Brief.new(projects.folder_for(other))
	assert(not restored.recovered and restored.data.pocherk.size()==3)
	assert(restored.build(other,"start","X",[role]),restored.error)
	assert(book.review(source.id,false,"Сменить карту"))
	assert(not book.build(id,"start","X",[role]))
	assert(Brief.valid(book.data) and panel.map_options(key).size()==1)
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS pocherk workflow")
	quit()
