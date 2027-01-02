extends SceneTree
const Model = preload("res://editor/blocking.gd")
const Drape = preload("res://editor/drape.gd")
const Scan = preload("res://tools/self_scan.gd")
const View = preload("res://editor/volume.gd")

const Geometry = preload("res://tools/cloth_study.gd")

# Compare against the two oriented ellipsoids used by the mannequin.
func leg_hits(panel: Drape, a: Dictionary, side: int) -> int:
	var count := 0
	var hip := Model.hip(a)
	var leg := hip+Vector3(side*.092,0,0)
	var knee := leg+Vector3.DOWN.rotated(Vector3.RIGHT,-side*deg_to_rad(a.stride))*.42
	if a.pose==2:
		knee = leg+Vector3(0,-.02,.42)
	var foot := Vector3(leg.x,.10,.42 if a.pose==2 else knee.z*2)
	for pair in [[leg,knee,.091],[knee,foot,.067]]:
		var v: Vector3 = (pair[1]-pair[0]).normalized()
		var z := Vector3.RIGHT.cross(v)
		var rot := Basis(Vector3.RIGHT,v,z).transposed()
		var r := Vector3(pair[2],pair[0].distance_to(pair[1])*.5+pair[2]*.52,pair[2])
		var p := PackedVector3Array()
		for q in panel.points:
			p.append((rot*(q-(pair[0]+pair[1])*.5))/r)
		var n := panel.sides
		for i in panel.rows*n:
			if panel.open_seam and (i+1)%n==0:
				continue
			var j := i+1 if (i+1)%n else i+1-n
			count += int(Geometry.intersects(p[i],p[j],p[i+n]))
			count += int(Geometry.intersects(p[j],p[j+n],p[i+n]))
	return count

func _initialize():
	var s := Model.fresh()
	var a: Dictionary = s.actors[0]
	a.fabric = Model.fabric_settings(1)
	for bad in [null,false,-1,0,1.5,Model.GARMENTS.size(),"1"]:
		a.fabric.garment = bad
		assert(not Model.valid(s,{}))
	a.fabric.erase("garment")
	assert(Model.valid(s,{}) and Drape.solve(a).size()==3)
	var matrix := "--matrix" in OS.get_cmdline_user_args()
	var count := 0
	var stress := "--stress" in OS.get_cmdline_user_args()
	for cut in range(1,Model.GARMENTS.size()):
		a.fabric.garment = cut
		assert(Drape.note(a.fabric).contains(Model.GARMENTS[cut]))
		for pose in Model.POSES.size():
			Model.pose(a,pose)
			if stress:
				if pose not in [2,4,5]:
					continue
				a.bend = 22 if "--moderate" in OS.get_cmdline_user_args() else 55
				a.fabric.wind = 1.
				a.fabric.ease = 6
			for m in [1,2,3]:
				if not matrix and m!=pose%3+1:
					continue
				a.fabric.material = m
				var saved := s.duplicate(true)
				var p := Drape.solve(a)
				assert(s==saved and Model.valid(s,{}))
				var extra: Drape = p[3]
				assert(extra.open_seam==(cut!=4))
				assert(extra.fixed.count(1)==extra.sides)
				assert(Scan.self_pairs(extra).is_empty(),str([cut,pose,m]))
				for k in 3:
					assert(Scan.layer_pairs(extra,p[k]).is_empty(),str([cut,pose,m,k]))
				var belt: int = p[0].sides*p[0].rows
				for i in extra.points.size():
					assert(extra.points[i].is_finite() and is_finite(extra.strain[i]))
					if extra.fixed[i]:
						assert(extra.points[i]==extra.anchors[i])
						if cut>=3:
							assert(extra.points[i]==p[0].points[belt+(i+6)%24])
						else:
							assert(p[0].points.has(extra.points[i]))
				if cut>=3:
					assert(p[0].strain.size()==p[0].points.size())
					assert(leg_hits(extra,a,-1)==0 and leg_hits(extra,a,1)==0,str([cut,pose,m]))
				if cut==3:
					assert(extra.points[-1].distance_to(extra.points[-extra.sides])>.1)
				count += 1
		var loaded: Dictionary = JSON.parse_string(JSON.stringify(s))
		assert(Model.valid(loaded,{}))
		var v := View.new()
		v.study(loaded,160,4)
		var pattern: Drape = v.panels[loaded.actors[0].color][3]
		assert(pattern.points==Drape.solve(a)[3].points)
		a.fabric.wind = -1. if stress else 1.
		var blown: Drape = Drape.solve(a)[3]
		assert(pattern.points!=blown.points)
		if cut<3:
			assert(pattern.anchors.slice(0,pattern.sides)==blown.anchors.slice(0,pattern.sides))
		a.fabric.wind = 0.
	print("PASS garments ",count)
	quit()
