extends SceneTree

const MarkPatch = preload("res://editor/mark_patch.gd")

func _initialize():
	var patch := {"version":1,"ref":{"file":"source.png","view":"Анфас"},"label":"mole","size":[120,96],"source":[40,40],"target":[62,40],"donor":[84,40],"radius":6,"quad":[[15,18],[105,18],[105,80],[15,80]]}
	assert(MarkPatch.valid_patch(patch))
	var image := Image.create_empty(120,96,false,Image.FORMAT_RGBA8)
	# Deterministic contrasting texture across the skin. A compact mark is
	# entirely inside the source's full-opacity core.
	for y in image.get_height():
		for x in image.get_width():
			var v := 0.66+0.12*float((x*7+y*13)%17)/16
			image.set_pixel(x,y,Color(v,v,v,1))
	for y in range(38,43):
		for x in range(38,43):
			if Vector2(x,y).distance_to(Vector2(40,40)) <= 2.0:
				image.set_pixel(x,y,Color(0.1,0.1,0.1,1))
	image.set_pixel(45,40,Color(0.45,0.45,0.45,1))
	image.set_pixel(67,40,Color(0.8,0.8,0.8,1))
	var original := image.get_data()
	var output := MarkPatch.render(image,patch)
	assert(output != null and output.get_size() == image.get_size())
	assert(image.get_data() == original)
	assert(output.get_pixel(40,40) == image.get_pixel(84,40))
	assert(output.get_pixel(62,40) == image.get_pixel(40,40))
	assert(output.get_pixel(84,40) == image.get_pixel(84,40))
	for y in image.get_height():
		for x in image.get_width():
			var p := Vector2(x,y)
			if p.distance_to(Vector2(40,40)) >= 6 and p.distance_to(Vector2(62,40)) >= 6:
				assert(output.get_pixel(x,y) == image.get_pixel(x,y))
	# A partial blend at radius 5 is neither hard clone nor original.
	var feather := output.get_pixel(67,40).r
	var src := image.get_pixel(45,40).r
	var dst := image.get_pixel(67,40).r
	assert(feather > minf(src,dst) and feather < maxf(src,dst))
	assert(MarkPatch.render(image,patch).get_data() == output.get_data())
	assert(MarkPatch.render(image,JSON.parse_string(JSON.stringify(patch))).get_data() == output.get_data())
	# JPEG-like RGB8 input is decoded appearance, caller format/bytes unchanged.
	var rgb: Image = image.duplicate()
	rgb.convert(Image.FORMAT_RGB8)
	var before := rgb.get_data()
	assert(MarkPatch.render(rgb,patch).get_data() == output.get_data())
	assert(rgb.get_format() == Image.FORMAT_RGB8 and rgb.get_data() == before)
	var blank := Image.create_empty(120,96,false,Image.FORMAT_RGBA8)
	blank.fill(Color(0.75,0.75,0.75,1))
	assert(MarkPatch.render(blank,patch) == null)
	# Transparent sampling and mismatched local ring tone both fail closed.
	var bad_alpha: Image = image.duplicate()
	bad_alpha.set_pixel(84,40,Color(0.75,0.75,0.75,0.5))
	assert(MarkPatch.render(bad_alpha,patch) == null)
	var bad_tone: Image = image.duplicate()
	bad_tone.fill_rect(Rect2i(55,33,15,15),Color(0.1,0.1,0.1,1))
	assert(MarkPatch.render(bad_tone,patch) == null)
	assert(MarkPatch.render(null,patch) == null)
	assert(MarkPatch.render(Image.create_empty(100,96,false,Image.FORMAT_RGBA8),patch) == null)
	var bad: Dictionary
	for key in patch:
		bad = patch.duplicate(true)
		bad.erase(key)
		assert(not MarkPatch.valid_patch(bad))
	bad = patch.duplicate(true)
	bad.extra = "unknown"
	assert(not MarkPatch.valid_patch(bad))
	for invalid in [true,null,2,33,4.5,NAN,INF]:
		bad = patch.duplicate(true)
		bad.radius = invalid
		assert(not MarkPatch.valid_patch(bad))
	for invalid in [[40,40],[50,40],[54,40],[40.5,40],[40,NAN],[0,40],[99,40],[105,40],[62,84]]:
		bad = patch.duplicate(true)
		bad.target = invalid
		# [54,40] is exactly tangent to the 2px margin, but must be
		# allowed (distance 14); no overlapping discs.
		if invalid == [54,40]:
			assert(MarkPatch.valid_patch(bad))
		else:
			assert(not MarkPatch.valid_patch(bad))
	bad = patch.duplicate(true)
	bad.donor = [102,40]
	assert(not MarkPatch.valid_patch(bad))
	bad = patch.duplicate(true)
	bad.target = [40,89]
	assert(not MarkPatch.valid_patch(bad))
	bad = patch.duplicate(true)
	bad.quad.reverse()
	assert(not MarkPatch.valid_patch(bad))
	bad = patch.duplicate(true)
	bad.quad[1] = [41,20]
	assert(not MarkPatch.valid_patch(bad))
	bad = patch.duplicate(true)
	bad.quad = [[35,33],[105,18],[105,80],[35,80]]
	assert(not MarkPatch.valid_patch(bad))
	bad = patch.duplicate(true)
	bad.size = [120,96.5]
	assert(not MarkPatch.valid_patch(bad))
	bad = patch.duplicate(true)
	bad.label = "mole\nfoo"
	assert(not MarkPatch.valid_patch(bad))
	print("PASS mark patch bounded local clone")
	quit()
