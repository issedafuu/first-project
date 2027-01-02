extends RefCounted

# A static equilibrium study in actor-local metres. Rings run from shoulder
# to hem/cuff. The three panels share a pose, never a camera or a clock.
const Model = preload("res://editor/blocking.gd")
# Stretch, shear, bend, effective weight, thickness (m).
const MATERIALS := [
	[.88,.42,.18,1.0,.003],
	[.47,.19,.055,1.18,.005],
	[.93,.62,.62,1.32,.011]
]
const NOTES := [
	"Поплин держит край. От локтя идут две короткие острые складки. На натянутой стороне оставь один длинный залом.",
	"Трикотаж тянется от опоры. Мягкое провисание и округлые складки, без жёстких граней. Вязка огибает объём.",
	"Сукно держит толщину и крупные плоскости. Немного широких тяжёлых складок и тёмная щель под отворотом."
]

static func note(f: Dictionary) -> String:
	var breeze := "Без ветра."
	if absf(f.wind) > .01:
		breeze = "Ветер к %s плечу персонажа." % ("левому" if f.wind > 0 else "правому")
	return "Ткань на схеме · %s Свобода %.2f см, напуск у манжеты %.1f см. %s Уточняй только видимые вещи из гардероба, сохрани крой и длину рукава." % [NOTES[int(f.material)-1],f.ease,f.length,breeze]

# The designer's angles remain in the file. If crossed forearms actually
# overlap, solve toward the separated pose, stopping at first clearance.
# Both the mannequin and the two pieces must use the same corrected chain.
static func arm(a: Dictionary, side: int) -> Dictionary:
	if a.pose != 4 or not a.has("fabric"):
		return chain(a,side)
	var target := a.duplicate(true)
	Model.pose(target,4)
	var candidate := a.duplicate()
	for step in 13:
		var t := step/12.
		for key in ["ls","rs","la","ra","le","re"]:
			candidate[key] = lerpf(a[key],target[key],t)
		var left := chain(candidate,1)
		var right := chain(candidate,-1)
		if clear_forearms(a,left,right) or step==12:
			return left if side>0 else right
	return chain(a,side)

static func clear_forearms(a: Dictionary, left: Dictionary, right: Dictionary) -> bool:
	var closest := Geometry3D.get_closest_points_between_segments(left.joint,left.end,right.joint,right.end)
	if closest[0].distance_to(closest[1]) < .176:
		return false
	var inv := Basis(Vector3.RIGHT,-deg_to_rad(a.bend))
	for b in [left,right]:
		var start: Vector3 = inv*(b.joint-Model.hip(a))
		var finish: Vector3 = inv*(b.end-Model.hip(a))
		for y in [.373,.19]:
			var centre: Vector3 = Vector3.UP*y
			var r := Vector3(.302,.299,.217) if y>.2 else Vector3(.234,.303,.188)
			var q := Geometry3D.get_closest_point_to_segment(Vector3.ZERO,(start-centre)/r,(finish-centre)/r)
			if q.length_squared()<1:
				return false
	return true

static func chain(a: Dictionary, side: int) -> Dictionary:
	var trunk := Basis(Vector3.RIGHT,deg_to_rad(a.bend))
	var shoulder := Model.hip(a)+trunk*Vector3(side*.207,.46,0)
	var prefix := "l" if side==1 else "r"
	var arm_angle: float = a[prefix+"a"]
	if a.has("fabric") and a.pose!=4:
		var close := 1-smoothstep(12,65,absf(a[prefix+"s"]))
		var fold := smoothstep(75,145,a[prefix+"e"])
		arm_angle = lerpf(arm_angle,maxf(arm_angle,14+fold*22),close)
	var upper := trunk*Basis(Vector3.BACK,side*deg_to_rad(arm_angle))*Basis(Vector3.RIGHT,-deg_to_rad(a[prefix+"s"]))
	var lower := upper*Basis(Vector3.UP,-side*deg_to_rad(81 if a.pose == 4 else 9))*Basis(Vector3.RIGHT,-deg_to_rad(a[prefix+"e"]))
	var elbow := shoulder-upper.y*.302
	return {"root":shoulder,"joint":elbow,"end":elbow-lower.y*.26,"upper":upper,"lower":lower}

var open_seam := false
var piece := ""
var rows: int
var sides: int
var points := PackedVector3Array()
var anchors := PackedVector3Array()
var fixed := PackedByteArray()
var centres := PackedVector3Array()
var outward := PackedVector3Array()
var links := PackedInt32Array()
var lengths := PackedFloat32Array()
var stiffness := PackedFloat32Array()
var strain := PackedFloat32Array()
var side: int
var material: Array
var torso := Basis.IDENTITY
var clearance := PackedVector2Array()
var arm_pose := {}

