extends SceneTree

const Brief = preload("res://editor/brief.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for f in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(f)) == OK)
	for d in DirAccess.get_directories_at(folder):
		clean(folder.path_join(d))
	assert(DirAccess.remove_absolute(folder) == OK)

func sample(book: RefCounted, path: String, kind: String, color: Color, size: int) -> Dictionary:
	var image := Image.create_empty(size,size,false,Image.FORMAT_RGBA8)
	image.fill(color)
	assert(image.save_png(path) == OK)
	return book.attach(path,kind)

func run():
	var temp := "user://multiview-calibration-prompt-"+Brief.uid()
	assert(DirAccess.make_dir_recursive_absolute(temp+"/project") == OK)
	var book := Brief.new(temp+"/project")
	var front := sample(book,temp+"/front.png","Анфас",Color.BEIGE,400)
	var right := sample(book,temp+"/right.png","Три четверти",Color.LIGHT_BLUE,800)
	var left := sample(book,temp+"/left.png","Профиль",Color.GOLD,400)
	var tilted := sample(book,temp+"/tilted.png","Три четверти",Color.GREEN,400)
	var front_record := {"ref":front,"yaw":0,"size":[400,400],"marks":{"Начало":[100,100],"Масштаб":[102,200],"Шрам":[140,160],"Родинка":null}}
	var right_record := {"ref":right,"yaw":40,"size":[800,800],"marks":{"Начало":[200,200],"Масштаб":[204,400],"Шрам":[280,320],"Родинка":null}}
	var left_record := {"ref":left,"yaw":-80,"size":[400,400],"marks":{"Начало":[100,100],"Масштаб":null,"Шрам":[140,160]}}
	var tilted_record := {"ref":tilted,"yaw":-40,"size":[400,400],"marks":{"Начало":[100,100],"Масштаб":[180,110],"Шрам":[140,160]}}
	var data := {"version":1,"views":[front_record,right_record,left_record,tilted_record],"calibration":{"origin":"Начало","scale":"Масштаб"}}
	var look := book.approve({"name":"A","look":"I","keep":"Шрам"},[front,right,left,tilted],"","",{},data)
	assert(not look.is_empty())
	var cast := [{"key":Brief.key(look),"refs":[front],"outfit":"Куртка","direction":"Три четверти","view_yaw":40}]
	var job := book.build("P","S","Кадр",cast,[],0,true)
	assert(not job.is_empty() and job.cast[0].multiview_reference == right_record)
	assert(job.prompt.contains("280.0, 320.0") and job.prompt.contains("35.000% ширины и 40.000% высоты"))
	assert(job.prompt.contains("Смещение от начала: (0.4000, 0.6000).") and job.prompt.contains("не 3D-геометрия"))
	assert(job.prompt.contains("Метка «Родинка»: скрыта") and job.prompt.contains("Неразмеченные признаки неизвестны"))
	assert(job.style_preset == Brief.GRAPHITE_ID)
	assert(not book.export_job(temp,job).is_empty())
	cast[0].view_yaw = 0
	job = book.build("P","S","Кадр",cast)
	assert(job.prompt.contains("140.0, 160.0") and job.prompt.contains("35.000% ширины и 40.000% высоты"))
	assert(job.prompt.contains("Смещение от начала: (0.4000, 0.6000)."))
	cast[0].view_yaw = -80
	job = book.build("P","S","Кадр",cast)
	assert(job.prompt.contains("35.000% ширины и 40.000% высоты") and job.prompt.contains("Относительные смещения не вычислены"))
	assert(not job.prompt.contains("Смещение от начала:") and not job.prompt.contains("Метка «Родинка»"))
	cast[0].view_yaw = -40
	job = book.build("P","S","Кадр",cast)
	assert(job.prompt.contains("35.000% ширины и 40.000% высоты") and job.prompt.contains("Относительные смещения не вычислены"))
	assert(not job.prompt.contains("Смещение от начала:"))
	# A historical catalogue may be structurally valid but have false image
	# dimensions. Hash matching does not establish the coordinate basis.
	# Reopen such a revision, reject its annotated job without writing files,
	# and let the author explicitly approve a corrected new revision.
	var repair := book.approve({"name":"A","look":"I","keep":"Шрам"},[front,right,left,tilted],look.character_id,look.look_id,{},data)
	assert(not repair.is_empty())
	cast[0].key = Brief.key(repair)
	cast[0].view_yaw = 40
	var prepared := book.build("P","S","Кадр",cast)
	assert(not prepared.is_empty())
	var corrupted := book.data.duplicate(true)
	corrupted.looks[-1].multiview.views[1].size = [900,900]
	assert(Brief.valid(corrupted))
	assert(Brief.Storage.write(book.index,corrupted))
	book = Brief.new(temp+"/project")
	assert(not book.locked and not book.recovered and book.intact(right.file))
	assert(not book.multiview_images_intact(corrupted.looks[-1].multiview))
	assert(not book.multiview_view_intact(corrupted.looks[-1].multiview.views[1]))
	assert(book.multiview_view_intact(front_record))
	assert(book.multiview_images_intact({}))
	assert(not book.multiview_images_intact({"views":null}))
	assert(not book.multiview_images_intact({"views":[{}]}))
	var stamp := book.stamp()
	assert(book.build("P","S","Кадр",cast).is_empty())
	assert(book.error.contains("размер"))
	# A manually supplied/retried manifest also cannot bypass this check.
	prepared.cast[0].multiview_reference = book.find(Brief.key(repair)).multiview.views[1].duplicate(true)
	var next := book.data.duplicate(true)
	next.jobs.append(prepared)
	assert(Brief.valid(next))
	assert(not book.save(next))
	assert(book.export_job(temp,prepared).is_empty())
	assert(book.error.contains("размер"))
	assert(not DirAccess.dir_exists_absolute(temp.path_join("Frame-"+prepared.id.left(12))))
	assert(book.stamp() == stamp)
	# Other actual annotated views remain usable, even if an unselected view
	# has invalid metadata. A repair can preserve all historical revisions.
	cast[0].view_yaw = 0
	assert(not book.build("P","S","Кадр",cast).is_empty())
	var fixed := book.approve({"name":"A","look":"I","keep":"Шрам"},[front,right,left,tilted],look.character_id,look.look_id,{},data)
	assert(fixed.look_revision == repair.look_revision+1)
	cast[0].key = Brief.key(fixed)
	cast[0].view_yaw = 40
	assert(book.multiview_images_intact(fixed.multiview))
	assert(not book.export_job(temp,book.build("P","S","Кадр",cast)).is_empty())
	# The exact helper checks bytes even when altered dimensions still match.
	assert(DirAccess.copy_absolute(temp+"/front.png",book.folder.path_join(left.file)) == OK)
	assert(not book.multiview_view_intact(left_record))
	assert(not book.multiview_images_intact(fixed.multiview))
	assert(DirAccess.copy_absolute(temp+"/left.png",book.folder.path_join(left.file)) == OK)
	assert(book.multiview_images_intact(fixed.multiview))
	clean(temp)
	print("PASS identity multiview calibration prompt")
	quit()
