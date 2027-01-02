extends RefCounted

# CPU perspective renderer for both the live sketch and the exported reference.
# Ellipsoids intersect the camera ray analytically. Boxes use clipped triangles.
const Model = preload("res://editor/blocking.gd")
const PALETTE = ["e3a65c","5eb9b6","b59ad8","dd8270","7aa9dc","a5ba77"]
const NEAR = 0.045
var width: int
var height: int
var lens: float
var camera: Transform3D
var light: Vector3
var power: float
var rim := Vector3.ZERO
var rim_power := 0.0
var ambient := 1.0
var reflected := 0.0
var depth := PackedFloat32Array()
var image: Image
# Opt-in buffers for the light study. The ordinary colour reference keeps
# its old shading, contact oval and memory footprint.
enum Surface { SKY, FLOOR, ROOM, CITY, OBJECT, CLOTH, SKIN, EYE, PANE, FRAME }
var depth_only := false
var capture := false
var geometric := false
var normals_buffer := PackedVector3Array()
var surfaces := PackedByteArray()
var surface := Surface.SKY
var smooth_facet := false
var na := Vector3.ZERO
var nb := Vector3.ZERO
var nc := Vector3.ZERO
var plane_normal := Vector3.ZERO
const Relief = preload("res://editor/relief.gd")
var relief := false
var eye_ids := PackedByteArray()
var eye_id := 0
var facets := PackedVector3Array()
const Drape = preload("res://editor/drape.gd")
var panels := {}
var strain_buffer := PackedFloat32Array()
var strain_value := -10.0
var local := Transform3D.IDENTITY

func render(state: Dictionary, size := 640, shared := {}) -> Image:
	relief = state.get("relief",false)
	panels = shared
	strain_value = -10.0
	width = size
	height = roundi(size*9.0/16.0)
	var view: Dictionary = state.view
	lens = height*0.5/tan(deg_to_rad(view.fov)*0.5)
	var axes := Basis(Vector3.UP,deg_to_rad(view.orbit))*Basis(Vector3.RIGHT,-deg_to_rad(view.elevation))*Basis(Vector3.BACK,deg_to_rad(view.roll))
	var aim := Vector3(view.aim_x,view.aim_y,view.aim_z)
	camera = Transform3D(axes,aim+axes.z*view.distance).inverse()
	light = Basis(Vector3.UP,deg_to_rad(view.azimuth))*Basis(Vector3.RIGHT,-deg_to_rad(view.altitude))*Vector3.BACK
	power = view.power
	var rig := Model.light_snapshot(state)
	ambient = rig.ambient
	rim_power = rig.power2
	rim = Basis(Vector3.UP,deg_to_rad(rig.azimuth2))*Basis(Vector3.RIGHT,-deg_to_rad(rig.altitude2))*Vector3.BACK
	reflected = rig.bounce*(power*light.y+rim_power*rim.y)
	image = Image.create_empty(width,height,false,Image.FORMAT_RGB8)
	depth.resize(width*height)
	depth.fill(1e6)
	if depth_only:
		surfaces.resize(depth.size())
		surfaces.fill(Surface.SKY)
	if capture:
		normals_buffer.resize(width*height)
		normals_buffer.fill(Vector3.ZERO)
		surfaces.resize(width*height)
		surfaces.fill(Surface.SKY)
		eye_ids.resize(depth.size())
		eye_ids.fill(0)
		facets.resize(depth.size())
		facets.fill(Vector3.ZERO)
		strain_buffer.resize(depth.size())
		strain_buffer.fill(-10.0)
	local = Transform3D.IDENTITY
	for y in height:
		var col := Color("242e40").lerp(Color("8795a2"),float(y)/height)
		image.fill_rect(Rect2i(0,y,width,1),col)
	setting(state.set_id)
	for actor in state.actors:
		local = Model.placement(actor)
		if actor.has("fabric") and not panels.has(actor.color):
			panels[actor.color] = Drape.solve(actor,state.set_id == 2)
		figure(actor)
		if actor.has("fabric"):
			for panel in panels[actor.color]:
				clothing(panel,Color(PALETTE[int(actor.color)]))
	return image

func shade(col: Color, normal: Vector3) -> Color:
	var brightness := (0.34+0.12*normal.y)*ambient+maxf(0,normal.dot(light))*power*0.78
	brightness += maxf(0,normal.dot(rim))*rim_power*.78+reflected*.35*(1-normal.y)
	return (col*brightness+Color(0.035,0.045,0.071)).clamp()

