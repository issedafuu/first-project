extends SceneTree

const P = preload("res://editor/pocherk.gd")
const Session = preload("res://editor/pocherk_session.gd")
const CLI = preload("res://tools/pocherk.gd")
const Store = preload("res://storage.gd")
const Lab = preload("res://tools/pocherk_lab.tscn")
const CoreTest = preload("res://test_pocherk.gd")
const SIZE := Vector2i(320,256)
const BASE := [[75,75],[180,75]]
const POINTS := [[155,135],[195,135]]
const LINE := {"name":"Значок","kind":"Вещь","piece":0,"points":POINTS,"frame":0}
const REGION := [[45,40],[205,40],[205,195],[45,195]]
const BODY_REGION := [[40,100],[290,100],[290,245],[40,245]]

func _initialize():
	call_deferred("run")

func geometry_checks():
	assert(P.valid_region(REGION,SIZE))
	var opposite:=REGION.duplicate(true)
	opposite.reverse()
	assert(P.valid_region(opposite,SIZE))
	assert(P.region_contains(REGION,Vector2(45,40)))
	assert(P.region_contains(REGION,Vector2(180,135)))
	assert(not P.region_contains(REGION,Vector2(206,135)))
	assert(P.region_contains([],Vector2(250,220)))
	assert(P.region_segment(REGION,BASE))
	assert(not P.region_segment(REGION,[[180,135],[215,135]]))
	for bad in [[],[[1,1],[10,10]],[[10,10],[20,20],[30,30]],[[0,0],[100,0],[30,30],[100,100],[0,100]],
		[[10,10],[100,100],[100,10],[10,100]],[[10,10],[100,10],[100,100],[10,100],[10,10]],
		[[10,10],[320,10],[10,100]],[[10,10],[90,NAN],[50,100]],[[10,10],[90,INF],[50,100]],[[10,10],["90",10],[50,100]]]:
		assert(not P.valid_region(bad,SIZE),str(bad))

func search_checks() -> Array:
	var original:=CoreTest.canvas()
	CoreTest.stamp(original,Vector2i(175,135),20)
	var foreign:=CoreTest.canvas()
	CoreTest.stamp(foreign,Vector2i(190,135),20)
	var baseline:=P.search(original,foreign,BASE,BASE,LINE)
	assert(baseline.has("points") and P.midpoint(baseline.points).distance_to(Vector2(190,135))<=3.0,str(baseline))
	assert(P.search(original,foreign,BASE,BASE,LINE,[])==baseline)
	# The foreign stamp's centre remains inside the polygon, but its texture
	# footprint crosses the right edge. A centre-only mask would still accept it.
	assert(P.region_contains(REGION,Vector2(190,135)))
	var blocked:=P.search(original,foreign,BASE,BASE,LINE,REGION)
	assert(not blocked.has("points"),str(blocked))
	var target:=CoreTest.canvas()
	CoreTest.stamp(target,Vector2i(175,135),20)
	target.set_pixel(310,250,Color.WHITE)
	var allowed:=P.search(original,target,BASE,BASE,LINE,REGION)
	assert(allowed.has("points") and P.midpoint(allowed.points).distance_to(Vector2(175,135))<=3.0,str(allowed))
	assert(P.search(original,target,BASE,BASE,LINE,[[190,40],[280,40],[280,200],[190,200]]).status=="outside_owner")
	assert(P.search(original,target,BASE,BASE,LINE,[[1,1],[2,2],[3,3]]).status=="outside_owner")
	var wall:=CoreTest.canvas()
	var changed:=CoreTest.canvas()
	wall.fill_rect(Rect2i(100,0,60,256),Color.WHITE)
	changed.fill_rect(Rect2i(104,0,66,256),Color.WHITE)
	var beam:={"kind":P.BAND,"name":"Стойка","points":[[100,160],[160,160]],"piece":0}
	assert(P.search(wall,changed,BASE,BASE,beam).status=="section")
	assert(P.search(wall,changed,BASE,BASE,beam,REGION).status=="section")
	# Both section endpoints are inside; some edge-profile samples are not.
	var narrow:=[[70,40],[182,40],[182,165],[70,165]]
	assert(P.region_segment(narrow,beam.points))
	assert(P.search(wall,changed,BASE,BASE,beam,narrow).status=="outside_owner")
	return [original,target,foreign]

