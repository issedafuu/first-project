extends SceneTree

const C = preload("res://editor/multiview_calibration.gd")
const POINT := [0.23,0.42,-0.17]
const ANCHORS := {"origin":"верх","scale":"низ"}

func view(yaw: float, base: float, origin: Vector2, id: String) -> Dictionary:
	var p := C.project(POINT,yaw)*base+origin
	return {"ref":{"file":id.repeat(64)+".png","view":"Эталон"},"yaw":yaw,"size":[1000,1000],
		"marks":{"верх":[origin.x,origin.y],"низ":[origin.x,origin.y+base],"родинка":[p.x,p.y]}}

func exact(data: Dictionary) -> void:
	var result := C.estimate(data)
	assert(result.usable_views == 3 and result.rejected_views == 0)
	assert(result.marks.keys() == ["родинка"])
	var mark: Dictionary = result.marks["родинка"]
	assert(mark.status == "ok" and mark.samples == 3 and mark.cross_checked and mark.rms < 0.00001)
	for i in 3:
		assert(absf(mark.point[i]-POINT[i]) < 0.00001)
	assert(C.project(mark.point,30).distance_to(C.project(POINT,30)) < 0.00001)

# Generate a real rotated source coordinate set without using the solver
# registration to manufacture the expected result.
func rolled(record: Dictionary, degrees: float) -> Dictionary:
	var result := record.duplicate(true)
	result.roll = degrees
	var mark: Array = record.marks["верх"]
	var origin := Vector2(mark[0],mark[1])
	for label in record.marks:
		var p = record.marks[label]
		if p != null:
			var q := origin+(Vector2(p[0],p[1])-origin).rotated(deg_to_rad(degrees))
			result.marks[label] = [q.x,q.y]
	return result

