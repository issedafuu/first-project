extends RefCounted

# A separate close-view diagnostic. Fit an orientation-preserving 2D
# similarity to independently selected, visible anchors only. This is not a
# correction of perspective or an automatic judgement of character identity.
const Multiview = preload("res://editor/multiview.gd")
const MAX_YAW_DELTA = Multiview.REVIEW_DELTA
const MIN_ANCHORS = 3
const MAX_ANCHORS = 8
const MIN_BASELINE_PX = 12.0
const MIN_TRIANGLE_AREA = 0.08
const MAX_ANCHOR_RMS = 0.06
const MAX_ANCHOR_ERROR = 0.10

static func report(status: String, reason: String) -> Dictionary:
	return {"status":status,"reason":reason,"marks":{}}

static func valid_candidate(candidate: Dictionary) -> bool:
	# Use exactly the same coordinate, label and angle rules as an approved
	# view; the temporary ref only satisfies the structural validator.
	if candidate.size() != 3 or not candidate.has("size") or not candidate.has("yaw") or not candidate.has("marks"):
		return false
	return Multiview.valid_view({"ref":{"file":"candidate","view":"candidate"},"size":candidate.size,"yaw":candidate.yaw,"marks":candidate.marks})

static func point(record: Dictionary, label: String) -> Vector2:
	var raw: Array = record.marks[label]
	return Vector2(raw[0],raw[1])

static func baseline(points: Array[Vector2]) -> float:
	var distance := 0.0
	for i in points.size():
		for j in range(i+1,points.size()):
			var pair := points[i].distance_to(points[j])
			# Coincident anchors are not independent.
			if pair <= 0.0001:
				return 0.0
			distance = maxf(distance,pair)
	return distance

static func center(points: Array[Vector2]) -> Vector2:
	var mean := Vector2.ZERO
	for p in points:
		mean += p
	return mean / points.size()

static func apply_fit(p: Vector2, mean_ref: Vector2, mean_cand: Vector2, a: float, b: float) -> Vector2:
	var d := p - mean_ref
	return mean_cand + Vector2(a*d.x-b*d.y,b*d.x+a*d.y)

static func compare(reference: Dictionary, candidate: Dictionary, anchors: Array) -> Dictionary:
	if not Multiview.valid_view(reference) or not valid_candidate(candidate):
		return report("invalid","invalid_records")
	if not Multiview.review_reason(reference.yaw,candidate.yaw).is_empty():
		return report("angle_mismatch","incompatible_yaw")
	if anchors.size() < MIN_ANCHORS:
		return report("insufficient","not_enough_anchors")
	if anchors.size() > MAX_ANCHORS:
		return report("invalid","too_many_anchors")
	var seen := {}
	var labels := []
	for label in anchors:
		if not Multiview.valid_label(label) or seen.has(label):
			return report("invalid","invalid_or_duplicate_anchor")
		seen[label] = true
		labels.append(label)
	# Sorting makes the same labels produce the same diagnostic independently
	# of the order the author clicked them.
	labels.sort()
	var source: Array[Vector2] = []
	var target: Array[Vector2] = []
	for label in labels:
		if reference.marks.get(label) == null or candidate.marks.get(label) == null:
			return report("insufficient","anchor_missing_or_hidden")
		source.append(point(reference,label))
		target.append(point(candidate,label))
	var source_base := baseline(source)
	var target_base := baseline(target)
	if source_base < MIN_BASELINE_PX or target_base < MIN_BASELINE_PX:
		return report("degenerate","anchor_baseline")
	# Require a common, sufficiently spread triplet in both images. Choose
	# the strongest shared triangle (area / respective baseline²). Its signed
	# orientation lets us reject reflections without trying a reflected fit.
	var best := 0.0
	var reversed := false
	for i in source.size():
		for j in range(i+1,source.size()):
			for k in range(j+1,source.size()):
				var src_area := (source[j]-source[i]).cross(source[k]-source[i])*0.5
				var dst_area := (target[j]-target[i]).cross(target[k]-target[i])*0.5
				var shared := minf(absf(src_area)/(source_base*source_base),absf(dst_area)/(target_base*target_base))
				if shared > best:
					best = shared
					reversed = src_area*dst_area < 0.0
	if best < MIN_TRIANGLE_AREA:
		return report("degenerate","anchor_triangle")
	if reversed:
		return report("inconsistent","reflected_anchors")
	var mean_ref := center(source)
	var mean_cand := center(target)
	var denom := 0.0
	var dot := 0.0
	var cross := 0.0
	for i in source.size():
		var p := source[i]-mean_ref
		var q := target[i]-mean_cand
		denom += p.length_squared()
		dot += p.dot(q)
		cross += p.cross(q)
	if denom <= 0.0:
		return report("degenerate","anchor_fit")
	var a := dot/denom
	var b := cross/denom
	if not is_finite(a) or not is_finite(b) or a*a+b*b <= 1e-12:
		return report("degenerate","anchor_fit")
	var squared := 0.0
	var largest := 0.0
	for i in source.size():
		var fit := apply_fit(source[i],mean_ref,mean_cand,a,b)
		var residual := fit.distance_to(target[i])/target_base
		squared += residual*residual
		largest = maxf(largest,residual)
	var rms := sqrt(squared/source.size())
	var good := rms <= MAX_ANCHOR_RMS and largest <= MAX_ANCHOR_ERROR
	var result := report("ok" if good else "inconsistent","" if good else "anchor_residual")
	result.basis_px = target_base
	result.anchor_rms = rms
	result.anchor_max = largest
	if not good:
		return result
	# Only score marks present and independently visible in both images.
	# Hidden, missing and out-of-image points never acquire a prediction.
	var scored: Array = reference.marks.keys()
	for label in candidate.marks:
		if label not in scored:
			scored.append(label)
	scored.sort()
	for label in scored:
		if seen.has(label):
			continue
		var row := {}
		var ref_mark = reference.marks.get(label)
		var cand_mark = candidate.marks.get(label)
		if cand_mark != null:
			row.observed = cand_mark.duplicate()
		if not reference.marks.has(label) or not candidate.marks.has(label):
			row.status = "missing"
		elif ref_mark == null and cand_mark == null:
			row.status = "hidden"
		elif ref_mark == null or cand_mark == null:
			row.status = "visibility_mismatch"
		else:
			var predicted := apply_fit(point(reference,label),mean_ref,mean_cand,a,b)
			if not predicted.is_finite() or predicted.x < 0 or predicted.y < 0 or predicted.x >= candidate.size[0] or predicted.y >= candidate.size[1]:
				row.status = "out_of_bounds"
			else:
				row.status = "ok"
				row.predicted = [predicted.x,predicted.y]
				var offset := (point(candidate,label)-predicted)/target_base
				row.error = offset.length()
				row.offset_pct = [offset.x*100,offset.y*100]
		result.marks[label] = row
	return result
