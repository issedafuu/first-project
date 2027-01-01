extends RefCounted

const Model = preload("res://editor/blocking.gd")
# Local ellipsoidal coordinates. Width, jaw, nose and both eyes follow the
# actor, including hidden aspects. No image or biometric data is involved.
const SLICES := 64
const ROWS := 46
var points := PackedVector3Array()
var normals := PackedVector3Array()
var eye: Vector3
var radii: Vector3
var nose: float
var jaw: float

func _init(actor: Dictionary):
	radii = Model.skull_radii(actor)
	eye = Model.eye_offset(actor,1)
	nose = Model.face_value(actor,"nose_projection")
	jaw = Model.face_value(actor,"jaw_width")
	for row in ROWS+1:
		var y := cos(PI*row/ROWS)
		var r := sqrt(maxf(0,1-y*y))
		for col in SLICES:
			# More vertices near the nose and eyes than on the occiput.
			var u := TAU*col/SLICES-PI
			var angle := u-.58*sin(u)
			var p := Vector3(r*sin(angle),y,r*cos(angle))*radii
			var chin := 1.0-smoothstep(-1.0,-.24,y)
			p.x *= lerpf(1.0,.73*jaw,chin)
			if p.z > 0:
				p.z += profile(absf(p.x),p.y)*smoothstep(0,.034,p.z)
			points.append(p)
	for i in points.size():
		if i < SLICES or i >= ROWS*SLICES:
			normals.append(Vector3.UP if i < SLICES else Vector3.DOWN)
		else:
			var prev := i-1 if i%SLICES else i+SLICES-1
			var next := i+1 if (i+1)%SLICES else i+1-SLICES
			var across := points[next]-points[prev]
			var down := points[i+SLICES]-points[i-SLICES]
			normals.append(down.cross(across).normalized())

static func mound(dx: float,dy: float) -> float:
	return exp(-dx*dx-dy*dy)

func profile(x: float, y: float) -> float:
	var h := y*.128/radii.y
	var e := x-eye.x
	var z := .011*mound(e/.033,(h-.026)/.013) # brow
	z -= .004*mound(e/.027,(h-.005)/.012)
	z += .008*mound((e-.01)/.032,(h+.022)/.021) # cheek
	z += nose*(.018*mound(x/.011,(h+.005)/.036)+.018*mound(x/.013,(h+.026)/.012))
	z += .012*mound((x-.013)/.007,(h+.031)/.007)
	z += .015*mound(x/.044,(h+.067)/.046)
	z += .004*mound(x/.023,(h+.050)/.004)
	z += .005*mound(x/.018,(h+.061)/.005)
	z += .026*mound(x/.042,(h+.098)/.024)
	return z

# Place the lid on the drawn surface instead of floating above the socket.
func lid(side: int, t: float) -> Vector3:
	var x := eye.x+t*.016
	var y := eye.y+.004*(1-t*t)+t*.0015
	var z := radii.z*sqrt(maxf(0,1-pow(x/radii.x,2)-pow(y/radii.y,2)))
	return Vector3(x*side,y,z+profile(x,y)+.0005)