func _initialize():
	var data := {"version":1,"calibration":ANCHORS,"views":[
		view(-60,100,Vector2(200,100),"a"),view(0,200,Vector2(500,200),"b"),view(60,300,Vector2(250,300),"c")
	]}
	exact(data)
	exact(JSON.parse_string(JSON.stringify(data)))
	var explicit_zero := data.duplicate(true)
	explicit_zero.views[0].roll = 0.0
	assert(C.estimate(explicit_zero) == C.estimate(data))
	assert(C.view_basis(explicit_zero.views[0],ANCHORS) == C.view_basis(data.views[0],ANCHORS))
	var mixed := data.duplicate(true)
	mixed.views[0] = rolled(data.views[0],15)
	mixed.views[2] = rolled(data.views[2],-24)
	exact(mixed)
	exact(JSON.parse_string(JSON.stringify(mixed)))
	var basis := C.view_basis(mixed.views[0],ANCHORS)
	assert(absf(basis.scale-100) < 0.0001 and basis.roll == 15)
	assert(mixed.views[0].marks["низ"][0] < mixed.views[0].marks["верх"][0])
	assert(mixed.views[2].marks["низ"][0] > mixed.views[2].marks["верх"][0])
	var p: Array = mixed.views[0].marks["родинка"]
	var uv := C.normalized_offset(mixed.views[0],ANCHORS,p)
	assert(uv.distance_to(C.project(POINT,-60)) < 0.00001)
	assert(C.to_source(basis,uv).distance_to(Vector2(p[0],p[1])) < 0.0001)
	assert(C.normalized_offset(mixed.views[0],ANCHORS,Vector2(p[0],p[1])) == uv)
	assert(not C.normalized_offset(mixed.views[0],ANCHORS,null).is_finite())
	assert(not C.normalized_offset(mixed.views[0],ANCHORS,[-1,0]).is_finite())
	assert(C.normalized_offset(mixed.views[0],ANCHORS,[999.999999,10]).is_finite())
	assert(not C.normalized_offset(mixed.views[0],ANCHORS,[1000,10]).is_finite())
	assert(not C.normalized_offset(mixed.views[0],ANCHORS,[NAN,0]).is_finite())
	assert(not C.to_source({},uv).is_finite())
	assert(not C.to_source(basis,Vector2.INF).is_finite())
	for invalid in [31,-31,true,NAN]:
		var broken: Dictionary = mixed.views[0].duplicate(true)
		broken.roll = invalid
		assert(C.view_basis(broken,ANCHORS).is_empty())
	var undeclared: Dictionary = mixed.views[0].duplicate(true)
	undeclared.erase("roll")
	assert(C.view_basis(undeclared,ANCHORS).is_empty())
	var wrong: Dictionary = mixed.views[0].duplicate(true)
	wrong.roll = -15
	assert(C.view_basis(wrong,ANCHORS).is_empty())
	assert(not C.normalized_offset(wrong,ANCHORS,p).is_finite())
	# An explicit roll is not permission to rectify residual anchor shift.
	var skewed: Dictionary = mixed.views[0].duplicate(true)
	var lower: Array = skewed.marks["низ"]
	var skew := Vector2(30,0).rotated(deg_to_rad(15))
	skewed.marks["низ"] = [lower[0]+skew.x,lower[1]+skew.y]
	assert(C.view_basis(skewed,ANCHORS).is_empty())
	var short := rolled(view(25,5,Vector2(200,100),"d"),25)
	assert(C.view_basis(short,ANCHORS).is_empty())
	# Hidden anchors cannot be repaired by specifying an angle.
	var hidden_anchor: Dictionary = mixed.views[0].duplicate(true)
	hidden_anchor.marks["верх"] = null
	assert(C.view_basis(hidden_anchor,ANCHORS).is_empty())
	var reversed := data.duplicate(true)
	reversed.views.reverse()
	assert(C.estimate(data) == C.estimate(reversed))
	var hidden := data.duplicate(true)
	hidden.views[0].marks["родинка"] = null
	hidden.views[1].marks["шрам"] = null
	hidden.views[2].marks["шрам"] = [55,88]
	var report := C.estimate(hidden)
	assert(report.marks["родинка"].samples == 2 and report.marks["родинка"].status == "ok" and not report.marks["родинка"].cross_checked)
	assert(report.marks["шрам"].samples == 1 and report.marks["шрам"].status == "insufficient")
	assert(not report.marks["шрам"].has("point"))
	hidden.views[2].marks["родинка"] = null
	hidden.views[2].marks["шрам"] = null
	report = C.estimate(hidden)
	assert(report.marks["родинка"].samples == 1 and report.marks["родинка"].status == "insufficient")
	assert(report.marks["шрам"].samples == 0 and not report.marks["шрам"].has("point"))
	var noisy := data.duplicate(true)
	noisy.views[0].marks["родинка"][0] += 2
	noisy.views[1].marks["родинка"][1] -= 2
	var result: Dictionary = C.estimate(noisy).marks["родинка"]
	assert(result.status == "ok" and result.rms > 0 and result.rms < C.MAX_RMS)
	var inconsistent := data.duplicate(true)
	inconsistent.views[0].marks["родинка"][0] += 50
	result = C.estimate(inconsistent).marks["родинка"]
	assert(result.status == "inconsistent" and result.rms > C.MAX_RMS and not result.has("point"))
	var vertical := data.duplicate(true)
	vertical.views[2].marks["родинка"][1] += 100
	assert(C.estimate(vertical).marks["родинка"].status == "inconsistent")
	var weak := {"version":1,"calibration":ANCHORS,"views":[
		view(0,100,Vector2(200,100),"a"),view(5,100,Vector2(200,100),"b")
	]}
	assert(C.estimate(weak).marks["родинка"].status == "unstable")
	assert(not C.estimate(weak).marks["родинка"].has("point"))
	# Three angles are not a full independent check if two are effectively
	# duplicates and the third is the sole source of depth.
	var lopsided := weak.duplicate(true)
	lopsided.views.append(view(60,100,Vector2(200,100),"c"))
	var provisional: Dictionary = C.estimate(lopsided).marks["родинка"]
	assert(provisional.status == "ok" and provisional.samples == 3 and not provisional.cross_checked)
	var bad := data.duplicate(true)
	bad.views[0].marks["низ"] = [200,105]
	bad.views[1].marks["низ"] = [540,400]
	bad.views[2].marks["верх"] = null
	report = C.estimate(bad)
	assert(report.usable_views == 0 and report.rejected_views == 3)
	assert(report.marks["родинка"].samples == 0)
	var duplicate := data.duplicate(true)
	duplicate.views[1].yaw = -60.0
	report = C.estimate(duplicate)
	assert(report.usable_views == 1 and report.rejected_views == 2)
	assert(report.marks["родинка"].status == "insufficient")
	assert(C.baseline(data.views[0],ANCHORS) == 100)
	assert(C.view_basis(data.views[0],ANCHORS) == {"origin":[200.0,100.0],"scale":100.0})
	assert(C.baseline(data.views[0],{"origin":"низ","scale":"верх"}) == 0)
	assert(not C.project([1,NAN,0],0).is_finite())
	assert(not C.project(POINT,99).is_finite())
	assert(C.estimate({"views":data.views}).marks.is_empty())
	print("PASS multiview calibration")
	quit()
