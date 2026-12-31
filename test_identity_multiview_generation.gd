extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Face = preload("res://editor/face.gd")
const SurfaceMap = preload("res://editor/skin.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for f in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(f)) == OK)
	for d in DirAccess.get_directories_at(folder):
		clean(folder.path_join(d))
	assert(DirAccess.remove_absolute(folder) == OK)

func sample(book: RefCounted, path: String, kind: String, color: Color) -> Dictionary:
	var image := Image.create_empty(400,400,false,Image.FORMAT_RGBA8)
	image.fill(color)
	image.fill_rect(Rect2i(99,220,4,4),Color.BLACK)
	assert(image.save_png(path) == OK)
	return book.attach(path,kind)

func run():
	var temp := "user://multiview-generation-"+Brief.uid()
	assert(DirAccess.make_dir_recursive_absolute(temp+"/project") == OK)
	var book := Brief.new(temp+"/project")
	var front := sample(book,temp+"/front.png","Анфас",Color.BEIGE)
	var left := sample(book,temp+"/left.png","Профиль",Color.GOLD)
	var right := sample(book,temp+"/right.png","Три четверти",Color.LIGHT_BLUE)
	var pose := sample(book,temp+"/pose.png","Поза",Color.GRAY)
	var source := Image.load_from_file(temp+"/front.png")
	var face := Face.record(source,[[136,190],[264,190],[200,386]])
	face.ref = front
	var left_record := {"ref":left,"yaw":-80,"size":[400,400],"marks":{"Родинка":[98,222],"Шрам":null}}
	var right_record := {"ref":right,"yaw":40,"size":[400,400],"marks":{"Родинка":null,"Шрам":[220,110]}}
	var front_record := {"ref":front,"yaw":0,"size":[400,400],"marks":{"Родинка":[99,220]}}
	var data := {"version":1,"views":[left_record,right_record,front_record]}
	var look := book.approve({"name":"A","look":"I","keep":"Родинка"},[front,left,right,pose],"","",face,data)
	assert(not look.is_empty())
	var cast := [{"key":Brief.key(look),"refs":[pose],"outfit":"Куртка","direction":"Три четверти","turn":SurfaceMap.pose(44,0)}]
	var job := book.build("P","S","Кадр",cast,[],0,true)
	assert(not job.is_empty() and job.cast[0].multiview_requested_yaw == 44)
	assert(job.cast[0].multiview_reference == right_record)
	assert(job.cast[0].refs[0] == look.face.crop and job.cast[0].refs[1] == right)
	assert(pose in job.cast[0].refs and left not in job.cast[0].refs)
	assert(job.files[0].reference_role == "primary_face" and job.files[1].reference_role == "multiview_actual")
	assert(job.files.back().reference_role == "surface_projection")
	assert(job.prompt.contains("не к пикселям нового кадра") and job.prompt.contains("40.0°"))
	assert(job.prompt.contains("Метка «Родинка»: скрыта") and job.prompt.contains("220.0, 110.0"))
	assert(job.prompt.contains("Неразмеченные признаки неизвестны") and job.style_preset == Brief.GRAPHITE_ID)
	var out := book.export_job(temp,job)
	assert(not out.is_empty() and FileAccess.get_sha256(out.path_join(job.files[1].name)) == right.file.get_basename())
	cast[0].turn = SurfaceMap.pose(-76,0)
	job = book.build("P","S","Кадр",cast)
	assert(job.cast[0].multiview_reference == left_record)
	cast[0].turn = SurfaceMap.pose(85,0)
	job = book.build("P","S","Кадр",cast)
	assert(job.cast[0].multiview_requested_yaw == 85 and not job.cast[0].has("multiview_reference"))
	assert(job.prompt.contains("нет утверждённого размеченного изображения") and not job.prompt.contains("реальный утверждённый размеченный ракурс"))
	cast[0].erase("turn")
	cast[0].direction = "Профиль"
	job = book.build("P","S","Кадр",cast)
	assert(not job.cast[0].has("multiview_requested_yaw"))
	cast[0].direction = "Анфас"
	job = book.build("P","S","Кадр",cast)
	assert(job.cast[0].multiview_reference == front_record and job.cast[0].refs[0] == look.face.crop)
	assert(job.cast[0].refs[1] == front and job.files[1].reference_role == "multiview_actual")
	assert(book.export_job(temp,job) != "")
	cast[0].direction = "Профиль"
	cast[0].view_yaw = -75
	cast[0].refs = [left,pose]
	job = book.build("P","S","Кадр",cast)
	assert(job.cast[0].multiview_reference == left_record and job.cast[0].refs.count(left) == 1)
	assert(book.export_job(temp,job) != "")
	cast[0].multiview_reference = right_record
	assert(book.build("P","S","Кадр",cast).is_empty())
	# Generic same-label three-quarter refs do not encode a signed side.
	# Reproduce the actual pilot ordering: opposite reference first, closest
	# signed observed reference after it. An unpinned look must promote that
	# real angle, while retaining (not mirroring) the opposite support view.
	var opposite := sample(book,temp+"/opposite.png","Три четверти",Color.PURPLE)
	var near_record := right_record.duplicate(true)
	near_record.yaw = 25
	var opposite_record := {"ref":opposite,"yaw":-45,"size":[400,400],"marks":{"Шрам":[250,102]}}
	var signed_data := {"version":1,"views":[opposite_record,front_record,near_record]}
	var signed_refs := [opposite,front,right,pose]
	var unpinned := book.approve({"name":"B","look":"I","keep":"Шрам"},signed_refs,"","",{},signed_data)
	assert(not unpinned.is_empty())
	var signed_cast := [{"key":Brief.key(unpinned),"refs":signed_refs,"outfit":"Куртка","direction":"Три четверти","view_yaw":40}]
	job = book.build("P","S","Кадр",signed_cast)
	assert(job.cast[0].multiview_reference == near_record)
	assert(job.cast[0].refs == [right,opposite,front,pose])
	assert(job.cast[0].primary_reference == job.files[0].name and job.files[0].reference_role == "primary_face" and job.files[0].file == right.file)
	assert(job.files[1].file == opposite.file and job.files[1].reference_role == "support_face")
	assert(job.prompt.contains("Файл %s — эталон противоположной стороны (-45.0°)" % job.files[1].name))
	assert(job.prompt.contains("Основной эталон лица — "+job.files[0].name))
	assert(book.export_job(temp,job) != "")
	# A deliberately omitted closest source is attached once, first; callers
	# still retain all other selected source files (including opposite poses).
	signed_cast[0].refs = [opposite,front,pose]
	job = book.build("P","S","Кадр",signed_cast)
	assert(job.cast[0].refs == [right,opposite,front,pose])
	signed_cast[0].view_yaw = 80
	job = book.build("P","S","Кадр",signed_cast)
	assert(not job.cast[0].has("multiview_reference"))
	assert(job.prompt.contains("нет утверждённого размеченного изображения"))
	assert(job.prompt.contains("эталон противоположной стороны"))
	# The same inputs with an immutable pinned portrait preserve its priority.
	var pinned := book.approve({"name":"B","look":"Pinned","keep":"Шрам"},signed_refs,"","",face,signed_data)
	assert(not pinned.is_empty())
	signed_cast[0].key = Brief.key(pinned)
	signed_cast[0].refs = signed_refs
	signed_cast[0].view_yaw = 40
	job = book.build("P","S","Кадр",signed_cast)
	assert(job.cast[0].refs == [pinned.face.crop,right,opposite,pose])
	assert(job.cast[0].primary_reference == job.files[0].name and job.files[0].reference_role == "primary_face")
	assert(job.files[1].reference_role == "multiview_actual" and job.files[1].file == right.file)
	assert(book.export_job(temp,job) != "")
	clean(temp)
	print("PASS identity multiview generation")
	quit()
