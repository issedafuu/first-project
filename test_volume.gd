extends SceneTree

const Volume = preload("res://editor/volume.gd")
const Stage = preload("res://editor/blocking.gd")
const Probe = preload("res://editor/ink_probe.gd")

func _initialize():
	check_shadow_maps()
	var room := Stage.preset(1)
	room.view.azimuth = 162
	room.view.altitude = 24
	var original := room.duplicate(true)
	var v := Volume.new()
	var tone := v.study(room,256,1)
	assert(room == original and v.shadow.count(2) > 0 and not v.shadow.has(3))
	assert(v.surfaces.has(Volume.Surface.ROOM) and v.surfaces.has(Volume.Surface.CITY))
	var coverage := v.shadow.duplicate()
	var depth := v.depth.duplicate()
	var normals := v.normals_buffer.duplicate()
	var idx := coverage.find(2)
	assert(v.inspect(Vector2i(idx%256,idx/256)).contains("Падающая"))
	assert(v.inspect(Vector2i(-1,0)) == "")
	assert(v.study(room,256,1).get_data() == tone.get_data())
	room.view.azimuth = -62
	assert(v.study(room,256,1).get_data() != tone.get_data())
	assert(v.depth == depth and v.normals_buffer == normals and v.shadow != coverage)
	var z := v.study(room,256,2)
	var n := v.study(room,256,3)
	assert(z.get_data() != n.get_data() and v.depth == depth)
	var desk := Stage.preset(2)
	v.study(desk,192,1)
	assert(v.surfaces.has(Volume.Surface.OBJECT) and v.surfaces.has(Volume.Surface.CLOTH))
	Stage.focus(desk,0,false)
	v.study(desk,192,1)
	assert(v.surfaces.has(Volume.Surface.SKIN) and v.surfaces.has(Volume.Surface.EYE))
	for i in v.depth.size():
		if v.depth[i] < 1e6:
			assert(is_equal_approx(v.normals_buffer[i].length(),1.0))
	var img := Image.create_empty(60,30,false,Image.FORMAT_RGBA8)
	img.fill(Color.BLACK)
	img.fill_rect(Rect2i(0,0,30,30),Color.WHITE)
	img.set_pixel(15,15,Color.BLACK)
	var pair := [[.25,.5],[.75,.5]]
	assert(Probe.compare(img,pair).contains("+255"))
	assert(Probe.agreement(img,pair,img,pair).contains("совпадает"))
	assert(Probe.agreement(img,pair,img,[pair[1],pair[0]]).contains("поменялись"))
	assert(Probe.agreement(img,[pair[0],pair[0]],img,pair).contains("потерян"))
	pair.reverse()
	assert(Probe.compare(img,pair).contains("светлее"))
	assert(Probe.compare(img,[[0,0],[.1,.1]]).contains("один тон"))
	img.fill(Color(1,1,1,0))
	assert(Probe.compare(img,pair).contains("прозрачной"))
	assert(Probe.valid({"Лицо":pair}))
	for invalid in [null,{"x":pair},{"Лицо":[[1,2]]},{"Лицо":[[0,0],[1,.8]]},{"Одежда":[[0,NAN],[0,0]]}]:
		assert(not Probe.valid(invalid))
	print("PASS volume")
	quit()

# At 32 m the ordinary discriminant loses millimetres. A small isolated
# sphere must not grow into a square or stamp a halo onto its receiver.
class Bead extends "res://editor/blocking_render.gd":
	func setting(_id: int):
		ellipsoid(Vector3(0,1.5,0),Vector3.ONE*.01,Color.WHITE)

func check_shadow_maps():
	var beam := Stage.fresh()
	beam.actors.clear()
	beam.view.merge({"orbit":0,"elevation":0,"distance":32.0,"fov":rad_to_deg(2*atan(.4/64.0)),"aim_y":1.5},true)
	var bead := Bead.new()
	bead.depth_only = true
	bead.render(beam,640)
	for y in range(169,191):
		for x in range(309,331):
			var delta := Vector2(x+.5-320,y+.5-180)*.4/360
			assert((bead.depth[y*640+x]<1e6)==(delta.length()<.01))

	# The near shadow camera can actually be *behind* this wall at grazing
	# incidence, even though the directional source is above the front side.
	var wall := Stage.fresh()
	wall.actors[0].x = -3
	wall.set_id = 1
	wall.view.merge({"orbit":0,"elevation":0,"distance":6.0,"aim_z":-3.45,"fov":22,"aim_y":1.5,"aim_x":2.0,"altitude":18},true)
	for angle in [86,88]:
		wall.view.azimuth = angle
		assert(Stage.valid(wall,{}))
		var v := Volume.new()
		v.study(wall,320,1)
		for y in range(60,120):
			for x in range(135,185):
				var i := y*320+x
				assert(v.surfaces[i]==Volume.Surface.ROOM and v.shadow[i]==0)
