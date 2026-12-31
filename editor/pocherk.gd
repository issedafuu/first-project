extends RefCounted

# Portable pairs of oriented landmarks and 2D measurements. No dependency
# on the authoring application, scene graph, project storage or network.
const VERSION = 2
const MAX_FRAMES = 6
const MAX_GUIDES = 16
const BAND = "Окружение · полоса"
const KINDS = ["Лицо","Фигура","Вещь","Окружение",BAND]

static func pair(a: Array) -> Vector2:
	return Vector2(a[0],a[1])

static func coordinates(p: Vector2) -> Array:
	return [snappedf(p.x,0.01),snappedf(p.y,0.01)]

static func distance(points: Array) -> float:
	return pair(points[0]).distance_to(pair(points[1]))

static func midpoint(points: Array) -> Vector2:
	return (pair(points[0])+pair(points[1]))*0.5

static func finite(v) -> bool:
	return (v is int or v is float) and is_finite(v)

static func label(v) -> bool:
	if not v is String or v.length() > 64 or v.is_empty() or v != v.strip_edges():
		return false
	for i in v.length():
		if v.unicode_at(i) < 32:
			return false
	return true

static func segment(v, size: Vector2i, minimum := 4.0) -> bool:
	if not v is Array or v.size() != 2:
		return false
	for point in v:
		if not point is Array or point.size() != 2:
			return false
		for i in 2:
			if not finite(point[i]) or point[i] < 0 or point[i] >= size[i]:
				return false
	return distance(v) >= minimum

# Single-reference files (v1) are immutable in existing projects. Do not
# upgrade their JSON in place or change the text in historical prompts.
static func frames(map: Dictionary) -> Array:
	if map.version == 1:
		return [{"anchor":map.anchor, "base":map.base}]
	return map.frames

static func frame_index(line: Dictionary) -> int:
	return int(line.get("frame",0))

static func frame_for(map: Dictionary, line: Dictionary) -> Dictionary:
	return frames(map)[frame_index(line)]

static func valid(map, size: Vector2i) -> bool:
	if not map is Dictionary or not finite(map.get("version")) or (map.version!=1 and map.version!=VERSION):
		return false
	var single: bool = map.version == 1
	if map.size() != (5 if single else 4) or not map.get("size") is Array:
		return false
	if map.size.size()!=2 or map.size[0]!=size.x or map.size[1]!=size.y:
		return false
	if single and (not map.has("anchor") or not map.has("base")):
		return false
	if not single and not map.get("frames") is Array:
		return false
	var groups := frames(map)
	if groups.is_empty() or groups.size()>MAX_FRAMES:
		return false
	var names := {}
	for group in groups:
		if not group is Dictionary or group.size()!=2 or not label(group.get("anchor")) or not segment(group.get("base"),size,12.0):
			return false
		if names.has(group.anchor.to_lower()):
			return false
		names[group.anchor.to_lower()]=true
	if not map.get("guides") is Array or map.guides.is_empty() or map.guides.size()>MAX_GUIDES:
		return false
	var seen := {}
	var used := {}
	for line in map.guides:
		if not line is Dictionary or line.size()!=(4 if single else 5) or not label(line.get("name")) or line.get("kind") not in KINDS:
			return false
		if not segment(line.get("points"),size) or not finite(line.get("piece")) or line.piece != floor(line.piece) or line.piece<0 or line.piece>12:
			return false
		if line.kind!="Вещь" and line.piece!=0:
			return false
		if not single and (not finite(line.get("frame")) or line.frame!=floor(line.frame) or line.frame<0 or line.frame>=groups.size()):
			return false
		used[frame_index(line)]=true
		var key: String = line.name.to_lower()
		if seen.has(key):
			return false
		seen[key]=true
	return used.size()==groups.size()

static func basis(base: Array) -> Transform2D:
	var x := pair(base[1])-pair(base[0])
	return Transform2D(x,Vector2(-x.y,x.x),midpoint(base))

static func project(base: Array, target: Array, points: Array) -> Array:
	var tr := basis(target)*basis(base).affine_inverse()
	return [coordinates(tr*pair(points[0])),coordinates(tr*pair(points[1]))]

