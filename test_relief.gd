extends SceneTree

const Model = preload("res://editor/blocking.gd")
const Volume = preload("res://editor/volume.gd")
const Relief = preload("res://editor/relief.gd")
const Probe = preload("res://editor/ink_probe.gd")

func _initialize():
	const Guide = preload("res://editor/guide_marks.gd")
	var marks := Guide.visible(PackedByteArray([2,2,2,0,1,1,1,0,3,3,0,0,4,4,4,0]),Vector2i(8,2))
	assert(Guide.valid(marks) and marks.size()==2)
	assert(marks["Охра"]==[[1875,2500],[6875,2500]] and marks["Бирюзовый"].size()==1)
	assert(not Guide.valid({"Охра":[[20,0],[10,0]]}) and not Guide.valid({"x":[[10,20]]}))
	assert(Guide.visible(PackedByteArray([0,2,2,0]),Vector2i(2,2)).is_empty())
	var stage := Model.preset(1)
	var v := Volume.new()
	stage["relief"] = 1
	assert(not Model.valid(stage,{}))
	stage.relief = true
	assert(Model.valid(stage,{}))
	var before := stage.duplicate(true)
	var wide := v.study(stage,192,1)
	assert(v.surfaces.has(Volume.Surface.PANE) and stage == before)
	assert(wide.get_data()==v.study(stage,192,1).get_data())
	var a: Dictionary = stage.actors.front()
	a.face = Model.defaults(Model.FACE)
	var head := Relief.new(a)
	assert(head.points.size()==(Relief.ROWS+1)*Relief.SLICES)
	for i in head.points.size():
		assert(head.points[i].is_finite() and is_equal_approx(head.normals[i].length(),1.0))
	assert(head.profile(.04,.005)<head.profile(.04,.026))
	var nose := head.profile(0,-.026)
	a.face.nose_projection = 1.24
	a.face.eye_spacing = 1.19
	var changed := Relief.new(a)
	assert(changed.profile(0,-.026)>nose and changed.lid(1,0).x>head.lid(1,0).x)
	for angle in [0,40,-65,90]:
		Model.focus(stage,0,false,angle)
		v.study(stage,224,1)
		assert(v.surfaces.has(Volume.Surface.EYE))
		if angle == 0:
			assert(v.visible_eyes()["Охра"].size()==2)
		if angle == 90:
			assert(v.visible_eyes()["Охра"].size()==1)
		assert(v.surfaces.has(Volume.Surface.SKIN))
		for i in v.depth.size():
			if v.depth[i]<1e6:
				assert(v.normals_buffer[i].is_normalized())
	var eyes := [[.25,.25],[.5,.25]]
	var target := Vector2i(1280,720)
	var check := Probe.framing(target,eyes,target/2,eyes)
	assert(check.offset.is_zero_approx() and check.scale == 0 and check.angle == 0)
	check = Probe.framing(target,[[.25,.5],[.75,.5]],target,eyes)
	assert(check.offset.is_equal_approx(Vector2(12.5,25)) and is_equal_approx(check.scale,100))
	assert(Probe.framing(target,eyes,Vector2i(300,400),eyes).has("error"))
	assert(Probe.framing(target,eyes,target,[eyes[1],eyes[0]]).has("error"))
	assert(Probe.framing(target,[eyes[0],eyes[0]],target,eyes).has("error"))
	const Dialog = preload("res://editor/blocking_dialog.gd")
	stage = Model.fresh()
	stage["relief"] = true
	stage.actors[0].fabric = Model.fabric_settings(2)
	var first := Dialog.draw_preview(stage.duplicate(true),128,0)
	stage.view.orbit = -34
	var again := Dialog.draw_preview(stage.duplicate(true),128,2,first.cache)
	assert(first.cache.panels[0][0] == again.cache.panels[0][0])
	assert(again.image.get_data() == Volume.new().study(stage,128,2).get_data())
	stage.actors[0].le = 70
	var moved := Dialog.draw_preview(stage.duplicate(true),128,0,first.cache)
	assert(moved.cache.panels[0][0] != first.cache.panels[0][0])
	print("PASS relief")
	quit()
