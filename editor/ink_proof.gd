extends RefCounted

# A diagnostic proof, not a classifier. Resize a copy to a common long edge.
# Ignore translucent pixels: invisible RGB is arbitrary in cut-out layers.
const EDGE := 384
static func measure(source: Image) -> Dictionary:
	if not source or source.is_empty():
		return {}
	var img := source.duplicate() as Image
	var factor := minf(1.0, float(EDGE)/maxi(img.get_width(),img.get_height()))
	if factor < 1:
		img.resize(maxi(1,roundi(img.get_width()*factor)),maxi(1,roundi(img.get_height()*factor)),Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGBA8)
	return summarize(img,224)

const ROLES := ["near","focus","far"]

# Rectangles are half-open in page UV. The right/bottom endpoints may be 1.
static func valid_regions(regions) -> bool:
	if not regions is Dictionary or regions.size() > ROLES.size():
		return false
	for key in regions:
		var box = regions[key]
		if key not in ROLES or not box is Array or box.size() != 4:
			return false
		for c in box:
			if typeof(c) not in [TYPE_INT,TYPE_FLOAT] or not is_finite(c) or c < 0 or c > 1:
				return false
		if box[0] >= box[2] or box[1] >= box[3]:
			return false
	return true

# Filter once at page scale. Premultiplication keeps invisible RGB out of
# the mip chain. Never enlarge an individual crop or count its outer border.
static func page_copy(source: Image) -> Image:
	if not source or source.is_empty():
		return null
	var page := source.duplicate() as Image
	page.clear_mipmaps()
	page.convert(Image.FORMAT_RGBA8)
	var scale := float(EDGE)/maxi(page.get_width(),page.get_height())
	if scale < 1:
		if page.detect_alpha() != Image.ALPHA_NONE:
			page.premultiply_alpha()
		page.resize(maxi(1,roundi(page.get_width()*scale)),maxi(1,roundi(page.get_height()*scale)),Image.INTERPOLATE_TRILINEAR)
	return page

static func planes(page: Image, regions: Dictionary) -> Dictionary:
	var result := {}
	if not page or not valid_regions(regions):
		return result
	var size := page.get_size()
	for key in regions:
		# Restore the same precision as the canvas after JSON round trips.
		var box := PackedFloat32Array(regions[key])
		var start := Vector2i(roundi(box[0]*size.x),roundi(box[1]*size.y))
		var end := Vector2i(roundi(box[2]*size.x),roundi(box[3]*size.y))
		if end.x-start.x >= 8 and end.y-start.y >= 8:
			var stats := summarize(page.get_region(Rect2i(start,end-start)),243)
			if stats:
				result[key] = stats
	return result

static func summarize(img: Image, minimum_alpha: int) -> Dictionary:
	var pixels := img.get_data()
	var hist := PackedInt32Array()
	hist.resize(256)
	var values := PackedInt32Array()
	values.resize(img.get_width()*img.get_height())
	values.fill(-1)
	var count := 0
	var chroma := 0
	var color := 0
	var strong := 0
	var pairs := 0
	var black := 0
	var paper := 0
	var w := img.get_width()
	for i in values.size():
		var p := i*4
		if pixels[p+3] < minimum_alpha:
			continue
		var r := pixels[p]
		var g := pixels[p+1]
		var b := pixels[p+2]
		var spread := maxi(r,maxi(g,b))-mini(r,mini(g,b))
		chroma += spread
		color += int(spread > 24)
		var y := (54*r + 183*g + 19*b + 128) >> 8
		values[i] = y
		hist[y] += 1
		count += 1
		black += int(y < 48)
		paper += int(y >= 216)
		if i >= w and values[i-w] >= 0:
			pairs += 1
			strong += int(absi(y-values[i-w]) >= 72)
		if i % w and values[i-1] >= 0:
			pairs += 1
			strong += int(absi(y-values[i-1]) >= 72)
	if count < 256 or pairs < 128:
		return {}
	var low := percentile(hist,count,.02)
	var high := percentile(hist,count,.98)
	return {"chroma":float(chroma)/count,"color":100.0*color/count,"black":100.0*black/count,
		"paper":100.0*paper/count,"edges":100.0*strong/pairs,"span":high-low}

