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

# Only an author-declared rotation in the image plane is corrected.
# The same visible, independent centerline anchors still need to agree with
# the upright baseline after unrolling. Never infer roll from either anchor
# pair or scored landmarks, and never treat it as pitch/perspective correction.
static func view_basis(record, calibration) -> Dictionary:
	if not valid_anchors(calibration) or not Multiview.valid_view(record):
		return {}
	var a = record.marks.get(calibration.origin)
	var b = record.marks.get(calibration.scale)
	if a == null or b == null:
		return {}
	var roll: float = record.get("roll",0)
	var dx: float = b[0]-a[0]
	var height: float = b[1]-a[1]
	if roll != 0.0:
		var delta := Vector2(dx,height).rotated(-deg_to_rad(roll))
		dx = delta.x
		height = delta.y
	if height < MIN_BASELINE_PX or absf(dx) > MAX_ANCHOR_SLOPE*height:
		return {}
	var basis := {"origin":a.duplicate(),"scale":height}
	# Keep legacy callers and persisted diagnostics unchanged at zero roll.
	if roll != 0.0:
		basis.roll = roll
	return basis

static func baseline(record, calibration) -> float:
	return float(view_basis(record,calibration).get("scale",0.0))

# Source pixels -> normalized upright offsets. Rotation correction moves
# neither the stored marks nor the original artwork.
static func offset_in_basis(basis: Dictionary, x: float, y: float) -> Vector2:
	var delta := Vector2(x-basis.origin[0],y-basis.origin[1])
	var roll: float = basis.get("roll",0)
	if roll != 0.0:
		delta = delta.rotated(-deg_to_rad(roll))
	return delta/float(basis.scale)

static func normalized_offset(record, calibration, point) -> Vector2:
	var basis := view_basis(record,calibration)
	if basis.is_empty():
		return Vector2.INF
	var x: float
	var y: float
	if point is Vector2:
		x = point.x
		y = point.y
	elif Face.coordinates(point):
		x = point[0]
		y = point[1]
	else:
		return Vector2.INF
	# Validate the actual scalar source coordinates before conversion to
	# Vector2, which can round an interior point onto the raster boundary.
	if not is_finite(x) or not is_finite(y) or x < 0 or y < 0 or x >= record.size[0] or y >= record.size[1]:
		return Vector2.INF
	return offset_in_basis(basis,x,y)

# Inverse registration for an upright normalized prediction on the exact
# source image. Bounds/visibility are checked by the caller.
static func to_source(basis: Dictionary, offset: Vector2) -> Vector2:
	if not Face.coordinates(basis.get("origin")) or not Face.finite(basis.get("scale")) or basis.scale < MIN_BASELINE_PX or not Multiview.valid_roll(basis.get("roll",0)) or not offset.is_finite():
		return Vector2.INF
	var delta := offset*float(basis.scale)
	var roll: float = basis.get("roll",0)
	if roll != 0.0:
		delta = delta.rotated(deg_to_rad(roll))
	var point := delta+Vector2(basis.origin[0],basis.origin[1])
	return point if point.is_finite() else Vector2.INF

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
		var basis := view_basis(record,calibration)
		if basis.is_empty() or files[record.ref.file] != 1 or angles[float(record.yaw)] != 1:
			report.rejected_views += 1
			continue
		report.usable_views += 1
		for label in record.marks:
			if not labels.has(label) or record.marks[label] == null:
				continue
			var p: Array = record.marks[label]
			if not basis.has("roll"):
				# Preserve legacy double-precision scalar samples exactly.
				# A Vector2 conversion could change old scores near thresholds.
				labels[label].append({"yaw":record.yaw,"u":(p[0]-basis.origin[0])/basis.scale,"v":(p[1]-basis.origin[1])/basis.scale})
			else:
				var offset := offset_in_basis(basis,p[0],p[1])
				labels[label].append({"yaw":record.yaw,"u":offset.x,"v":offset.y})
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
		var predicted := to_source(basis,project(fitted.point,target.yaw))
		if not predicted.is_finite() or not Rect2(0,0,target.size[0],target.size[1]).has_point(predicted):
			entry.status = "out_of_bounds"
			continue
		entry.predicted = [predicted.x,predicted.y]
		entry.error = predicted.distance_to(Vector2(mark[0],mark[1]))/scale
	return report
