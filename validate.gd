extends RefCounted

static func check(nodes: Dictionary) -> String:
	if not nodes.has("start"):
		return "missing start"
	for id in nodes:
		var n = nodes[id]
		if not n is Dictionary or not n.get("text") is String:
			return "%s: invalid text" % id
		if n.has("speaker") and not n.speaker is String:
			return "%s: invalid speaker" % id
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
			for field in ["if", "set"]:
				if not e.get(field, {}) is Dictionary:
					return location + ": invalid " + field
	return ""
