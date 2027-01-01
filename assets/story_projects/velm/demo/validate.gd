extends RefCounted

const RULES = ["if","set","unless","at_least","below","counter"]
const CONDITIONS = {"if":"=", "unless":"≠", "at_least":"≥", "below":"<"}

static func rule_type(field: String, value: Variant) -> String:
	if field == "counter":
		if not value is Dictionary or value.size() != 3:
			return ""
		for key in ["by","min","max"]:
			var n = value.get(key)
			if value_type(n) != "number" or absf(n) > 1000000 or floor(n) != n:
				return ""
		if value.by == 0 or value.min >= value.max:
			return ""
		return "number"
	var kind := value_type(value)
	if field in ["at_least","below"] and kind != "number":
		return ""
	return kind

static func check(nodes: Dictionary) -> String:
	if not nodes.has("start"):
		return "missing start"
	if not nodes.start is Dictionary or not nodes.start.get("vars", {}) is Dictionary:
		return "start: invalid vars"
	var strict: bool = nodes.start.has("vars")
	var types: Dictionary = nodes.start.get("vars", {}).duplicate()
	for key in types:
		if not key is String or key.strip_edges().is_empty() or types[key] not in ["bool", "number", "string"]:
			return "invalid variable: " + str(key)
	for id in nodes:
		if not id is String or id.strip_edges().is_empty():
			return "invalid node id"
		var n = nodes[id]
		if not n is Dictionary or not n.get("text") is String:
			return "%s: invalid text" % id
		if n.has("title") and (not n.title is String or n.title.length() > 64 or n.title.contains("\n")):
			return "%s: invalid scene title" % id
		if n.has("speaker") and not n.speaker is String:
			return "%s: invalid speaker" % id
		if not n.get("continue",false) is bool:
			return "%s: invalid continuation" % id
		var issue := preload("res://visual/picture.gd").check(n.get("shot", {}))
		if issue != "":
			return "%s: %s" % [id,issue]
		issue = preload("res://sound/library.gd").check(n.get("audio",{}))
		if issue != "":
			return "%s: %s" % [id,issue]
		if not n.has("choices"):
			continue
		if not n.choices is Array or n.choices.is_empty():
			return "%s: empty or invalid choices" % id
		var seen := {}
		for i in n.choices.size():
			var e = n.choices[i]
			var location := "%s[%s]" % [id, i]
			if not e is Dictionary:
				return location + ": invalid choice"
			for field in ["id", "label", "to"]:
				if not e.get(field) is String or e[field].strip_edges().is_empty():
					return location + ": invalid " + field
			if seen.has(e.id):
				return location + ": duplicate " + e.id
			seen[e.id] = true
			if not nodes.has(e.to):
				return location + ": missing target " + e.to
			for field in RULES:
				if not e.get(field, {}) is Dictionary:
					return location + ": invalid " + field
				for key in e.get(field, {}):
					if field == "counter" and e.get("set",{}).has(key):
						return location + ": conflicting actions " + str(key)
					var kind := rule_type(field,e[field][key])
					if not key is String or key.strip_edges().is_empty() or kind == "":
						return location + ": invalid value " + str(key)
					if not strict and not types.has(key):
						types[key] = kind
					if types.get(key) != kind:
						return location + ": wrong type or unknown variable " + key
	return ""

static func value_type(value: Variant) -> String:
	if value is bool:
		return "bool"
	if value is String:
		return "string"
	if (value is float or value is int) and is_finite(float(value)):
		return "number"
	return ""
