extends SceneTree

const P = preload("res://editor/pocherk.gd")
const CLI = preload("res://tools/pocherk.gd")
const Store = preload("res://storage.gd")

static func canvas() -> Image:
	var img:=Image.create_empty(320,256,false,Image.FORMAT_RGBA8)
	img.fill(Color("1d1d1d"))
	return img

static func stamp(img: Image, center: Vector2i, radius: int):
	for y in range(-radius,radius+1):
		for x in range(-radius,radius+1):
			if x*x+y*y <= radius*radius:
				img.set_pixelv(center+Vector2i(x,y),Color.WHITE if x<0 or y<0 else Color.DIM_GRAY)

static func sample() -> Dictionary:
	return {"version":1,"size":[320,256],"anchor":"Окно","base":[[80,80],[180,80]],"guides":[{"kind":"Окружение","piece":0,"points":[[105,155],[145,155]],"name":"Вывеска"}]}

func check_geometry():
	var dims := Vector2i(400,300)
	var jaw := [[100,150],[260,150]]
	var eyes := [[140,90],[220,90]]
	var moved := [[120,120],[280,120]]
	var translation := P.diagnostic(jaw,moved,eyes,[[160,60],[240,60]],dims,dims)
	assert(P.pair(translation.framing.offset_pct).is_equal_approx(Vector2(5,-10)))
	assert(is_zero_approx(translation.change) and not translation.size_resolved)
	assert(P.pair(translation.offset).length()<.001)
	var wider := P.diagnostic(jaw,jaw,eyes,[[130,90],[230,90]],dims,dims)
	assert(wider.framing.offset_pct==[0.0,0.0] and wider.size_resolved)
	assert(is_equal_approx(wider.change,25) and P.pair(wider.offset).length()<.001)
	var local := P.diagnostic(jaw,jaw,eyes,[[150,90],[230,90]],dims,dims)
	assert(not local.size_resolved and is_equal_approx(local.offset[0],6.25))
	assert(not P.independent(jaw,[[260,150],[100,150]]))
	var scaled := P.diagnostic(jaw,[[200,300],[520,300]],eyes,[[280,180],[440,180]],dims,dims*2)
	assert(scaled.framing.scale==1 and scaled.framing.offset_pct==[0.0,0.0] and not scaled.size_resolved)
	assert(P.framing(jaw,moved,dims,Vector2i(400,400)).is_empty())

# Hand measurements from the six-cell trial in docs/POCHERK_AUDIT.md.
# Similar eye spacing cannot identify a role. A smile changes mouth width.
func check_expression_sample():
	var dims := Vector2i(512,512)
	var face := [[183,254],[369,254]]
	var smile := [[179,249],[368,249]]
	var eyes := [[226,221],[329,214]]
	var same := P.diagnostic(face,smile,eyes,[[221,216],[324,209]],dims,dims)
	var other := P.diagnostic(face,[[172,249],[358,249]],eyes,[[218,203],[319,202]],dims,dims)
	var mouth := P.diagnostic(face,smile,[[261,318],[304,316]],[[253,310],[309,305]],dims,dims)
	assert(not same.size_resolved and not other.size_resolved)
	assert(mouth.size_resolved and absf(mouth.change-28.54)<0.01)

