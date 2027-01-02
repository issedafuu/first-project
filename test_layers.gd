extends SceneTree
const Model = preload("res://editor/blocking.gd")
const Drape = preload("res://editor/drape.gd")
const Scan = preload("res://tools/self_scan.gd")
const Geometry = preload("res://tools/cloth_study.gd")

func body_hits(a: Dictionary, panel: Drape) -> int:
	var inv := panel.torso.transposed()
	var hip := Model.hip(a)
	var hits := 0
	var n := panel.sides
	for k in 3:
		var p := PackedVector3Array()
		for point in panel.points:
			var local := point-hip
			if k < 2:
				local = inv*local-Vector3.UP*(.373 if k==0 else .19)
			p.append(local/Geometry.RADII[k])
		for i in panel.rows*n:
			var j := i+1 if (i+1)%n else i+1-n
			hits += int(Geometry.intersects(p[i],p[j],p[i+n]))
			hits += int(Geometry.intersects(p[j],p[j+n],p[i+n]))
	return hits

func _initialize():
	var cases := 0
	var peak := 0.
	var full := "--matrix" in OS.get_cmdline_user_args()
	for variation in ["base","loose","flex","lean"]:
		for pose in 6:
			if not full and variation!="base" and pose!={"loose":4,"flex":1,"lean":2}[variation]:
				continue
			for m in [1,2,3]:
				var a := Model.actor(0)
				Model.pose(a,pose)
				a.fabric = Model.fabric_settings(m)
				match variation:
					"loose": a.fabric.merge({"ease":6,"wind":1,"length":9},true)
					"flex": a.merge({"le":145,"re":145},true)
					"lean": a.bend=55
				var panels := Drape.solve(a)
				var body: Drape = panels[0]
				var hits := 0
				var last := -1
				for arm: Drape in panels.slice(1):
					for pair in Scan.layer_pairs(arm,body):
						var row: int = pair.x/(2*arm.sides)
						hits += int(row>=9)
						last = maxi(last,row)
				assert(hits==0 and last<=4)
				assert(body_hits(a,body)==0 and Scan.self_pairs(body).is_empty())
				assert(Scan.layer_pairs(panels[1],panels[2]).is_empty())
				cases += 1
				for value in body.strain:
					peak = maxf(peak,value)
	assert(peak<.45)
	print("PASS layers ",cases," poses, max stretch ",peak)
	quit()