# Raise a forward-reaching segment in the sagittal plane, preserving its
# length, lateral displacement and transported frame. Angles in the book
# remain the authored pose. The support exists only in the desk set.
static func supported_axes(axes: Basis, rise: float) -> Basis:
	var v := -axes.y
	var r := Vector2(v.y,v.z).length()
	if v.y >= rise or r < .00001:
		return axes
	var turn := atan2(v.y,v.z)-asin(clampf(rise/r,-1,1))
	return Basis(Vector3.RIGHT,turn)*axes

func support_arm(a: Dictionary) -> bool:
	var b := arm_pose
	var tr := Model.placement(a)
	var scale: float = a.height/1.78
	var slab := Model.DESK
	var wrist: Vector3 = tr*b.end
	var hand: Vector3 = tr*(b.end-b.lower.y*.145)
	var reach := Rect2(Vector2(slab.position.x,slab.position.z),Vector2(slab.size.x,slab.size.z))
	# Ignore a hand beside the desk or an arm explicitly drawn back to rest.
	if b.lower.y.z > -.4 or not reach.grow(.035*scale).intersects(
			Rect2(Vector2(wrist.x,wrist.z),Vector2(hand.x-wrist.x,hand.z-wrist.z)).abs(),true):
		return false
	var top := slab.end.y/scale
	var cuff: float = .056+float(material[4])+a.fabric.ease*.00117+.001
	if minf(b.joint.y,b.end.y)>top+.09:
		return false
	# Support a compressed elbow and a pinned cuff separately. Use the same
	# corrected chain for the skin, the cloth and every light-map pass.
	b.upper = supported_axes(b.upper,(top+.068-b.root.y)/.302)
	b.joint = b.root-b.upper.y*.302
	b.lower = supported_axes(b.lower,(top+cuff-b.joint.y)/.26)
	b.end = b.joint-b.lower.y*.26
	# Lower the palm until the oriented ellipsoid touches the slab. The
	# wrist stays pinned even when a thick cuff raises it off the table.
	var lo := 0.
	var hi := .65
	for step in 12:
		var mid := (lo+hi)*.5
		var axes: Basis = Basis(Vector3.RIGHT,mid)*b.lower
		var radius := ((axes.transposed()*Vector3.UP)*Model.HAND_RADII).length()
		if b.end.y-axes.y.y*.058-radius < top+.0005:
			hi = mid
		else:
			lo = mid
	b.palm = Basis(Vector3.RIGHT,lo)*b.lower
	return true

func press_sleeve(a: Dictionary):
	var tr := Model.placement(a)
	var scale: float = a.height/1.78
	var slab := Model.DESK
	# Extend the support by one edge around the rim so triangles spanning
	# the edge cannot sink between two vertex tests.
	var area := Rect2(Vector2(slab.position.x,slab.position.z),Vector2(slab.size.x,slab.size.z))
	for i in points.size():
		if fixed[i]:
			continue
		var p := tr*points[i]
		var xz := Vector2(p.x,p.z)
		var d := xz.distance_to(xz.clamp(area.position,area.end))/scale
		var y := (slab.end.y+.0005)/scale-maxf(0,d-.065)*.45
		points[i].y = maxf(points[i].y,y)

static func solve(a: Dictionary, desk := false) -> Array:
	var result := []
	if a.has("fabric"):
		for part in [0,-1,1]:
			var panel := new()
			panel.build(a,part,desk)
			result.append(panel)
		result[0].fit_layers(a,result[1].arm_pose,result[2].arm_pose)
		result[0].measure_strain(a.fabric)
	return result

func build(a: Dictionary, part: int, desk := false):
	side = part
	var f: Dictionary = a.fabric
	material = MATERIALS[int(f.material)-1]
	torso = Basis(Vector3.RIGHT,deg_to_rad(a.bend))
	rows = 18 if side else 16
	sides = 14 if side else 24
	var supported := false
	if side:
		arm_pose = arm(a,side)
		supported = desk and a.pose == 2 and support_arm(a)
	for row in rows+1:
		ring(a,f,float(row)/rows,row)
	if side:
		fit_sleeve(a)
		join_body(a)
	anchors = points.duplicate()
	constrain(f)
	relax(f)
	if supported:
		press_sleeve(a)
	if side:
		measure_strain(f)