func ellipsoid(center: Vector3, radii: Vector3, color: Color, basis := Basis.IDENTITY):
	var object := local*Transform3D(basis*Basis.from_scale(radii),center)
	var view := camera*object
	var p := view.origin
	var radius := maxf(view.basis.x.length(),maxf(view.basis.y.length(),view.basis.z.length()))
	if -p.z+radius <= NEAR:
		return
	var z := maxf(-p.z,NEAR)
	var projected := Vector2(p.x,-p.y)*lens/z
	var extent := (projected.abs()+Vector2.ONE*lens)*radius/maxf(z-radius,NEAR)
	projected += Vector2(width,height)*0.5
	var x0 := maxi(0,floori(projected.x-extent.x))
	var x1 := mini(width,ceili(projected.x+extent.x))
	var y0 := maxi(0,floori(projected.y-extent.y))
	var y1 := mini(height,ceili(projected.y+extent.y))
	if x0 >= x1 or y0 >= y1:
		return
	var inv := view.affine_inverse()
	var o := inv.origin
	var c := o.length_squared()-1.0
	var normals := object.basis.inverse().transposed()
	var dx := inv.basis.x/lens
	for y in range(y0,y1):
		var ray := inv.basis*Vector3((x0+0.5-width*0.5)/lens,(height*0.5-y-0.5)/lens,-1)
		var offset := y*width
		for x in range(x0,x1):
			var a := ray.length_squared()
			var b := o.dot(ray)
			# At 32–96 m b² and ac round to the same float32 value for small
			# casters. Lagrange's identity keeps the impact parameter local.
			var det := a-o.cross(ray).length_squared() if depth_only else b*b-a*c
			if det >= 0:
				var t := (-b-sqrt(det))/a
				if t > NEAR and t < depth[offset+x]:
					depth[offset+x] = t
					var normal := (normals*(o+ray*t)).normalized()
					if depth_only:
						surfaces[offset+x] = surface
					else:
						image.set_pixel(x,y,shade(color,normal))
					if capture:
						normals_buffer[offset+x] = normal
						surfaces[offset+x] = surface
						eye_ids[offset+x] = eye_id
						facets[offset+x] = normal
						strain_buffer[offset+x] = -10.0
			ray += dx

func project(p: Vector3) -> Vector3:
	return Vector3(width*0.5-p.x*lens/p.z,height*0.5+p.y*lens/p.z,-1.0/p.z)

func triangle(a: Vector3,b: Vector3,c: Vector3,col: Color):
	var u := b-a
	var v := c-a
	var det := u.x*v.y-v.x*u.y
	if absf(det)<0.00001:
		return
	var x0 := maxi(0,floori(minf(a.x,minf(b.x,c.x))))
	var x1 := mini(width,ceili(maxf(a.x,maxf(b.x,c.x))))
	var y0 := maxi(0,floori(minf(a.y,minf(b.y,c.y))))
	var y1 := mini(height,ceili(maxf(a.y,maxf(b.y,c.y))))
	if x0>=x1:
		return
	var ds := v.y/det
	var dt := -u.y/det
	for y in range(y0,y1):
		var s := ((x0+0.5-a.x)*v.y-(y+0.5-a.y)*v.x)/det
		var t := ((y+0.5-a.y)*u.x-(x0+0.5-a.x)*u.y)/det
		var idx := y*width+x0
		for x in range(x0,x1):
			if s >= -0.000001 and t >= -0.000001 and s+t <= 1.000001:
				var distance := 1.0/maxf(0.000001,a.z+s*u.z+t*v.z)
				if distance < depth[idx]:
					depth[idx] = distance
					var normal := plane_normal
					if smooth_facet:
						normal = (na*((1-s-t)*a.z)+nb*(s*b.z)+nc*(t*c.z)).normalized()
						if normal.is_zero_approx():
							normal = plane_normal
						image.set_pixel(x,y,shade(col,normal))
					elif not depth_only:
						image.set_pixel(x,y,col)
					else:
						surfaces[idx] = surface
					if capture:
						normals_buffer[idx] = normal
						surfaces[idx] = surface
						eye_ids[idx] = 0
						facets[idx] = plane_normal
						strain_buffer[idx] = strain_value
			idx += 1
			s += ds
			t += dt

