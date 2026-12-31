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

func run():
	var temp := "user://identity-multiview-"+Brief.uid()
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
	var legacy := book.approve(fields,refs)
	assert(not legacy.is_empty() and not legacy.has("multiview"))
	var data := {"version":1,"views":[
		{"ref":first,"yaw":0,"size":[160,160],"marks":{"scar":[70,80],"mole":[105,90]}},
		{"ref":second,"yaw":70,"roll":11.5,"size":[160,160],"marks":{"scar":[90,80],"mole":null}}]}
	var stamp := book.stamp()
	var wrong := data.duplicate(true)
	wrong.views[0].size = [161,160]
	assert(book.approve(fields,refs,legacy.character_id,legacy.look_id,{},wrong).is_empty())
	assert(book.stamp() == stamp)
	wrong = data.duplicate(true)
	wrong.views[0].ref = {"file":"0".repeat(64)+".png","view":"Анфас"}
	assert(book.approve(fields,refs,legacy.character_id,legacy.look_id,{},wrong).is_empty())
	assert(book.stamp() == stamp)
	var approved := book.approve(fields,refs,legacy.character_id,legacy.look_id,{},data)
	assert(approved.look_revision == 2 and approved.multiview == data)
	data.views[0].marks.scar[0] = 50
	data.views[1].roll = -7.5
	assert(book.find(Brief.key(approved)).multiview.views[0].marks.scar[0] == 70)
	assert(book.find(Brief.key(approved)).multiview.views[1].roll == 11.5)
	var preserved := book.approve(fields,refs,approved.character_id,approved.look_id)
	assert(preserved.look_revision == 3 and preserved.multiview == approved.multiview)
	assert(book.approve(fields,[first],approved.character_id,approved.look_id).is_empty())
	var next := book.data.duplicate(true)
	next.looks[1].multiview.views[0].marks.scar[0] = 50
	assert(not book.save(next))
	next = book.data.duplicate(true)
	next.looks[1].multiview.views[1].roll = 12.5
	assert(not book.save(next))
	book = Brief.new(temp)
	assert(book.data.looks.size() == 3 and book.data.looks[-1].multiview.views[1].marks.mole == null)
	assert(book.data.looks[-1].multiview.views[1].roll == 11.5)
	assert(not book.data.looks[-1].multiview.views[0].has("roll"))
	# A generation manifest can cite only the nearest approved record from
	# the exact historical look and must include its real ref in the role.
	var job := book.build("fixture","start","Portrait",[{"key":Brief.key(approved),"refs":refs,"direction":"Profile","outfit":""}])
	assert(not job.is_empty())
	var role: Dictionary = job.cast[0]
	role.multiview_requested_yaw = 70
	role.view_yaw = 70
	role.multiview_reference = approved.multiview.views[0].duplicate(true)
	next = book.data.duplicate(true)
	next.jobs.append(job)
	assert(not Brief.valid(next))
	role.multiview_reference = book.find(Brief.key(approved)).multiview.views[1]
	assert(Brief.valid(next))
	role.multiview_reference = role.multiview_reference.duplicate(true)
	role.multiview_reference.marks.scar[0] = 10
	assert(not Brief.valid(next))
	role.multiview_reference = book.find(Brief.key(approved)).multiview.views[1].duplicate(true)
	role.multiview_reference.roll = 12.5
	assert(not Brief.valid(next))
	role.multiview_reference.erase("roll")
	assert(not Brief.valid(next))
	role.multiview_reference = book.find(Brief.key(approved)).multiview.views[1]
	role.multiview_requested_yaw = -70
	assert(not Brief.valid(next))
	role.view_yaw = -70
	assert(not Brief.valid(next))
	role.erase("multiview_reference")
	assert(Brief.valid(next))
	var cleared := book.approve(fields,[first],approved.character_id,approved.look_id,{},{})
	assert(cleared.look_revision == 4 and not cleared.has("multiview"))
	assert(book.find(Brief.key(approved)).multiview.views.size() == 2)
	# Omitting annotations after an explicit clear must not resurrect old data.
	var final := book.approve(fields,[first],approved.character_id,approved.look_id)
	assert(final.look_revision == 5 and not final.has("multiview"))
	clean(temp)
	print("PASS identity multiview")
	quit()
