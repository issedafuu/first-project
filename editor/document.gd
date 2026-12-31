extends RefCounted

const Storage = preload("res://storage.gd")
const Schema = preload("res://validate.gd")
const LIMIT = 50
var nodes: Dictionary
var selected := "start"
var past := []
var future := []
var group := ""
var saved := {}
var revision := 0

func _init(data: Dictionary):
	nodes = data.duplicate(true)
	saved = nodes.duplicate(true)

func _snapshot() -> Array:
	return [nodes.duplicate(true), selected]

func _begin(key := ""):
	revision += 1
	if key != "" and group == key:
		return
	group = key
	past.push_back(_snapshot())
	if past.size() > LIMIT:
		past.pop_front()
	future.clear()

func undo(redo := false):
	group = ""
	var source := future if redo else past
	var target := past if redo else future
	if source.is_empty():
		return
	revision += 1
	target.push_back(_snapshot())
	var prior: Array = source.pop_back()
	nodes = prior[0]
	selected = prior[1]

func replace(data: Dictionary):
	_begin()
	nodes = data.duplicate(true)
	selected = "start"

func add_node(pos: Vector2) -> String:
	_begin()
	return _allocate(pos)

func _allocate(pos: Vector2) -> String:
	var i := 1
	while nodes.has("scene_%d" % i):
		i += 1
	selected = "scene_%d" % i
	nodes[selected] = {"text":"Новая сцена", "pos":[pos.x, pos.y]}
	return selected

func move(id: String, pos: Vector2):
	_begin()
	nodes[id].pos = [pos.x, pos.y]

func remove_node() -> bool:
	if selected == "start":
		return false
	for node in nodes.values():
		for edge in node.get("choices", []):
			if edge.to == selected:
				return false
	_begin()
	nodes.erase(selected)
	selected = "start"
	return true

func edit(field: String, value: String, index := -1):
	var item: Dictionary = nodes[selected] if index < 0 else nodes[selected].choices[index]
	if item.get(field, "") == value:
		return
	_begin("%s/%s/%d" % [selected, field, index])
	if field in ["title","speaker"] and value == "":
		item.erase(field)
	else:
		item[field] = value

func link(target: String, index := -1):
	if not nodes.has(target):
		return
	var node: Dictionary = nodes[selected]
	var edges: Array = node.get("choices", [])
	if index >= 0:
		if edges[index].to != target:
			_begin()
			edges[index].to = target
		return
	_begin()
	_append_edge(node,target,"Далее")

func _append_edge(node: Dictionary, target: String, label: String):
	var edges: Array = node.get("choices",[])
	var i := 1
	while edges.any(func(e): return e.id == "option_%d" % i):
		i += 1
	node.erase("continue")
	edges.append({"id":"option_%d" % i, "label":label, "to":target})
	node.choices = edges

func unlink(index: int):
	_begin()
	var node: Dictionary = nodes[selected]
	node.choices.remove_at(index)
	node.erase("continue")
	if node.choices.is_empty():
		node.erase("choices")

func save_to(path: String) -> String:
	var error := Schema.check(nodes)
	if error != "":
		return error
	if not Storage.write(path, nodes):
		return "Ошибка записи"
	group = ""
	saved = nodes.duplicate(true)
	return ""

static func problem(data: Variant) -> String:
	if not data is Dictionary:
		return "Нет читаемого черновика"
	var error := Schema.check(data)
	if error != "":
		return error
	for id in data:
		var pos = data[id].get("pos", [0,0])
		if not pos is Array or pos.size() != 2:
			return "Ошибка координат " + id
		for coord in pos:
			if Schema.value_type(coord) != "number":
				return "Ошибка координат " + id
	return ""

func open_from(path: String) -> String:
	var data = Storage.read(path)
	var error := problem(data)
	if error:
		return error
	replace(data)
	saved = nodes.duplicate(true)
	return ""

# Find a real playable route. Two paths may share a node but differ in flags.
func preview(target: String):
	var scan = preload("res://editor/audit.gd").new(nodes,4096,target)
	return scan.replay(scan.reached.get(target,-1))

func set_rule(index: int, field: String, key: String, value: Variant) -> String:
	var kind := Schema.rule_type(field,value)
	if key.strip_edges() == "" or kind == "" or field not in Schema.RULES:
		return "Проверьте имя и значение"
	var edge: Dictionary = nodes[selected].choices[index]
	var types: Dictionary = nodes.start.get("vars", {})
	if types.has(key) and types[key] != kind:
		return "У переменной другой тип. Ожидается " + str(types[key])
	var trial := nodes.duplicate(true)
	var item: Dictionary = trial[selected].choices[index]
	item.get_or_add(field, {})[key] = value
	if trial.start.has("vars"):
		trial.start.vars[key] = kind
	var error := Schema.check(trial)
	if error:
		return error
	_begin()
	edge.get_or_add(field, {})[key] = value
	if nodes.start.has("vars"):
		nodes.start.vars[key] = kind
	return ""

func remove_rule(index: int, field: String, key: String):
	_begin()
	var edge: Dictionary = nodes[selected].choices[index]
	edge[field].erase(key)
	if edge[field].is_empty():
		edge.erase(field)

func apply_shot(shot: Dictionary):
	if nodes[selected].get("shot", {}) == shot:
		return
	_begin()
	if shot.is_empty():
		nodes[selected].erase("shot")
	else:
		nodes[selected].shot = shot.duplicate(true)

