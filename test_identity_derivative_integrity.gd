extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Face = preload("res://editor/face.gd")
const POINTS = [[65,50],[95,50],[80,100]]
const ZONE = [[60,35],[100,35],[100,45],[60,45]]

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for file in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for dir in DirAccess.get_directories_at(folder):
		clean(folder.path_join(dir))
	assert(DirAccess.remove_absolute(folder) == OK)

func run():
	var temp := "user://identity-derivative-"+Brief.uid()
	assert(DirAccess.make_dir_recursive_absolute(temp) == OK)
	var portrait := Image.create_empty(160,160,false,Image.FORMAT_RGBA8)
	portrait.fill(Color.GOLD)
	for x in range(60,100,2):
		portrait.fill_rect(Rect2i(x,35,1,10),Color.DARK_RED)
	var file := temp.path_join("portrait.png")
	assert(portrait.save_png(file) == OK)
	var book := Brief.new(temp)
	var ref := book.attach(file,"Анфас")
	var face := Face.record(portrait,POINTS)
	face.ref = ref
	face.skin = {"shape":{"version":1,"yaw":0,"pitch":0},"zones":{"Лоб":ZONE}}
	var look := book.approve({"name":"Fixture","look":"Adult","keep":"Face"},[ref],"","",face)
	assert(not look.is_empty())
	var job := book.build("fixture","start","Portrait",[{"key":Brief.key(look),"refs":[ref],"direction":"Front","outfit":""}])
	assert(not job.is_empty() and not book.export_job(temp,job).is_empty())
	var candidate := Image.create_empty(160,160,false,Image.FORMAT_RGBA8)
	candidate.fill(Color.GRAY)
	var source := temp.path_join("candidate.png")
	assert(candidate.save_png(source) == OK)
	var id := book.submit(job.id,source)
	assert(not id.is_empty())
	var parent: Dictionary = book.data.results[0]
	var stamp := book.stamp()
	var next := book.data.duplicate(true)
	var impostor := {"id":Brief.uid(),"job":job.id,"file":parent.file,"state":"pending","notes":"",
		"parent":id,"slot":1,"marks":POINTS,"size":[160,160],"keep_mouth":false}
	next.results.append(impostor)
	assert(Brief.valid(next))
	assert(not book.save(next))
	assert(book.stamp() == stamp)
	var fixed := book.imprint_face(id,1,POINTS)
	assert(not fixed.is_empty())
	var genuine: Dictionary = book.data.results[-1]
	next = book.data.duplicate(true)
	impostor = genuine.duplicate(true)
	impostor.id = Brief.uid()
	impostor.size = [161,160]
	next.results.append(impostor)
	assert(Brief.valid(next))
	assert(not book.save(next))
	var skin := book.transfer_skin(id,1,"Лоб",ZONE,0.8)
	assert(not skin.is_empty())
	next = book.data.duplicate(true)
	impostor = book.data.results[-1].duplicate(true)
	impostor.id = Brief.uid()
	impostor.file = parent.file
	next.results.append(impostor)
	assert(Brief.valid(next))
	assert(not book.save(next))
	impostor.file = book.data.results[-1].file
	impostor.skin_patch.size = [161,160]
	assert(Brief.valid(next))
	assert(not book.save(next))
	book = Brief.new(temp)
	assert(book.data.results.size() == 3)
	# Historical derivatives remain reviewable and further corrections chain
	# from the precise candidate selected by the author.
	assert(book.confirm_face(fixed,1,POINTS))
	assert(book.review(fixed,true,"Reviewed"))
	clean(temp)
	print("PASS identity derivative integrity")
	quit()