func measure_strain(f: Dictionary):
	strain.resize(points.size())
	for i in points.size():
		var j := i+sides if i < rows*sides else i-sides
		var rest := rest_length(f)
		if not side:
			rest = maxf(rest,anchors[i].distance_to(anchors[j]))
		strain[i] = points[i].distance_to(points[j])/rest-1.0

func ring(a: Dictionary, f: Dictionary, t: float, row: int):
	var axes := torso
	var size: Vector2
	var centre: Vector3
	var ease: float = f.ease*.01
	var thick: float = material[4]
	if side:
		var b := arm_pose
		# Parallel transport across the hinge, including crossed arms.
		var q := Quaternion(b.upper.y,b.lower.y)
		axes = Basis(Quaternion.IDENTITY.slerp(q,smoothstep(.33,.75,t)))*b.upper
		var distance := .562*t
		centre = b.root-b.upper.y*minf(distance,.302)-b.lower.y*maxf(0,distance-.302)
		var radius := lerpf(.070,.056,smoothstep(.28,.65,t))+.01*(1.0-smoothstep(0,.15,t))
		size = Vector2.ONE*(radius+thick)
		ease *= .65*(1.0-.82*smoothstep(.83,1,t))
	else:
		var y := .585-.66*t
		centre = Model.hip(a)+torso.y*y
		# Envelope of the chest, waist and pelvis ellipsoids.
		var chest := sqrt(maxf(0,1-pow((y-.373)/.21,2)))
		var waist := sqrt(maxf(0,1-pow((y-.19)/.214,2)))
		var pelvis := sqrt(maxf(0,1-pow(y/.134,2)))
		var collar := 1.0-smoothstep(.04,.22,t)
		var half_width := maxf(.213*chest,maxf(.145*waist,.176*pelvis))
		var neck := .078+.157*smoothstep(0,.13,t)
		var pattern := minf(neck,.19+.045*(1.0-smoothstep(.18,.50,t)))
		size = Vector2(maxf(half_width,pattern),maxf(.075*collar,maxf(.128*chest,maxf(.112*waist,.119*pelvis))))
		size.y = maxf(size.y,lerpf(.075,.118,smoothstep(0,.28,t)))
		size += Vector2.ONE*(thick+.009)
		ease *= smoothstep(0,.25,t)
	centres.append(centre)
	clearance.append(size)
	for j in sides:
		var angle := TAU*j/sides
		var radial := Vector3(cos(angle),0,sin(angle))
		var n := axes*radial
		var base := axes*Vector3(radial.x*size.x,0,radial.z*size.y)
		# Slight bias at the underarm breaks a symmetric buckling solution.
		var bias := .003*sin(2*angle+11*t)*sin(PI*t)
		if side:
			# The inner elbow has surplus fabric, the outer edge is taut.
			var squeeze := maxf(0,n.dot(arm_pose.upper.y-arm_pose.lower.y))
			var surplus := float(f.length)*.01
			var pinch := exp(-pow((t-.54)/.16,2))
			bias += (surplus*.18+ease*.24)*sin(34*t+angle)*pinch*squeeze
		else:
			var pinch := smoothstep(.3,.75,t)*(1.0-smoothstep(.82,1,t))
			bias += ease*.34*sin(22*t+2*angle)*pinch
		points.append(centre+base+n*(ease+bias))
		outward.append(n)
		fixed.append(int(row == 0 or (side and row == rows)))

func rest_length(f: Dictionary) -> float:
	return (.562+float(f.length)*.01)/rows if side else .693/rows

func link(i: int, j: int, length: float, strength: float):
	links.append(i)
	links.append(j)
	lengths.append(length)
	stiffness.append(strength)

func constrain(f: Dictionary):
	var step := rest_length(f)
	for i in points.size():
		var row := i/sides
		var next := i+1 if (i+1)%sides else i+1-sides
		var width := points[i].distance_to(points[next])
		link(i,next,width,material[0])
		if row == rows:
			continue
		var along := step
		if not side:
			along = maxf(step,points[i].distance_to(points[i+sides]))
		link(i,i+sides,along,material[0])
		var diag := sqrt(width*width+along*along)
		link(i,next+sides,diag,material[1])
		link(next,i+sides,diag,material[1])
		if row < rows-1:
			link(i,i+2*sides,2*along,material[2])

