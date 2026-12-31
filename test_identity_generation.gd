extends SceneTree

const Brief = preload("res://editor/brief.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for file in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for dir in DirAccess.get_directories_at(folder):
		clean(folder.path_join(dir))
	assert(DirAccess.remove_absolute(folder) == OK)

func sample(book: RefCounted, path: String, kind: String, shade: Color) -> Dictionary:
	var image := Image.create_empty(8,8,false,Image.FORMAT_RGBA8)
	image.fill(shade)
	assert(image.save_png(path) == OK)
	return book.attach(path,kind)

func run():
	var temp := "user://identity-generation-"+Brief.uid()
	assert(DirAccess.make_dir_recursive_absolute(temp+"/project") == OK)
	var book := Brief.new(temp+"/project")
	var pose := sample(book,temp+"/pose.png","Поза",Color.BLUE)
	var profile := sample(book,temp+"/profile.png","Профиль",Color.RED)
	var face := sample(book,temp+"/face.png","Лицо",Color.GOLD)
	var expression := sample(book,temp+"/expression.png","Эмоции",Color.GREEN)
	var front := sample(book,temp+"/front.png","Анфас",Color.PURPLE)
	var first := book.approve({"name":"Герой","look":"Взрослый","keep":"Глаза и подбородок"},[pose,front,expression,face,profile])
	var second := book.approve({"name":"Герой","look":"Подросток","keep":"Глаза и подбородок"},[front,pose],first.character_id)
	assert(not first.is_empty() and not second.is_empty())
	var stage := sample(book,temp+"/stage.png","Композиция",Color.BROWN)
	stage.figures = [{"color":"Охра","key":Brief.key(first)},{"color":"Бирюзовый","key":Brief.key(second)}]
	assert(book.add_style("Карандаш",temp+"/expression.png"))
	var cast := [
		{"key":Brief.key(first),"outfit":"Синий шарф","direction":"Слева, профиль, крупный план"},
		{"key":Brief.key(second),"outfit":"Пальто","direction":"Справа, анфас, улыбка","refs":[front]}
	]
	var unchanged := cast.duplicate(true)
	var plain := book.build("project","scene","Кадр",cast)
	var ink := book.build("project","scene","Кадр",cast,[],0,true)
	assert(ink.style == 0 and ink.style_preset == Brief.GRAPHITE_ID)
	assert(ink.prompt.contains(Brief.GRAPHITE_PROMPT) and not plain.prompt.contains(Brief.GRAPHITE_PROMPT))
	assert(ink.files == plain.files and ink.cast == plain.cast)
	assert(book.build("project","scene","Кадр",cast,[],1,true).is_empty())
	var job := book.build("project","scene","Кадр",cast,[stage],1)
	assert(not job.is_empty() and cast == unchanged)
	assert(job.cast[0].requested_view == "Профиль" and job.cast[0].requested_view_available)
	assert(job.cast[0].refs == [profile,face,front,expression,pose])
	assert(job.cast[0].primary_reference == "01_02.png" and job.cast[0].slot == 1)
	assert(job.cast[1].refs == [front] and job.cast[1].slot == 2)
	assert(job.files.size() == 8 and job.files[1].reference_role == "primary_face")
	assert(job.files[2].reference_role == "support_face")
	assert(job.files[4].reference_role == "expression" and job.files[5].reference_role == "pose")
	assert(job.prompt.contains("Основной эталон лица — 01_02.png") and job.prompt.contains("Глаза и подбородок"))
	assert(job.prompt.contains("Синий шарф") and job.prompt.contains("Карандаш"))
	assert(job.prompt.contains("Охра — персонаж №1") and job.prompt.contains("Бирюзовый — персонаж №2"))
	var out := book.export_job(temp,job)
	assert(not out.is_empty() and Brief.valid(book.data))
	var manifest: Dictionary = Brief.Storage.read(out+"/manifest.json")
	assert(manifest.cast[0].primary_reference == "01_02.png")
	for file in manifest.files:
		assert(FileAccess.get_sha256(out.path_join(file.name)) == file.sha256)
	assert(manifest.prompt == FileAccess.get_file_as_string(out+"/prompt.txt"))
	assert(job.cast[1].expression_requested and not job.cast[1].expression_reference_available)
	assert(job.prompt.contains("Нет выбранного листа эмоций"))
	var emotional := [{"key":Brief.key(first),"outfit":"","direction":"Улыбка, профиль"}]
	var emotion_job := book.build("project","scene","Кадр",emotional)
	assert(emotion_job.cast[0].refs == [profile,expression,face,front,pose])
	assert(emotion_job.cast[0].expression_reference_available and emotion_job.files[1].reference_role == "expression")
	assert(emotion_job.prompt.contains("Мимику уточни по листу эмоций"))
	# Explicit selection must never silently acquire extra images.
	cast[0].refs = [pose]
	var missing_face := book.build("project","scene","Кадр",cast)
	assert(missing_face.cast[0].refs == [pose] and missing_face.cast[0].primary_reference.is_empty())
	assert(not missing_face.cast[0].requested_view_available)
	assert(missing_face.prompt.contains("нет выбранного эталона лица") and missing_face.prompt.contains("нет выбранного эталона «Профиль»"))
	cast[0].refs = [front,face]
	var missing_angle := book.build("project","scene","Кадр",cast)
	assert(not missing_angle.cast[0].requested_view_available and missing_angle.cast[0].primary_reference == "01_01.png")
	assert(missing_angle.cast[0].refs == [face,front])
	# Ambiguous 3D mapping is rejected instead of silently pointing to the first duplicate.
	var duplicates := [cast[0],cast[0].duplicate(true),cast[1]]
	assert(book.build("project","scene","Кадр",duplicates,[stage]).is_empty())
	assert(book.build("project","scene","Кадр",[{}]).is_empty())
	assert(book.build("project","scene","Кадр",cast,[],2).is_empty())
	assert(Brief.requested_view("3/4, full body") == "Три четверти")
	assert(Brief.requested_view("Close-up, smile") == "Лицо")
	var ink_dir := book.export_job(temp,ink)
	assert(not ink_dir.is_empty())
	assert(Brief.Storage.read(ink_dir+"/manifest.json").style_preset == Brief.GRAPHITE_ID)
	assert(Brief.new(temp+"/project").data.jobs.back().prompt == ink.prompt)
	# Wrong bytes cannot be exported even though an old reference key exists.
	assert(DirAccess.remove_absolute(book.folder.path_join(face.file)) == OK)
	assert(book.export_job(temp,missing_angle).is_empty())
	clean(temp)
	print("PASS identity generation reference ranking")
	quit()