static func percentile(hist: PackedInt32Array, count: int, q: float) -> int:
	var remaining := ceili(count*q)
	for i in hist.size():
		remaining -= hist[i]
		if remaining <= 0:
			return i
	return 255

static func describe(m: Dictionary) -> String:
	if not m:
		return "Мало непрозрачных пикселей"
	return "Тушь %.1f%% · свет %.1f%%\nРезкие границы %.1f%% · цвет %.1f%%" % [m.black,m.paper,m.edges,m.color]

# The two supplied examples bound a range. Only large departures warrant
# a hint: the amount of ink in a close-up and a skyline legitimately differs.
static func hints(m: Dictionary, a: Dictionary, b: Dictionary, exposure := 0, plan := 0) -> PackedStringArray:
	var lines := PackedStringArray()
	if not m or not a or not b:
		return PackedStringArray(["Мало данных для сравнения. Проверьте вручную."])
	if m.color > maxf(a.color,b.color)+2 or m.chroma > maxf(a.chroma,b.chroma)+7:
		lines.append("Проверьте цветной оттенок бумаги и теней.")
	# A skyline is no reference distribution for an eye or a small prop.
	if plan >= 2:
		if exposure == 2 and m.paper < 1:
			lines.append("Проверьте, есть ли световой акцент в темноте.")
		return lines
	if m.span < minf(a.span,b.span)-40 or m.black < minf(a.black,b.black)*.15:
		lines.append("Проверьте плотность туши и контраст.")
	if exposure == 2:
		if m.black < minf(a.black,b.black):
			lines.append("Для тёмной комнаты проверьте, где объединить тени.")
		if m.paper < 1:
			lines.append("Проверьте, есть ли световой акцент в темноте.")
	elif exposure == 1 and m.paper < a.paper*.75:
		lines.append("Проверьте белые просветы дальнего города.")
	elif m.paper < minf(a.paper,b.paper)*.45:
		lines.append("Мало светлой бумаги. Проверьте заливку теней.")
	if m.edges < minf(a.edges,b.edges)*.32:
		lines.append("Редкие резкие границы. Проверьте резкость пера.")
	elif m.edges > maxf(a.edges,b.edges)*2.1:
		lines.append("Проверьте лишнюю сетку и дробность штриха.")
	return lines

# Compare only the author's named regions within one image. A solid dark
# silhouette can have very few edges, so don't treat it as a soft focus.
static func plane_hints(stats: Dictionary, plan: int, exposure: int) -> PackedStringArray:
	var lines := PackedStringArray()
	if not stats.has("far"):
		return lines
	var far: Dictionary = stats.far
	if stats.has("focus"):
		var focus: Dictionary = stats.focus
		if far.edges > focus.edges * 1.4 + 2.0:
			var action := "Ослабьте штрих за главным предметом." if plan == 3 else "Проверьте, не теряется ли взгляд или жест."
			lines.append("Вдали больше резких границ, чем в центре внимания (+%.1f п. п.). %s" % [far.edges-focus.edges,action])
	if plan < 2 and stats.has("near"):
		var near: Dictionary = stats.near
		if exposure != 2 and far.black > near.black + 8.0:
			var action := "Проверьте просветы между крышами." if exposure == 1 else "Сверьте вес ближнего силуэта."
			lines.append("Вдали больше туши, чем у края (+%.1f п. п.). %s" % [far.black-near.black,action])
		elif far.edges > near.edges * 1.5 + 2.0 and far.black >= near.black:
			lines.append("Вдали больше резких границ, чем у края (+%.1f п. п.). Проверьте частоту дальнего штриха." % (far.edges-near.edges))
	return lines
