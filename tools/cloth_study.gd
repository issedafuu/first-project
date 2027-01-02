extends SceneTree
# godot --headless -s tools/cloth_study.gd
# Independent of solver projections. Lengths in actor-local mm at 1.78 m.
const Model = preload("res://editor/blocking.gd")
const Drape = preload("res://editor/drape.gd")
const Renderer = preload("res://editor/blocking_render.gd")
const EPS := .00005
const RADII := [Vector3(.213,.21,.128), Vector3(.145,.214,.099), Vector3(.176,.134,.119)]
const OLD := {"ls":18,"rs":12,"le":108,"re":102,"la":2,"ra":1}

class Stats:
	var samples := 0
	var hits := Vector3i.ZERO
	var peak := 0.0
	var total := 0.0
	func add(kind: int,d: float):
		samples += 1
		if d > EPS:
			hits[kind] += 1
			peak = maxf(peak,d)
			total += d

	func report() -> String:
		var n := hits.x+hits.y+hits.z
		return "%d/%d (%d+%d+%d) max=%.3f mean=%.3f" % [n,samples,hits.x,hits.y,hits.z,peak*1000,total*1000/maxi(1,n)]

class Band:
	var torso := Stats.new()
	var own := Stats.new()
	var other := Stats.new()
	var triangles := 0
	var inside := 0
	var capsule_hits := Vector2i.ZERO
	func report() -> String:
		return "torso %s tris=%d/%d own %s tris=%d other %s tris=%d" % [torso.report(),inside,triangles,own.report(),capsule_hits.x,other.report(),capsule_hits.y]

# Exact distance from an interior point to a triaxial ellipsoid by solving
# |r*p/(r²+t)|²=1. Here the shortest axis is always z. Its zero component
# has a limiting solution at t=-rz². 28 bisections resolve the 0.05 mm test.
static func inside_depth(p: Vector3,r: Vector3) -> float:
	if (p/r).length_squared() >= 1.0:
		return 0.0
	var rr := r*r
	var lo := 0.0
	var hi := rr.z
	var base := rr-Vector3.ONE*rr.z
	var q := p*r
	if absf(p.z) < .0000001:
		var v := Vector3(q.x/base.x,q.y/base.y,0)
		if v.length_squared() <= 1:
			v.z = sqrt(1-v.length_squared())
			return p.distance_to(r*v)
	for _i in 28:
		var m := (lo+hi)*.5
		if (q/(base+Vector3.ONE*m)).length_squared() > 1:
			lo = m
		else:
			hi = m
	# Normalize the surface point near the singular pole.
	return p.distance_to((q/(base+Vector3.ONE*hi)).normalized()*r)

static func capsule(p: Vector3,b: Dictionary) -> float:
	return maxf(.066-p.distance_to(Geometry3D.get_closest_point_to_segment(p,b.root,b.joint)),
		.054-p.distance_to(Geometry3D.get_closest_point_to_segment(p,b.joint,b.end)))

# Coordinates for each visible torso ellipsoid in Renderer.figure. The
# pelvis stays upright even for a leaning figure.
var hip: Vector3
var inverse: Basis
var own: Dictionary
var other: Dictionary

func sample(band: Band,kind: int,p: Vector3):
	var q := inverse*(p-hip)
	var d := maxf(inside_depth(q-Vector3.UP*.373,RADII[0]),inside_depth(q-Vector3.UP*.19,RADII[1]))
	band.torso.add(kind,maxf(d,inside_depth(p-hip,RADII[2])))
	band.own.add(kind,capsule(p,own))
	band.other.add(kind,capsule(p,other))

# Intersections between samples: transform the facet to the unit-sphere
# frame and test its nearest point, including all three edges. This count
# is geometric, not an extrapolation from the centroid statistics.
static func intersects(a: Vector3,b: Vector3,c: Vector3) -> bool:
	if a.length_squared() < 1 or b.length_squared() < 1 or c.length_squared() < 1:
		return true
	var n := (b-a).cross(c-a)
	if n.length_squared() > 1e-14:
		var h := a.dot(n)
		if h*h >= n.length_squared():
			return false
		if a.cross(b).dot(n) >= 0 and b.cross(c).dot(n) >= 0 and c.cross(a).dot(n) >= 0:
			return true
	return Geometry3D.get_closest_point_to_segment(Vector3.ZERO,a,b).length_squared() < 1 or \
		Geometry3D.get_closest_point_to_segment(Vector3.ZERO,b,c).length_squared() < 1 or \
		Geometry3D.get_closest_point_to_segment(Vector3.ZERO,c,a).length_squared() < 1

# Segment against the face and its boundary, including the two spherical
# ends. No assumption that the largest penetration sits at an edge midpoint.
static func capsule_facet(a: Vector3,b: Vector3,c: Vector3,u: Vector3,v: Vector3,r: float) -> bool:
	if intersects((a-u)/r,(b-u)/r,(c-u)/r) or intersects((a-v)/r,(b-v)/r,(c-v)/r):
		return true
	if Geometry3D.segment_intersects_triangle(u,v,a,b,c) != null:
		return true
	var corners := [a,b,c]
	for j in 3:
		var d := Geometry3D.get_closest_points_between_segments(u,v,corners[j],corners[(j+1)%3])
		if d[0].distance_squared_to(d[1]) < r*r:
			return true
	return false

static func arm_facet(a: Vector3,b: Vector3,c: Vector3,arm: Dictionary) -> bool:
	return capsule_facet(a,b,c,arm.root,arm.joint,.066) or capsule_facet(a,b,c,arm.joint,arm.end,.054)

