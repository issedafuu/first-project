extends RefCounted

# A single frontal portrait is the texture. Coordinate units are the distance
# between the eyes, with Y down and Z towards the viewer. Only the hemisphere
# observed by the author is textured. No mirrored or randomly filled temples.
const Face = preload("res://editor/face.gd")
const VERSION = 1
const SHAPE = {"width":[0.75,1.3],"jaw":[0.72,1.24],"nose":[0.5,1.5]}
const COLUMNS = 80
const ROWS = 72
const ZONES = ["Лоб","Щека слева на портрете","Щека справа на портрете","Переносица","Угол глаза слева","Угол глаза справа","Подбородок"]

static func valid_pose(pose) -> bool:
	if not pose is Dictionary or pose.get("version") != VERSION or not Face.finite(pose.get("yaw")) or absf(pose.yaw)>90 or not Face.finite(pose.get("pitch")) or absf(pose.pitch)>25:
		return false
	for key in SHAPE:
		var value = pose.get(key,1)
		if not Face.finite(value) or value < SHAPE[key][0] or value > SHAPE[key][1]:
			return false
	return true

static func pose(yaw: float, pitch := 0.0) -> Dictionary:
	return {"version":VERSION,"yaw":yaw,"pitch":pitch}

static func surface(x: float, y: float, radius: float, nose := 1.0) -> Vector3:
	var z := sqrt(maxf(0,radius*radius-x*x))*0.88
	var tip := exp(-pow(x/0.175,2)-pow((y-0.44)/0.18,2))
	var ridge := exp(-pow(x/0.155,2)-pow((y-0.17)/0.38,2))
	var cheek := exp(-pow((absf(x)-0.58)/0.35,2)-pow((y-0.39)/0.36,2))
	var lips := exp(-pow(x/0.43,2)-pow((y-0.94)/0.28,2))
	return Vector3(x,y,z+nose*(0.29*tip+0.18*ridge)+0.08*cheek+0.1*lips)

static func source_point(face: Dictionary, x: float, y: float) -> Vector2:
	var end := Face.chin(face.marks)
	return Face.basis(face.marks)*Vector2(x+end.x*maxf(0,y/1.53),y*end.y/1.53)

static func project(p: Vector3, rotation: Basis, size: int) -> Vector3:
	var q := rotation*(p-Vector3(0,0.12,0.33))
	return q*(size/3.36)+Vector3(size*0.5,size*0.5,0)

static func radius(y: float, turn: Dictionary) -> float:
	var r := 1.055*sqrt(maxf(0,1.0-pow((y-0.02)/(1.51 if y>0.02 else 1.6),2)))
	r *= turn.get("width",1.0)*lerpf(1.0,turn.get("jaw",1.0),smoothstep(0.28,1.2,y))
	return r

static func vertex(i: int, j: int, turn: Dictionary) -> Vector3:
	var y := lerpf(-1.32,1.53,float(j)/ROWS)
	var r := radius(y,turn)
	return surface(r*sin(PI*(float(i)/COLUMNS-0.5)),y,r,turn.get("nose",1.0))

static func texel(img: Image, p: Vector2) -> Color:
	var i := floori(p.x)
	var j := floori(p.y)
	if i < 0 or j < 0 or i+1 >= img.get_width() or j+1 >= img.get_height():
		return Color.TRANSPARENT
	var a := img.get_pixel(i,j).lerp(img.get_pixel(i+1,j),p.x-i)
	var b := img.get_pixel(i,j+1).lerp(img.get_pixel(i+1,j+1),p.x-i)
	return a.lerp(b,p.y-j)