func _initialize():
	check_geometry()
	check_expression_sample()
	var map:=sample()
	var source:=canvas()
	stamp(source,Vector2i(125,155),20)
	assert(P.valid(map,source.get_size()))
	for bad in [null,{},[],[[],[]],[[0,0],[1,1]],[[0,0],[-100,10]],[[0,0],[INF,10]],[[0,NAN],[1,1]],[[0,0],[320,10]]]:
		assert(not P.segment(bad,source.get_size()))
	for bad in [{"version":10},{"guides":[]},{"guides":null},{"guides":[{},null]},{"anchor":"bad\nname"},{"guides":[map.guides[0],map.guides[0]]}]:
		var broken:=map.duplicate(true)
		broken.merge(bad,true)
		assert(not P.valid(broken,source.get_size()))
	var line:Array=map.guides[0].points
	var base:Array=map.base
	var target:=canvas()
	var anchor:=[[132,50],[252,50]]
	# Expected position after zoom and translation = (186,140).
	var predicted:=P.project(base,anchor,line)
	assert(P.midpoint(predicted)==Vector2(186,140))
	stamp(target,Vector2i(192,134),28)
	var original:=target.get_data()
	var candidate:=P.locate(source,target,base,anchor,line)
	assert(candidate.status=="suggested",str(candidate))
	assert(P.midpoint(candidate.points).distance_to(Vector2(192,134))<3)
	assert(abs(P.distance(candidate.points)-56)<5)
	assert(target.get_data()==original)
	assert(P.locate(source,target,base,anchor,line)==candidate)
	var rotated:=[[220,20],[220,170]]
	var expected:=P.project(base,rotated,line)
	assert(P.midpoint(expected)==Vector2(107.5,87.5))
	var m:=P.compare(base,rotated,line,expected)
	assert(is_zero_approx(m.change) and m.offset==[0.0,0.0])
	assert(P.locate(source,canvas(),base,base,line).status=="weak")
	assert(P.locate(canvas(),source,base,base,line).status=="texture")
	assert(P.locate(source,target,base,[[200,222],[300,222]],line).status=="outside")
	assert(P.locate(source,source,base,base,[[121,155],[128,155]]).status=="size")
	var transparent:=target.duplicate()
	transparent.fill(Color.TRANSPARENT)
	assert(not P.locate(source,transparent,base,anchor,line).has("points"))
	var twins:=canvas()
	stamp(twins,Vector2i(101,155),20)
	stamp(twins,Vector2i(149,155),20)
	var match_twins:=P.locate(source,twins,base,base,line)
	assert(match_twins.status=="ambiguous",str(match_twins))
	# A lone, far-away duplicate can still pass a round trip.
	var other:=canvas()
	stamp(other,Vector2i(152,155),20)
	var wide:=[[30,80],[270,80]]
	assert(P.round_trip(source,other,wide,wide,line).has("points"))
	var moved:=P.search(source,other,wide,wide,map.guides[0])
	assert(moved.status=="displaced" and not moved.has("points"))
	# On a long beam only the transverse edges give a unique dimension.
	var wall:=canvas()
	var changed:=canvas()
	wall.fill_rect(Rect2i(100,0,60,256),Color.WHITE)
	changed.fill_rect(Rect2i(104,0,66,256),Color.WHITE)
	var beam:={"kind":P.BAND,"name":"Стойка","points":[[100,160],[160,160]],"piece":0}
	var width:=P.search(wall,changed,base,base,beam)
	assert(width.status=="section",str(width))
	assert(abs(width.measurement.change-10)<2 and abs(width.measurement.offset[0]-7)<2)
	assert(P.search(wall,canvas(),base,base,beam).status=="weak")
	assert(P.search(canvas(),wall,base,base,beam).status=="texture")
	assert(P.section(wall,changed,base,base,[[1,30],[99,30]]).status=="outside")
	assert(P.section(wall,changed,base,base,[[90,30],[100,30]]).status=="size")
	var with_beam:=map.duplicate(true)
	with_beam.guides.append(beam)
	assert(P.valid(with_beam,wall.get_size()))
	var note:=P.reference_note(with_beam,"Фасад",[1])
	assert(note.contains("Стойка") and not note.contains("Вывеска"))
	var dir:="user://pocherk-"+str(Time.get_ticks_usec())
	assert(DirAccess.make_dir_absolute(dir)==OK)
	var a:=dir+"/a.png"
	var b:=dir+"/b.png"
	var f:=dir+"/map.json"
	assert(source.save_png(a)==OK and target.save_png(b)==OK)
	assert(Store.write(f,{"map":map,"sha256":FileAccess.get_sha256(a)}))
	var args:=PackedStringArray([f,a,b,"132","50","252","50"])
	var reply:=CLI.run(args)
	assert(reply.results[0].kind=="Окружение" and reply.results[0].points==candidate.points)
	args[1]=b
	assert(CLI.run(args).has("error"))
	args[1]=a
	args[3]="invalid"
	assert(CLI.run(args).has("error"))
	for file in [a,b,f,dir]:
		assert(DirAccess.remove_absolute(file)==OK)
	print("PASS pocherk core")
	quit()
