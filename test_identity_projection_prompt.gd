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

func run():
	var temp := "user://projection-prompt-"+Brief.uid()
	assert(DirAccess.make_dir_recursive_absolute(temp+"/project") == OK)
	var book := Brief.new(temp+"/project")
	var image := Image.create_empty(400,400,false,Image.FORMAT_RGBA8)
	image.fill(Color.BEIGE)
	image.fill_rect(Rect2i(99,220,4,4),Color.BLACK)
	assert(image.save_png(temp+"/source.png") == OK)
	var ref := book.attach(temp+"/source.png","Анфас")
	var face := Face.record(image,[[136,190],[264,190],[200,386]])
	face.ref = ref
	var look := book.approve({"name":"A","look":"I","keep":"Родинка"},[ref],"","",face)
	assert(not look.is_empty())
	var cast := [{"key":Brief.key(look),"refs":[],"outfit":"","direction":"Анфас","turn":SurfaceMap.pose(0.0,0.0)}]
	var job := book.build("P","S","Чёрно-белая манга",cast)
	assert(not job.is_empty() and job.cast[0].requested_view_available)
	assert(job.prompt.contains("исходный ракурс: Анфас"))
	assert(job.prompt.contains("0.0° без поворота") and job.prompt.contains("0.0° без наклона"))
	assert(job.prompt.contains("не навязывай цвет или фотореализм") and job.prompt.contains("Не добавляй невидимые"))
	assert(job.prompt.contains("Свет и тени перестрой") and job.prompt.contains("не отражай их на другую щёку"))
	assert(job.files[0].reference_role == "primary_face" and job.files[1].reference_role == "surface_projection")
	assert(not book.export_job(temp,job).is_empty())
	cast[0].direction = "Профиль"
	cast[0].turn = SurfaceMap.pose(-65.5,4.5)
	job = book.build("P","S","Кадр",cast)
	assert(not job.is_empty() and not job.cast[0].requested_view_available)
	assert(job.prompt.contains("нет выбранного эталона «Профиль»"))
	assert(job.prompt.contains("65.5° влево") and job.prompt.contains("4.5° вниз"))
	clean(temp)
	print("PASS identity projection prompt")
	quit()