# Depth test is independent of traversal order. Never sample through the nose.
static func triangle(out: Image, depth: PackedFloat32Array, texture: Image, a: Vector3, b: Vector3, c: Vector3, u: Vector2, v: Vector2, w: Vector2):
	var ab := b-a
	var ac := c-a
	var det := ab.x*ac.y-ab.y*ac.x
	if det <= 0.00001:
		return
	var size := out.get_width()
	var x0 := maxi(0,floori(minf(a.x,minf(b.x,c.x))))
	var x1 := mini(size,ceili(maxf(a.x,maxf(b.x,c.x))))
	var y0 := maxi(0,floori(minf(a.y,minf(b.y,c.y))))
	var y1 := mini(size,ceili(maxf(a.y,maxf(b.y,c.y))))
	var ds := ac.y/det
	var dt := -ab.y/det
	for y in range(y0,y1):
		var s := ((x0+0.5-a.x)*ac.y-(y+0.5-a.y)*ac.x)/det
		var t := ((y+0.5-a.y)*ab.x-(x0+0.5-a.x)*ab.y)/det
		var index := y*size+x0
		for x in range(x0,x1):
			if s >= -0.00001 and t >= -0.00001 and s+t <= 1.00001:
				var z := a.z+ab.z*s+ac.z*t
				if depth[index] < z:
					depth[index] = z
					out.set_pixel(x,y,texel(texture,u+(v-u)*s+(w-u)*t))
			s += ds
			t += dt
			index += 1

static func orientation(turn: Dictionary) -> Basis:
	return Basis(Vector3.UP,deg_to_rad(turn.yaw))*Basis(Vector3.RIGHT,-deg_to_rad(turn.pitch))

static func render(texture: Image, face: Dictionary, turn: Dictionary, size: int, depth := PackedFloat32Array()) -> Image:
	if not Face.fits(texture,face) or not valid_pose(turn) or size < 64 or size > 2048:
		return null
	var out := Image.create_empty(size,size,false,Image.FORMAT_RGBA8)
	depth.resize(size*size)
	depth.fill(-INF)
	var rotation := orientation(turn)
	var points := PackedVector3Array()
	var uv := PackedVector2Array()
	for j in ROWS+1:
		for i in COLUMNS+1:
			var p := vertex(i,j,turn)
			points.append(project(p,rotation,size))
			uv.append(source_point(face,p.x,p.y)-Vector2(0.5,0.5))
			if i and j:
				var d := points.size()-1
				var a := d-COLUMNS-2
				triangle(out,depth,texture,points[a],points[a+1],points[d],uv[a],uv[a+1],uv[d])
				triangle(out,depth,texture,points[a],points[d],points[d-1],uv[a],uv[d],uv[d-1])
	return out

static func valid_quad(points, dims: Vector2i) -> bool:
	if not points is Array or points.size() != 4:
		return false
	var q := PackedVector2Array()
	for p in points:
		if not Face.coordinates(p) or p[0] < 0 or p[0] >= dims.x or p[1] < 0 or p[1] >= dims.y:
			return false
		q.append(Vector2(p[0],p[1]))
	for i in 4:
		var ab := q[(i+1)%4]-q[i]
		var bc := q[(i+2)%4]-q[(i+1)%4]
		if ab.length() < 4 or ab.cross(bc) < 4:
			return false
	return true

static func valid_zones(zones, dims: Vector2i) -> bool:
	if not zones is Dictionary:
		return false
	for key in zones:
		if key not in ZONES or not valid_quad(zones[key],dims):
			return false
	return true

# Homogeneous 3x3 transformation from the unit square to any convex quad.
static func quad(points: Array) -> Basis:
	var a := Vector2(points[0][0],points[0][1])
	var b := Vector2(points[1][0],points[1][1])
	var c := Vector2(points[2][0],points[2][1])
	var d := Vector2(points[3][0],points[3][1])
	var diff := a-b+c-d
	var det := (b-c).cross(d-c)
	var g := diff.cross(d-c)/det
	var h := (b-c).cross(diff)/det
	var u := b*(1+g)-a
	var v := d*(1+h)-a
	return Basis(Vector3(u.x,u.y,g),Vector3(v.x,v.y,h),Vector3(a.x,a.y,1))

static func at(matrix: Basis, point: Vector2) -> Vector2:
	var p := matrix*Vector3(point.x,point.y,1)
	return Vector2(p.x,p.y)/p.z if absf(p.z)>0.000001 else Vector2.INF

static func bounds(points: Array) -> Rect2i:
	var r := Rect2(Vector2(points[0][0],points[0][1]),Vector2.ZERO)
	for p in points:
		r = r.expand(Vector2(p[0],p[1]))
	return Rect2i(Vector2i(r.position.floor()),Vector2i(r.end.ceil()-r.position.floor()))

