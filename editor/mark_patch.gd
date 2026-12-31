extends RefCounted

# Explicit local clone correction on one candidate. The author must identify
# the visible feature, nearby clean donor, and an unobstructed skin region.
# Geometry and tone checks are conservative heuristics, not skin detection.
const Face = preload("res://editor/face.gd")
const Multiview = preload("res://editor/multiview.gd")
const SurfaceMap = preload("res://editor/skin.gd")
const MIN_RADIUS = 3
const MAX_RADIUS = 32
const SAFE_MARGIN = 2.0
const MAX_DISTANCE = 96.0
const MAX_RING_DELTA = 0.16

static func integer(value) -> bool:
	return Face.finite(value) and value == floor(value)

static func center(value) -> Vector2:
	return Vector2(value[0],value[1])

static func valid_center(value, dims: Vector2i, margin: float, quad: Array) -> bool:
	if not Face.coordinates(value) or not integer(value[0]) or not integer(value[1]):
		return false
	var p := center(value)
	if p.x < margin or p.y < margin or p.x > dims.x-1-margin or p.y > dims.y-1-margin:
		return false
	# The polygon is clockwise in screen coordinates. Perpendicular signed
	# distance to every edge proves that the whole circle and margin fit.
	for i in 4:
		var a := center(quad[i])
		var edge := center(quad[(i+1)%4])-a
		if edge.cross(p-a)/edge.length() < margin:
			return false
	return true

static func valid_patch(patch) -> bool:
	if not patch is Dictionary or patch.size() != 9 or not Face.finite(patch.get("version")) or patch.version != 1:
		return false
	var ref = patch.get("ref")
	if not ref is Dictionary or ref.size() != 2 or not ref.get("file") is String or ref.file.is_empty() or not ref.get("view") is String or ref.view.is_empty() or not Multiview.valid_label(patch.get("label")):
		return false
	var size = patch.get("size")
	if not Face.coordinates(size) or not integer(size[0]) or not integer(size[1]) or size[0] < 1 or size[1] < 1 or size[0] > 65536 or size[1] > 65536:
		return false
	var dims := Vector2i(size[0],size[1])
	var radius = patch.get("radius")
	if not integer(radius) or radius < MIN_RADIUS or radius > MAX_RADIUS or not SurfaceMap.valid_quad(patch.get("quad"),dims):
		return false
	var centers: Array[Vector2] = []
	for label in ["source","target","donor"]:
		if not valid_center(patch.get(label),dims,radius+SAFE_MARGIN,patch.quad):
			return false
		centers.append(center(patch[label]))
	var minimum: float = 2.0*radius+SAFE_MARGIN
	var local_limit: float = minf(MAX_DISTANCE,8.0*radius)
	for i in centers.size():
		for j in range(i+1,centers.size()):
			if centers[i].distance_to(centers[j]) < minimum:
				return false
	if centers[0].distance_to(centers[1]) > local_limit or centers[0].distance_to(centers[2]) > local_limit:
		return false
	return true

# Inspect all sampled disc pixels for opacity; average only each outer ring
# (0.8r <= distance <= r) to compare neighborhood tone, not the mark center.
# A channel mean difference > 0.16 rejects a potentially incompatible clone.
static func ring(image: Image, p: Vector2i, radius: int) -> Dictionary:
	var total := Vector3.ZERO
	var count := 0
	var inner := 0.8*radius
	for y in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			var squared := x*x+y*y
			if squared > radius*radius:
				continue
			var c := image.get_pixel(p.x+x,p.y+y)
			if c.a < 1.0:
				return {}
			if squared >= inner*inner:
				total += Vector3(c.r,c.g,c.b)
				count += 1
	return {"mean":total/count} if count > 0 else {}

static func compatible(a: Vector3, b: Vector3) -> bool:
	var delta := (a-b).abs()
	return maxf(delta.x,maxf(delta.y,delta.z)) <= MAX_RING_DELTA

static func clone_disc(original: Image, output: Image, from: Vector2i, into: Vector2i, radius: int) -> bool:
	var changed := false
	for y in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			var squared := x*x+y*y
			if squared >= radius*radius:
				continue
			# Full-opacity center, smooth feather from 55% of the radius to the
			# outside edge. Source samples always come from the untouched image.
			var t := clampf((sqrt(float(squared))/radius-0.55)/0.45,0.0,1.0)
			var weight := 1.0-t*t*(3.0-2.0*t)
			var a := original.get_pixel(into.x+x,into.y+y)
			var b := original.get_pixel(from.x+x,from.y+y)
			output.set_pixel(into.x+x,into.y+y,a.lerp(b,weight))
			# Verify the actual quantized RGBA8 result, not the float blend.
			if output.get_pixel(into.x+x,into.y+y) != a:
				changed = true
	return changed

static func render(image: Image, patch: Dictionary) -> Image:
	if image == null or image.is_empty() or image.is_compressed() or not valid_patch(patch) or image.get_size() != Vector2i(patch.size[0],patch.size[1]):
		return null
	# Decoded PNG/JPEG/WebP appearance is compared as RGBA8. Do not mutate
	# the caller's Image or allow channel-format conversion to affect it.
	var original: Image = image
	if image.get_format() != Image.FORMAT_RGBA8:
		original = image.duplicate()
		original.convert(Image.FORMAT_RGBA8)
	var source := Vector2i(patch.source[0],patch.source[1])
	var target := Vector2i(patch.target[0],patch.target[1])
	var donor := Vector2i(patch.donor[0],patch.donor[1])
	var radius: int = patch.radius
	var old_ring := ring(image,source,radius)
	var target_ring := ring(image,target,radius)
	var donor_ring := ring(image,donor,radius)
	if old_ring.is_empty() or target_ring.is_empty() or donor_ring.is_empty() or not compatible(old_ring.mean,target_ring.mean) or not compatible(old_ring.mean,donor_ring.mean):
		return null
	var output: Image = original.duplicate()
	var removed := clone_disc(original,output,donor,source,radius)
	var moved := clone_disc(original,output,source,target,radius)
	return output if removed or moved else null
