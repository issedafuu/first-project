extends SceneTree

const Map = preload("res://editor/skin.gd")
const Brief = preload("res://editor/brief.gd")
const Face = preload("res://editor/face.gd")
const Projects = preload("res://editor/projects.gd")
const Model = preload("res://editor/blocking.gd")
const MARKS = [[136,190],[264,190],[200,386]]
const CHEEK = [[98,210],[155,215],[157,285],[99,278]]
const TARGET = [[212,91],[254,82],[268,141],[215,162]]
const KEY = "Щека слева на портрете"

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for f in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(f)) == OK)
	for d in DirAccess.get_directories_at(folder):
		clean(folder.path_join(d))
	assert(DirAccess.remove_absolute(folder) == OK)

func draw_marks(dialog, points: Array):
	for p in points:
		var e := InputEventMouseButton.new()
		e.pressed = true
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = dialog.placement()*Vector2(p[0],p[1])
		dialog._gui_input(e)
		e.pressed = false
		dialog._gui_input(e)
	await process_frame
	assert(dialog.marks.size() == points.size())

func centroid(image: Image) -> Vector2:
	var s := Vector2.ZERO
	var n := 0
	for y in image.get_height():
		for x in image.get_width():
			var c := image.get_pixel(x,y)
			if c.r > 0.8 and c.g < 0.1 and c.a > 0.9:
				s += Vector2(x+0.5,y+0.5)
				n += 1
	return s/n if n else Vector2.INF

func geometry():
	# A foreground triangle must win even if the hidden cheek is drawn last.
	var texture := Image.create_empty(4,2,false,Image.FORMAT_RGBA8)
	texture.fill(Color.BLUE)
	texture.fill_rect(Rect2i(0,0,2,2),Color.RED)
	for sequence in [[0,1],[1,0]]:
		var out := Image.create_empty(4,4,false,Image.FORMAT_RGBA8)
		var depth := PackedFloat32Array()
		depth.resize(16)
		depth.fill(-INF)
		for z in sequence:
			var uv := Vector2(2*z,0)
			Map.triangle(out,depth,texture,Vector3(0,0,z),Vector3(4,0,z),Vector3(0,4,z),uv,uv,uv)
		assert(out.get_pixel(1,1) == Color.BLUE)
	assert(not Map.valid_pose(Map.pose(INF)))
	assert(not Map.valid_pose({"version":1,"yaw":0,"pitch":0,"width":0}))
	assert(not Map.valid_quad([[1,1],[9,9],[9,1],[1,9]],Vector2i(12,12)))
	assert(not Map.valid_quad([[1,1],[9,1],[8,1],[1,9]],Vector2i(12,12)))
	assert(not Map.valid_quad(TARGET,Vector2i(20,20)))
	assert(Map.valid_quad(CHEEK,Vector2i(400,400)))
	var map := Map.quad(TARGET)
	var unit := [Vector2.ZERO,Vector2.RIGHT,Vector2.ONE,Vector2.DOWN]
	for i in 4:
		assert(Map.at(map,unit[i]).distance_to(Vector2(TARGET[i][0],TARGET[i][1]))<0.001)
	var img := Image.create_empty(400,400,false,Image.FORMAT_RGBA8)
	img.fill(Color("9e8873"))
	var face := Face.record(img,MARKS)
	assert(Map.suggest(img,face,Map.pose(0),CHEEK,face) == CHEEK)
	assert(Map.suggest(img,face,Map.pose(65),CHEEK,face).is_empty())
	assert(Map.suggest(img,face,Map.pose(32),CHEEK,face).size() == 4)
	# The landmark record is individually valid, but the fit to this
	# portrait would shrink vertical anatomy by roughly 3x.
	var squeezed := Face.record(img,[[136,190],[264,190],[200,260]])
	assert(Face.valid_marks(squeezed))
	assert(Map.suggest(img,face,Map.pose(0),CHEEK,squeezed).is_empty())
	# Uniform scale is not a deformation or an identity error.
	var smaller := Face.record(img,[[168,195],[232,195],[200,293]])
	assert(Map.suggest(img,face,Map.pose(0),CHEEK,smaller).size() == 4)
	# A transparent hole in the approved portrait is not observed skin.
	var incomplete := img.duplicate() as Image
	incomplete.fill_rect(Rect2i(117,238,28,30),Color.TRANSPARENT)
	assert(Map.suggest(incomplete,face,Map.pose(0),CHEEK,face).is_empty())

	var beside_nose := [[225,235],[238,235],[238,255],[225,255]]
	assert(Map.suggest(img,face,Map.pose(0),beside_nose,face) == beside_nose)
	assert(Map.suggest(img,face,Map.pose(42),beside_nose,face).is_empty())
	var p := Map.vertex(23,42,Map.pose(0))
	var src := Map.source_point(face,p.x,p.y)
	img.fill_rect(Rect2i(Vector2i(src)-Vector2i(6,6),Vector2i(13,13)),Color.RED)
	var last: Image
	for angle in [0,30,58,87,-85]:
		var projection := Map.render(img,face,Map.pose(angle),320)
		var c := centroid(projection)
		if angle == -85:
			assert(not c.is_finite())
		else:
			var projected := Map.project(p,Basis(Vector3.UP,deg_to_rad(angle)),320)
			assert(c.distance_to(Vector2(projected.x,projected.y)) < 1.5)
		if angle == 30:
			last = projection
	assert(Map.render(img,face,Map.pose(30),320).get_data() == last.get_data())
	assert(Map.render(img,face,Map.pose(30,18),320).get_data() != last.get_data())
	var state := Model.fresh()
	Model.focus(state,0,false,45)
	assert(Map.stage_pose(state,state.actors[0]).yaw == -45)
	state.actors[0].turn = 180
	assert(Map.stage_pose(state,state.actors[0]).is_empty())
	# Same room/camera, two actors with different lateral/depth positions.
	# Their skin guides must expose opposite cheeks instead of both frontal.
	state = Model.fresh()
	state.view.merge({"orbit":0,"elevation":0,"roll":0,"aim_x":0,"aim_y":Model.head_center(state.actors[0]).y,"aim_z":0,"distance":2.0},true)
	var left: Dictionary = state.actors[0]
	left.x = -1.0
	var right := Model.actor(1)
	right.x = 1.0
	state.actors.append(right)
	assert(Map.stage_pose(state,left).yaw == -27)
	assert(Map.stage_pose(state,right).yaw == 27)
	right.z = 1.0
	assert(Map.stage_pose(state,right).yaw == 45)
	# A centered close-up has no spurious pitch. Elevation changes the
	# direction to that head rather than assuming it is at screen centre.
	state.view.aim_y += 0.5
	assert(Map.stage_pose(state,right).is_empty())
	state.view.aim_y -= 0.25
	assert(Map.stage_pose(state,right).pitch == 14)
	# Roll changes screen alignment, not visibility; eye/chin fit handles it.
	var before_roll := Map.stage_pose(state,left)
	state.view.roll = 35
	assert(Map.stage_pose(state,left) == before_roll)