func face(points: Array, col: Color):
	var clipped := []
	var last: Vector3 = points[-1]
	for point: Vector3 in points:
		if (last.z < -NEAR) != (point.z < -NEAR):
			clipped.append(project(last.lerp(point,(-NEAR-last.z)/(point.z-last.z))))
		if point.z < -NEAR:
			clipped.append(project(point))
		last = point
	for i in range(2,clipped.size()):
		triangle(clipped[0],clipped[i-1],clipped[i],col)

func box(center: Vector3, dimensions: Vector3, color: Color):
	var tr := camera*local
	var eye := tr.affine_inverse().origin
	var half := dimensions*0.5
	for axis in 3:
		var normal := Vector3.ZERO
		normal[axis] = signf(eye[axis]-center[axis])
		if absf(eye[axis]-center[axis]) <= half[axis]:
			continue
		var middle := tr*(center+normal*half[axis])
		var i := (axis+1)%3
		var j := (axis+2)%3
		var u := tr.basis[i]*half[i]
		var v := tr.basis[j]*half[j]
		plane_normal = (local.basis*normal).normalized()
		face([middle-u-v,middle+u-v,middle+u+v,middle-u+v],shade(color,plane_normal))

func setting(id: int):
	surface = Surface.FLOOR
	box(Vector3(0,-0.05,0),Vector3(18,0.1,18),Color("707987"))
	if id == 1:
		surface = Surface.ROOM
		var wall := Color("b0b3b0")
		box(Vector3(0,0.45,-1.32),Vector3(7,0.9,0.18),wall)
		box(Vector3(0,2.95,-1.32),Vector3(7,1.1,0.18),wall)
		for side in [-1,1]:
			box(Vector3(side*2.35,1.65,-1.32),Vector3(2.3,1.5,0.18),wall)
		box(Vector3(0,0.92,-1.2),Vector3(2.7,0.055,0.38),Color("ded9cd"))
		if depth_only:
			surface = Surface.FRAME
		box(Vector3(0,1.65,-1.32),Vector3(0.055,1.5,0.07),Color("dcd6c8"))
		surface = Surface.CITY
		for i in range(-6,7):
			var h := 1.2+0.6*sin(i*3.4)
			box(Vector3(i*1.1,h/2,-5.7),Vector3(1,h,1),Color("8090a3"))
			if relief:
				facade(i*1.1,h,-5.7,1.0)
				var high := 2.8+1.3*sin(7.5*i)
				box(Vector3(i*1.55,high/2,-8.2),Vector3(1.42,high,1),Color("a6b0bd"))
				facade(i*1.55,high,-8.2,1.42)
	if id == 2:
		surface = Surface.OBJECT
		var desk := Color("b2a696")
		box(Model.DESK.get_center(),Model.DESK.size,desk)
		for x in [-0.69,0.69]:
			box(Vector3(x,0.35,0.72),Vector3(0.06,0.70,0.6),desk)
		box(Vector3(0.28,1.08,0.89),Vector3(0.56,0.34,0.046),Color("454c5a"))
		box(Vector3(0.28,0.85,0.89),Vector3(0.06,0.20,0.06),Color("545a62"))

func limb(a: Vector3,b: Vector3,r: float,col: Color):
	var axis := (b-a).normalized()
	var side := axis.cross(Vector3.BACK if absf(axis.z)<0.95 else Vector3.UP).normalized()
	var orientation := Basis(side,axis,side.cross(axis))
	ellipsoid((a+b)*0.5,Vector3(r,a.distance_to(b)*0.5+r*0.52,r),col,orientation)

