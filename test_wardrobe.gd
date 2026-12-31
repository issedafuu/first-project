extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Projects = preload("res://editor/projects.gd")
const Kit = preload("res://editor/wardrobe.gd")
const Model = preload("res://editor/blocking.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for f in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(f)) == OK)
	for d in DirAccess.get_directories_at(folder):
		clean(folder.path_join(d))
	assert(DirAccess.remove_absolute(folder) == OK)

func sample(folder: String, color: Color) -> String:
	var image := Image.create_empty(160,160,false,Image.FORMAT_RGBA8)
	image.fill(color)
	var path := folder.path_join(color.to_html()+".png")
	assert(image.save_png(path)==OK)
	return path

func run():
	var temp := "user://wardrobe-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var nodes := {"start":{"text":"X"}}
	var id := projects.create("Тест",nodes)
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = temp+"/draft.json"
	editor.projects = projects
	root.add_child(editor)
	assert(editor.switch_project(id) == "")
	var panel = editor.show_characters()
	var book: RefCounted = panel.book
	var keys := []
	for color in [Color.RED,Color.BLUE]:
		var ref: Dictionary = book.attach(sample(temp,color),"Анфас")
		var face := {"ref":ref,"marks":[[51,62],[109,62],[80,136]],"size":[160,160]}
		var look: Dictionary = book.approve({"name":"Герой","look":"Взрослый","keep":"Глаза"},[ref],"","",face)
		assert(look,book.error)
		keys.append(Brief.key(look))
	panel.refresh()
	panel.tabs.current_tab = 2
	var state := Model.fresh()
	state.actors.append(Model.actor(1))
	state.actors[0].key = keys[0]
	state.actors[1].key = keys[1]
	var stage: Dictionary = book.attach(sample(temp,Color.WHITE),"Композиция")
	panel.receive_stage(stage,state)
	panel.roles.select(0)
	var dialog = panel.open_wardrobe()
	await process_frame
	await process_frame
	assert(dialog.size.x <= 1070 and dialog.size.y <= 590)
	dialog.title_field.text = "Офис"
	dialog.part_name.text = "Часы"
	dialog.kind.select(2)
	dialog.side.select(1)
	dialog.detail.text = "Белый циферблат"
	var detail := sample(temp,Color.YELLOW)
	dialog.attach(detail)
	dialog.add_part()
	dialog.part_name.text = "Куртка"
	dialog.detail.text = "Две молнии"
	dialog.attach(sample(temp,Color.PURPLE))
	dialog.state.select(3)
	dialog.commit()
	await process_frame
	assert(panel.cast[0].kit.items.size()==2)
	var kit: Dictionary = panel.cast[0].kit
	assert(kit.items[0].side == "Слева у героя")
	var hidden_file: String = kit.items[1].file
	var sample_file: String = kit.items[0].file
	var bad_items: Array = kit.items.duplicate(true)
	bad_items[0].file = book.data.looks[1].face.crop.file
	assert(book.add_kit(keys[0],"Копия",bad_items).is_empty())
	panel.roles.select(1)
	dialog = panel.open_wardrobe()
	await process_frame
	assert(dialog.picker.item_count==1)
	dialog.title_field.text = "Вечер"
	dialog.part_name.text = "Серьга"
	dialog.detail.text = "Кольцо"
	dialog.side.select(2)
	dialog.kind.select(2)
	dialog.state.select(1)
	dialog.commit()
	assert(dialog.visible and dialog.status.text.contains("видимую"))
	dialog.note.text = "Дуга из-под волос"
	dialog.commit()
	await process_frame
	assert(book.data.wardrobe.size()==2)
	state.actors.reverse()
	panel.receive_stage(stage,state)
	assert(panel.cast[1].kit == kit and panel.cast[0].kit.title=="Вечер")
	assert(panel.cast[1].wear[1].state=="Снят")
	var broken: Array = panel.cast.duplicate(true)
	broken[1].kit = panel.cast[0].kit
	broken[1].wear = panel.cast[0].wear
	assert(book.build(id,"start","X",broken).is_empty())
	assert(book.build(id,"start","X",panel.cast,[{"file":hidden_file,"view":"Деталь"}]).is_empty())
	panel.goal.text = "Два героя"
	panel.export_task(temp)
	assert(panel.output,book.error)
	var job: Dictionary = Projects.Storage.read(panel.output+"/manifest.json")
	assert(job.cast[1].refs.front().file == book.find(keys[0]).face.crop.file)
	assert(job.prompt.contains("№2.1") and job.prompt.contains("Слева у героя") and job.prompt.contains("Дуга из-под волос"))
	assert(job.prompt.contains("Куртка") and not job.prompt.contains("Две молнии"))
	var images := []
	for file in job.files:
		assert(file.file != hidden_file)
		if file.get("reference_role") == Kit.TAG:
			images.append(file)
	assert(images.size()==1 and images[0].slot==2 and images[0].file==sample_file)
	assert(FileAccess.get_sha256(panel.output.path_join(images[0].name)) == sample_file.get_basename())
	var last := Kit.last_outfit(book.data.jobs,kit.look_id)
	assert(last.id == kit.id and last.wear[1].state=="Снят")
	assert(not Kit.last_outfit([job,{"cast":[{"look_id":kit.look_id}]}],kit.look_id))
	assert(not Kit.last_outfit([{"cast":[job.cast[1],job.cast[1]]}],kit.look_id))
	assert(not Kit.last_outfit([job],"other"))
	panel.tabs.current_tab = 2
	panel.roles.select(1)
	panel.cast[1].wear[1].state = "Виден"
	dialog = panel.open_wardrobe()
	await process_frame
	await process_frame
	assert(dialog.size.x <= 1070 and dialog.size.y <= 590)
	dialog.load_kit(0)
	dialog.restore.pressed.emit()
	assert(dialog.picker.selected == 1 and dialog.wear[1].state=="Снят")
	dialog.commit()
	await process_frame
	assert(book.data.wardrobe.size()==2 and panel.cast[1].wear[1].state=="Снят")
	panel.tabs.current_tab = 3
	var invalid: Dictionary = book.data.duplicate(true)
	invalid.jobs[0].cast[1].slot = 1
	assert(not Brief.valid(invalid))
	invalid = book.data.duplicate(true)
	invalid.jobs[0].prompt = job.prompt.replace("Белый циферблат","Другой цвет")
	assert(not Brief.valid(invalid))
	invalid = book.data.duplicate(true)
	invalid.jobs[0].files.filter(func(f):return f.file==sample_file)[0].piece=2
	assert(not Brief.valid(invalid))
	invalid = book.data.duplicate(true)
	invalid.jobs[0].cast[1].wear[0].state="Скрыт"
	assert(not Brief.valid(invalid))
	invalid = book.data.duplicate(true)
	invalid.wardrobe[0].title="Переписано"
	assert(not book.save(invalid))
	# Kit variants append; the earlier order and shot notes remain frozen.
	var parts: Array = kit.items.duplicate(true)
	parts[0].detail = "Новый ремешок"
	assert(book.add_kit(keys[0],"Офис",parts))
	assert(book.data.jobs.front().cast[1].kit == kit)
	assert(book.data.wardrobe.size()==3)
	panel.submit(sample(temp,Color.BROWN))
	var candidate: String = panel.current_result().id
	assert(book.confirm_face(candidate,1,[],"manual"))
	assert(book.confirm_face(candidate,2,[],"manual"))
	panel.fill_results()
	assert(panel.accept_button.disabled and not book.review(candidate,true,""))
	dialog = panel.check_kit()
	await process_frame
	await process_frame
	assert(dialog.size.x <= 1070 and dialog.size.y <= 590)
	dialog.decide(1)
	dialog.commit()
	await process_frame
	panel.next_role()
	assert(panel.selected_slot()==2)
	dialog = panel.check_kit()
	await process_frame
	dialog.decide(2)
	dialog.select_part(1)
	dialog.decide(1)
	dialog.commit()
	await process_frame
	assert(panel.accept_button.disabled and not book.review(candidate,true,""))
	assert(not book.confirm_kit(candidate,1,["ok","ok"]))
	panel.retry_job(temp)
	var retry: Dictionary = book.data.jobs.back()
	assert(retry.prompt.contains("Исправить у героя №2 · Аксессуар «Часы»"))
	assert(retry.cast == book.data.jobs.front().cast)
	panel.submit(sample(temp,Color.GREEN))
	assert(panel.current_result().get("wardrobe_checks",{}).is_empty())
	assert(panel.accept_button.disabled)
	panel.next_role()
	dialog = panel.check_kit()
	await process_frame
	var measure = dialog.compare_size()
	await process_frame
	await process_frame
	assert(measure and measure.choices.item_count == 1)
	assert(measure.size.x <= 1070 and measure.size.y <= 590)
	measure.left.marks = [[0,0],[100,0],[50,60],[70,60]]
	measure.right.marks = [[0,0],[0,50],[30,40],[30,50]]
	measure.update_ratio()
	assert(measure.readout.text.contains("+0.0 %"))
	measure.right.marks[3] = [30,51]
	measure.update_ratio()
	assert(measure.readout.text.contains("+10.0 %"))
	measure.right.marks[3] = [30,40]
	measure.update_ratio()
	assert(measure.readout.text.contains("короче"))
	measure.hide()
	dialog.select_part(1)
	assert(dialog.scale_button.disabled)
	dialog.hide()
	await process_frame
	panel.show_job(1)
	dialog = panel.check_kit()
	dialog.decide(2)
	dialog.commit()
	await process_frame
	panel.retry_job(temp)
	var second: Dictionary = book.data.jobs.back()
	assert(not second.prompt.contains("Исправить у героя №2"))
	assert(second.prompt.contains("Исправить у героя №1 · Аксессуар «Серьга»"))
	assert(second.files.size()==retry.files.size())
	panel.show_job(0)
	panel.next_role()
	dialog = panel.check_kit()
	await process_frame
	assert(dialog.decisions == ["issue","ok"])
	dialog.decide(1)
	dialog.commit()
	await process_frame
	assert(not panel.accept_button.disabled)
	var file: String = book.folder.path_join(sample_file)
	var bytes := FileAccess.get_file_as_bytes(file)
	assert(DirAccess.remove_absolute(file)==OK)
	assert(not book.review(candidate,true,""))
	var handle := FileAccess.open(file,FileAccess.WRITE)
	handle.store_buffer(bytes)
	handle.close()
	panel.request_accept()
	assert(panel.current_result().state=="accepted")
	assert(not book.confirm_kit(candidate,2,["issue","issue"]))
	# A round accessory can be resized on a new copy. No changes outside
	# the local radius, no check carryover, no patch for a removed piece.
	panel.show_job(2)
	var pin := Image.create_empty(160,160,false,Image.FORMAT_RGBA8)
	pin.fill(Color.BLACK)
	for y in range(90,111):
		for x in range(70,91):
			if Vector2i(x-80,y-100).length() <= 10:
				pin.set_pixel(x,y,Color.WHITE)
	assert(pin.save_png(temp+"/pin.png")==OK)
	panel.submit(temp+"/pin.png")
	var source: Dictionary = panel.current_result()
	assert(book.confirm_kit(source.id,2,["issue","ok"]))
	panel.fill_results()
	panel.next_role()
	dialog = panel.check_kit()
	measure = dialog.compare_size()
	measure.left.marks = [[10,10],[110,10],[52,100],[68,100]]
	measure.right.marks = [[10,10],[110,10],[70,100],[90,100]]
	measure.update_ratio()
	var patch: Dictionary = measure.geometry()
	assert(patch.target==16)
	for bad in [{"target":12},{"piece":2},{"piece":0},{"center":[6,6]},{"size":[161,160]}]:
		var broken_patch := patch.duplicate(true)
		broken_patch.merge(bad,true)
		assert(not book.resize_accessory(source.id,2,broken_patch))
	var preview = measure.preview()
	assert(preview)
	preview.confirmed.emit()
	await process_frame
	await process_frame
	var copy: Dictionary = panel.current_result()
	assert(copy.parent==source.id and copy.state=="pending" and copy.file!=source.file)
	assert(not copy.has("checks") and not copy.has("wardrobe_checks"))
	var image := Image.load_from_file(book.folder.path_join(copy.file))
	assert(image.get_pixel(89,100).r < 0.3 and image.get_pixel(87,100).r > 0.9)
	for y in 160:
		for x in 160:
			if Vector2i(x-80,y-100).length()>=20:
				assert(image.get_pixel(x,y)==pin.get_pixel(x,y))
	var fake := copy.duplicate(true)
	fake.id = Brief.uid()
	fake.file = source.file
	invalid = book.data.duplicate(true)
	invalid.results.append(fake)
	assert(not book.save(invalid))
	var handoff := projects.send(temp,"Копия",nodes,projects.folder_for(id))
	assert(handoff,projects.error)
	var other := projects.receive(handoff+"/project.json")
	assert(other,projects.error)
	var restored := Brief.new(projects.folder_for(other))
	assert(restored.intact(hidden_file) and restored.intact(sample_file))
	assert(restored.data.wardrobe == book.data.wardrobe and not restored.recovered)
	var fresh: Dictionary = restored.data.jobs.front().duplicate(true)
	fresh.id = Brief.uid()
	fresh.project = other
	assert(restored.export_job(temp,fresh))
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS wardrobe")
	quit()
