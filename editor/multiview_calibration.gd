extends RefCounted

# Approximate orthographic landmark offsets from author-marked drawings.
# The same visible centerline anchors define origin and scale in each view.
# The returned coordinates are relative to that baseline, never a mesh,
# texture, hidden-feature reconstruction or score of character likeness.
const Multiview = preload("res://editor/multiview.gd")
const Face = preload("res://editor/face.gd")
const MIN_BASELINE_PX = 12.0
const MAX_ANCHOR_SLOPE = 0.15
const MAX_CONDITION = 4.0
const MAX_RMS = 0.06
const MAX_RESIDUAL = 0.12

static func valid_anchors(calibration) -> bool:
	return calibration is Dictionary and calibration.size() == 2 and Multiview.valid_label(calibration.get("origin")) and Multiview.valid_label(calibration.get("scale")) and calibration.origin != calibration.scale

# A usable view needs the same upper/lower centerline features visible.
# Too-short baselines amplify pixel errors; tilted or horizontally shifted
# anchors violate the upright, same-centerline assumption.
static func view_basis(record, calibration) -> Dictionary:
	if not valid_anchors(calibration) or not Multiview.valid_view(record):
		return {}
	var a = record.marks.get(calibration.origin)
	var b = record.marks.get(calibration.scale)
	if a == null or b == null:
		return {}
	var height: float = b[1]-a[1]
	if height < MIN_BASELINE_PX or absf(b[0]-a[0]) > MAX_ANCHOR_SLOPE*height:
		return {}
	return {"origin":a.duplicate(),"scale":height}

static func baseline(record, calibration) -> float:
	return float(view_basis(record,calibration).get("scale",0.0))

# Signed yaw matches nose direction. Y points down in artwork. The screen
# coordinates are normalized offsets, not pixel coordinates or visibility.
static func project(point, yaw) -> Vector2:
	if not point is Array or point.size() != 3 or not Multiview.valid_yaw(yaw):
		return Vector2.INF
	for v in point:
		if not Face.finite(v):
			return Vector2.INF
	var angle := deg_to_rad(yaw)
	return Vector2(cos(angle)*point[0]+sin(angle)*point[2],point[1])

# Normal equations for the two-column horizontal regression. Reject rank
# deficiency and large condition number (sqrt of Gram eigenvalue ratio).
# The vertical coordinate is a mean of the same actually observed samples.
static func conditioned(cc: float, cs: float, ss: float) -> bool:
	var det := cc*ss-cs*cs
	var spread := sqrt(maxf(0,pow(cc-ss,2)+4.0*cs*cs))
	var high := (cc+ss+spread)*0.5
	var low := (cc+ss-spread)*0.5
	return det > 0.000001 and low > 0.000001 and high/low <= MAX_CONDITION*MAX_CONDITION

static func fit(samples: Array) -> Dictionary:
	var result := {"status":"insufficient","samples":samples.size(),"cross_checked":false}
	if samples.size() < 2:
		return result
	var cc := 0.0
	var cs := 0.0
	var ss := 0.0
	var cu := 0.0
	var su := 0.0
	var vy := 0.0
	for sample in samples:
		var angle := deg_to_rad(float(sample.yaw))
		var c := cos(angle)
		var s := sin(angle)
		cc += c*c
		cs += c*s
		ss += s*s
		cu += c*sample.u
		su += s*sample.u
		vy += sample.v
	var det := cc*ss-cs*cs
	if not conditioned(cc,cs,ss):
		result.status = "unstable"
		return result
	var point := [(ss*cu-cs*su)/det,vy/samples.size(),(cc*su-cs*cu)/det]
	var squared := 0.0
	var worst := 0.0
	for sample in samples:
		var error := project(point,sample.yaw).distance_to(Vector2(sample.u,sample.v))
		squared += error*error
		worst = maxf(worst,error)
	var rms := sqrt(squared/samples.size())
	result.rms = rms
	if rms > MAX_RMS or worst > MAX_RESIDUAL:
		result.status = "inconsistent"
		return result
	result.status = "ok"
	# Two angles determine x/z but leave no independent horizontal check.
	# Likewise a third near-duplicate angle may only check the same axis.
	# Require well-conditioned geometry even when any one view is withheld.
	result.cross_checked = samples.size() >= 3
	if result.cross_checked:
		for sample in samples:
			var angle := deg_to_rad(float(sample.yaw))
			var c := cos(angle)
			var s := sin(angle)
			if not conditioned(cc-c*c,cs-c*s,ss-s*s):
				result.cross_checked = false
				break
	result.point = point
	return result

