extends RefCounted

# Approved drawings only, no reconstruction or interpolation. Yaw is signed
# nose direction on screen. Labels describe stable author-identified features;
# explicit null means hidden, absent means not annotated.
const VERSION = 1
const MAX_VIEWS = 8
const MAX_MARKS = 64
const MAX_LABEL = 80
const MAX_DELTA = 30.0
const REVIEW_DELTA = 15.0
const MAX_ROLL = 30.0
const Face = preload("res://editor/face.gd")

static func valid_yaw(value) -> bool:
	return Face.finite(value) and absf(value) <= 90.0

# Explicit in-plane roll, clockwise on screen (positive angles). Missing
# roll preserves legacy zero-roll semantics; do not infer it from marks.
static func valid_roll(value) -> bool:
	return Face.finite(value) and absf(value) <= MAX_ROLL

# Labels are shown verbatim in author packets. Never silently normalize
# identifiers or let one label create additional lines/control characters.
static func valid_label(label) -> bool:
	if not label is String or label.is_empty() or label != label.strip_edges() or label.length() > MAX_LABEL:
		return false
	for i in label.length():
		var code: int = label.unicode_at(i)
		if code < 32 or (code >= 127 and code <= 159) or code in [0x2028,0x2029]:
			return false
	return true

static func valid_view(record) -> bool:
	if not record is Dictionary or record.size() != (5 if record.has("roll") else 4) or not valid_yaw(record.get("yaw")):
		return false
	if record.has("roll") and not valid_roll(record.roll):
		return false
	var ref = record.get("ref")
	if not ref is Dictionary or ref.size() != 2 or not ref.get("file") is String or ref.file.is_empty() or not ref.get("view") is String or ref.view.is_empty():
		return false
	var dims = record.get("size")
	if not Face.coordinates(dims):
		return false
	for dim in dims:
		if dim < 1 or dim > 65536 or dim != floor(dim):
			return false
	var marks = record.get("marks")
	if not marks is Dictionary or marks.size() > MAX_MARKS:
		return false
	for label in marks:
		if not valid_label(label):
			return false
		var point = marks[label]
		if point == null:
			continue
		if not Face.coordinates(point) or point[0] < 0 or point[1] < 0 or point[0] >= dims[0] or point[1] >= dims[1]:
			return false
	return true

static func valid(data, refs) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	# JSON decodes numbers as floats; reject booleans and nonfinite values.
	if data.size() != (3 if data.has("calibration") else 2) or not Face.finite(data.get("version")) or data.version != VERSION or not data.get("views") is Array or not refs is Array:
		return false
	if data.views.is_empty() or data.views.size() > MAX_VIEWS:
		return false
	var angles := []
	var files := {}
	var labels := {}
	for record in data.views:
		if not valid_view(record) or record.ref not in refs or record.yaw in angles or files.has(record.ref.file):
			return false
		angles.append(float(record.yaw))
		files[record.ref.file] = true
		for label in record.marks:
			labels[label] = true
	if data.has("calibration"):
		var calibration = data.calibration
		# This is an author's baseline, not a reconstruction certificate.
		# A marked label can be hidden in some/all views; the solver reports
		# inadequate visible observations rather than losing the annotation.
		if not calibration is Dictionary or calibration.size() != 2 or not valid_label(calibration.get("origin")) or not valid_label(calibration.get("scale")):
			return false
		if calibration.origin == calibration.scale or not labels.has(calibration.origin) or not labels.has(calibration.scale):
			return false
	return true

# Compare with entries from valid approved data. Validate the structure again
# because callers may have a draft. Approval itself is the owner's responsibility.
static func nearest(data, yaw) -> Dictionary:
	if not valid_yaw(yaw) or not data is Dictionary or not data.get("views") is Array:
		return {}
	if data.views.is_empty() or data.views.size() > MAX_VIEWS:
		return {}
	var refs := []
	for record in data.views:
		if not valid_view(record):
			return {}
		refs.append(record.ref)
	if not valid(data,refs):
		return {}
	var best := {}
	var best_delta := INF
	for record in data.views:
		# Never substitute the other cheek. Frontal can be used within tolerance.
		if record.yaw*yaw < 0:
			continue
		var delta := absf(record.yaw-yaw)
		if delta > MAX_DELTA:
			continue
		# At equal distance prefer the exact side over frontal, otherwise
		# choose lower signed angle deterministically, independent of order.
		if delta < best_delta or (delta == best_delta and (best.is_empty() or (record.yaw != 0 and best.yaw == 0) or (best.yaw != 0 and record.yaw != 0 and record.yaw < best.yaw))):
			best = record
			best_delta = delta
	return best.duplicate(true)

static func review_reason(source, observed) -> String:
	if not valid_yaw(observed):
		return "Нужен наблюдаемый угол рисунка."
	if not valid_yaw(source):
		return "У исходника не указан поворот."
	if source*observed < 0:
		return "Показаны разные стороны лица."
	var delta := absf(source-observed)
	if delta > REVIEW_DELTA:
		return "Разница поворота %.2f° превышает допуск %d°." % [delta,REVIEW_DELTA]
	return ""

# Only an observed angle may select a drawing for inspection. Never switch
# the underlying annotation or take a newer revision of the same character.
static func review_view(book, key: String, observed) -> Dictionary:
	if not valid_yaw(observed) or key.is_empty():
		return {"view":{},"note":""}
	var look: Dictionary = book.find(key)
	var data: Dictionary = look.get("multiview",{})
	var unavailable := false
	while not data.is_empty():
		var view := nearest(data,observed)
		if view.is_empty() or not review_reason(view.yaw,observed).is_empty():
			break
		if book.multiview_view_intact(view):
			return {"view":view,"note":"Для сверки · %s %+.1f°." % [view.ref.view,view.yaw]}
		unavailable = true
		# Drop invalid files from a temporary list only.
		var rest: Array = data.views.duplicate()
		rest.erase(view)
		data = {"version":VERSION,"views":rest}
	return {"view":{},"note":"Подходящий эталон отсутствует или изменён." if unavailable else "У этой версии облика нет близкого подписанного ракурса."}

# Image-relative marks for overlays of the same view at different resolutions.
# These coordinates are NOT aligned across views, expressions or crops.
static func normalized_marks(record) -> Dictionary:
	if not valid_view(record):
		return {}
	var result := {}
	for label in record.marks:
		var point = record.marks[label]
		result[label] = null if point == null else [float(point[0])/record.size[0],float(point[1])/record.size[1]]
	return result
