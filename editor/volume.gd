extends "res://editor/blocking_render.gd"

# Per-pixel light study for the blocking geometry. Camera and shadow passes
# share the exact same intersections, including ellipsoid normals and clipping.
const Renderer = preload("res://editor/blocking_render.gd")
const NAMES := ["Небо","Пол","Стена / окно","Дальний город","Предмет","Одежда","Лицо / кожа","Глаза","Дальнее окно"]
const MODES := ["Постановка","Тон и тени","Глубина","Нормали","Натяжение ткани"]
const LIGHTS := ["Город за окном","Свет сбоку","Высокий свет"]
const KEYS := [[162,24,1.30],[-62,32,1.1],[30,72,1.25]]
var shadow := PackedByteArray()
var near_limit := 0.0
var far_limit := 0.0

func study(state: Dictionary, size: int, mode: int, shared := {}) -> Image:
	capture = true
	geometric = true
	render(state,size,shared)
	shadow.resize(depth.size())
	shadow.fill(0)
	var source: Renderer
	var relative := Transform3D.IDENTITY
	var bias := 0.0
	var room: Renderer
	var room_relative := Transform3D.IDENTITY
	var room_bias := 0.0
	if mode == 1:
		# A long lens near-parallel to the key. Frame a smaller light map around
		# the camera aim on close-ups, preserving the nose and brow shadows.
		var v: Dictionary = state.view
		var span := clampf(2.6*v.distance*tan(deg_to_rad(v.fov)*.5),.40,6.0)
		var stage := state.duplicate(true)
		stage.view.merge({"orbit":v.azimuth,"elevation":v.altitude,"roll":0.0,
			"distance":32.0,"fov":rad_to_deg(2*atan(span/64.0))},true)
		source = Renderer.new()
		source.geometric = true
		source.depth_only = true
		source.render(stage,clampi(size,320,960),panels)
		relative = source.camera*camera.inverse()
		bias = span/source.height
		# Wide fallback for the floor and walls outside the facial map.
		stage.view.merge({"aim_x":0.0,"aim_y":1.5,"aim_z":0.0,
			"distance":96.0,"fov":rad_to_deg(2*atan(30.0/192.0))},true)
		room = Renderer.new()
		room.depth_only = true
		room.geometric = true
		room.render(stage,clampi(size,384,960),panels)
		room_relative = room.camera*camera.inverse()
		room_bias = 30.0/room.height
	near_limit = 1e6
	far_limit = 0.0
	for d in depth:
		if d < 1e6:
			near_limit = minf(near_limit,d)
			far_limit = maxf(far_limit,d)
	var ramp := maxf(.001,far_limit-near_limit)
	for i in depth.size():
		var x := i%width
		var y := i/width
		var d := depth[i]
		var normal := normals_buffer[i]
		var kind := surfaces[i]
		if kind == Surface.SKY:
			image.set_pixel(x,y,Color.WHITE if mode == 1 else Color.BLACK)
			continue
		if mode == 4:
			var strain := strain_buffer[i]
			var color := Color("39414b")
			if strain != -10.0:
				color = Color("efe8d9").lerp(Color("cf4022") if strain > 0 else Color("2852ad"),clampf(absf(strain)*4,0,1))
			image.set_pixel(x,y,color)
			continue
		if mode == 3:
			var n := camera.basis*normal
			image.set_pixel(x,y,Color(.5+n.x*.5,.5+n.y*.5,.5+n.z*.5))
			continue
		var tone := 1.0-.9*(d-near_limit)/ramp
		if mode == 1:
			var dot := normal.dot(light)
			# Use the actual triangle slope for shadow bias, not its smooth
			# shading normal. Otherwise grazing light stripes a flat panel.
			var incidence := facets[i].dot(light)
			var key := maxf(0,dot)
			if key > 0.0 and incidence > 0.0:
				var pos := Vector3((x+.5-width*.5)*d/lens,(height*.5-y-.5)*d/lens,-d)
				var slope := minf(key,incidence)
				shadow[i] = slope_occlusion(source,relative*pos,bias,facets[i],slope)
				if shadow[i] == 3:
					shadow[i] = slope_occlusion(room,room_relative*pos,room_bias,facets[i],slope,true)
				if shadow[i] == 2:
					key = 0.0
			else:
				key = 0.0
				shadow[i] = 1 # turned away
			# Neutral proxy materials. The reflected floor light keeps unlit
			# faces legible, with a darker value under the jaw and sleeves.
			var fill := .45+.10*normal.y
			if kind == Surface.SKIN:
				fill += .15
			elif kind == Surface.CLOTH:
				fill -= .07
			elif kind == Surface.ROOM:
				fill -= .18
			if shadow[i] == 2:
				fill -= .13
			tone = clampf(fill+key*power*.54,.08,.98)
			tone = snappedf(tone,.08)
			if kind == Surface.EYE:
				tone = .055
			elif kind == Surface.CITY:
				tone = .83+.14*key
			if relief:
				tone = ink_tone(i,x,y,tone)
			elif (x > 0 and outline(i,i-1)) or (y > 0 and outline(i,i-width)):
				tone = .38 if kind == Surface.CITY else .07
		image.set_pixel(x,y,Color(tone,tone,tone))
	return image

