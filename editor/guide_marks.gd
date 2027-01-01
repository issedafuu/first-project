extends RefCounted

const Model = preload("res://editor/blocking.gd")
const TITLE := "Видимые веки на схеме · отсчёт от левого верхнего угла"
# Integer units of 1/10000 of the drawing make JSON round-trips exact.
static func valid(data) -> bool:
	if not data is Dictionary or data.is_empty() or data.size()>Model.MAX_ACTORS:
		return false
	for color in data:
		var list = data[color]
		if color not in Model.COLORS or not list is Array or list.size() not in [1,2]:
			return false
		for p in list:
			if not p is Array or p.size()!=2 or not Model.option(p[0],10000) or not Model.option(p[1],10000):
				return false
		if list.size()==2 and list[0][0]>list[1][0]:
			return false
	return true

static func direction(data: Dictionary) -> String:
	var lines := PackedStringArray([TITLE+". X — доля ширины вправо, Y — высоты вниз. Удержи масштаб и положение в кадре. Видимость уточняй по рисунку."])
	for color in Model.COLORS:
		if not data.has(color):
			continue
		var text: String = color
		for point in data[color]:
			text += "  ·  X %.2f%% Y %.2f%%" % [point[0]*.01,point[1]*.01]
		lines.append(text)
	return "\n".join(lines)

# Count only pixels which survived the final depth test. An occluded eye
# cannot be reconstructed from the visible eye. Isolated specks are ignored.
static func visible(ids: PackedByteArray, size: Vector2i) -> Dictionary:
	var sums := PackedVector2Array()
	var counts := PackedInt32Array()
	sums.resize(Model.MAX_ACTORS*2)
	counts.resize(sums.size())
	for i in ids.size():
		var id := ids[i]-1
		if id>=0:
			sums[id] += Vector2(i%size.x+.5,i/size.x+.5)
			counts[id] += 1
	var data := {}
	for i in sums.size():
		if counts[i] < 3:
			continue
		var xy := sums[i]/counts[i]/Vector2(size)*10000.0
		var list: Array = data.get_or_add(Model.COLORS[i/2],[])
		list.append([clampi(roundi(xy.x),0,9999),clampi(roundi(xy.y),0,9999)])
		if list.size()==2 and list[0][0]>list[1][0]:
			list.reverse()
	return data

static func pair(points: Array) -> Array:
	return points.map(func(p): return [p[0]*.0001,p[1]*.0001])
