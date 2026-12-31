extends SceneTree

const C = preload("res://editor/multiview_calibration.gd")
const POINT := [0.23,0.42,-0.17]
const ANCHORS := {"origin":"верх","scale":"низ"}

func view(yaw: float, base: float, origin: Vector2, id: String) -> Dictionary:
	var p := C.project(POINT,yaw)*base+origin
	return {"ref":{"file":id.repeat(64)+".png","view":"Эталон"},"yaw":yaw,"size":[1000,1000],
		"marks":{"верх":[origin.x,origin.y],"низ":[origin.x,origin.y+base],"родинка":[p.x,p.y]}}

func mark(report: Dictionary) -> Dictionary:
	assert(report.status == "ok" and report.marks.has("родинка"))
	assert(not report.marks.has("верх") and not report.marks.has("низ"))
	return report.marks["родинка"]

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
	var frozen := data.duplicate(true)
	var target: Dictionary = data.views[2].ref
	var exact: Dictionary = mark(C.holdout(data,target))
	assert(exact.status == "ok" and exact.samples == 2 and exact.error < 0.00001)
	assert(exact.observed == data.views[2].marks["родинка"])
	assert(data == frozen)
	var mixed := data.duplicate(true)
	mixed.views[0] = rolled(data.views[0],19)
	mixed.views[2] = rolled(data.views[2],-24)
	var rolled_frozen := mixed.duplicate(true)
	var scored_roll := mark(C.holdout(mixed,target))
	assert(scored_roll.status == "ok" and scored_roll.error < 0.00001)
	assert(scored_roll.observed == mixed.views[2].marks["родинка"])
	assert(mixed == rolled_frozen)
	var rolled_outlier := mixed.duplicate(true)
	rolled_outlier.views[2].marks["родинка"][0] += 60
	var changed := mark(C.holdout(rolled_outlier,target))
	assert(changed.predicted == scored_roll.predicted and absf(changed.error-0.2) < 0.00001)
	var roll_hidden := mixed.duplicate(true)
	roll_hidden.views[2].marks["родинка"] = null
	var ignored := mark(C.holdout(roll_hidden,target))
	assert(ignored.status == "hidden" and not ignored.has("predicted") and not ignored.has("error"))
	var wrong := mixed.duplicate(true)
	wrong.views[2].roll = 24
	assert(C.holdout(wrong,target).status == "unavailable")
	mixed.views[2].erase("roll")
	assert(C.holdout(mixed,target).status == "unavailable")
	# The result is deterministic after reordering and JSON decoding.
	var reordered := data.duplicate(true)
	reordered.views.reverse()
	assert(C.holdout(data,target) == C.holdout(reordered,target))
	var decoded: Dictionary = JSON.parse_string(JSON.stringify(data))
	assert(mark(C.holdout(decoded,decoded.views[2].ref)).error < 0.00001)
	# Withheld outlier is measured independently of all-view fitting. Only
	# the two anchor locations / height register the projection on target.
	var outlier := data.duplicate(true)
	outlier.views[2].marks["родинка"][1] += 90
	var scored := mark(C.holdout(outlier,target))
	assert(C.estimate(outlier).marks["родинка"].status == "inconsistent")
	assert(scored.status == "ok" and scored.samples == 2 and scored.predicted == exact.predicted)
	assert(absf(scored.error-0.3) < 0.00001)
	# No coordinates or score for hidden points; no row for unmarked points.
	var hidden := data.duplicate(true)
	hidden.views[2].marks["родинка"] = null
	var entry := mark(C.holdout(hidden,target))
	assert(entry.status == "hidden" and not entry.has("observed") and not entry.has("predicted") and not entry.has("error"))
	hidden.views[2].marks.erase("родинка")
	assert(C.holdout(hidden,target).marks.is_empty())
	# Lack of usable training views and weak angles cannot fabricate a score.
	var insufficient := data.duplicate(true)
	insufficient.views[0].marks["родинка"] = null
	entry = mark(C.holdout(insufficient,target))
	assert(entry.status == "insufficient" and entry.samples == 1 and not entry.has("predicted") and not entry.has("error"))
	var unstable := data.duplicate(true)
	unstable.views[0] = view(5,100,Vector2(300,100),"a")
	entry = mark(C.holdout(unstable,target))
	assert(entry.status == "unstable" and not entry.has("predicted") and not entry.has("error"))
	var inconsistent := data.duplicate(true)
	inconsistent.views.append(view(30,100,Vector2(300,100),"d"))
	inconsistent.views[3].marks["родинка"][1] += 80
	entry = mark(C.holdout(inconsistent,target))
	assert(entry.status == "inconsistent" and entry.samples == 3 and not entry.has("predicted") and not entry.has("error"))
	# Off-canvas reprojection is diagnostic unavailability, not a clamped point.
	var outside := data.duplicate(true)
	outside.views[2].marks["верх"] = [1,300]
	outside.views[2].marks["низ"] = [1,600]
	outside.views[2].marks["родинка"] = [3,426]
	entry = mark(C.holdout(outside,target))
	assert(entry.status == "out_of_bounds" and entry.observed == [3,426] and not entry.has("predicted") and not entry.has("error"))
	# The reference and angle must be unique before excluding any record.
	var duplicate := data.duplicate(true)
	duplicate.views[0].ref.file = target.file
	assert(C.holdout(duplicate,target).status == "unavailable")
	duplicate = data.duplicate(true)
	duplicate.views[0].yaw = data.views[2].yaw
	assert(C.holdout(duplicate,target).status == "unavailable")
	var unregistered := data.duplicate(true)
	unregistered.views[2].marks["верх"] = null
	assert(C.holdout(unregistered,target).status == "unavailable")
	assert(C.holdout(data,{"file":target.file,"view":"Другое"}).status == "unavailable")
	print("PASS multiview holdout")
	quit()