static func compare(base: Array, target: Array, points: Array, found: Array) -> Dictionary:
	var ref := distance(base)
	var now := distance(target)
	var old_span := distance(points)
	var new_span := distance(found)
	var before := old_span/ref
	var after := new_span/now
	var delta := basis(target).affine_inverse()*midpoint(found)-basis(base).affine_inverse()*midpoint(points)
	# If each endpoint may move by one pixel, the length may vary by two.
	# Worst-case sensitivity, not a probability or a model of camera error.
	var low := (new_span-2)*(ref-2)/((now+2)*(old_span+2))
	var high := (new_span+2)*(ref+2)/((now-2)*(old_span-2))
	return {"before":before,"after":after,"change":100.0*(after/before-1.0),"offset":coordinates(delta*100.0),
		"range_1px":[100.0*(low-1.0),100.0*(high-1.0)]}

# Compare luminance patches in the orientation of the two anchor pairs.
# Only fully opaque patches are eligible. A weak, ambiguous or clipped
# pattern yields no measured segment, never a zero deviation.
const GRID = 11
const MIN_CONTRAST = 0.075

static func offsets(side: float, axis: Vector2, width := GRID) -> PackedVector2Array:
	var x := axis.normalized()*(side/float(width-1))
	var y := Vector2(-x.y,x.x)
	var result := PackedVector2Array()
	for j in width:
		for i in width:
			result.append(x*(i-(width>>1))+y*(j-(width>>1)))
	return result

static func template(img: Image, center: Vector2, samples: PackedVector2Array) -> PackedFloat32Array:
	var values := PackedFloat32Array()
	var mean := 0.0
	for delta in samples:
		var pos := Vector2i((center+delta).round())
		if not Rect2i(Vector2i.ZERO,img.get_size()).has_point(pos):
			return []
		var color := img.get_pixelv(pos)
		if color.a < 0.99:
			return []
		var v := color.get_luminance()
		mean += v/samples.size()
		values.append(v)
	var total := 0.0
	for i in values.size():
		values[i] -= mean
		total += values[i]*values[i]
	if total < values.size()*MIN_CONTRAST*MIN_CONTRAST:
		return []
	var norm := sqrt(total)
	for i in values.size():
		values[i] /= norm
	return values

# Read a bounded tile once. Negative values mark pixels that cannot be used.
static func tile(img: Image, center: Vector2i, extent: int) -> Dictionary:
	var rect := Rect2i(center-Vector2i.ONE*extent,Vector2i.ONE*(2*extent+1)).intersection(Rect2i(Vector2i.ZERO,img.get_size()))
	var values := PackedFloat32Array()
	values.resize(rect.get_area())
	var i := 0
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			var c := img.get_pixel(x,y)
			values[i] = c.get_luminance() if c.a>=0.99 else -1.0
			i+=1
	return {"rect":rect,"values":values}

static func pattern(side: float, axis: Vector2, stride: int, width := GRID) -> Dictionary:
	var indices := PackedInt32Array()
	var edge := 0
	for offset in offsets(side,axis,width):
		var d := Vector2i(offset.round())
		indices.append(d.x+d.y*stride)
		edge = maxi(edge,maxi(absi(d.x),absi(d.y)))
	return {"offsets":indices,"edge":edge}

static func score(values: PackedFloat32Array, origin: int, indices: PackedInt32Array, model: PackedFloat32Array) -> float:
	var sum := 0.0
	var sq := 0.0
	var dot := 0.0
	for i in model.size():
		var v := values[origin+indices[i]]
		if v < 0.0:
			return -1.0
		sum += v
		sq += v*v
		dot += v*model[i]
	var variance := sq-sum*sum/model.size()
	return dot/sqrt(variance) if variance >= model.size()*MIN_CONTRAST*MIN_CONTRAST else -1.0

