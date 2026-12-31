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
		if pixels[p+3] < 224:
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
static func hints(m: Dictionary, a: Dictionary, b: Dictionary, exposure := 0) -> PackedStringArray:
	var lines := PackedStringArray()
	if not m or not a or not b:
		return PackedStringArray(["Мало данных для сравнения. Проверьте вручную."])
	if m.color > maxf(a.color,b.color)+2 or m.chroma > maxf(a.chroma,b.chroma)+7:
		lines.append("Проверьте цветной оттенок бумаги и теней.")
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
