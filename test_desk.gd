extends SceneTree
const Model = preload("res://editor/blocking.gd")
const Drape = preload("res://editor/drape.gd")
const Scan = preload("res://tools/self_scan.gd")
const Preview = preload("res://editor/blocking_dialog.gd")

# Clip a whole triangle to the finite footprint before measuring its low
# point. A triangle can straddle the rim with no vertex above the table.
func overlap(poly: Array) -> float:
	var slab := Model.DESK
	for axis in [0,2]:
		for sign_side in [1,-1]:
			var edge: float = slab.position[axis] if sign_side == 1 else slab.end[axis]
			var clipped := []
			var last: Vector3 = poly.back()
			for point: Vector3 in poly:
				var u: float = (last[axis]-edge)*sign_side
				var v: float = (point[axis]-edge)*sign_side
				if (u<0) != (v<0):
					clipped.append(last.lerp(point,u/(u-v)))
				if v>=0:
					clipped.append(point)
				last = point
			if clipped.is_empty():
				return INF
			poly = clipped
	var low := INF
	for p in poly:
		low = minf(low,p.y-slab.end.y)
	return low

func measure(a: Dictionary, panel: Drape) -> float:
	var tr := Model.placement(a)
	var p := tr*panel.points
	var n := panel.sides
	var gap := INF
	for i in panel.rows*n:
		var j := i+1 if (i+1)%n else i+1-n
		gap = minf(gap,overlap([p[i],p[j],p[i+n]]))
		gap = minf(gap,overlap([p[j],p[j+n],p[i+n]]))
	return gap

func _initialize():
	assert(overlap([Vector3(-1,.7,.5),Vector3(1,.7,.5),Vector3(0,.8,.2)])<-.05)
	var s := Model.preset(2)
	var a: Dictionary = s.actors[0]
	var solved := 0
	var elapsed := 0
	for material in [1,2,3]:
		a.fabric = Model.fabric_settings(material)
		for height in [1.50,1.78,1.95]:
			a.height = height
			for tilt in [0,8,22]:
				a.bend = tilt
				var saved := s.duplicate(true)
				var start := Time.get_ticks_usec()
				var panels := Drape.solve(a,true)
				elapsed += Time.get_ticks_usec()-start
				solved += 1
				assert(saved == s)
				for panel: Drape in panels.slice(1):
					var gap := measure(a,panel)
					var b := panel.arm_pose
					var palm: Basis = b.palm
					var radius := ((palm.transposed()*Vector3.UP)*Model.HAND_RADII).length()
					var clearance: float = (b.end.y-palm.y.y*.058-radius)*height/1.78-Model.DESK.end.y
					assert(gap>=-.00005 and gap<.005 and clearance>=0 and clearance<.002)
					assert(is_equal_approx(b.root.distance_to(b.joint),.302))
					assert(is_equal_approx(b.end.distance_to(b.joint),.26))
					assert(Scan.self_pairs(panel).is_empty())
					for i in panel.points.size():
						assert(not panel.fixed[i] or panel.points[i]==panel.anchors[i])
						assert(panel.strain[i]<.45)
	a.x = 2.
	assert(Drape.solve(a,true)[1].points==Drape.solve(a)[1].points)
	a.x = 0.
	a.turn = 180
	assert(Drape.solve(a,true)[2].points==Drape.solve(a)[2].points)
	a.turn = 0
	a.height = 1.78
	a.bend = 8
	var raw := Drape.solve(a)
	assert(measure(a,raw[1])<-.10)
	var preview := Preview.draw_preview(s,160,4)
	var panel: Drape = preview.cache.panels[0][1]
	assert(measure(a,panel)>0)
	s.view.orbit = 95
	Model.set_light(s,1)
	var lit := Preview.draw_preview(s,160,1,preview.cache)
	assert(lit.cache.panels[0][1] == panel)
	s.set_id = 0
	var free := Preview.draw_preview(s,160,4,lit.cache)
	assert(free.cache.panels[0][1].points == raw[1].points)
	print("PASS desk ",solved," scenes, mean ms ",elapsed/1000./solved," peak MiB ",OS.get_static_memory_peak_usage()/1048576.)
	quit()