static func locate(source: Image, target: Image, base: Array, anchors: Array, points: Array) -> Dictionary:
	if not source or not target or not segment(base,source.get_size(),12.0) or not segment(anchors,target.get_size(),12.0) or not segment(points,source.get_size()):
		return {"status":"anchors"}
	var projected := project(base,anchors,points)
	var span := distance(projected)
	var center := Vector2i(midpoint(projected).round())
	if not segment(projected,target.get_size()):
		return {"status":"outside"}
	if span < 10 or span > 220 or distance(points)<10 or distance(points)>220:
		return {"status":"size"}
	var model := template(source,midpoint(points),offsets(distance(points)*1.32,basis(base).x))
	if model.is_empty():
		return {"status":"texture"}
	var reach := midpoint(projected).distance_to(midpoint(anchors))
	var radius := clampi(roundi(distance(anchors)*0.23+reach*0.12),12,112)
	var step := maxi(ceili(radius/20.0),clampi(roundi(span*0.065),2,8))
	var area := tile(target,center,radius+ceili(span*1.35)+4)
	var axis := basis(anchors).x
	var stride: int = area.rect.size.x
	var region := Rect2i(center-Vector2i.ONE*radius,Vector2i.ONE*(radius*2+1))
	var best := -1.0
	var peak := center
	var factor := 1.0
	var candidates := []
	var coarse := 0.0
	var width := GRID
	for phase in 3:
		var scales := [0.7,0.85,1.0,1.15,1.3]
		var search := region
		var jump := step
		if phase:
			if best < 0.49:
				return {"status":"weak"}
			if phase==2:
				width = 23
				model = template(source,midpoint(points),offsets(distance(points)*1.32,basis(base).x,width))
				if model.is_empty():
					return {"status":"texture"}
				coarse = best
				best = -1.0
				step = 2
			search = region.intersection(Rect2i(peak-Vector2i.ONE*step,Vector2i.ONE*(step*2+1)))
			jump = 1
			scales = []
			for k in range(-4,5):
				scales.append(factor+(0.03 if phase==1 else 0.02)*k)
		for scale in scales:
			var shape := pattern(span*1.32*scale,axis,stride,width)
			if 2*shape.edge >= mini(area.rect.size.x,area.rect.size.y):
				continue
			var box := search.intersection(area.rect.grow(-shape.edge))
			if not box.has_area():
				continue
			for y in range(box.position.y,box.end.y,jump):
				for x in range(box.position.x,box.end.x,jump):
					var pos := Vector2i(x,y)
					var local: Vector2i = pos-area.rect.position
					var quality := score(area.values,local.y*stride+local.x,shape.offsets,model)
					if quality>best:
						best=quality
						peak=pos
						factor=scale
					if not phase and quality>=0.56:
						candidates.append([pos,quality])
	if best<0.72:
		return {"status":"weak"}
	for candidate in candidates:
		if peak.distance_to(candidate[0])>maxf(span*0.45,6.0) and candidate[1]>=coarse-0.10:
			return {"status":"ambiguous"}
	if max(abs(peak.x-center.x),abs(peak.y-center.y))>=radius-1 or factor<0.65 or factor>1.35:
		return {"status":"limit"}
	var half := (pair(projected[1])-pair(projected[0]))*factor*0.5
	var match_points := [coordinates(Vector2(peak)-half),coordinates(Vector2(peak)+half)]
	return {"status":"suggested","points":match_points,"measurement":compare(base,anchors,points,match_points)}

# Build a standalone reference note without exporting paths, personal notes
# or unrelated people. The caller chooses which measures are still visible.
static func reference_note(map: Dictionary, subject: String, selected: Array) -> String:
	if not label(subject) or selected.is_empty():
		return ""
	var lines := PackedStringArray(["Образец · "+subject+". Сопоставляй размеры при близком ракурсе."])
	var groups := frames(map)
	for n in groups.size():
		var group: Dictionary = groups[n]
		var details := PackedStringArray()
		for kind in KINDS:
			var ratios := PackedStringArray()
			for i in map.guides.size():
				var line: Dictionary = map.guides[i]
				if i in selected and line.kind==kind and frame_index(line)==n:
					ratios.append("%s ≈ %.3f" % [line.name,distance(line.points)/distance(group.base)])
			if ratios.size():
				details.append(kind+" · "+", ".join(ratios)+".")
		if details.size():
			lines.append("За единицу прими «"+group.anchor+"». "+" ".join(details))
	if lines.size()==1:
		return ""
	lines.append("Сохрани пропорции видимых деталей с поправкой на перспективу и перекрытия. Не переноси признаки между героями. Не рисуй числа и разметку.")
	return "\n".join(lines)

# A long beam is invariant along its length. Measure only its transverse
# section, taking the median across nine nearby parallel scan lines.