func relax(f: Dictionary):
	var previous := points.duplicate()
	var force: Vector3 = (Vector3.DOWN+Vector3.RIGHT*f.wind)*(.00145*float(material[3]))
	for iteration in 14:
		for i in points.size():
			if fixed[i]:
				continue
			var p := points[i]
			points[i] += (p-previous[i])*.78+force
			previous[i] = p
		# Position-based distance constraints with pinned ends. Alternating
		# sweep avoids systematic rotation of the seam.
		for k in lengths.size():
			var edge := k if iteration%2 else lengths.size()-1-k
			var i := links[edge*2]
			var j := links[edge*2+1]
			var w := 2-fixed[i]-fixed[j]
			if not w:
				continue
			var delta := points[j]-points[i]
			var d := delta.length()
			if d < .000001:
				continue
			var correction := delta*((d-lengths[edge])*stiffness[edge]/(w*d))
			if not fixed[i]:
				points[i] += correction
			if not fixed[j]:
				points[j] -= correction
		for i in points.size():
			if fixed[i]:
				continue
			# Limit sliding relative to the pattern, then project outside
			# the mannequin. The silhouette is independent of the view.
			points[i] = anchors[i]+(points[i]-anchors[i]).limit_length(.065)
			var row := i/sides
			var c := centres[row]
			var r := clearance[row]
			if side:
				var b := arm_pose
				var cap := minf(anchors[i].distance_to(anchors[i+sides]),anchors[i].distance_to(anchors[i-sides]))*.12
				points[i] = anchors[i]+(points[i]-anchors[i]).limit_length(minf(cap,.002 if absf(i/sides-10)>2 else .0003))
				var p := Geometry3D.get_closest_point_to_segment(points[i],b.root,b.joint)
				var q := Geometry3D.get_closest_point_to_segment(points[i],b.joint,b.end)
				points[i] = outside(i,p,.070)
				points[i] = outside(i,q,.057)
			else:
				var local := torso.transposed()*(points[i]-c)
				var ellipse := Vector2(local.x/r.x,local.z/r.y)
				if ellipse.length_squared() < 1:
					ellipse = ellipse.normalized()
					points[i] = c+torso*Vector3(ellipse.x*r.x,local.y,ellipse.y*r.y)

func outside(i: int, centre: Vector3, radius: float) -> Vector3:
	var d := points[i]-centre
	if d.length_squared() >= radius*radius:
		return points[i]
	return centre+(d.normalized() if d.length_squared() > 1e-10 else outward[i])*radius


# A uniform angular interpolation reverses whole rings on the inside of a
# bent sleeve. Lay out each longitudinal fibre by its own arc length.
func fit_sleeve(a: Dictionary):
	var u: Vector3 = -arm_pose.upper.y
	var v: Vector3 = -arm_pose.lower.y
	var bend := u.angle_to(v)
	var axis := u.cross(v).normalized() if bend>.0001 else Vector3(arm_pose.upper.x)
	var joint: Vector3 = arm_pose.joint
	var peak := minf(.082,.071+float(material[4])*.55+a.fabric.ease*.0016)
	var elbow_radius := minf(peak,.226/maxf(.001,tan(.5*bend)))
	for j in sides:
		var n := outward[j]
		var inside := axis.cross(u).dot(n)
		var inset := maxf(0,inside)*elbow_radius*tan(.5*bend)
		var arc := maxf(0,-inside)*peak*bend
		var first := .302-inset
		var path := .562-2*inset+arc
		for row in rows+1:
			var i := row*sides+j
			var t := float(row)/rows
			var dist := path*t
			if inside > 0:
				dist = lerpf(0,first,row/10.) if row<=10 else lerpf(first,path,(row-10)/8.)
			var at := joint
			var theta := 0.0
			if dist <= first:
				at += u*(dist-.302)
			elif dist >= first+arc:
				at += v*(dist-first-arc+inset)
				theta = bend
			else:
				theta = bend*(dist-first)/arc
			var radial := n.rotated(axis,theta)
			var r := elbow_radius if inside>0 else peak
			r = lerpf(points[j].distance_to(centres[0]),r,smoothstep(0,.35,t))
			r = lerpf(r,points[rows*sides+j].distance_to(centres[-1]),smoothstep(.72,1,t))
			if row and row<rows:
				var ease := float(a.fabric.ease)*.01
				var fold := (.001+.0004*float(a.fabric.length)+.08*ease)*sin(32*t+TAU*j/sides)*sin(PI*t)
				var softness := 1-float(material[2])*.7
				var crease := smoothstep(.5,.95,inside)*smoothstep(1.7,2.52,bend)
				r = lerpf(r+fold*softness,elbow_radius,crease*sin(PI*t))
				if inside>0:
					# Keep both sides of the compressed fold on their side
					# of the bisector. Avoid crossing it on thickness changes.
					var gap := absf(dist-first)
					r = lerpf(elbow_radius,r,smoothstep(0,.085,gap))
				points[i] = at+radial*r
				outward[i] = radial