func run():
	geometry()
	var temp := "user://skin-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var nodes := {"start":{"text":"A"}}
	var id := projects.create("Кожа",nodes)
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = temp+"/draft.json"
	editor.projects = projects
	root.add_child(editor)
	assert(editor.switch_project(id) == "")
	var panel = editor.show_characters()
	var source := Image.create_empty(400,400,false,Image.FORMAT_RGBA8)
	source.fill(Color("dfb591"))
	var uv := Vector2(0.35,0.44)
	var spot := Map.at(Map.quad(CHEEK),uv)
	source.fill_rect(Rect2i(Vector2i(spot)-Vector2i(2,2),Vector2i(5,5)),Color("432813"))
	source.fill_rect(Rect2i(110,260,26,2),Color("8b5c3a"))
	var frame := Image.create_empty(400,400,false,Image.FORMAT_RGBA8)
	frame.fill(Color("71788c"))
	assert(source.save_png(temp+"/first.png") == OK and frame.save_png(temp+"/frame.png") == OK)
	panel.fields.name.text = "A"
	panel.fields.look.text = "I"
	panel.fields.keep.text = "Родинка и складка"
	panel.attach(temp+"/first.png")
	var face = panel.pin_face()
	await process_frame
	await draw_marks(face.canvas,MARKS)
	var setup = face.open_surface()
	await process_frame
	await process_frame
	assert(setup.size.x <= 1070 and setup.size.y <= 590)
	setup.switch_zone(1)
	await draw_marks(setup.left,CHEEK)
	setup.fields.jaw.value = 0.9
	assert(not setup.apply_button.disabled and setup.zones.has(KEY))
	setup.commit()
	await process_frame
	face.confirm()
	await process_frame
	panel.approve()
	var look: Dictionary = panel.book.data.looks[0]
	assert(look.face.skin.zones.has(KEY) and is_equal_approx(look.face.skin.shape.jaw,0.9))
	var state := Model.fresh()
	state.actors[0].key = Brief.key(look)
	Model.focus(state,0,false,45)
	panel.tabs.current_tab = 2
	panel.receive_stage(panel.book.attach(temp+"/frame.png","Композиция"),state)
	assert(panel.cast[0].turn.yaw == -45)
	var guide = panel.open_projection()
	await process_frame
	guide.angle_to(42)
	guide.commit()
	await process_frame
	panel.goal.text = "Портрет"
	panel.export_task(temp)
	assert(panel.output and panel.book.data.jobs.size() == 1)
	var job: Dictionary = Projects.Storage.read(panel.output+"/manifest.json")
	var role: Dictionary = job.cast[0]
	assert(role.turn.yaw == 42 and is_equal_approx(role.turn.jaw,0.9))
	assert(role.face == look.face.crop.file and role.refs.front() == look.face.crop)
	assert(job.files[1].reference_role == "surface_projection" and job.files[1].slot == 1)
	assert(FileAccess.get_sha256(panel.output.path_join(job.files[1].name)) == role.projection.file.get_basename())
	assert(job.prompt.contains("проекцию кожи"))
	var broken: Dictionary = panel.book.data.duplicate(true)
	broken.jobs[0].cast[0].turn.width = 1.25
	assert(not Brief.valid(broken))
	broken = panel.book.data.duplicate(true)
	broken.looks[0].face.skin.zones[KEY][0] = [-1,0]
	assert(not Brief.valid(broken))
	panel.submit(temp+"/frame.png")
	var parent: Dictionary = panel.current_result()
	face = panel.check_face()
	await process_frame
	await draw_marks(face.canvas,MARKS)
	face.method.select(1)
	face.refresh()
	var patch = face.open_surface()
	await process_frame
	patch.suggest_zone()
	assert(patch.left.marks.size() == 4)
	var initial_quad: Array = patch.left.marks.duplicate(true)
	assert(not patch.spot_button.disabled)
	patch.spot_button.pressed.emit()
	assert(patch.left.marks == initial_quad and patch.status.text.contains("Нет однозначной"))
	assert(panel.current_result().id == parent.id)
	patch.erase_zone()
	await draw_marks(patch.left,TARGET)
	assert(not patch.apply_button.disabled)
	patch.preview_patch()
	assert(patch.show_patch)
	patch.commit()
	await process_frame
	await process_frame
	var result: Dictionary = panel.current_result()
	assert(result.parent == parent.id and result.state == "pending" and result.skin_patch.zone == KEY)
	assert(panel.accept_button.disabled)
	var changed := Image.load_from_file(panel.book.folder.path_join(result.file))
	var dst := Vector2i(Map.at(Map.quad(TARGET),uv))
	assert(changed.get_pixelv(dst).r < frame.get_pixelv(dst).r-0.18)
	assert(changed.get_pixel(234,110).b > changed.get_pixel(234,110).r)
	var inv := Map.quad(TARGET).inverse()
	for y in 400:
		for x in 400:
			if not Rect2(0,0,1,1).has_point(Map.at(inv,Vector2(x+0.5,y+0.5))):
				assert(changed.get_pixel(x,y) == frame.get_pixel(x,y))
	face = panel.check_face()
	await process_frame
	assert(face.canvas.marks.is_empty())
	face.method.select(1)
	face.refresh()
	face.confirm()
	await process_frame
	panel.request_accept()
	assert(panel.current_result().state == "accepted")
	var handoff := projects.send(temp,"Копия",nodes,projects.folder_for(id))
	var other := projects.receive(handoff+"/project.json")
	assert(other)
	var restored := Brief.new(projects.folder_for(other))
	assert(restored.intact(role.projection.file) and restored.data.results.back().skin_patch.zone == KEY)
	var retry: Dictionary = restored.data.jobs.front().duplicate(true)
	retry.id = Brief.uid()
	retry.project = other
	assert(restored.export_job(temp,retry))
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS skin projection")
	quit()
