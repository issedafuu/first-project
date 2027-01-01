extends SceneTree

const Lab = preload("res://tools/pocherk_lab.tscn")
const P = preload("res://editor/pocherk.gd")
const Store = preload("res://storage.gd")
const Session = preload("res://editor/pocherk_session.gd")
const CLI = preload("res://tools/pocherk.gd")
const CoreTest = preload("res://test_pocherk.gd")

func _initialize():
	call_deferred("run")

func map_checks(map:Dictionary):
	var size:=Vector2i(320,256)
	assert(P.valid(map,size))
	assert(P.frame_for(map,map.guides[1]).anchor=="Воротник")
	var text:=P.reference_note(map,"Герой",[1])
	assert(text.contains("Воротник") and text.contains("Зажим ≈ 0.250") and not text.contains("Глаза"))
	for bad in [-1,0,0.5,2,"1",INF,null]:
		var broken:=map.duplicate(true)
		broken.guides[1].frame=bad
		assert(not P.valid(broken,size))
	var dup:=map.duplicate(true)
	dup.frames[0].anchor="воротник"
	assert(not P.valid(dup,size))
	dup=map.duplicate(true)
	dup.frames[0].base[1]=[321,10]
	assert(not P.valid(dup,size))
	dup=map.duplicate(true)
	dup.guides[0].erase("frame")
	assert(not P.valid(dup,size))
	var m:=P.compare([[0,0],[100,0]],[[0,0],[100,0]],[[0,0],[30,0]],[[0,0],[31,0]])
	assert(m.change>3 and m.range_1px[0]<0 and m.range_1px[1]>0)
	m=P.compare([[0,0],[100,0]],[[0,0],[100,0]],[[0,0],[30,0]],[[0,0],[42,0]])
	assert(m.range_1px[0]>0)

func check_session(path:String,map:Dictionary):
	var data:Dictionary=Store.read(path)
	var size:=Vector2i(320,256)
	var sha:String=data.source
	var target:String=data.target
	assert(Session.unpack(data,map,sha,target,size))
	assert(not Session.unpack(data,map,sha,sha,size))
	assert(not Session.unpack(data,map,target,target,size))
	var other:=map.duplicate(true)
	other.frames[0].base[0][0]+=1.0
	assert(not Session.unpack(data,other,sha,target,size))
	for changes in [{"approved":true},{"skip":["Бровь","Бровь"]},{"skip":["Зажим"]},{"skip":["Другое"]},
			{"anchors":{}},{"anchors":{"Воротник":[[40,50],[40,50]]}},{"manual":{"Зажим":[[300,120],[330,120]]}}]:
		var bad:=data.duplicate(true)
		bad.merge(changes,true)
		assert(not Session.unpack(bad,map,sha,target,size))

func run():
	var temp:="user://pocherk-frames-"+str(Time.get_ticks_usec())
	assert(DirAccess.make_dir_absolute(temp)==OK)
	var panel=Lab.instantiate()
	root.add_child(panel)
	await process_frame
	var src:=temp+"/0.png"
	var dst:=temp+"/1.png"
	for i in 2:
		var img:=CoreTest.canvas()
		CoreTest.stamp(img,Vector2i(125+8*i,155),20)
		CoreTest.stamp(img,Vector2i(95,42),10)
		var path:=src if i==0 else dst
		assert(img.save_png(path)==OK and panel.open_image(path,i))
	var dialog=panel.create_map()
	await process_frame
	dialog.title_box.text="Две опоры"
	dialog.anchor.text="Убрать"
	dialog.name_box.text="Лишняя мера"
	dialog.canvas.marks=[[90,80],[190,80],[90,30],[160,30]]
	dialog.add_line()
	dialog.new_group()
	dialog.anchor.text="Глаза"
	dialog.name_box.text="Бровь"
	dialog.canvas.marks=[[70.125,70],[145,70],[85,42],[105,42]]
	dialog.add_line()
	dialog.new_group()
	dialog.kind.select(2)
	dialog.anchor.text="Воротник"
	dialog.name_box.text="Предмет"
	dialog.canvas.marks=[[60,110],[220,110],[105,155],[145,155]]
	dialog.add_line()
	dialog.show_line(0)
	dialog.remove_line()
	assert(dialog.lines[1].frame==1 and dialog.lines[0].frame==0)
	dialog.show_line(1)
	dialog.name_box.text="Зажим"
	dialog.commit()
	assert(not panel.active and dialog.visible)
	dialog.add_line()
	dialog.commit()
	await process_frame
	var map:Dictionary=panel.active.map
	map_checks(map)
	var f:=temp+"/map.json"
	panel.write_map(f)
	var d=panel.compare_pair()
	await process_frame
	await process_frame
	assert(d.size.x<=1070 and d.size.y<=590)
	d.toggle_hidden()
	d.select_group(1)
	d.right.marks=[[68,110],[228,110]]
	d.marked()
	await d.scan_all()
	assert(d.records[0].status=="occluded" and d.records[1].status=="suggested")
	assert(d.records[1].has("return_px"))
	var path:=temp+"/check.json"
	d.save_session(path)
	assert(Store.read(path).manual.is_empty())
	d.load_session(path)
	assert(not d.records.has(1) and not d.pairs.has(0))
	d.right.marks.append_array([[113,155],[153,155]])
	d.marked()
	d.save_session(temp+"/manual")
	var manual:=temp+"/manual.json"
	assert(d.measurement(1).change==0 and d.report().contains("±1"))
	assert(d.report().contains("Центр опоры в кадре") and d.report().contains("центр относительно опоры"))
	check_session(manual,map)
	d.clear_anchors()
	d.load_session(manual)
	assert(d.records[1].status=="manual")
	var args:=PackedStringArray([f,src,dst,"70.125","70","145","70"])
	assert(CLI.run(args).has("error"))
	args.append_array(PackedStringArray(["68","110","228","110"]))
	var results:Array=CLI.run(args).results
	assert(results[1].anchor=="Воротник" and results[1].status=="suggested")
	args=PackedStringArray([f,src,dst,manual])
	results=CLI.run(args).results
	assert(results[0].status=="occluded" and not results[0].has("points"))
	assert(results[1].status=="manual" and results[1].measurement.change==0)
	d.select_group(0)
	d.toggle_hidden()
	d.save_session(temp+"/partial")
	args[3]=temp+"/partial.json"
	assert(CLI.run(args).results[0].status=="anchors")
	d.select_group(1)
	d.manual()
	d.scan_all()
	await process_frame
	d.load_session(manual)
	await d.scan_all()
	var end:=Time.get_ticks_msec()+5000
	while d.worker.is_started() and Time.get_ticks_msec()<end:
		await process_frame
	assert(d.records[1].status=="manual" and not d.worker.is_started())
	d.manual()
	d.scan_all()
	await process_frame
	d.hide()
	await process_frame
	panel.queue_free()
	await process_frame
	await process_frame
	for file in DirAccess.get_files_at(temp):
		assert(DirAccess.remove_absolute(temp.path_join(file))==OK)
	assert(DirAccess.remove_absolute(temp)==OK)
	print("PASS pocherk frames")
	quit()
