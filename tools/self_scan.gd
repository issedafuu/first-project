extends RefCounted

# Offline geometric check of the actual rendered triangles. Only proper
# crossings count: endpoint touches, coplanar contact and zero-area triangles
# are excluded. The tolerance on angles and barycentric coordinates is unitless.
const EPS := 1.0e-5

static func pierces(p: Vector3, q: Vector3, a: Vector3, b: Vector3, c: Vector3) -> bool:
	var edge := q-p
	var ab := b-a
	var ac := c-a
	var h := edge.cross(ac)
	var det := ab.dot(h)
	if absf(det) <= EPS * edge.length()*ab.cross(ac).length():
		return false
	var ap := p-a
	var u := ap.dot(h)/det
	if u <= EPS or u >= 1-EPS:
		return false
	var k := ap.cross(ab)
	var v := edge.dot(k)/det
	if v <= EPS or u+v >= 1-EPS:
		return false
	var t := ac.dot(k)/det
	return t > EPS and t < 1-EPS

static func crosses(x: Array, y: Array) -> bool:
	return (pierces(x[0],x[1],y[0],y[1],y[2]) or pierces(x[1],x[2],y[0],y[1],y[2])
		or pierces(x[2],x[0],y[0],y[1],y[2]) or pierces(y[0],y[1],x[0],x[1],x[2])
		or pierces(y[1],y[2],x[0],x[1],x[2]) or pierces(y[2],y[0],x[0],x[1],x[2]))

static func self_pairs(panel) -> Array:
	return _scan(panel,null)

# X indexes the first panel, Y the second, even if the second sorts first.
static func layer_pairs(panel1, panel2) -> Array:
	return _scan(panel1,panel2)

static func _triangles(tris: Array, panel, layer: int):
	var p: PackedVector3Array = panel.points
	var n: int = panel.sides
	var slit: bool = "open_seam" in panel and panel.open_seam
	# Same diagonal as blocking_render.gd clothing(). IDs are 2*grid_index
	# and 2*grid_index+1. Retain the gap for a coat's omitted seam faces.
	for i: int in panel.rows*n:
		if slit and (i+1)%n == 0:
			continue
		var j := i+1 if (i+1)%n else i+1-n
		var id := 2*i
		for idx in [[i,j,i+n],[j,j+n,i+n]]:
			var a := p[idx[0]]
			var b := p[idx[1]]
			var c := p[idx[2]]
			tris.append({"id":id,"layer":layer,"idx":idx,"pts":[a,b,c],
				"lo":a.min(b).min(c),"hi":a.max(b).max(c)})
			id += 1

static func _scan(panel, second) -> Array:
	var tris := []
	_triangles(tris,panel,0)
	if second != null:
		_triangles(tris,second,1)
	tris.sort_custom(func(a,b): return a.lo.y < b.lo.y)
	var pairs := []
	for i in tris.size():
		var a: Dictionary = tris[i]
		for j in range(i+1,tris.size()):
			var b: Dictionary = tris[j]
			if b.lo.y > a.hi.y:
				break
			if b.lo.x > a.hi.x or b.hi.x < a.lo.x or b.lo.z > a.hi.z or b.hi.z < a.lo.z:
				continue
			if second != null:
				if a.layer == b.layer:
					continue
			elif a.idx[0] in b.idx or a.idx[1] in b.idx or a.idx[2] in b.idx:
				continue
			if crosses(a.pts,b.pts):
				if second == null:
					pairs.append(Vector2i(mini(a.id,b.id),maxi(a.id,b.id)))
				else:
					pairs.append(Vector2i(a.id,b.id) if a.layer == 0 else Vector2i(b.id,a.id))
	pairs.sort()
	return pairs