static func estimate(data) -> Dictionary:
	var report := {"usable_views":0,"rejected_views":0,"marks":{}}
	if not data is Dictionary or not valid_anchors(data.get("calibration")) or not data.get("views") is Array:
		return report
	if data.views.is_empty() or data.views.size() > Multiview.MAX_VIEWS:
		return report
	var calibration: Dictionary = data.calibration
	var valid_views := []
	var labels := {}
	var files := {}
	var angles := {}
	for record in data.views:
		if not Multiview.valid_view(record):
			report.rejected_views += 1
			continue
		valid_views.append(record)
		files[record.ref.file] = files.get(record.ref.file,0)+1
		var yaw: float = record.yaw
		angles[yaw] = angles.get(yaw,0)+1
		for label in record.marks:
			if label != calibration.origin and label != calibration.scale:
				labels[label] = []
	# Deterministic accumulation even if author rearranges the reference list.
	valid_views.sort_custom(func(a,b): return a.yaw < b.yaw)
	for record in valid_views:
		var height := baseline(record,calibration)
		if height == 0.0 or files[record.ref.file] != 1 or angles[float(record.yaw)] != 1:
			report.rejected_views += 1
			continue
		report.usable_views += 1
		var origin: Array = record.marks[calibration.origin]
		for label in record.marks:
			if not labels.has(label) or record.marks[label] == null:
				continue
			var p: Array = record.marks[label]
			labels[label].append({"yaw":record.yaw,"u":(p[0]-origin[0])/height,"v":(p[1]-origin[1])/height})
	var ordered := labels.keys()
	ordered.sort()
	for label in ordered:
		report.marks[label] = fit(labels[label])
	return report

# Predict the marked coordinates of one actual, withheld reference. Only its
# two independent anchors register the fitted geometry; the target's scored
# marks never enter the fit. There is no prediction for hidden/unmarked points.
static func holdout(data, target_ref) -> Dictionary:
	var report := {"status":"unavailable","marks":{}}
	if not data is Dictionary or not valid_anchors(data.get("calibration")) or not data.get("views") is Array or not target_ref is Dictionary:
		return report
	if data.views.is_empty() or data.views.size() > Multiview.MAX_VIEWS:
		return report
	# Fail closed against duplicate files/angles even if one of them is the
	# target; otherwise the same source could leak into the training fit.
	var refs := []
	for record in data.views:
		if not Multiview.valid_view(record):
			return report
		refs.append(record.ref)
	if not Multiview.valid(data,refs) or target_ref not in refs:
		return report
	var target := {}
	var training := []
	for record in data.views:
		if record.ref == target_ref:
			target = record
		else:
			training.append(record)
	var calibration: Dictionary = data.calibration
	var basis := view_basis(target,calibration)
	if basis.is_empty():
		return report
	var fit_marks: Dictionary = estimate({"views":training,"calibration":calibration}).marks
	var labels: Array = target.marks.keys()
	labels.sort()
	var origin := Vector2(basis.origin[0],basis.origin[1])
	var scale: float = basis.scale
	report.status = "ok"
	for label in labels:
		if label in [calibration.origin,calibration.scale]:
			continue
		var mark = target.marks[label]
		var fitted: Dictionary = fit_marks.get(label,{"status":"insufficient","samples":0})
		var entry := {"status":fitted.status,"samples":fitted.samples}
		report.marks[label] = entry
		if mark == null:
			entry.status = "hidden"
			continue
		entry.observed = mark.duplicate()
		if fitted.status != "ok":
			continue
		var predicted := project(fitted.point,target.yaw)*scale+origin
		if not predicted.is_finite() or not Rect2(0,0,target.size[0],target.size[1]).has_point(predicted):
			entry.status = "out_of_bounds"
			continue
		entry.predicted = [predicted.x,predicted.y]
		entry.error = predicted.distance_to(Vector2(mark[0],mark[1]))/scale
	return report