# Low frequencies describe local lighting. Replace fine variation, including
# existing noise in the target, instead of adding a second layer of pores.
static func low_pass(image: Image, rect: Rect2i, radius: int) -> Image:
	var low := image.get_region(rect)
	low.resize(maxi(1,rect.size.x/radius),maxi(1,rect.size.y/radius),Image.INTERPOLATE_LANCZOS)
	low.resize(rect.size.x,rect.size.y,Image.INTERPOLATE_BILINEAR)
	return low

static func transfer(source: Image, from: Array, target: Image, into: Array, amount: float) -> Image:
	if not valid_quad(from,source.get_size()) or not valid_quad(into,target.get_size()) or not is_finite(amount) or amount <= 0 or amount > 1:
		return null
	var a := quad(from)
	var b := quad(into).inverse()
	var src := bounds(from)
	var dst := bounds(into)
	var blur_a := low_pass(source,src,clampi(roundi(sqrt(src.get_area())/14),3,32))
	var blur_b := low_pass(target,dst,clampi(roundi(sqrt(dst.get_area())/14),3,32))
	var out := target.duplicate() as Image
	out.convert(Image.FORMAT_RGBA8)
	var touched := false
	for y in range(dst.position.y,dst.end.y):
		for x in range(dst.position.x,dst.end.x):
			var uv := at(b,Vector2(x+0.5,y+0.5))
			var edge := minf(minf(uv.x,1-uv.x),minf(uv.y,1-uv.y))
			if edge <= 0:
				continue
			var p := at(a,uv)-Vector2(0.5,0.5)
			var ink := texel(source,p)
			var base := texel(blur_a,p-Vector2(src.position))
			var old := out.get_pixel(x,y)
			if minf(ink.a,minf(base.a,old.a)) < 0.99:
				continue
			var detail := ink.get_luminance()-base.get_luminance()
			var low := blur_b.get_pixel(x-dst.position.x,y-dst.position.y)
			var mixed := old.lerp(low+Color(detail,detail,detail,0),amount*smoothstep(0,0.14,edge)).clamp()
			mixed.a = old.a
			if mixed.to_rgba32() != old.to_rgba32():
				touched = true
				out.set_pixel(x,y,mixed)
	return out if touched else null

static func valid_map(map, face: Dictionary) -> bool:
	if not map is Dictionary or not valid_pose(map.get("shape")):
		return false
	var dims := Vector2i(face.size[0],face.size[1])
	return valid_zones(map.get("zones"),dims)

static func valid_patch(patch, face: Dictionary) -> bool:
	if not patch is Dictionary or not face.get("skin",{}).get("zones",{}).has(patch.get("zone")):
		return false
	if not Face.coordinates(patch.get("size")) or not Face.finite(patch.get("amount")) or patch.amount <= 0 or patch.amount > 1:
		return false
	for dim in patch.size:
		if dim < 1 or dim > 65536 or dim != floor(dim):
			return false
	return valid_quad(patch.get("quad"),Vector2i(patch.size[0],patch.size[1]))

static func stage_pose(state: Dictionary, actor: Dictionary) -> Dictionary:
	if not state.has("view"):
		return {}
	var view: Dictionary = state.view
	var model = preload("res://editor/blocking.gd")
	var camera := Basis(Vector3.UP,deg_to_rad(view.orbit))*Basis(Vector3.RIGHT,-deg_to_rad(view.elevation))*Basis(Vector3.BACK,deg_to_rad(view.roll))
	var body := Basis(Vector3.UP,deg_to_rad(actor.turn))
	var head := body*model.head_axes(actor)
	# The blocking renderer is perspective, not orthographic: two actors
	# at opposite edges of one frame do not share the optical-axis view.
	var eye: Vector3 = Vector3(view.aim_x,view.aim_y,view.aim_z)+camera.z*view.distance
	var center: Vector3 = Vector3(actor.x,0,actor.z)+body*model.head_center(actor)*(actor.height/1.78)
	var ray := eye-center
	if ray.length_squared() < 0.000001:
		return {}
	var dir := head.inverse()*ray.normalized()
	if dir.z < -0.00001:
		return {}
	# Skin coordinates use Y down. Inverting Y(yaw)*X(-pitch) to
	# obtain the local camera ray yields x=-sin(yaw), y=-cos(yaw)*sin(pitch).
	# The Y-down sign is reversed relative to the blocking head basis.
	var turn := pose(roundf(-rad_to_deg(asin(clampf(dir.x,-1,1)))),roundf(rad_to_deg(atan2(dir.y,maxf(0,dir.z)))))
	return turn if valid_pose(turn) else {}

