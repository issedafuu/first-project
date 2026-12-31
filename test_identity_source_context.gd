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
	var temp := "user://identity-context-"+Brief.uid()
	assert(DirAccess.make_dir_recursive_absolute(temp+"/project") == OK)
	var book := Brief.new(temp+"/project")
	var image := Image.create_empty(400,800,false,Image.FORMAT_RGBA8)
	image.fill(Color.BEIGE)
	image.fill_rect(Rect2i(99,220,4,4),Color.BLACK)
	image.fill_rect(Rect2i(50,500,110,80),Color.BLUE)
	assert(image.save_png(temp+"/source.png") == OK)
	var ref := book.attach(temp+"/source.png","В полный рост")
	var face := Face.record(image,[[136,190],[264,190],[200,386]])
	face.ref = ref
	var look := book.approve({"name":"A","look":"I","keep":"Родинка"},[ref],"","",face)
	assert(not look.is_empty())
	var cast := [{"key":Brief.key(look),"refs":[ref],"outfit":"Куртка","direction":"В полный рост"}]
	var job := book.build("P","S","Кадр",cast)
	assert(not job.is_empty() and job.cast[0].requested_view_available)
	assert(job.cast[0].refs == [look.face.crop,ref])
	assert(job.files.size() == 2 and job.files[0].reference_role == "primary_face" and job.files[1].reference_role == "body")
	assert(job.prompt.contains("исходный лист: В полный рост") and job.prompt.contains("не копируй посторонних людей"))
	var out := book.export_job(temp,job)
	assert(not out.is_empty() and FileAccess.get_sha256(out.path_join(job.files[1].name)) == ref.file.get_basename())
	cast[0].refs = []
	job = book.build("P","S","Кадр",cast)
	assert(not job.is_empty() and not job.cast[0].requested_view_available and job.files.size() == 1)
	assert(job.prompt.contains("нет выбранного эталона «В полный рост»"))
	cast[0].direction = "Профиль"
	cast[0].turn = SurfaceMap.pose(0.0,0.0)
	job = book.build("P","S","Кадр",cast)
	assert(not job.is_empty() and not job.cast[0].requested_view_available)
	assert(job.prompt.contains("ракурс «Профиль» расходится") and job.files.back().reference_role == "surface_projection")
	assert(Brief.projection_conflicts("Анфас",60) and not Brief.projection_conflicts("Профиль",90))
	assert(not Brief.projection_conflicts("Три четверти",45) and Brief.projection_conflicts("Три четверти",0))
	clean(temp)
	print("PASS identity source context")
	quit()
