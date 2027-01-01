extends RefCounted

var nodes: Dictionary
var current := "start"
var flags := {}
var history: Array = []

func _init(data: Dictionary):
	nodes = data

const Schema = preload("res://validate.gd")

# Shared by the reader and the editor's explanations. An unset flag never
# passes a comparison, including "unless".
static func condition_matches(field: String, key: String, target: Variant, values: Dictionary) -> bool:
	if not values.has(key):
		return false
	match field:
		"if": return values[key] == target
		"unless": return values[key] != target
		"at_least": return values[key] >= target
		"below": return values[key] < target
	return false

static func allowed(edge: Dictionary, values: Dictionary) -> bool:
	for field in Schema.CONDITIONS:
		if not edge.has(field):
			continue
		for key in edge[field]:
			if not condition_matches(field,key,edge[field][key],values):
				return false
	return true

static func apply_actions(values: Dictionary, edge: Dictionary):
	values.merge(edge.get("set",{}),true)
	for key in edge.get("counter",{}):
		var change: Dictionary = edge.counter[key]
		values[key] = clampf(float(values.get(key,0))+change.by,change.min,change.max)

func options() -> Array:
	var result := []
	for edge in nodes[current].get("choices", []):
		if allowed(edge,flags):
			result.append(edge)
	return result

func choose(index: int) -> bool:
	var available := options()
	if index < 0 or index >= available.size():
		return false
	var edge: Dictionary = available[index]
	if not nodes.has(edge.to):
		return false
	history.append({"from":current, "choice":edge.id, "to":edge.to})
	apply_actions(flags,edge)
	current = edge.to
	return true

func status() -> String:
	if not nodes[current].has("choices"):
		return "end"
	return "blocked" if options().is_empty() else "active"

func summary() -> Dictionary:
	var ids := []
	for edge in options():
		ids.append(edge.id)
	return {"node":current, "status":status(), "choices":ids, "flags":flags.duplicate(true)}

func choose_id(id: String) -> bool:
	var available := options()
	for i in available.size():
		if available[i].id == id:
			return choose(i)
	return false

func snapshot() -> Dictionary:
	return {"version":1, "node":current, "flags":flags.duplicate(true), "history":history.duplicate(true)}

# Replay into a new session. Never partially apply invalid or outdated input.
func restore(data: Variant) -> bool:
	if not data is Dictionary or typeof(data.get("version")) not in [TYPE_FLOAT, TYPE_INT] or data.version != 1 or not data.get("history") is Array:
		return false
	var candidate = get_script().new(nodes)
	for step in data.history:
		if not step is Dictionary or not step.get("from") is String or step.from != candidate.current:
			return false
		if not step.get("choice") is String or not candidate.choose_id(step.choice):
			return false
		if not step.get("to") is String or step.to != candidate.current:
			return false
	if not data.get("node") is String or data.node != candidate.current or not data.get("flags") is Dictionary:
		return false
	if candidate.flags.size() != data.flags.size() or candidate.status() == "blocked":
		return false
	for key in candidate.flags:
		var value = data.flags.get(key)
		var schema = preload("res://validate.gd")
		if schema.value_type(value) != schema.value_type(candidate.flags[key]) or value != candidate.flags[key]:
			return false
	current = candidate.current
	flags = candidate.flags
	history = candidate.history
	return true
