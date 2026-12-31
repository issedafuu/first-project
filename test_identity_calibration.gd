extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Multiview = preload("res://editor/multiview.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for file in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for dir in DirAccess.get_directories_at(folder):
		clean(folder.path_join(dir))
	assert(DirAccess.remove_absolute(folder) == OK)

func run():
	var temp := "user://identity-calibration-"+Brief.uid()
	assert(DirAccess.make_dir_recursive_absolute(temp) == OK)
	var image := Image.create_empty(160,160,false,Image.FORMAT_RGBA8)
	image.fill(Color.GOLD)
	var front := temp.path_join("front.png")
	assert(image.save_png(front) == OK)
	image.fill(Color.CORAL)
	var side := temp.path_join("side.png")
	assert(image.save_png(side) == OK)
	var book := Brief.new(temp)
	var first := book.attach(front,"Анфас")
	var second := book.attach(side,"Профиль")
	var refs := [first,second]
	var fields := {"name":"Fixture","look":"Adult","keep":"Face"}
	var uncalibrated := {"version":1,"views":[
		{"ref":first,"yaw":0,"size":[160,160],"marks":{"root":[70,80],"tip":[105,90]}},
		{"ref":second,"yaw":70,"size":[160,160],"marks":{"root":[90,80],"tip":null,"chin":[90,100]}}]}
	assert(Multiview.valid({},refs))
	assert(Multiview.valid(uncalibrated,refs))
	var old := book.approve(fields,refs,"","",{},uncalibrated)
	assert(not old.is_empty() and not old.multiview.has("calibration"))
	var data := uncalibrated.duplicate(true)
	var stamp := book.stamp()
	for invalid in [null,{},[],{"origin":"root"},{"origin":"root","scale":"root"},
		{"origin":"root","scale":"missing"},{"origin":" root","scale":"tip"},
		{"origin":"root","scale":7},{"origin":"root","scale":"tip","other":true}]:
		data.calibration = invalid
		assert(not Multiview.valid(data,refs))
		assert(book.approve(fields,refs,old.character_id,old.look_id,{},data).is_empty())
		assert(book.stamp() == stamp)
	data.calibration = {"origin":"root","scale":"tip"}
	assert(Multiview.valid(data,refs))
	assert(Multiview.nearest(data,70).ref == second)
	# Existence is the schema rule, not evidence of geometric observability.
	var incomplete := data.duplicate(true)
	incomplete.views[0].marks.root = null
	incomplete.views[1].marks.root = null
	incomplete.calibration.scale = "chin"
	assert(Multiview.valid(incomplete,refs))
	incomplete.extra = true
	assert(not Multiview.valid(incomplete,refs))
	var approved := book.approve(fields,refs,old.character_id,old.look_id,{},data)
	assert(approved.look_revision == 2 and approved.multiview == data)
	data.calibration.origin = "tip"
	assert(book.find(Brief.key(approved)).multiview.calibration.origin == "root")
	var preserved := book.approve(fields,refs,old.character_id,old.look_id)
	assert(preserved.look_revision == 3 and preserved.multiview == approved.multiview)
	var other := book.approve(fields,refs,old.character_id)
	assert(other.look_id != old.look_id and not other.has("multiview"))
	var next := book.data.duplicate(true)
	next.looks[1].multiview.calibration = {"origin":"tip","scale":"root"}
	assert(Brief.valid(next))
	assert(not book.save(next))
	book = Brief.new(temp)
	assert(book.data.looks.size() == 4)
	assert(book.find(Brief.key(approved)).multiview.calibration == {"origin":"root","scale":"tip"})
	var removed := book.approve(fields,refs,old.character_id,old.look_id,{},uncalibrated)
	assert(removed.look_revision == 4 and not removed.multiview.has("calibration") and removed.multiview.views.size() == 2)
	var final := book.approve(fields,refs,old.character_id,old.look_id)
	assert(final.look_revision == 5 and not final.multiview.has("calibration"))
	assert(book.find(Brief.key(approved)).multiview.calibration == {"origin":"root","scale":"tip"})
	clean(temp)
	print("PASS identity calibration")
	quit()
