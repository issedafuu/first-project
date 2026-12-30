extends RefCounted

var nodes: Dictionary
var current := "start"
var flags := {}

func _init(data: Dictionary):
	nodes = data

func options() -> Array:
	var result := []
	for edge in nodes[current].get("choices", []):
		var allowed := true
		for key in edge.get("if", {}):
			if not flags.has(key) or flags[key] != edge["if"][key]:
				allowed = false
				break
		if allowed:
			result.append(edge)
	return result

func choose(index: int) -> bool:
	var available := options()
	if index < 0 or index >= available.size():
		return false
	var edge: Dictionary = available[index]
	if not nodes.has(edge.to):
		return false
	flags.merge(edge.get("set", {}), true)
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
