extends RefCounted

# Pixel coordinates in the original artwork. Eye order is left-to-right on
# screen. The chin is independent of the transform, so drift stays visible.
static func coordinates(p) -> bool:
	return p is Array and p.size() == 2 and finite(p[0]) and finite(p[1])

static func finite(value) -> bool:
	return (value is float or value is int) and is_finite(value)

static func axis(marks: Array) -> Vector2:
	return Vector2(marks[1][0]-marks[0][0],marks[1][1]-marks[0][1])

static func basis(marks: Array) -> Transform2D:
	var line := axis(marks)
	var middle := Vector2(marks[0][0],marks[0][1])+line*0.5
	return Transform2D(line,Vector2(-line.y,line.x),middle)

static func chin(marks: Array) -> Vector2:
	return basis(marks).affine_inverse()*Vector2(marks[2][0],marks[2][1])

static func valid_marks(record) -> bool:
	if not record is Dictionary or not coordinates(record.get("size")):
		return false
	for dim in record.size:
		if dim < 1 or dim > 65536 or dim != floor(dim):
			return false
	var marks = record.get("marks")
	if not marks is Array or marks.size() != 3:
		return false
	for p in marks:
		if not coordinates(p) or p[0] < 0 or p[1] < 0 or p[0] >= record.size[0] or p[1] >= record.size[1]:
			return false
	if axis(marks).x <= 0 or axis(marks).length() < 4:
		return false
	var end := chin(marks)
	return end.y > 0.4 and end.y < 4 and absf(end.x) < 1.8

static func record(image: Image, marks: Array) -> Dictionary:
	return {"size":[image.get_width(),image.get_height()],"marks":marks.duplicate(true)}

static func fits(image: Image, data: Dictionary) -> bool:
	return image != null and valid_marks(data) and image.get_width() == data.size[0] and image.get_height() == data.size[1]

# Keep original pixels. Include hairline and jaw, leave the rest of the sheet out.
static func crop(image: Image, data: Dictionary) -> Image:
	if not fits(image,data):
		return null
	return image.get_region(crop_rect(image,data))

static func crop_rect(image: Image, data: Dictionary) -> Rect2i:
	var eyes := basis(data.marks)
	var bottom := chin(data.marks)
	var rect := Rect2(eyes.origin,Vector2.ZERO)
	for x in [-1.32,1.32]:
		for y in [-1.42,bottom.y+0.22]:
			rect = rect.expand(eyes*Vector2(x,y))
	rect = rect.expand(eyes*bottom)
	var area := Rect2i(Vector2i(rect.position.floor()),Vector2i(rect.end.ceil()-rect.position.floor()))
	return area.intersection(Rect2i(Vector2i.ZERO,image.get_size()))

# Resample only the inner oval. Outside this area every source pixel in the
# scene is retained. The eyes determine a similarity transform, never a warp.
static func imprint(portrait: Image, source: Dictionary, frame: Image, target: Dictionary, keep_mouth := false) -> Image:
	if not fits(portrait,source) or not fits(frame,target):
		return null
	var a := basis(source.marks)
	var b := basis(target.marks)
	var inv := b.affine_inverse()
	var lower := minf(chin(source.marks).y,chin(target.marks).y)
	# Rounded upper corners cover the outer brows. An ellipse centred below
	# the eyes can leave two overlapping eyebrow shapes at the temples.
	var upper := 0.78
	lower *= 0.42 if keep_mouth else 0.91
	var radius := ceilf(Vector2(1.0,maxf(upper,lower)).length()*b.x.length())
	var center := b.origin
	var out := frame.duplicate() as Image
	out.convert(Image.FORMAT_RGBA8)
	var touched := false
	for y in range(maxi(0,floori(center.y-radius)),mini(out.get_height(),ceili(center.y+radius))):
		for x in range(maxi(0,floori(center.x-radius)),mini(out.get_width(),ceili(center.x+radius))):
			var local := inv*Vector2(x+0.5,y+0.5)
			var v := local.y/(upper if local.y < 0 else lower)
			var r := local.x*local.x*local.x*local.x + v*v*v*v
			if r >= 1:
				continue
			var uv := a*local-Vector2(0.5,0.5)
			if uv.x < 0 or uv.y < 0 or uv.x >= portrait.get_width()-1 or uv.y >= portrait.get_height()-1:
				continue
			var i := floori(uv.x)
			var j := floori(uv.y)
			var up := portrait.get_pixel(i,j).lerp(portrait.get_pixel(i+1,j),uv.x-i)
			var down := portrait.get_pixel(i,j+1).lerp(portrait.get_pixel(i+1,j+1),uv.x-i)
			var ink := up.lerp(down,uv.y-j)
			var old := out.get_pixel(x,y)
			var color := old.lerp(ink,ink.a*(1.0-smoothstep(0.46,1.0,r)))
			color.a = old.a
			if color.to_rgba32() != old.to_rgba32():
				touched = true
				out.set_pixel(x,y,color)
	return out if touched else null

static func valid_anchor(face, refs: Array) -> bool:
	return valid_marks(face) and face.get("ref") is Dictionary and face.ref in refs \
		and face.get("crop") is Dictionary and face.crop.get("view") == "Лицо" and face.crop.get("file") is String

static func checks_valid(item: Dictionary, job: Dictionary) -> bool:
	var checks = item.get("checks",{})
	if not checks is Dictionary:
		return false
	var count := 0
	for i in job.cast.size():
		if not job.cast[i].has("face"):
			continue
		var key := str(i+1)
		if not checks.has(key):
			if item.state == "accepted":
				return false
			continue
		count += 1
		var proof = checks[key]
		if not proof is Dictionary or proof.get("face") != job.cast[i].face or proof.get("frame") != item.file:
			return false
		if proof.get("status") == "matched":
			if not valid_marks(proof):
				return false
		elif proof.get("status") not in ["manual","hidden"]:
			return false
	return count == checks.size()
