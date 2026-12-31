extends SceneTree

const Projects = preload("res://editor/projects.gd")
const Brief = preload("res://editor/brief.gd")
const Publisher = preload("res://editor/publisher.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	var dir := DirAccess.open(folder)
	dir.include_hidden = true
	for file in dir.get_files():
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for name in dir.get_directories():
		clean(folder.path_join(name))
	assert(DirAccess.remove_absolute(folder) == OK)

# Deliberately synthetic rasters: exercise exact asset identity, never
# pretend this fixture measures artistic likeness.
func fixture(path: String, tint: Color, spot: Vector2i):
	var image := Image.create_empty(96,96,false,Image.FORMAT_RGBA8)
	image.fill(tint)
	image.fill_rect(Rect2i(spot,Vector2i(2,2)),Color.BLACK)
	assert(image.save_png(path) == OK)

func packet_equal(before: String, after: String, manifest: Dictionary):
	assert(FileAccess.get_file_as_bytes(before.path_join("prompt.txt")) == FileAccess.get_file_as_bytes(after.path_join("prompt.txt")))
	for item in manifest.files:
		var first := before.path_join(item.name)
		var second := after.path_join(item.name)
		assert(FileAccess.file_exists(first) and FileAccess.file_exists(second))
		assert(FileAccess.get_sha256(first) == item.sha256)
		assert(FileAccess.get_file_as_bytes(first) == FileAccess.get_file_as_bytes(second))

func run():
	var temp := "user://multiview-exchange-"+Brief.uid()
	var projects := Projects.new(temp.path_join("projects"))
	var graph := {"start":{"text":"A"}}
	var id := projects.create("Test multi-view",graph)
	assert(id != "")
	var base := projects.folder_for(id)
	var book := Brief.new(base)
	fixture(temp+"/front.png",Color.BEIGE,Vector2i(33,50))
	fixture(temp+"/right.png",Color.GRAY,Vector2i(52,54))
	fixture(temp+"/left.png",Color.LIGHT_GRAY,Vector2i(16,54))
	fixture(temp+"/result.png",Color.DIM_GRAY,Vector2i(55,53))
	var front := book.attach(temp+"/front.png","Анфас")
	var right := book.attach(temp+"/right.png","Три четверти")
	var left := book.attach(temp+"/left.png","Профиль")
	var refs := [front,right,left]
	var records := {"version":1,"views":[
		{"ref":front,"yaw":0,"size":[96,96],"marks":{"freckle":[33,50],"scar":[68,48]}},
		{"ref":right,"yaw":60,"size":[96,96],"marks":{"freckle":[52,54],"scar":null}},
		{"ref":left,"yaw":-80,"size":[96,96],"marks":{"freckle":null,"scar":[16,54]}}]}
	var fields := {"name":"Fixture person","look":"Initial","keep":"Persistent neutral marks"}
	var first := book.approve(fields,refs,"","",{},records)
	assert(not first.is_empty() and first.multiview == records)
	var old_job := book.build(id,"start","Fixture first",[{ "key":book.key(first),"direction":"Три четверти","outfit":"","view_yaw":58,"refs":[front]}])
	assert(not old_job.is_empty())
	var old_role: Dictionary = old_job.cast[0]
	assert(old_role.multiview_reference == records.views[1] and right in old_role.refs)
	assert(old_job.files.any(func(item): return item.file == right.file and item.slot == 1 and item.reference_role == "multiview_actual"))
	var first_packet := book.export_job(temp,old_job)
	assert(first_packet != "")
	# Update the real-view annotations without mutating the preceding
	# revision or any historical assignment using that reference.
	var updated := records.duplicate(true)
	updated.views[1].marks.freckle = [53,55]
	var second := book.approve(fields,refs,first.character_id,first.look_id,{},updated)
	assert(not second.is_empty() and second.look_revision == 2)
	assert(book.find(book.key(first)).multiview == records and second.multiview == updated)
	var job := book.build(id,"start","Fixture second",[{ "key":book.key(second),"direction":"Три четверти","outfit":"","view_yaw":58,"refs":[front]}])
	assert(not job.is_empty() and job.cast[0].multiview_reference == updated.views[1])
	var second_packet := book.export_job(temp,job)
	assert(second_packet != "")
	var result := book.submit(job.id,temp+"/result.png")
	assert(result != "" and book.review(result,true,"Neutral test acceptance"))
	var frame := Brief.asset(book.data.results.back())
	graph.start.shot = {"back":frame}
	var handoff := projects.send(temp,"Handoff",graph,base)
	assert(handoff != "")
	var other := projects.receive(handoff.path_join("project.json"))
	assert(other != "" and other != id)
	var restored := Brief.new(projects.folder_for(other))
	assert(restored.data == Projects.Storage.read(book.index))
	for ref in refs:
		assert(restored.intact(ref.file))
		assert(FileAccess.get_file_as_bytes(book.folder.path_join(ref.file)) == FileAccess.get_file_as_bytes(restored.folder.path_join(ref.file)))
	assert(restored.find(book.key(first)).multiview == Projects.Storage.read(book.index).looks[0].multiview)
	assert(restored.find(book.key(second)).multiview == Projects.Storage.read(book.index).looks[1].multiview)
	for i in 2:
		var source_packet: String = [first_packet,second_packet][i]
		var manifest: Dictionary = Projects.Storage.read(source_packet.path_join("manifest.json"))
		assert(restored.data.jobs[i] == manifest)
		var again: Dictionary = restored.data.jobs[i].duplicate(true)
		again.id = Brief.uid()
		again.project = other
		var copy_packet := restored.export_job(temp,again)
		assert(copy_packet != "")
		packet_equal(source_packet,copy_packet,manifest)
		var saved: Dictionary = Projects.Storage.read(copy_packet.path_join("manifest.json"))
		saved.id = manifest.id
		saved.project = manifest.project
		assert(saved == manifest)
	var publisher := Publisher.new()
	publisher.template = temp+"/template"
	assert(DirAccess.make_dir_absolute(publisher.template) == OK)
	for name in Publisher.FILES:
		assert(Projects.Storage.write(publisher.template.path_join(name),{"fixture":true}))
	var release := publisher.publish(temp,projects,other,graph)
	assert(release != "")
	var novel := release.path_join("novel")
	assert(not DirAccess.dir_exists_absolute(novel.path_join("identity")))
	assert(DirAccess.get_files_at(novel.path_join("art")) == PackedStringArray([frame]))
	assert(FileAccess.get_sha256(novel.path_join("art/"+frame)) == FileAccess.get_sha256(temp+"/result.png"))
	assert(not Projects.Storage.read(novel.path_join("project.json")).has("author_identity"))
	assert(not FileAccess.get_file_as_string(novel.path_join("story.json")).contains("freckle"))
	clean(temp)
	print("PASS multiview author exchange")
	quit()