func apply_timeline(audio: Dictionary, shot: Dictionary):
	var node: Dictionary = nodes[selected]
	if node.get("audio",{}) == audio and node.get("shot",{}) == shot:
		return
	_begin()
	if audio.is_empty():
		node.erase("audio")
	else:
		node.audio = audio.duplicate(true)
	if not shot.is_empty():
		node.shot = shot.duplicate(true)

func set_continue(enabled: bool):
	_begin()
	if enabled:
		nodes[selected]["continue"] = true
	else:
		nodes[selected].erase("continue")

func variable_types() -> Dictionary:
	var types: Dictionary = nodes.start.get("vars",{}).duplicate()
	for node in nodes.values():
		for edge in node.get("choices",[]):
			for field in Schema.RULES:
				for key in edge.get(field,{}):
					types[key] = Schema.rule_type(field,edge[field][key])
	return types

func duplicate_scene(pos: Vector2) -> String:
	var original := selected
	var copy: Dictionary = nodes[original].duplicate(true)
	var id := add_node(pos)
	copy.pos = nodes[id].pos
	copy.erase("vars")
	copy.title = (copy.get("title",original) + " · копия").left(64)
	for edge in copy.get("choices",[]):
		if edge.to == original:
			edge.to = id
	nodes[id] = copy
	return id

func caption(id: String) -> String:
	var title: String = nodes[id].get("title","").strip_edges()
	return title + "  ·  " + id if title else id

# A continuous shot keeps the cast and loops. Entrance effects, one-shots
# and track automation belong to the original cut only.
static func presentation(source: Dictionary, full: bool) -> Dictionary:
	var result := {}
	if source.has("shot"):
		var shot: Dictionary = source.shot.duplicate(true)
		result.shot = shot
		if not shot.is_empty():
			shot.continuous = not full
		if not full and shot.has("motion"):
			for key in ["reveal","entry","entry_seconds"]:
				shot.motion.erase(key)
	if source.has("audio"):
		var audio: Dictionary = source.audio.duplicate(true)
		if not full:
			audio.erase("cues")
			for key in ["music","bed","air"]:
				if audio.has(key) and audio[key].get("curve",[]):
					audio[key].gain = audio[key].get("gain",.65)*audio[key].curve.back().gain
					audio[key].erase("curve")
		if full or audio.has("music") or audio.has("bed") or audio.has("air"):
			result.audio = audio
	return result

func append_lines(rows: Array, positions: Array, label: String, copy_mode: int, automatic: bool) -> Array:
	if rows.is_empty() or rows.size() > 64 or rows.size() != positions.size() or label.strip_edges().is_empty():
		return []
	for row in rows:
		if not row is Dictionary or not row.get("text") is String or row.text.strip_edges().is_empty() or not row.get("speaker","") is String:
			return []
	var style := presentation(nodes[selected],copy_mode == 2) if copy_mode else {}
	var ids := []
	_begin()
	for i in rows.size():
		var previous: Dictionary = nodes[selected]
		var id := _allocate(positions[i])
		var node: Dictionary = nodes[id]
		node.text = rows[i].text
		if rows[i].get("speaker","") != "":
			node.speaker = rows[i].speaker
		node.merge(style.duplicate(true))
		_append_edge(previous,id,label if i == 0 else "Далее")
		if automatic and previous.choices.size() == 1:
			previous["continue"] = true
		ids.append(id)
	selected = ids.front()
	return ids

# Follow only an unambiguous chain. A shared scene may belong to another cut.
func linear_followers() -> Array:
	var incoming := {}
	for node in nodes.values():
		for edge in node.get("choices",[]):
			incoming[edge.to] = incoming.get(edge.to,0)+1
	var seen := {selected:true,"start":true}
	var result := []
	var id := selected
	while nodes[id].get("choices",[]).size() == 1:
		id = nodes[id].choices[0].to
		if seen.has(id) or incoming.get(id,0) != 1 or not nodes.has(id):
			break
		seen[id] = true
		result.append(id)
	return result

# Only replace enabled groups present in the source. A continued soundtrack
# keeps the destination's local cues, e.g. a knock at a particular line.
func transfer_plan(targets: Array, full: bool, picture: bool, sound: bool) -> Dictionary:
	var source := presentation(nodes[selected],full)
	var changes := {}
	for id in targets:
		if id == selected or not nodes.has(id):
			return {}
		var target: Dictionary = nodes[id]
		var patch := {}
		if picture and not source.get("shot",{}).is_empty() and target.get("shot",{}) != source.shot:
			patch.shot = source.shot.duplicate(true)
		if sound and not source.get("audio",{}).is_empty():
			var audio: Dictionary = source.audio.duplicate(true)
			var old: Dictionary = target.get("audio",{})
			if not full and old.has("cues"):
				audio.cues = old.cues.duplicate(true)
			if old != audio:
				patch.audio = audio
		if patch:
			changes[id] = patch
	return changes

func transfer_presentation(targets: Array, full: bool, picture: bool, sound: bool) -> int:
	var changes := transfer_plan(targets,full,picture,sound)
	if not changes:
		return 0
	_begin()
	for id in changes:
		nodes[id].merge(changes[id],true)
	return changes.size()