func figure(a: Dictionary):
	var col := Color(PALETTE[int(a.color)])
	var joint := col.darkened(0.26)
	var hip := Model.hip(a)
	var trunk := Basis(Vector3.RIGHT,deg_to_rad(a.bend))
	var head := Model.head_axes(a)
	var skull := Model.head_center(a)
	if not geometric:
		ellipsoid(Vector3(0,0.005,0.03),Vector3(0.38,0.009,0.29+absf(a.stride)/100.0),Color("454d5c"))
	surface = Surface.OBJECT
	if a.pose == 2:
		var chair := Color("646b7a")
		box(Vector3(0,0.398,-0.015),Vector3(0.48,0.052,0.46),chair)
		box(Vector3(0,0.68,-0.235),Vector3(0.48,0.58,0.044),chair)
		for x in [-0.195,0.195]:
			for z in [-0.19,0.17]:
				box(Vector3(x,0.19,z),Vector3(0.037,0.38,0.037),chair)
	surface = Surface.CLOTH
	ellipsoid(hip,Vector3(0.176,0.134,0.119),col)
	ellipsoid(hip+trunk.y*0.19,Vector3(0.145,0.214,0.099),joint,trunk)
	ellipsoid(hip+trunk.y*0.373,Vector3(0.213,0.21,0.128),col,trunk)
	surface = Surface.SKIN
	limb(hip+trunk.y*0.50,skull-head.y*0.065,0.066,joint)
	var length := Model.face_value(a,"face_length")
	var breadth := Model.face_value(a,"face_width")
	var nose := Model.face_value(a,"nose_projection")
	if relief:
		var key := "head"+str(a.color)
		if not panels.has(key):
			panels[key] = Relief.new(a)
		head_mesh(panels[key],Transform3D(head,skull),col)
	else:
		ellipsoid(skull,Model.skull_radii(a),col,head)
		ellipsoid(skull+head*Vector3(0,-0.044*length,0.041),Vector3(0.086*Model.face_value(a,"jaw_width"),0.082*length,0.079),col,head)
		ellipsoid(skull+head*Vector3(0,-0.018*length,0.111+0.008*nose),Vector3(0.018,0.03*length,0.022*nose),col,head)
	for sign_side: int in [-1,1]:
		surface = Surface.SKIN
		ellipsoid(skull+head*Vector3(0.099*sign_side*breadth,-0.012*length,0),Vector3(0.013,0.029,0.021),joint,head)
		surface = Surface.EYE
		eye_id = 1+2*int(a.color)+int(sign_side>0)
		if relief:
			var face_mesh: Relief = panels["head"+str(a.color)]
			var start := skull+head*face_mesh.lid(sign_side,-1)
			for j in range(1,9):
				var t := j*.25-1
				var end := skull+head*face_mesh.lid(sign_side,t)
				limb(start,end,.001+.0012*(1-t*t),joint.darkened(.60))
				start = end
		else:
			ellipsoid(skull+head*Model.eye_offset(a,sign_side),Vector3(0.019,0.005,0.008),joint.darkened(0.43),head)
		eye_id = 0
		surface = Surface.CLOTH
		var leg := hip+Vector3(sign_side*0.092,0,0)
		var foot := Vector3(leg.x,0.10,0)
		var knee := leg+Vector3.DOWN.rotated(Vector3.RIGHT,-sign_side*deg_to_rad(a.stride))*0.42
		foot.z = knee.z*2
		if a.pose == 2:
			knee = leg+Vector3(0,-0.02,0.42)
			foot.z = 0.42
		limb(leg,knee,0.091,col)
		ellipsoid(knee,Vector3.ONE*0.068,joint)
		limb(knee,foot,0.067,col)
		ellipsoid(foot+Vector3(0,-0.042,0.074),Vector3(0.063,0.058,0.145),joint)
		var arm: Dictionary = panels[a.color][1 if sign_side<0 else 2].arm_pose if a.has("fabric") else Drape.arm(a,sign_side)
		var shoulder: Vector3 = arm.root
		var elbow: Vector3 = arm.joint
		var wrist: Vector3 = arm.end
		var lower: Basis = arm.get("palm",arm.lower)
		var cap := .076
		if a.has("fabric"):
			cap = .081+float(Drape.MATERIALS[int(a.fabric.material)-1][4])+a.fabric.ease*.0065
		ellipsoid(shoulder,Vector3.ONE*cap,col)
		limb(shoulder,elbow,0.066,col)
		ellipsoid(elbow,Vector3.ONE*0.052,joint)
		limb(elbow,wrist,0.054,col)
		surface = Surface.SKIN
		ellipsoid(wrist-lower.y*0.058,Model.HAND_RADII,col,lower)

