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
static func valid_regions(regions, roles := ROLES) -> bool:
	if not regions is Dictionary or regions.size() > roles.size():
		return false
	for key in regions:
		var box = regions[key]
		if key not in roles or not box is Array or box.size() != 4:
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

static func bounds(size: Vector2i, region: Array) -> Rect2i:
	# Restore the same precision as the canvas after JSON round trips.
	var box := PackedFloat32Array(region)
	var start := Vector2i(roundi(box[0]*size.x),roundi(box[1]*size.y))
	var end := Vector2i(roundi(box[2]*size.x),roundi(box[3]*size.y))
	return Rect2i(start,end-start)

static func planes(page: Image, regions: Dictionary) -> Dictionary:
	var result := {}
	if not page or not valid_regions(regions):
		return result
	var size := page.get_size()
	for key in regions:
		var rect := bounds(size,regions[key])
		if mini(rect.size.x,rect.size.y) >= 8:
			var stats := summarize(page.get_region(rect),243)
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

# Analyze the native drawing in deliberately selected *interior* patches.
# No image-wide test can tell light hair from a badly rendered black hairstyle.
const PATCHES := ["hair","cheek","features"]
const PATCH_LABELS := ["Тёмные волосы внутри","Щека без контура","Кончик носа и рот"]
const PATCH_HELP := [
	"Выделите только тёмную массу волос без фона. Светлые волосы пропустите.",
	"Выделите открытую щёку без глаза, прядей и контура челюсти.",
	"Обведите кончик носа и спокойный рот вместе. Не захватывайте фон и подбородок."
]

# Bound work even if a 4K frame is selected accidentally. Sample source
# pixels rather than resampling the drawing and introducing false midtones.
static func patch_stats(data: PackedByteArray, width: int, rect: Rect2i) -> Dictionary:
	var hist := PackedInt32Array()
	hist.resize(256)
	var count := 0
	var total := 0
	var black := 0
	var sx := ceili(rect.size.x/512.0)
	var sy := ceili(rect.size.y/512.0)
	for y in range(rect.position.y,rect.end.y,sy):
		for x in range(rect.position.x,rect.end.x,sx):
			var p := (y*width+x)*4
			total += 1
			if data[p+3] < 243:
				continue
			var tone := (54*data[p]+183*data[p+1]+19*data[p+2]+128) >> 8
			hist[tone] += 1
			count += 1
			black += int(tone < 48)
	if count < 256 or count < total*.9:
		return {}
	var mid := percentile(hist,count,.5)
	var shade := 0
	for i in range(48,256):
		if absi(mid-i) > 18:
			shade += hist[i]
	return {"black":100.0*black/count,"spread":percentile(hist,count,.95)-percentile(hist,count,.05),
		"shade":100.0*shade/count}

static func patches(page: Image, boxes: Dictionary) -> Dictionary:
	var result := {}
	if not page or boxes.is_empty() or page.get_format() != Image.FORMAT_RGBA8 or not valid_regions(boxes,PATCHES):
		return result
	var data := page.get_data()
	for key in boxes:
		var rect := bounds(page.get_size(),boxes[key])
		if mini(rect.size.x,rect.size.y) < 16:
			continue
		var m := patch_stats(data,page.get_width(),rect)
		if m:
			result[key] = m
	return result

static func patch_feedback(key: String, m: Dictionary) -> String:
	if not m:
		return "Мало данных · проверьте рамку"
	match key:
		"hair":
			return "Тушь %.1f%% · %s" % [m.black,"проверьте блики" if m.black < 90 else "цельное пятно"]
		"cheek":
			return "Перепад %d/255 · %s" % [m.spread,"проверьте свет" if m.spread > 32 else "ровный тон"]
		"features":
			if m.black < .1 and m.shade < .5:
				return "Черты не видны · проверьте рамку"
			return "Полутона %.1f%% · %s" % [m.shade,"проверьте объём" if m.shade > 12 else "мало полутонов"]
	return ""

static func patch_warnings(stats: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	if stats.has("hair") and stats.hair.black < 90:
		lines.append("Проверьте, не дробят ли блики чёрную массу волос.")
	if stats.has("cheek") and stats.cheek.spread > 32:
		lines.append("Проверьте градиент или световую полосу на щеке.")
	if stats.has("features") and stats.features.shade > 12:
		lines.append("Проверьте лишнюю моделировку носа и губ.")
	return lines
