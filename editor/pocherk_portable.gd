extends RefCounted

# Optional, portable source-angle provenance. Binding detects accidental
# changes to the exact map, source digest or declaration; it is not a signature
# or evidence that the author estimated the angle correctly.
const P = preload("res://editor/pocherk.gd")
const Session = preload("res://editor/pocherk_session.gd")
const Multiview = preload("res://editor/multiview.gd")
const FACE_MAX_DELTA := Multiview.REVIEW_DELTA

static func compatibility(source_yaw, target_yaw) -> String:
	if not Session.valid_yaw(source_yaw) or not Session.valid_yaw(target_yaw):
		return "unverified"
	return "compatible" if Multiview.review_reason(source_yaw,target_yaw).is_empty() else "incompatible"

static func face_compatible(source_yaw, target_yaw) -> bool:
	# Unknown viewpoints have always been conditional, not disallowed.
	return compatibility(source_yaw,target_yaw)!="incompatible"

static func valid_digest(source: String) -> bool:
	if source.length()!=64:
		return false
	for c in source:
		if not "0123456789abcdef".contains(c):
			return false
	return true

static func binding(map: Dictionary, source: String, kind: String, yaw) -> String:
	return Session.stamp({"map":Session.stamp(map),"sha256":source,"kind":kind,"yaw":yaw})

static func pack(map: Dictionary, source: String, angle: Dictionary={}, title=null) -> Dictionary:
	var record := {"sha256":source,"map":map.duplicate(true)}
	if title!=null:
		record.title=title
	if not angle.is_empty() and angle.get("kind")!="unknown":
		if not angle.get("kind") is String or angle.kind not in ["reference","observed"] or not Session.valid_yaw(angle.get("yaw")) or not valid_digest(source):
			return {}
		record.source_angle={"kind":angle.kind,"yaw":angle.yaw,"binding":binding(map,source,angle.kind,angle.yaw)}
	return record

static func unpack(record, source: String, size: Vector2i) -> Dictionary:
	if not record is Dictionary or source.is_empty() or record.get("sha256")!=source or not P.valid(record.get("map"),size):
		return {}
	if record.has("title") and not record.title is String:
		return {}
	var result := {"map":record.map.duplicate(true),"angle":{}}
	if record.has("title"):
		result.title=record.title
	if record.has("source_angle"):
		var a=record.source_angle
		if not valid_digest(source) or not a is Dictionary or a.size()!=3 or not a.get("kind") is String or a.kind not in ["reference","observed"] or not Session.valid_yaw(a.get("yaw")) or not a.get("binding") is String:
			return {}
		if a.binding!=binding(record.map,source,a.kind,a.yaw):
			return {}
		result.angle={"kind":a.kind,"yaw":a.yaw}
	return result