# Our shadow lens is long, but not orthographic. Near the edge it
# can even see the wrong side of a wall. Retry in the wider map.
static func slope_occlusion(source: Renderer, point: Vector3, bias: float, normal: Vector3, incidence: float, last := false) -> int:
	var cosine := (source.camera.basis*normal).dot(-point.normalized())
	if cosine <= .0001:
		return 0 if last else 3
	return occlusion(source,point,bias*(.60+.88/maxf(.001,minf(incidence,cosine))))

static func occlusion(source: Renderer, point: Vector3, bias: float) -> int:
	var uv := source.project(point)
	var u := floori(uv.x)
	var v := floori(uv.y)
	if u < 0 or v < 0 or u >= source.width or v >= source.height:
		return 3
	return 2 if -point.z > source.depth[v*source.width+u]+bias else 0

func outline(a: int,b: int) -> bool:
	return surfaces[a] != surfaces[b] or absf(depth[a]-depth[b]) > maxf(.015,depth[a]*.025) or normals_buffer[a].dot(normals_buffer[b]) < .58

func inspect(point: Vector2i, tension := false) -> String:
	if not Rect2i(0,0,width,height).has_point(point):
		return ""
	var i := point.y*width+point.x
	var kind := surfaces[i]
	if kind == Surface.SKY:
		return NAMES[kind]
	if tension:
		if strain_buffer[i] == -10.0:
			return NAMES[kind]+" · вне сетки ткани"
		return "Ткань · вдоль кроя %+.1f%% · синий — сжатие, красный — растяжение" % (strain_buffer[i]*100)
	var label: String = ["Свет","Собственная тень","Падающая тень","Вне карты"][shadow[i]]
	return "%s · глубина %.2f м · %s · угол %.0f°" % [NAMES[kind],depth[i],label,rad_to_deg(normals_buffer[i].angle_to(light))]

# Restrict contact shade to neighbours above the tangent plane and within
# a small world-space radius. A foreground arm cannot darken the skyline.
const AXES := [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]

func contact(i: int,x: int,y: int) -> float:
	var n := camera.basis*normals_buffer[i]
	var d := depth[i]
	var radius := .024 if surfaces[i] == Surface.SKIN else .055
	var step := clampi(roundi(.50*radius*lens/d),1,18)
	var sum := 0.0
	for offset: Vector2i in AXES:
		var px: int = x+offset.x*step
		var py: int = y+offset.y*step
		if px < 0 or py < 0 or px >= width or py >= height:
			continue
		var other := depth[py*width+px]
		if absf(other-d) >= radius:
			continue
		var delta := Vector3(((px+.5-width*.5)*other-(x+.5-width*.5)*d)/lens,
			((height*.5-py-.5)*other-(height*.5-y-.5)*d)/lens,d-other)
		var dist := delta.length()
		if dist > .00001 and dist < radius:
			sum += maxf(0,n.dot(delta)/dist-.10)*(1.0-dist/radius)
	return minf(sum*.34,.25)

func ink_tone(i: int,x: int,y: int,tone: float) -> float:
	var kind := surfaces[i]
	if kind == Surface.EYE:
		return .025
	var far_plane := smoothstep(2.5,10.0,depth[i])
	var edge := (x>0 and outline(i,i-1)) or (y>0 and outline(i,i-width))
	if kind == Surface.PANE:
		return .48+.34*far_plane
	if kind == Surface.CITY:
		return .27+.46*far_plane if edge else .93+.05*far_plane
	if edge:
		return .045+.38*far_plane
	var local_shade := contact(i,x,y)
	var ink := tone-local_shade
	if kind == Surface.SKIN:
		# A broken wedge of paper on the lit plane and a legible half-tone.
		ink = 1.0 if ink >= .90 else (.74 if ink >= .66 else ink)
	elif kind == Surface.CLOTH:
		ink = snappedf(ink,.12)
		# Follow compression. Only short groups inside folds get ink.
		var strain := strain_buffer[i]
		if strain != -10 and strain < -.065 and ink < .58:
			var n := camera.basis*normals_buffer[i]
			var run := (x+y*signf(n.x*n.y))*640.0/width
			if fposmod(run,4.0) < .85 and fposmod((x-y)*640.0/width,19.0) < 11.0:
				ink -= .20
	return lerpf(clampf(ink,.04,1.0),.92,.30*far_plane)

func visible_eyes() -> Dictionary:
	return preload("res://editor/guide_marks.gd").visible(eye_ids,Vector2i(width,height))