static func edge_profile(image: Image, points: Array) -> PackedFloat32Array:
	var normal := (pair(points[1])-pair(points[0])).normalized()
	var along := Vector2(-normal.y,normal.x)
	var start := midpoint(points)
	var span := distance(points)
	var values := PackedFloat32Array()
	for i in range(-50,51):
		var samples := PackedFloat32Array()
		for j in range(-4,5):
			var pixel := Vector2i((start+normal*(i*span/60.0)+along*(j*span/16.0)).round())
			if not Rect2i(Vector2i.ZERO,image.get_size()).has_point(pixel):
				return []
			var color := image.get_pixelv(pixel)
			if color.a<0.99:
				return []
			samples.append(color.get_luminance())
		samples.sort()
		values.append(samples[4])
	return values

static func edge_jump(values: PackedFloat32Array, i: int) -> float:
	var delta := 0.0
	for k in range(1,5):
		delta+=values[i+k]-values[i-k]
	return delta*0.25

static func edges(a: PackedFloat32Array, b: PackedFloat32Array, index: int) -> Dictionary:
	var source := 0.0
	var offset := 0
	for i in range(index-3,index+4):
		var jump := edge_jump(a,i)
		if absf(jump)>absf(source):
			source=jump
			offset=i-index
	if absf(source)<0.12:
		return {"status":"texture"}
	var scores := PackedFloat32Array()
	var peak := -1.0
	var best := 0
	for i in range(index-14,index+15):
		var strength := signf(source)*edge_jump(b,i)
		scores.append(strength)
		if strength>peak:
			peak=strength
			best=i-index
	if peak<maxf(0.10,absf(source)*0.4):
		return {"status":"weak"}
	if abs(best)>=14:
		return {"status":"limit"}
	for i in scores.size():
		if absi(i-14-best)>5 and scores[i]>peak*0.85:
			return {"status":"ambiguous"}
	return {"status":"section","shift":best-offset}

static func section(source: Image,target: Image,base: Array,anchors: Array,points: Array) -> Dictionary:
	if not source or not target or not segment(base,source.get_size(),12.0) or not segment(anchors,target.get_size(),12.0) or not segment(points,source.get_size()):
		return {"status":"anchors"}
	var projected:=project(base,anchors,points)
	if minf(distance(points),distance(projected))<16:
		return {"status":"size"}
	var a:=edge_profile(source,points)
	var b:=edge_profile(target,projected)
	if a.is_empty() or b.is_empty():
		return {"status":"outside"}
	var step:=(pair(projected[1])-pair(projected[0]))/60.0
	var found:=[]
	for i in 2:
		var edge:=edges(a,b,20+60*i)
		if edge.status!="section":
			return edge
		found.append(coordinates(pair(projected[i])+step*float(edge.shift)))
	if absf(distance(found)/distance(projected)-1.0)>0.3:
		return {"status":"limit"}
	return {"status":"section","points":found,"measurement":compare(base,anchors,points,found)}

static func search(source: Image,target: Image,base: Array,anchors: Array,line: Dictionary) -> Dictionary:
	if line.kind==BAND:
		return section(source,target,base,anchors,line.points)
	var result:=round_trip(source,target,base,anchors,line.points)
	if result.has("points"):
		# Even a reversible match can be a new, identical article. If
		# the centre has left the projected radius, ask the artist.
		var predicted:=project(base,anchors,line.points)
		var shift:=midpoint(predicted).distance_to(midpoint(result.points))
		if shift>0.5*distance(predicted):
			return {"status":"displaced","shift_px":snappedf(shift,0.01)}
	return result

static func round_trip(source:Image,target:Image,base:Array,anchors:Array,points:Array) -> Dictionary:
	var forward := locate(source,target,base,anchors,points)
	if not forward.has("points"):
		return forward
	# A strong local match can be the wrong button. Start the inverse
	# search from the proposed detail, never from the known original.
	var back := locate(target,source,anchors,base,forward.points)
	if not back.has("points"):
		return {"status":"unverified", "reason":back.status}
	var span := distance(points)
	var error := midpoint(back.points).distance_to(midpoint(points))
	var drift := absf(distance(back.points)/span-1.0)
	if error>maxf(2.0,span*0.10) or drift>0.14:
		return {"status":"inconsistent"}
	forward.return_px = snappedf(error,0.01)
	return forward
