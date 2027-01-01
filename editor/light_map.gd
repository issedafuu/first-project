extends RefCounted

# A directional source with a finite angular radius. Maps are scratch storage
# for one lighting pass. Only the diagnostic bytes survive with the preview.
const Renderer = preload("res://editor/blocking_render.gd")
const DISC := [Vector2(.38,0), Vector2(-.38,0), Vector2(0,.38), Vector2(0,-.38),
	Vector2(.81,.34),Vector2(-.81,-.34),Vector2(.34,-.81),Vector2(-.34,.81),
	Vector2(-.73,.42),Vector2(.73,-.42),Vector2(.42,.73),Vector2(-.42,-.73)]
var direction: Vector3
var watts: float
var spread: float
var maps := []
var shadow := PackedByteArray() # lit / away / occluded / missing / off / penumbra
var blocker := PackedByteArray()
var coverage := PackedByteArray()

func _init(view: Renderer, state: Dictionary, rig: Dictionary, suffix: String):
	var az := float(rig["azimuth"+suffix])
	var alt := float(rig["altitude"+suffix])
	direction = Basis(Vector3.UP,deg_to_rad(az))*Basis(Vector3.RIGHT,-deg_to_rad(alt))*Vector3.BACK
	spread = tan(deg_to_rad(rig["radius"+suffix]))
	watts = rig["power"+suffix]
	shadow.resize(view.depth.size())
	if watts == 0:
		shadow.fill(4)
		return
	blocker.resize(shadow.size())
	coverage.resize(shadow.size())
	var v: Dictionary = state.view
	var span := clampf(2.6*v.distance*tan(deg_to_rad(v.fov)*.5),.40,6.0)
	var stage := state.duplicate(true)
	stage.view.merge({"orbit":az,"elevation":alt,"roll":0.0,
		"distance":32.0,"fov":rad_to_deg(2*atan(span/64.0))},true)
	add_map(view,stage,span,320)
	stage.view.merge({"aim_x":0.0,"aim_y":1.5,"aim_z":0.0,
		"distance":96.0,"fov":rad_to_deg(2*atan(30.0/192.0))},true)
	add_map(view,stage,30,384)

func add_map(view: Renderer,stage: Dictionary,span: float,minimum: int):
	var source := Renderer.new()
	source.geometric = true
	source.depth_only = true
	source.render(stage,clampi(view.width,minimum,960),view.panels)
	var step := span/source.height
	var r := clampi(roundi(.22*spread/step),1,12)
	maps.append({"map":source,"relative":source.camera*view.camera.inverse(),"step":step,"reach":r,
		"cross":[Vector2i(r,0),Vector2i(-r,0),Vector2i(0,r),Vector2i(0,-r)]})

func sample(i: int, pos: Vector3, n: Vector3, facet: Vector3) -> float:
	var cosine := n.dot(direction)
	var incidence := minf(cosine,facet.dot(direction))
	if incidence <= 0:
		shadow[i] = 1
		return 0
	for m in maps:
		var source: Renderer = m.map
		var point: Vector3 = m.relative*pos
		var uv := source.project(point)
		var u := floori(uv.x)
		var v := floori(uv.y)
		if u < 0 or v < 0 or u >= source.width or v >= source.height:
			continue
		var normal := source.camera.basis*facet
		var slope := normal.dot(-point.normalized())
		if slope <= .0001:
			if m == maps.back():
				return cosine
			continue
		var step: float = m.step
		var bias := step*(.60+.88/maxf(.001,minf(incidence,slope)))
		var center := v*source.width+u
		var gap := -point.z-source.depth[center]
		var hit := gap > bias
		if hit:
			blocker[i] = source.surfaces[center]
		if spread > 0:
			# Estimate the blocker distance with an axial cross, then sample
			# a disk scaled by angular size and separation. No blur across
			# camera-space silhouettes. Reject coplanar receivers at grazing angles.
			var dist := maxf(gap,0) if hit else 0.0
			var reach: int = m.reach
			for offset: Vector2i in m.cross:
				var x: int = u+offset.x
				var y: int = v+offset.y
				if x<0 or y<0 or x>=source.width or y>=source.height:
					continue
				var delta := -point.z-source.depth[y*source.width+x]
				if delta > dist and delta > bias+reach*step/slope:
					dist = delta
			var radius := minf(24,dist*spread/step)
			if radius >= .55:
				var total := 1
				var blocked := int(hit)
				for delta: Vector2 in DISC:
					var d := delta*radius
					var x := floori(uv.x+d.x)
					var y := floori(uv.y+d.y)
					if x<0 or y<0 or x>=source.width or y>=source.height:
						continue
					total += 1
					var j := y*source.width+x
					var plane := step*(normal.x*d.x-normal.y*d.y)/slope
					if -point.z-source.depth[j] > bias-plane:
						blocked += 1
						if not blocker[i]:
							blocker[i] = source.surfaces[j]
				if blocked and blocked < total:
					shadow[i] = 5
					coverage[i] = roundi(255.0*blocked/total)
					return cosine*(1.0-blocked/float(total))
		if hit:
			shadow[i] = 2
			coverage[i] = 255
			return 0
		return cosine
	shadow[i] = 3
	return cosine

func describe(i: int, names: Array) -> String:
	var label: String = ["Свет","Собственная тень","Падающая тень","Вне карты","Выключен","Полутень"][shadow[i]]
	if shadow[i] in [2,5]:
		label += " от «%s» %.0f%%" % [names[blocker[i]],coverage[i]*100./255.]
	return label
