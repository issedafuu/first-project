extends RefCounted

# A round pin plus its immediate fabric, specified in original image pixels.
# Never composite pixels from the comparison portrait or a generated retry.
const Face = preload("res://editor/face.gd")

static func eligible(role: Dictionary, i: int) -> bool:
	return role.has("kit") and i >= 0 and i < role.kit.items.size() and role.wear[i].state == "Виден" and role.kit.items[i].type in ["Аксессуар","Предмет"]

static func valid(p, role: Dictionary) -> bool:
	if not p is Dictionary or p.size()!=6 or p.get("version")!=1 or not Face.coordinates(p.get("size")) or not Face.coordinates(p.get("center")):
		return false
	for field in ["piece","diameter","target"]:
		if not Face.finite(p.get(field)) or p[field]!=floor(p[field]):
			return false
	if p.piece < 1 or p.piece > 12 or not eligible(role,int(p.piece)-1):
		return false
	if p.diameter < 10 or p.diameter > 192 or p.target == p.diameter or p.target < p.diameter*0.75 or p.target > p.diameter*1.25:
		return false
	for i in 2:
		var dim = p.size[i]
		var x = p.center[i]
		if dim != floor(dim) or dim > 65536 or x != floor(x) or x < p.diameter+2 or x >= dim-p.diameter-2:
			return false
	return true

static func render(image: Image, p: Dictionary, role: Dictionary) -> Image:
	if not valid(p,role) or not image or image.get_size()!=Vector2i(p.size[0],p.size[1]):
		return null
	var center := Vector2i(p.center[0],p.center[1])
	var radius := int(p.diameter)
	var scale := float(p.target)/radius
	var output := Image.create_from_data(image.get_width(),image.get_height(),false,image.get_format(),image.get_data())
	var changed := false
	for y in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			var offset := Vector2(x,y)
			var r := offset.length()
			if r >= radius:
				continue
			# Preserve a uniform scaling through the rim. Ease the displacement
			# into the surrounding fabric, with zero displacement at the boundary.
			var src_r := r/scale
			if r > p.target*0.5:
				src_r = r + (radius-p.target)*0.5*(1.0-smoothstep(p.target*0.5,radius,r))
			var src := Vector2(center)+offset.normalized()*src_r
			var a := Vector2i(src.floor())
			var f := src-Vector2(a)
			var c := image.get_pixelv(a).lerp(image.get_pixelv(a+Vector2i.RIGHT),f.x)
			var d := image.get_pixelv(a+Vector2i.DOWN).lerp(image.get_pixelv(a+Vector2i.ONE),f.x)
			var pos := center+Vector2i(x,y)
			var color := c.lerp(d,f.y)
			if color.a < 1.0 or image.get_pixelv(pos).a < 1.0:
				return null
			output.set_pixelv(pos,color)
			if not changed and output.get_pixelv(pos) != image.get_pixelv(pos):
				changed = true
	return output if changed else null