static func compose(face: Dictionary, turn: Dictionary) -> Dictionary:
	var result := pose(turn.yaw,turn.pitch)
	var shape: Dictionary = face.get("skin",{}).get("shape",{})
	for key in SHAPE:
		result[key] = shape.get(key,1.0)
	return result

# JSON parses every number as a float, including the integer version.
static func matches_pose(face: Dictionary, turn) -> bool:
	if not valid_pose(turn):
		return false
	var expected := compose(face,turn)
	for key in expected:
		if turn.get(key) != expected[key]:
			return false
	return turn.size() == expected.size()

# Suggest corners only. The generated head may differ from the guide. Check
# both pupils and a grid across the patch against the same depth buffer.
static func suggest(portrait: Image, face: Dictionary, turn: Dictionary, zone: Array, target: Dictionary) -> Array:
	if not Face.valid_marks(target) or not valid_pose(turn) or absf(turn.yaw)>55 or not Face.fits(portrait,face) or not valid_quad(zone,portrait.get_size()):
		return []
	var depth := PackedFloat32Array()
	const N = 512
	var guide := render(portrait,face,turn,N,depth)
	if not guide:
		return []
	var rotation := orientation(turn)
	var end := Face.chin(face.marks)
	var inverse := Face.basis(face.marks).affine_inverse()
	var projected := PackedVector2Array()
	var samples: Array = face.marks.slice(0,2)+zone
	var matrix := quad(zone)
	for v in 5:
		for u in 5:
			var sample := at(matrix,Vector2(u,v)/4.0)
			samples.append([sample.x,sample.y])
	for pixel in samples:
		var point := inverse*Vector2(pixel[0],pixel[1])
		var y := point.y*1.53/end.y
		var x := point.x-end.x*maxf(0,y/1.53)
		var r := radius(y,turn)
		if y < -1.32 or y >= 1.53 or absf(x) >= r:
			return []
		var p := project(surface(x,y,r,turn.get("nose",1.0)),rotation,N)
		var col := floori(p.x)
		var row := floori(p.y)
		if col<0 or row<0 or col>=N or row>=N:
			return []
		var front := depth[row*N+col]
		if not is_finite(front) or front-p.z > 2.0 or guide.get_pixel(col,row).a < 0.99:
			return []
		projected.append(Vector2(p.x,p.y))
	var chin := project(vertex(COLUMNS/2,ROWS,turn),rotation,N)
	var base := Transform2D(projected[1]-projected[0],Vector2(chin.x,chin.y)-projected[0],projected[0])
	if base.determinant() < 1:
		return []
	var marks := PackedVector2Array()
	for m in target.marks:
		marks.append(Vector2(m[0],m[1]))
	var fit := Transform2D(marks[1]-marks[0],marks[2]-marks[0],marks[0])*base.affine_inverse()
	# The three landmarks produce an exact affine fit even for absurd
	# stretches. Reject underconstrained anatomy instead of presenting it
	# as reliable. The Frobenius/determinant ratio is scale and roll invariant
	# and equals k + 1/k for singular-value ratio k.
	var det := fit.determinant()
	const MAX_STRETCH = 1.8
	if det <= 0.000001 or (fit.x.length_squared()+fit.y.length_squared())/det > MAX_STRETCH+1.0/MAX_STRETCH:
		return []
	var result := []
	for i in range(2,6):
		var q := fit*projected[i]
		result.append([roundi(q.x),roundi(q.y)])
	return result if valid_quad(result,Vector2i(target.size[0],target.size[1])) else []
