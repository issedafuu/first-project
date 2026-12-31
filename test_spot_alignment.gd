extends SceneTree

const Spots = preload("res://editor/spot_alignment.gd")
const ZONE = [[60,60],[140,60],[140,140],[60,140]]
const PAIR = [Vector2i(79,79),Vector2i(98,109)]

func paper(tone := 0.95) -> Image:
	var image := Image.create_empty(320,250,false,Image.FORMAT_RGBA8)
	image.fill(Color(tone,tone,tone))
	return image

func draw(image: Image, move: Vector2i, points := PAIR):
	for p in points:
		for y in range(-4,5):
			for x in range(-4,5):
				if x*x+y*y <= 16:
					image.set_pixelv(p+move+Vector2i(x,y),Color("202020"))

func _initialize():
	var source := paper()
	draw(source,Vector2i.ZERO)
	var target := paper(0.65)
	draw(target,Vector2i(-29,2))
	target.fill_rect(Rect2i(45,50,82,2),Color.BLACK)
	var before := target.get_data()
	var result := Spots.match(source,ZONE,target,ZONE)
	assert(result.count == 2 and result.shift == Vector2(-29,2))
	assert(result.quad == [[31,62],[111,62],[111,142],[31,142]])
	assert(target.get_data() == before and ZONE[0] == [60,60])
	# Never use one isolated dot, a reflection or a repeat as evidence.
	var single := paper()
	draw(single,Vector2i.ZERO,[PAIR[0]])
	assert(Spots.match(source,ZONE,single,ZONE).is_empty())
	assert(Spots.match(single,ZONE,target,ZONE).is_empty())
	var flipped := paper()
	draw(flipped,Vector2i.ZERO,[Vector2i(121,79),Vector2i(102,109)])
	assert(Spots.match(source,ZONE,flipped,ZONE).is_empty())
	draw(target,Vector2i(17,0))
	assert(Spots.match(source,ZONE,target,ZONE).is_empty())
	var far := paper()
	draw(far,Vector2i(54,0))
	assert(Spots.match(source,ZONE,far,ZONE).is_empty())
	var partial := source.duplicate() as Image
	partial.set_pixel(78,75,Color.TRANSPARENT)
	assert(Spots.match(source,ZONE,partial,ZONE).is_empty())
	assert(Spots.match(partial,ZONE,source,ZONE).is_empty())
	assert(Spots.match(source,ZONE,source,[]).is_empty())
	assert(Spots.match(source,ZONE,source,[[3,3],[301,3],[301,168],[3,168]]).is_empty())
	var group := source.duplicate() as Image
	draw(group,Vector2i.ZERO,[Vector2i(118,86)])
	assert(Spots.match(group,ZONE,group,ZONE).count == 3)
	assert(Spots.match(group,ZONE,source,ZONE).is_empty())
	print("PASS spot alignment")
	quit()
