extends SceneTree

const Projects = preload("res://editor/projects.gd")
const Brief = preload("res://editor/brief.gd")
const MarkPatch = preload("res://editor/mark_patch.gd")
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

func pixels(path: String, source: bool) -> Image:
	# Synthetic graphite-like fine variation with one distinct tiny dark mark.
	# All three manual patch locations have compatible tone and opaque pixels.
	var image := Image.create_empty(100,90,false,Image.FORMAT_RGBA8)
	for y in 90:
		for x in 100:
			var light := 0.72+float((x*13+y*7)%7-3)*0.004+(0.04 if source else 0.0)
			image.set_pixel(x,y,Color(light,light,light,1.0))
	var center := Vector2i(44 if source else 30,40)
	for y in range(-2,3):
		for x in range(-2,3):
			if x*x+y*y <= 4:
				image.set_pixelv(center+Vector2i(x,y),Color(0.12,0.12,0.12))
	assert(image.save_png(path) == OK)
	return image

func replace_bytes(path: String, bytes: PackedByteArray):
	var file := FileAccess.open(path,FileAccess.WRITE)
	assert(file != null)
	file.store_buffer(bytes)
	file.close()

func run():
	var temp := "user://mark-patch-workflow-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var nodes := {"start":{"text":"A"}}
	var id := projects.create("Mark patch fixture",nodes)
	assert(id != "")
	var book := Brief.new(projects.folder_for(id))
	pixels(temp+"/source.png",true)
	var original := pixels(temp+"/candidate.png",false)
	var ref := book.attach(temp+"/source.png","Три четверти")
	assert(not ref.is_empty())
	var multiview := {"version":1,"views":[{"ref":ref,"yaw":25,"size":[100,90],
		"marks":{"mole":[44,40],"hidden":null}}]}
	var look := book.approve({"name":"Fixture","look":"Neutral","keep":"Visible mark"},[ref],"","",{},multiview)
	assert(not look.is_empty() and not look.has("face"))
	var job := book.build(id,"start","Fixture shot",[{"key":Brief.key(look),"direction":"Три четверти","outfit":"","refs":[ref],"view_yaw":25}])
	assert(not job.is_empty() and not book.export_job(temp,job).is_empty())
	var parent := book.submit(job.id,temp+"/candidate.png")
	assert(parent != "")
	var parent_item: Dictionary = book.data.results.back().duplicate(true)
	var source_path := book.folder.path_join(ref.file)
	var parent_path := book.folder.path_join(parent_item.file)
	var source_bytes := FileAccess.get_file_as_bytes(source_path)
	var parent_bytes := FileAccess.get_file_as_bytes(parent_path)
	var patch := {"version":1,"ref":ref,"label":"mole","size":[100,90],"source":[30,40],
		"target":[50,40],"donor":[70,40],"radius":5,"quad":[[15,20],[85,20],[85,65],[15,65]]}
	assert(MarkPatch.valid_patch(patch))
	var frozen := patch.duplicate(true)
	var preview := MarkPatch.render(original,patch)
	assert(preview != null and preview.get_data() != original.get_data())
	assert(preview.get_pixel(30,40).r > 0.6 and preview.get_pixel(50,40).r < 0.3)
	var stamp := book.stamp()
	var snapshot := book.data.duplicate(true)
	# Wrong view or label, hidden and unknown labels, candidate dimension and
	# geometry errors cannot append a derivative or change review decisions.
	for kind in ["view","hidden","missing","size","overlap"]:
		var bad := frozen.duplicate(true)
		match kind:
			"view": bad.ref.view = "Профиль"
			"hidden": bad.label = "hidden"
			"missing": bad.label = "unannotated"
			"size": bad.size = [101,90]
			"overlap": bad.target = bad.source.duplicate()
		assert(book.move_landmark(parent,1,bad) == "" and not book.error.is_empty())
	assert(book.move_landmark(parent,0,patch) == "" and book.move_landmark(parent,2,patch) == "")
	assert(book.data == snapshot and book.stamp() == stamp)
	# SHA-addressed files must survive untouched; cannot silently fall back.
	replace_bytes(source_path,parent_bytes)
	assert(book.move_landmark(parent,1,patch) == "" and not book.error.is_empty())
	replace_bytes(source_path,source_bytes)
	replace_bytes(parent_path,source_bytes)
	assert(book.move_landmark(parent,1,patch) == "" and not book.error.is_empty())
	replace_bytes(parent_path,parent_bytes)
	assert(book.data == snapshot and book.stamp() == stamp)
	# New candidate is a dedicated pending immutable copy with no review proof
	# and exact reproduction from the original candidate, not an approved image.
	patch = JSON.parse_string(JSON.stringify(patch))
	var child := book.move_landmark(parent,1,patch)
	assert(child != "")
	var item: Dictionary = book.data.results.back().duplicate(true)
	assert(item.id == child and child != parent and item.parent == parent and item.slot == 1 and item.job == job.id)
	assert(item.state == "pending" and item.notes == "" and not item.has("checks"))
	assert(item.mark_patch == JSON.parse_string(JSON.stringify(frozen)) and item.file != parent_item.file and item.file.get_extension() == "png")
	var child_path := book.folder.path_join(item.file)
	var child_bytes := FileAccess.get_file_as_bytes(child_path)
	assert(book.intact(item.file) and Brief.same_pixels(preview,Image.load_from_file(child_path)))
	assert(FileAccess.get_file_as_bytes(parent_path) == parent_bytes and FileAccess.get_file_as_bytes(source_path) == source_bytes)
	assert(book.data.results[0] == parent_item and book.find(Brief.key(look)) == look)
	assert(not FileAccess.file_exists(book.root.path_join("art").path_join(Brief.asset(item))))
	# Mutating the caller's patch or public result history cannot alter saved
	# derivative parameters or bypass reproducibility checks.
	patch.source[0] = 31
	patch.quad[0][0] = 16
	assert(book.data.results.back().mark_patch == JSON.parse_string(JSON.stringify(frozen)))
	var altered := book.data.duplicate(true)
	altered.results.back().mark_patch.radius = 4
	assert(not book.save(altered) and book.data.results.back().mark_patch == JSON.parse_string(JSON.stringify(frozen)))
	assert(book.review(parent,false,"Rejected original"))
	assert(book.move_landmark(parent,1,frozen) == "" and not book.error.is_empty())
	assert(book.review(child,true,"Author checked synthetic local copy"))
	assert(book.move_landmark(child,1,frozen) == "" and not book.error.is_empty())
	# Author exchange preserves parent, visible source and child with original
	# metadata bytes and reproducible pixel result. Player contains only the
	# final explicitly accepted frame, never identity or parent/source media.
	var accepted: Dictionary = book.data.results.back().duplicate(true)
	var frame := Brief.asset(accepted)
	nodes.start.shot = {"back":frame}
	var handoff := projects.send(temp,"Handoff",nodes,book.root)
	assert(handoff != "")
	var other := projects.receive(handoff.path_join("project.json"))
	assert(other != "" and other != id)
	var restored := Brief.new(projects.folder_for(other))
	assert(not restored.locked and not restored.recovered and restored.data == Projects.Storage.read(book.index))
	assert(restored.data.results.back().mark_patch == JSON.parse_string(JSON.stringify(frozen)) and restored.data.results.back().parent == parent)
	assert(FileAccess.get_file_as_bytes(restored.folder.path_join(parent_item.file)) == parent_bytes)
	assert(FileAccess.get_file_as_bytes(restored.folder.path_join(ref.file)) == source_bytes)
	assert(FileAccess.get_file_as_bytes(restored.folder.path_join(item.file)) == child_bytes)
	var copied := restored.landmark_review_input(child,1,ref)
	assert(not copied.is_empty() and copied.record.marks.mole[0] == 44 and copied.record.marks.mole[1] == 40)
	var replay := MarkPatch.render(Image.load_from_file(restored.folder.path_join(parent_item.file)),restored.data.results.back().mark_patch)
	assert(Brief.same_pixels(replay,copied.frame))
	var publisher := Publisher.new()
	publisher.template = temp+"/template"
	assert(DirAccess.make_dir_absolute(publisher.template) == OK)
	for name in Publisher.FILES:
		assert(Projects.Storage.write(publisher.template.path_join(name),{"fixture":true}))
	var release := publisher.publish(temp,projects,other,nodes)
	assert(release != "")
	var novel := release.path_join("novel")
	assert(not DirAccess.dir_exists_absolute(novel.path_join("identity")))
	assert(DirAccess.get_files_at(novel.path_join("art")) == PackedStringArray([frame]))
	assert(FileAccess.get_file_as_bytes(novel.path_join("art/"+frame)) == child_bytes)
	for name in ["project.json","story.json"]:
		var runtime_text := FileAccess.get_file_as_string(novel.path_join(name))
		for author_only in ["mark_patch","\"donor\"","\"quad\"",parent_item.file,ref.file,parent,Brief.key(look)]:
			assert(not runtime_text.contains(author_only))
	clean(temp)
	print("PASS mark patch workflow and author exchange")
	quit()
