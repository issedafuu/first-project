extends SceneTree

const Alignment = preload("res://editor/landmark_alignment.gd")
const ANCHORS := ["eye_a","eye_b","bridge"]
const REF := {"ref":{"file":"approved.png","view":"close"},"yaw":25,"size":[400,400],"marks":{
	"eye_a":[100,100],"eye_b":[180,100],"bridge":[140,150],"mole":[120,135],
	"hidden":null,"now_visible":null,"now_hidden":[165,135],"missing":[155,130],"out":[350,350]}}
const ROT := 0.28
const SCALE_FACTOR := 1.5
const TRANSLATION := Vector2(15,35)

func candidate_from(reference: Dictionary) -> Dictionary:
	var record := {"size":[600,600],"yaw":35,"marks":{}}
	for label in reference.marks:
		var old = reference.marks[label]
		if old == null:
			record.marks[label] = null
		else:
			var transformed := Vector2(old[0],old[1]).rotated(ROT)*SCALE_FACTOR+TRANSLATION
			record.marks[label] = [transformed.x,transformed.y]
	# Explicit visibility and unknown annotations are different states.
	record.marks["now_visible"] = [190,200]
	record.marks["now_hidden"] = null
	record.marks.erase("missing")
	record.marks["candidate_only"] = [200,210]
	# This actual point is visible but its predicted location is off the image.
	record.marks["out"] = [500,580]
	return record

func _initialize():
	var reference := REF.duplicate(true)
	var candidate := candidate_from(reference)
	var frozen_ref := reference.duplicate(true)
	var frozen_candidate := candidate.duplicate(true)
	var normal := Alignment.compare(reference,candidate,ANCHORS)
	assert(normal.status == "ok" and normal.reason == "")
	assert(absf(normal.basis_px-120.0) < 0.001)
	assert(normal.anchor_rms < 0.00001 and normal.anchor_max < 0.00001)
	assert(normal.marks.mole.error < 0.00001)
	for anchor in ANCHORS:
		assert(not normal.marks.has(anchor))
	assert(normal.marks.hidden.status == "hidden")
	assert(normal.marks.now_visible.status == "visibility_mismatch")
	assert(normal.marks.now_hidden.status == "visibility_mismatch")
	assert(normal.marks.missing.status == "missing")
	assert(normal.marks.candidate_only.status == "missing")
	assert(normal.marks.out.status == "out_of_bounds")
	assert(normal.marks.now_visible.observed == [190,200])
	assert(not normal.marks.now_hidden.has("observed"))
	for label in ["hidden","now_visible","now_hidden","missing","candidate_only","out"]:
		assert(not normal.marks[label].has("predicted") and not normal.marks[label].has("error"))
	assert(reference == frozen_ref and candidate == frozen_candidate)
	# Changing a scored point cannot change the fit or anchor metrics.
	candidate.marks.mole[0] += 12
	var moved := Alignment.compare(reference,candidate,ANCHORS)
	assert(moved.marks.mole.predicted == normal.marks.mole.predicted)
	assert(absf(moved.marks.mole.error-0.1) < 0.00001)
	assert(absf(moved.marks.mole.offset_pct[0]-10) < 0.001)
	assert(absf(moved.marks.mole.offset_pct[1]) < 0.001)
	assert(not moved.marks.hidden.has("offset_pct"))
	assert(moved.anchor_rms == normal.anchor_rms)
	assert(Alignment.compare(reference,candidate,["bridge","eye_b","eye_a"]) == moved)
	candidate.marks.mole = null
	var masked := Alignment.compare(reference,candidate,ANCHORS)
	assert(masked.marks.mole.status == "visibility_mismatch" and not masked.marks.mole.has("predicted"))
	# Independent anchor checks refuse missing, hidden, duplicated,
	# collinear, reflection and deformation.
	candidate = candidate_from(reference)
	assert(Alignment.compare(reference,candidate,["eye_a","eye_b"]).status == "insufficient")
	assert(Alignment.compare(reference,candidate,["eye_a","eye_b","eye_a"]).status == "invalid")
	assert(Alignment.compare(reference,candidate,["eye_a","eye_b","absent"]).status == "insufficient")
	candidate.marks.bridge = null
	assert(Alignment.compare(reference,candidate,ANCHORS).status == "insufficient")
	candidate = candidate_from(reference)
	candidate.marks.bridge = candidate.marks.eye_a
	assert(Alignment.compare(reference,candidate,ANCHORS).status == "degenerate")
	candidate.marks = {"eye_a":[10,10],"eye_b":[100,10],"bridge":[50,10]}
	assert(Alignment.compare(reference,candidate,ANCHORS).status == "degenerate")
	candidate.marks = {"eye_a":[10,10],"eye_b":[15,10],"bridge":[12,15]}
	assert(Alignment.compare(reference,candidate,ANCHORS).status == "degenerate")
	candidate.marks = {"eye_a":[180,100],"eye_b":[100,100],"bridge":[140,150]}
	var reflected := Alignment.compare(reference,candidate,ANCHORS)
	assert(reflected.status == "inconsistent" and reflected.reason == "reflected_anchors" and reflected.marks.is_empty())
	candidate.marks = {"eye_a":[100,100],"eye_b":[180,100],"bridge":[140,210],"mole":[120,135]}
	var warped := Alignment.compare(reference,candidate,ANCHORS)
	assert(warped.status == "inconsistent" and warped.reason == "anchor_residual" and warped.marks.is_empty())
	assert(warped.anchor_rms > Alignment.MAX_ANCHOR_RMS or warped.anchor_max > Alignment.MAX_ANCHOR_ERROR)
	# Actual signed yaw gates cannot be bypassed by choosing closer marks.
	candidate = candidate_from(reference)
	for yaw in [-1,41,90]:
		candidate.yaw = yaw
		assert(Alignment.compare(reference,candidate,ANCHORS).status == "angle_mismatch")
	candidate.yaw = 40
	assert(Alignment.compare(reference,candidate,ANCHORS).status == "ok")
	reference.yaw = 5
	candidate.yaw = -5
	assert(Alignment.compare(reference,candidate,ANCHORS).status == "angle_mismatch")
	reference.yaw = 0
	assert(Alignment.compare(reference,candidate,ANCHORS).status == "ok")
	# Malformed points/labels, dimensions and additional candidate metadata.
	for yaw in [true,NAN,INF,"0"]:
		candidate.yaw = yaw
		assert(Alignment.compare(reference,candidate,ANCHORS).status == "invalid")
	candidate.yaw = 0
	candidate.marks.mole = [600,10]
	assert(Alignment.compare(reference,candidate,ANCHORS).status == "invalid")
	candidate.marks.mole = [30,10]
	candidate.ref = {"file":"candidate","view":"close"}
	assert(Alignment.compare(reference,candidate,ANCHORS).status == "invalid")
	candidate.erase("ref")
	candidate.marks[" malformed"] = [10,10]
	assert(Alignment.compare(reference,candidate,ANCHORS).status == "invalid")
	print("PASS landmark alignment")
	quit()