func session_checks(map:Dictionary):
	var source:="a".repeat(64)
	var target:="b".repeat(64)
	var pairs:={0:BASE,1:[[70,150],[240,150]]}
	var records:={0:{"status":"manual","points":POINTS},1:{"status":"occluded"}}
	var regions:={0:REGION,1:BODY_REGION}
	var old:=Session.pack(map,source,target,pairs,records)
	assert(old.size()==7 and not old.has("regions"))
	assert(Session.unpack(old,map,source,target,SIZE))
	var saved:=Session.pack(map,source,target,pairs,records,regions)
	assert(saved.regions["Глаза"]==REGION and saved.regions["Корпус"]==BODY_REGION)
	var unpacked:=Session.unpack(saved,map,source,target,SIZE)
	assert(unpacked.regions==regions and unpacked.records==records)
	assert(not Session.unpack(saved,map,target,source,SIZE))
	for change in [{"Глаза":[[0,0],[10,10],[20,20]]},{"Другая опора":REGION},{"Глаза":[[40,40],[160,40],[160,200],[40,200]]}]:
		var invalid:=saved.duplicate(true)
		invalid.regions=change
		assert(not Session.unpack(invalid,map,source,target,SIZE),str(change))
	var wrong_manual:=saved.duplicate(true)
	wrong_manual.manual["Значок"]=[[175,135],[210,135]]
	assert(not Session.unpack(wrong_manual,map,source,target,SIZE))

func click(view, point:Vector2):
	var event:=InputEventMouseButton.new()
	event.position=view.placement()*point
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=true
	view._gui_input(event)
	event.pressed=false
	view._gui_input(event)

func run():
	geometry_checks()
	var pictures:=search_checks()
	var second:={"name":"Корпус","kind":"Фигура","piece":0,"points":[[100,190],[210,190]],"frame":1}
	var map:={"version":2,"size":[320,256],"frames":[{"anchor":"Глаза","base":BASE},{"anchor":"Корпус","base":[[70,150],[240,150]]}],"guides":[LINE,second]}
	assert(P.valid(map,SIZE))
	session_checks(map)
	var temp:="user://pocherk-owner-"+str(Time.get_ticks_usec())
	assert(DirAccess.make_dir_absolute(temp)==OK)
	var panel=Lab.instantiate()
	root.add_child(panel)
	await process_frame
	for i in 2:
		var path:=temp+"/"+str(i)+".png"
		assert(pictures[i].save_png(path)==OK and panel.open_image(path,i))
	assert(panel.set_map("Проверка владельца",map))
	var map_path:=temp+"/map.json"
	panel.write_map(map_path)
	var foreign_path:=temp+"/foreign.png"
	assert(pictures[2].save_png(foreign_path)==OK)
	var scan_session:=temp+"/scan.json"
	assert(Store.write(scan_session,Session.pack(map,FileAccess.get_sha256(temp+"/0.png"),FileAccess.get_sha256(foreign_path),{0:BASE},{},{0:REGION})))
	var report:=CLI.run(PackedStringArray([map_path,temp+"/0.png",foreign_path,scan_session]))
	assert(report.owner_regions.has("Глаза") and not report.results[0].has("points"),str(report))
	var review=panel.compare_pair()
	await process_frame
	await process_frame
	assert(review.size.x<=1070 and review.size.y<=590)
	assert(review.regions.is_empty())
	# Capture real GUI polygon separately from ordinary landmark marks.
	review.begin_region()
	for pos in REGION:
		click(review.right,Vector2(pos[0],pos[1]))
	assert(review.right.owner_draft.size()==4 and review.right.marks.is_empty())
	review.apply_region()
	assert(review.regions.has(0))
	for pos in BASE:
		click(review.right,Vector2(pos[0],pos[1]))
	assert(review.pairs.has(0))
	await review.scan_all()
	assert(review.records[0].has("points"))
	review.manual()
	click(review.right,Vector2(155,135))
	click(review.right,Vector2(215,135))
	assert(not review.records.has(0) or review.records[0].status!="manual")
	review.manual()
	click(review.right,Vector2(155,135))
	click(review.right,Vector2(195,135))
	assert(review.records[0].status=="manual")
	review.select_group(1)
	review.begin_region()
	for pos in BODY_REGION:
		click(review.right,Vector2(pos[0],pos[1]))
	review.apply_region()
	assert(review.regions.size()==2)
	for pos in map.frames[1].base:
		click(review.right,Vector2(pos[0],pos[1]))
	review.toggle_hidden()
	var path:=temp+"/owner.json"
	review.save_session(path)
	assert(Store.read(path).regions.size()==2)
	review.clear_region()
	assert(review.regions.size()==1)
	review.load_session(path)
	assert(review.regions.size()==2 and review.records[0].status=="manual" and review.records[1].status=="occluded")
	review.select_group(0)
	review.begin_region()
	click(review.right,Vector2(10,10))
	review.cancel_region()
	assert(review.regions.size()==2 and review.records[0].status=="manual")
	review.clear_region()
	assert(not review.regions.has(0) and not review.records.has(0) and review.records[1].status=="occluded")
	review.hide()
	panel.queue_free()
	await process_frame
	await process_frame
	for f in DirAccess.get_files_at(temp):
		assert(DirAccess.remove_absolute(temp.path_join(f))==OK)
	assert(DirAccess.remove_absolute(temp)==OK)
	print("PASS pocherk owner")
	quit()
