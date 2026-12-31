extends RefCounted

# A state is a scene and its entire set of flags. Multiple histories that
# reach the same state have identical future options in the v1 story model.
const Story = preload("res://story.gd")
const Schema = preload("res://validate.gd")
const DEFAULT_LIMIT = 4096
const EDGE_LIMIT = 32768

var nodes: Dictionary
var states := []
var index := {}
var reached := {}
var used := {}
var findings := []
var endings := []
var count := 0
var truncated := false
var invalid := ""

func _init(data: Dictionary, limit := DEFAULT_LIMIT, stop_at := ""):
	nodes = data
	invalid = Schema.check(data)
	if invalid != "":
		return
	intern("start",{},-1,"")
	var session = Story.new(nodes)
	var cursor := 0
	while cursor < states.size():
		var state: Dictionary = states[cursor]
		if state.id == stop_at:
			return
		session.current = state.id
		session.flags = state.flags
		var choices: Array = session.options()
		if not nodes[state.id].has("choices"):
			endings.append(cursor)
		elif choices.is_empty():
			findings.append({"kind":"blocked","node":state.id,"state":cursor})
		for edge in choices:
			if count >= EDGE_LIMIT:
				truncated = true
				return
			var flags: Dictionary = state.flags.duplicate()
			flags.merge(edge.get("set",{}),true)
			var key := state_key(edge.to,flags)
			if not index.has(key) and states.size() >= maxi(1,limit):
				truncated = true
				return
			var next := intern(edge.to,flags,cursor,edge.id)
			state.out.append(next)
			states[next].parents.append(cursor)
			used.get_or_add(state.id,{})[edge.id] = true
			count += 1
		cursor += 1
	if stop_at != "":
		return
	# Group BFS indices once; witnesses are compared only within their scene.
	var variants := {}
	for i in states.size():
		variants.get_or_add(states[i].id, []).append(i)
	for id in nodes:
		if not reached.has(id):
			findings.append({"kind":"unreachable","node":id,"state":-1})
			continue
		for edge in nodes[id].get("choices",[]):
			if not used.get(id,{}).has(edge.id):
				var witness := closest_witness(variants[id],edge["if"])
				findings.append({"kind":"disabled","node":id,"state":witness,"choice":edge.id})
	closed_cycles()

# Called only after exhaustive exploration for a choice that never opened.
# Each mismatching or absent flag counts once. BFS order breaks ties by
# shortest route; stop at one since a zero-mismatch state would enable it.
func closest_witness(variants: Array, required: Dictionary) -> int:
	var best: int = variants[0]
	var best_score := required.size() + 1
	for i in variants:
		var flags: Dictionary = states[i].flags
		var score := 0
		for key in required:
			if not flags.has(key) or flags[key] != required[key]:
				score += 1
				if score >= best_score:
					break
		if score < best_score:
			best = i
			best_score = score
			if score == 1:
				break
	return best

static func state_key(id: String, flags: Dictionary) -> String:
	return JSON.stringify([id,flags],"",true,true)

func intern(id: String, flags: Dictionary, parent: int, choice: String) -> int:
	var key := state_key(id,flags)
	if index.has(key):
		return index[key]
	var i := states.size()
	index[key] = i
	if not reached.has(id):
		reached[id] = i
	states.append({"id":id,"flags":flags,"parent":parent,"choice":choice,"out":[],"parents":[]})
	return i

# Iterative Kosaraju traversal. A reachable cycle is an error only when
# its entire strongly connected component has no outgoing transition.
func closed_cycles():
	var seen := {}
	var order := []
	var stack := [0]
	while stack.size():
		var i: int = stack.pop_back()
		if i < 0:
			order.append(-1-i)
			continue
		if seen.has(i):
			continue
		seen[i] = true
		stack.append(-1-i)
		for j in states[i].out:
			if not seen.has(j):
				stack.append(j)
	seen.clear()
	order.reverse()
	for root in order:
		if seen.has(root):
			continue
		var group := {}
		stack.append(root)
		while stack.size():
			var i: int = stack.pop_back()
			if seen.has(i):
				continue
			seen[i] = true
			group[i] = true
			for parent in states[i].parents:
				if not seen.has(parent):
					stack.append(parent)
		if group.size() == 1 and not states[root].out.has(root):
			continue
		var closed := true
		for i in group:
			for j in states[i].out:
				if not group.has(j):
					closed = false
					break
			if not closed:
				break
		if closed:
			findings.append({"kind":"loop","node":states[root].id,"state":root,"size":group.size()})

func route(i: int) -> Array:
	var result := []
	while i >= 0 and states[i].parent >= 0:
		result.append(states[i].choice)
		i = states[i].parent
	result.reverse()
	return result

func replay(i: int):
	if i < 0 or i >= states.size():
		return null
	var session = Story.new(nodes)
	for key in route(i):
		if not session.choose_id(key):
			return null
	return session

func summary() -> Dictionary:
	return {"invalid":invalid,"truncated":truncated,"states":states.size(),"transitions":count,
		"scenes":reached.size(),"total":nodes.size(),"endings":endings.size(),"issues":findings.size()}