func facet(band: Band,p: Vector3,q: Vector3,r: Vector3):
	sample(band,2,(p+q+r)/3)
	band.triangles += 1
	band.capsule_hits.x += int(arm_facet(p,q,r,own))
	band.capsule_hits.y += int(arm_facet(p,q,r,other))
	var a := inverse*(p-hip)
	var b := inverse*(q-hip)
	var c := inverse*(r-hip)
	var chest := Vector3.UP*.373
	var waist := Vector3.UP*.19
	if intersects((a-chest)/RADII[0],(b-chest)/RADII[0],(c-chest)/RADII[0]) or \
		intersects((a-waist)/RADII[1],(b-waist)/RADII[1],(c-waist)/RADII[1]) or \
		intersects((p-hip)/RADII[2],(q-hip)/RADII[2],(r-hip)/RADII[2]):
		band.inside += 1

func study(a: Dictionary,label: String,details: bool):
	var t := Time.get_ticks_usec()
	var panels := Drape.solve(a)
	var ms := (Time.get_ticks_usec()-t)*.001
	hip = Model.hip(a)
	inverse = Basis(Vector3.RIGHT,-deg_to_rad(a.bend))
	var bands := [Band.new(),Band.new(),Band.new()]
	var cuff := 0.0
	var stretch := 0.0
	var sides := PackedStringArray()
	var pairs := []
	for s in [-1,1]:
		var arm: Drape = panels[1 if s<0 else 2]
		assert(arm.side == s)
		pairs.append(preload("res://tools/self_scan.gd").self_pairs(arm).size())
		own = Drape.arm(a,s)
		other = Drape.arm(a,-s)
		var peak := 0.0
		var pen := 0.0
		var p := arm.points
		var n := arm.sides
		for i in p.size():
			var row := i/n
			var j := i+1 if (i+1)%n else i+1-n
			# Partition by the proximal ring: first three strips at
			# the shoulder, upper arm, then elbow through cuff.
			var band: Band = bands[0 if row<3 else (1 if row<9 else 2)]
			sample(band,0,p[i])
			sample(band,1,(p[i]+p[j])*.5)
			if row == arm.rows:
				assert(arm.fixed[i])
				cuff = maxf(cuff,p[i].distance_to(arm.anchors[i]))
				continue
			var k := i+n
			var l := j+n
			sample(band,1,(p[i]+p[k])*.5)
			sample(band,1,(p[j]+p[k])*.5)
			facet(band,p[i],p[j],p[k])
			facet(band,p[j],p[l],p[k])
			peak = maxf(peak,p[i].distance_to(p[k])/arm.rest_length(a.fabric)-1)
			pen = maxf(pen,capsule((p[i]+p[k])*.5,own))
		stretch = maxf(stretch,peak)
		sides.append("%d:%.2f%%/%.3f" % [s,100*peak,1000*pen])
	var total := Stats.new()
	for i in 3:
		var band: Band = bands[i]
		total.hits += band.own.hits
		total.samples += band.own.samples
		total.peak = maxf(total.peak,band.own.peak)
		total.total += band.own.total
	print("M%d %s solve=%.2f ms stretch=%.2f%% cuff=%.3f side:stretch/long-edge-mm=%s own %s" %
		[a.fabric.material,label,ms,100*stretch,cuff*1000,",".join(sides),total.report()])
	print("  nonadjacent pairs R,L ",pairs)
	assert(pairs == [0,0] and total.hits == Vector3i.ZERO)
	assert(stretch < .45)
	if label in ["cross-preset","cross-legacy","flex-145"]:
		assert(bands.all(func(b): return b.inside == 0 and b.capsule_hits == Vector2i.ZERO))
	if details:
		for i in 3:
			print("  ",["seam","upper","forearm"][i]," ",bands[i].report())
	assert(cuff == 0.0)

func cameras(a: Dictionary):
	var stage := Model.fresh()
	stage.actors[0] = a
	var ref := Drape.solve(a)
	for angle in [0,45,95,115,145]:
		stage.view.orbit = angle
		var view := Renderer.new()
		view.render(stage,160) # always solve from scratch
		var candidate: Array = view.panels[a.color]
		assert(ref.size() == candidate.size())
		for i in ref.size():
			assert(ref[i].points == candidate[i].points and ref[i].strain == candidate[i].strain)
	print("M%d orbit 0/45/95/115/145: exact" % a.fabric.material)

func _initialize():
	assert(intersects(Vector3(0,3,0),Vector3(-3,-2,0),Vector3(3,-2,0)))
	assert(not intersects(Vector3(0,3,2),Vector3(-3,-2,2),Vector3(3,-2,2)))
	assert(capsule_facet(Vector3(0,3,0),Vector3(-3,-2,0),Vector3(3,-2,0),Vector3.BACK,Vector3.FORWARD,.05))
	assert(is_equal_approx(inside_depth(Vector3.ZERO,RADII[0]),.128))
	for material in [1,2,3]:
		var a := Model.actor(0)
		a.fabric = Model.fabric_settings(material)
		for angle in [0,45,95,115,145]:
			a.le = angle
			a.re = angle
			study(a,"flex-%d" % angle,angle==145)
		Model.pose(a,4)
		var old := a.duplicate(true)
		old.merge(OLD,true)
		var saved := old.duplicate(true)
		assert(not Drape.clear_forearms(old,Drape.chain(old,1),Drape.chain(old,-1)))
		assert(Drape.clear_forearms(old,Drape.arm(old,1),Drape.arm(old,-1)))
		study(old,"cross-legacy",true)
		assert(old == saved)
		if old != a:
			study(a,"cross-preset",true)
		cameras(a)
	print("PASS cloth study | stats: hits/N (vertices+unique midpoints+centroids), mm >0.05 | MiB ",snappedf(OS.get_static_memory_peak_usage()/1048576.,.1))
	quit()
