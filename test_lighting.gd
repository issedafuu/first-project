extends SceneTree
const Model = preload("res://editor/blocking.gd")
const Volume = preload("res://editor/volume.gd")

func check_additive():
	var s := Model.fresh()
	s.set_id = 1
	s.actors[0].fabric = Model.fabric_settings(2)
	s.view.merge({"orbit":0,"azimuth":-68,"altitude":26,"power":.6},true)
	s.light = Model.defaults(Model.LIGHT)
	var v := Volume.new()
	for relief in [false,true]:
		s.relief = relief
		s.light.power2 = 0
		var before := v.study(s,224,1).get_data()
		var z := v.depth.duplicate()
		var strain := v.strain_buffer.duplicate()
		var shadow := v.shadow.duplicate()
		for angle in [68,160]:
			s.light.merge({"azimuth2":angle,"altitude2":26,"power2":.6},true)
			var after := v.study(s,224,1,v.panels).get_data()
			assert(v.depth == z and v.strain_buffer == strain and v.shadow == shadow)
			var brighter := 0
			for i in z.size():
				assert(after[3*i]>=before[3*i])
				if strain[i]!=-10 and after[3*i]>before[3*i]:
					brighter += 1
			assert(brighter>0)

func _initialize():
	check_additive()
	var s := Model.fresh()
	s.set_id = 1
	s.view.merge({"orbit":0,"azimuth":-68,"altitude":26,"power":.6},true)
	var v := Volume.new()
	var old := v.study(s,224,1).get_data()
	var z := v.depth.duplicate()
	var lids := v.eye_ids.duplicate()
	s.light = Model.defaults(Model.LIGHT)
	assert(old == v.study(s,224,1).get_data())
	var key := v.shadow.duplicate()
	s.light.merge({"azimuth2":68,"altitude2":26,"power2":.6},true)
	var both := v.study(s,224,1).get_data()
	assert(v.primary.maps.is_empty() and v.secondary.maps.is_empty())
	assert(both != old and v.shadow == key and v.depth == z and v.eye_ids == lids)
	var second := v.secondary.shadow.duplicate()
	var counts := Vector2i.ZERO
	for i in key.size():
		if key[i]==2 and second[i]==0:
			counts.x += 1
			var hint := v.inspect(Vector2i(i%224,i/224))
			assert(hint.contains("I: Падающая тень от") and hint.contains("II: Свет"))
		if key[i]==0 and second[i]==2:
			counts.y += 1
	assert(counts.x>50 and counts.y>50)
	# Source order cannot change the summed light, even in cast shadows.
	s.view.azimuth = 68
	s.light.azimuth2 = -68
	assert(both == v.study(s,224,1).get_data())
	assert(v.shadow == second and v.secondary.shadow == key)
	s.view.power = 0
	assert(old == v.study(s,224,1).get_data())
	assert(v.shadow.count(4)==z.size())
	s.light.power2 = 0
	var dark := v.study(s,224,1).get_data()
	s.light.bounce = .8
	assert(v.study(s,224,1).get_data()==dark)
	s.view.power = .6
	var bounce := v.study(s,224,1).get_data()
	s.light.bounce = 0
	assert(v.study(s,224,1).get_data()!=bounce)
	s.light.radius = 9
	var soft := v.study(s,224,1).get_data()
	assert(v.shadow.count(5)>0 and v.depth==z and v.eye_ids==lids)
	assert(soft==v.study(JSON.parse_string(JSON.stringify(s)),224,1).get_data())
	var alt := v.shadow.duplicate()
	s.light.power2 = .7
	s.light.radius2 = 7
	v.study(s,224,1)
	assert(v.shadow==alt and v.secondary.shadow.has(5))
	for i in Model.SCENARIOS.size():
		for u in [0.,.5,1.]:
			Model.set_light(s,i,u)
			assert(Model.valid(s,{}) and Model.valid_light(Model.light_snapshot(s)))
	for bad in [null,{"power2":1},[],0]:
		s.light=bad
		assert(not Model.valid(s,{}))
	for k in Model.LIGHT:
		s.light = Model.defaults(Model.LIGHT)
		s.light[k] = NAN
		assert(not Model.valid(s,{}))
		s.light[k] = Model.LIGHT[k][2]+.01
		assert(not Model.valid(s,{}))
	# A narrow mullion must be identifiable on the receiving floor.
	s = Model.fresh()
	s.set_id = 1
	s.actors[0].x = -2
	s.view.merge({"azimuth":180,"altitude":45,"orbit":0,"elevation":30,"distance":4,"aim_y":.35},true)
	v.study(s,256,1)
	var frame := v.primary.blocker.find(Volume.Surface.FRAME)
	assert(frame>=0 and v.inspect(Vector2i(frame%256,frame/256)).contains("Переплёт"))
	print("PASS lighting")
	quit()
