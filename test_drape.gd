extends SceneTree

const Model = preload("res://editor/blocking.gd")
const Drape = preload("res://editor/drape.gd")
const Volume = preload("res://editor/volume.gd")

func _initialize():
	var stage := Model.fresh()
	var a: Dictionary = stage.actors[0]
	assert(Model.valid(stage,{}) and Drape.solve(a).is_empty())
	for bad in [null,{},Model.fabric_settings(0),Model.fabric_settings(4),{"material":1,"length":10,"ease":3,"wind":0}]:
		a.fabric = bad
		assert(not Model.valid(stage,{}))
	a.fabric = Model.fabric_settings(1)
	var baseline := stage.duplicate(true)
	var flat := Drape.solve(a)
	assert(stage == baseline and Model.valid(stage,{}))
	for i in 3:
		var panel: Drape = flat[i]
		assert(panel.points.size() == (panel.rows+1)*panel.sides)
		for j in panel.points.size():
			assert(panel.points[j].is_finite() and is_finite(panel.strain[j]))
			if panel.fixed[j]:
				assert(panel.points[j] == panel.anchors[j])
	assert(flat[2].points == Drape.solve(a)[2].points)
	a.le = 113
	var bent := Drape.solve(a)
	assert(bent[2].points != flat[2].points and bent[1].points == flat[1].points)
	assert(bent[2].strain.to_byte_array() != flat[2].strain.to_byte_array())
	a.fabric.length = 9
	var loose := Drape.solve(a)
	assert(loose[2].points != bent[2].points and loose[0].points == bent[0].points)
	a.fabric.material = 3
	var heavy := Drape.solve(a)
	assert(heavy[2].points != loose[2].points)
	a.fabric.wind = 1
	var gust := Drape.solve(a)
	a.fabric.wind = -1
	var reverse := Drape.solve(a)
	var shift := 0.0
	for i in gust[0].points.size():
		shift += gust[0].points[i].x-reverse[0].points[i].x
	assert(shift > 0)
	for pose in [2,4,5]:
		Model.pose(a,pose)
		a.bend = 55
		a.la = 120
		a.le = 145
		a.fabric.ease = 6
		for panel in Drape.solve(a):
			for p in panel.points:
				assert(p.is_finite() and p.length() < 3)
	# At full flexion pushing away from one segment alone can bury the
	# sleeve in the other one, especially with thick cloth.
	for material in [1,2,3]:
		var raised := Model.actor(0)
		raised.le = 145
		raised.fabric = Model.fabric_settings(material)
		var sleeve: Drape = Drape.solve(raised)[2]
		var b := sleeve.arm_pose
		for i in sleeve.points.size():
			var p := sleeve.points[i]
			assert(p.distance_to(Geometry3D.get_closest_point_to_segment(p,b.root,b.joint)) >= .066-.00005)
			assert(p.distance_to(Geometry3D.get_closest_point_to_segment(p,b.joint,b.end)) >= .054-.00005)
			assert(sleeve.strain[i] < .45)
	stage = baseline
	var v := Volume.new()
	var tone := v.study(stage,192,1)
	var z := v.depth.duplicate()
	assert(v.panels.size()==1)
	assert(v.study(stage,192,4).get_data()!=tone.get_data() and v.depth == z)
	var found := false
	for i in v.depth.size():
		if v.strain_buffer[i] != -10:
			assert(v.surfaces[i] == Volume.Surface.CLOTH)
			assert(v.inspect(Vector2i(i%v.width,i/v.width),true).contains("кроя"))
			found = true
			break
	assert(found)
	stage.actors[0].erase("fabric")
	v.study(stage,192,1)
	assert(v.panels.is_empty() and v.depth != z)
	print("PASS drape")
	quit()
