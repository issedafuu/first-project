extends RefCounted

# A visible pair can locate a patch after projection. This is registration,
# never independent evidence that the generator kept the pair in place.
const Map = preload("res://editor/skin.gd")
const MAX_SIDE = 256
const MAX_SHIFT = 64
const MAX_SPOTS = 24

static func _components(image: Image, area: Rect2i, scale: float) -> Array:
	# Bounded local read. Reject ink strokes, edge fragments and transparent
	# silhouettes. Centres use pixel-edge coordinates like the patch quads.
	var w := area.size.x
	var h := area.size.y
	var values := PackedFloat32Array()
	values.resize(w*h)
	for y in h:
		for x in w:
			var c := image.get_pixelv(area.position+Vector2i(x,y))
			values[y*w+x] = c.get_luminance() if c.a >= 0.99 else 1.0
	var sorted := values.duplicate()
	sorted.sort()
	var cutoff := sorted[sorted.size()/2]*0.66
	if cutoff < 0.13:
		return []
	var spots := []
	var queue := PackedInt32Array()
	for start in values.size():
		if values[start] >= cutoff:
			continue
		queue.clear()
		queue.append(start)
		values[start] = 1.0
		var bounds := Rect2i(start%w,start/w,1,1)
		var total := Vector2.ZERO
		var cursor := 0
		while cursor < queue.size():
			var index := queue[cursor]
			cursor += 1
			var x := index%w
			var y := index/w
			total += Vector2(x+0.5,y+0.5)
			bounds = bounds.merge(Rect2i(x,y,1,1))
			for j in range(maxi(0,y-1),mini(h,y+2)):
				for i in range(maxi(0,x-1),mini(w,x+2)):
					var k := j*w+i
					if values[k] < cutoff:
						queue.append(k)
						values[k] = 1.0
		var diameter := maxi(bounds.size.x,bounds.size.y)
		if cursor < 10 or diameter > minf(32,scale*0.25) or cursor < 0.45*diameter*diameter:
			continue
		if not Rect2i(0,0,w,h).encloses(bounds.grow(1)):
			continue
		var center := total/cursor+Vector2(area.position)
		# Compare the dark core to its immediate surroundings too.
		var light := 0
		for i in 12:
			var p := Vector2i((center+Vector2.from_angle(i*TAU/12)*diameter*0.85).floor())
			if not area.has_point(p):
				continue
			var sample := image.get_pixelv(p)
			if sample.a > 0.99 and sample.get_luminance() > cutoff+0.035:
				light += 1
		if light >= 10:
			spots.append({"point":center,"area":cursor})
			if spots.size() > MAX_SPOTS:
				return []
	return spots

static func _opaque(image: Image, region: Rect2i) -> bool:
	for y in range(region.position.y,region.end.y):
		for x in range(region.position.x,region.end.x):
			if image.get_pixel(x,y).a < 0.99:
				return false
	return true

static func match(source: Image, zone: Array, target: Image, proposal: Array) -> Dictionary:
	if not source or not target or not Map.valid_quad(zone,source.get_size()) or not Map.valid_quad(proposal,target.get_size()):
		return {}
	var src := Map.bounds(zone)
	var dst := Map.bounds(proposal)
	for region in [src,dst]:
		if region.size.x > MAX_SIDE or region.size.y > MAX_SIDE or mini(region.size.x,region.size.y) < 16:
			return {}
	if not _opaque(source,src):
		return {}
	var scale := sqrt(dst.get_area())
	var limit := mini(MAX_SHIFT,ceili(0.55*scale))
	var search := dst.grow(limit).intersection(Rect2i(Vector2i.ZERO,target.get_size()))
	var inverse := Map.quad(zone).inverse()
	var projection := Map.quad(proposal)
	var expected := []
	for dot in _components(source,src,sqrt(src.get_area())):
		var uv := Map.at(inverse,dot.point)
		if not Rect2(0.08,0.08,0.84,0.84).has_point(uv):
			continue
		expected.append({"point":Map.at(projection,uv),"area":dot.area*float(dst.get_area())/src.get_area()})
	if expected.size() < 2 or expected.size() > 6:
		return {}
	var visible := _components(target,search,scale)
	var tolerance := clampf(scale*0.065,2.0,6.0)
	var found := {}
	for candidate in visible:
		var delta: Vector2 = candidate.point-expected[0].point
		if delta.length() > limit:
			continue
		var used := []
		var shift := Vector2.ZERO
		for dot in expected:
			var index := -1
			for i in visible.size():
				var ratio: float = visible[i].area/dot.area
				if ratio < 0.4 or ratio > 2.5 or visible[i].point.distance_to(dot.point+delta) > tolerance:
					continue
				if index != -1:
					return {} # Two plausible centres for one dot.
				index = i
			if index < 0 or index in used:
				break
			used.append(index)
			shift += visible[index].point-dot.point
		if used.size() != expected.size():
			continue
		if not found.is_empty():
			return {} # A second group fits equally well.
		shift = (shift/used.size()).round()
		var result := []
		for p in proposal:
			result.append([p[0]+int(shift.x),p[1]+int(shift.y)])
		if shift.length() > limit or not Map.valid_quad(result,target.get_size()):
			continue
		if not _opaque(target,Map.bounds(result)):
			return {}
		found = {"quad":result,"shift":shift,"count":used.size()}
	return found