func join_body(a: Dictionary):
	var centre := Model.hip(a)+torso.y*.373
	var radii := Vector3(.213,.21,.128)+Vector3.ONE*.008
	var trace := points.duplicate()
	var starts := PackedFloat32Array()
	for j in sides:
		var start := 0.
		for row in 9:
			var i := row*sides+j
			var x := (torso.transposed()*(points[i]-centre))/radii
			var y := (torso.transposed()*(points[i+sides]-centre))/radii
			var v := y-x
			var aa := v.length_squared()
			if aa < .00000001:
				continue
			var b := v.dot(x)
			var det := b*b-aa*(x.length_squared()-1)
			if det>0 and (x.length()<1 or y.length()<1):
				start = maxf(start,row+clampf((-b+sqrt(det))/aa,0,1))
		starts.append(start)
	for j in sides:
		var start := starts[j]
		for k in sides:
			start = maxf(start,starts[k]-1.8*mini(absi(j-k),sides-absi(j-k)))
		if start>0:
			for row in 10:
				var pos := lerpf(start,10.,float(row)/10.)
				var k := floori(pos)*sides+j
				points[row*sides+j] = trace[k].lerp(trace[k+sides],pos-floor(pos))


# Furthest positive intersection of a radial fibre with an ellipsoid.
# The pelvis stays upright while chest and waist follow the spine.
static func shell_distance(origin: Vector3, direction: Vector3, radii: Vector3) -> float:
	var p := origin/radii
	var v := direction/radii
	var a := v.length_squared()
	var b := p.dot(v)
	var det := b*b-a*(p.length_squared()-1.)
	return maxf(0,(sqrt(det)-b)/a) if det>0 else 0.

func fit_layers(a: Dictionary, left: Dictionary, right: Dictionary):
	var hip := Model.hip(a)
	var inv := torso.transposed()
	var radius := minf(.082,.071+float(material[4])*.55+a.fabric.ease*.0016)+.020
	var shell := PackedFloat32Array()
	shell.resize(points.size())
	var segments := [[left.root,left.joint],[left.joint,left.end],[right.root,right.joint],[right.joint,right.end]]
	for i in points.size():
		if fixed[i]:
			continue
		var p := points[i]
		var y := (p-hip).dot(torso.y)
		var origin := hip+torso.y*y
		var radial := (p-origin).normalized()
		var local := inv*radial
		var limit := shell_distance(origin-hip,radial,Vector3(.187,.145,.130))
		limit = maxf(limit,shell_distance(Vector3.UP*(y-.373),local,Vector3(.224,.221,.139)))
		limit = maxf(limit,shell_distance(Vector3.UP*(y-.190),local,Vector3(.156,.225,.110)))
		shell[i] = limit
		var distance := p.distance_to(origin)
		for segment in segments:
			var q := Geometry3D.get_closest_point_to_segment(p,segment[0],segment[1])
			if p.distance_squared_to(q)>(radius+.060)*(radius+.060):
				continue
			# Stop at the near side of the sleeve even if the original
			# vertex popped out on the opposite side.
			var along := radial.dot(q-origin)
			var det := radius*radius-(q-origin).length_squared()+along*along
			if det>0 and along>0:
				distance = minf(distance,along-sqrt(det))
		points[i] = origin+radial*maxf(distance,limit)

	# Spread compression along the grain. Intersect each radial fibre with
	# a sphere about its neighbour, leaving room for the body underneath.
	for sweep in 4:
		for k in rows*sides:
			var i := k+sides if sweep%2==0 else rows*sides-1-k
			if fixed[i]:
				continue
			var j := i-sides if sweep%2==0 else i+sides
			var span := 1.32*maxf(.693/rows,anchors[i].distance_to(anchors[j]))
			if points[i].distance_squared_to(points[j])<=span*span:
				continue
			var centre := hip+torso.y*(points[i]-hip).dot(torso.y)
			var radial := (points[i]-centre).normalized()
			var delta := points[j]-centre
			var along := radial.dot(delta)
			var cap := along+sqrt(maxf(0,span*span-delta.length_squared()+along*along))
			if cap<points[i].distance_to(centre):
				points[i] = centre+radial*maxf(shell[i],cap)