# All passes, including the two shadow passes, rasterize the same settled
# triangles. Recompute just the projection, never the simulation, per pass.
func clothing(panel: Drape, col: Color):
	surface = Surface.CLOTH
	var tr := camera*local
	var view := PackedVector3Array()
	for p in panel.points:
		view.append(tr*p)
	var normals := PackedVector3Array()
	normals.resize(view.size())
	if not depth_only:
		for i in view.size():
			var before := i-1 if i%panel.sides else i+panel.sides-1
			var after := i+1 if (i+1)%panel.sides else i+1-panel.sides
			if panel.open_seam:
				if i%panel.sides==0:
					before = i
				if (i+1)%panel.sides==0:
					after = i
			var up := i-panel.sides if i >= panel.sides else i
			var down := i+panel.sides if i < panel.rows*panel.sides else i
			normals[i] = (view[after]-view[before]).cross(view[down]-view[up]).normalized()
	for i in panel.rows*panel.sides:
		if panel.open_seam and (i+1)%panel.sides==0:
			continue
		var j := i+1 if (i+1)%panel.sides else i+1-panel.sides
		var k := i+panel.sides
		var l := j+panel.sides
		strain_value = .5*(panel.strain[i]+panel.strain[j])
		var dye := col.darkened(.22) if i/panel.sides == panel.rows-1 else col
		facet(view[i],view[j],view[k],dye,normals[i],normals[j],normals[k])
		facet(view[j],view[l],view[k],dye,normals[j],normals[l],normals[k])
	strain_value = -10.0

func facet(a: Vector3,b: Vector3,c: Vector3,col: Color,n1: Vector3,n2: Vector3,n3: Vector3):
	if minf(a.z,minf(b.z,c.z)) >= -NEAR:
		return
	if not depth_only:
		var n := (b-a).cross(c-a).normalized()
		if n.is_zero_approx():
			return
		plane_normal = camera.basis.transposed()*(n if n.dot(a) <= 0 else -n)
	if maxf(a.z,maxf(b.z,c.z)) < -NEAR:
		var pa := project(a)
		var pb := project(b)
		var pc := project(c)
		if minf(pa.x,minf(pb.x,pc.x)) >= width or maxf(pa.x,maxf(pb.x,pc.x)) <= 0 or minf(pa.y,minf(pb.y,pc.y)) >= height or maxf(pa.y,maxf(pb.y,pc.y)) <= 0:
			return
		if not depth_only:
			smooth_facet = true
			na = soften(n1)
			nb = soften(n2)
			nc = soften(n3)
		triangle(pa,pb,pc,col)
		smooth_facet = false
	else:
		face([a,b,c],shade(col,plane_normal))

# Smooth light around tubes without smoothing away hard fold reversals.
func soften(n: Vector3) -> Vector3:
	var d := camera.basis.transposed()*n
	return plane_normal.lerp(d,.86).normalized() if d.dot(plane_normal) > .40 else plane_normal

func head_mesh(mesh: Relief, pose: Transform3D, col: Color):
	var tr := camera*local*pose
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	for i in mesh.points.size():
		points.append(tr*mesh.points[i])
		normals.append(tr.basis*mesh.normals[i])
	for i in Relief.ROWS*Relief.SLICES:
		var j := i+1 if (i+1)%Relief.SLICES else i+1-Relief.SLICES
		var k := i+Relief.SLICES
		var l := j+Relief.SLICES
		if i >= Relief.SLICES:
			facet(points[i],points[k],points[j],col,normals[i],normals[k],normals[j])
		if l < Relief.ROWS*Relief.SLICES:
			facet(points[j],points[k],points[l],col,normals[j],normals[k],normals[l])

func facade(x: float, h: float, z: float, span: float):
	# A building behind the lens or outside a narrow close-up needs no detail.
	var c := camera*Vector3(x,h*.5,z)
	var radius := maxf(span,h*.5)+.6
	if c.z > radius or absf(c.x)-radius > (radius-c.z)*width*.5/lens or absf(c.y)-radius > (radius-c.z)*height*.5/lens:
		return
	box(Vector3(x,h,z),Vector3(span+.04,.05,1.04),Color("ced3d7"))
	box(Vector3(x+.18,h+.1,z),Vector3(.32,.2,.4),Color("848f9b"))
	for row in int(h/.43):
		var y := h-.22-row*.43
		box(Vector3(x,y-.13,z+.52),Vector3(span,.035,.065),Color("d4d7dd"))
		surface = Surface.PANE
		for i in 3:
			box(Vector3(x+(i-1)*span*.31,y,z+.51),Vector3(span*.17,.19,.04),Color("485365"))
		surface = Surface.CITY
