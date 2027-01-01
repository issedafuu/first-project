extends SceneTree

const P = preload("res://editor/pocherk.gd")
const Portable = preload("res://editor/pocherk_portable.gd")
const Session = preload("res://editor/pocherk_session.gd")
const CLI = preload("res://tools/pocherk.gd")
const Lab = preload("res://tools/pocherk_lab.tscn")
const Review = preload("res://editor/pocherk_review.gd")
const Store = preload("res://storage.gd")
const SIZE := Vector2i(320,256)
const BASE := [[75,75],[180,75]]
const POINTS := [[150,135],[190,135]]
const TORSO := [[80,190],[210,190]]
const PAIRS := {0:BASE,1:TORSO}
const ANGLE := {"kind":"reference","yaw":25}

class TestBook extends RefCounted:
	var folder: String
	func intact(file: String) -> bool:
		return FileAccess.get_sha256(folder.path_join(file))==file.get_basename()
	func find(_key):
		return {}

class SignedHost extends "res://tools/pocherk_lab.gd":
	var book := TestBook.new()
	var notes := TextEdit.new()
	var candidate: Dictionary
	func label_for(_look) -> String:
		return "Герой"
	func current_result() -> Dictionary:
		return candidate
	func _ready():
		add_child(notes)
		add_child(summary)
		add_child(info)
		notes.hide()

func _initialize():
	call_deferred("run")

func map_data() -> Dictionary:
	var guides := []
	for i in 4:
		guides.append({"name":"Мера "+str(i),"kind":"Фигура" if i==3 else "Лицо","piece":0,"points":POINTS,"frame":1 if i==3 else 0})
	return {"version":2,"size":[320,256],"frames":[{"anchor":"Опора лица","base":BASE},{"anchor":"Опора фигуры","base":TORSO}],"guides":guides}

func envelope_checks(map:Dictionary):
	var src := "a".repeat(64)
	var dst := "b".repeat(64)
	var legacy := Portable.pack(map,src)
	assert(legacy=={"sha256":src,"map":map})
	assert(Portable.unpack(legacy,src,SIZE).angle.is_empty())
	var old_example := legacy.duplicate(true)
	old_example.target=dst
	old_example.anchors=BASE
	assert(Portable.unpack(old_example,src,SIZE).angle.is_empty())
	assert(Portable.pack(map,src,{"kind":"unknown","requested":65})==legacy)
	var signed := Portable.pack(map,src,{"kind":"observed","yaw":25.25,"requested":-65},"Карта")
	assert(signed.size()==4 and signed.source_angle.size()==3 and not signed.source_angle.has("requested"))
	var restored := Portable.unpack(JSON.parse_string(JSON.stringify(signed)),src,SIZE)
	assert(restored.angle=={"kind":"observed","yaw":25.25} and restored.title=="Карта")
	assert(not Portable.unpack(signed,dst,SIZE))
	for key in ["kind","yaw","binding"]:
		var bad := signed.duplicate(true)
		bad.source_angle.erase(key)
		assert(not Portable.unpack(bad,src,SIZE),key)
	for yaw in [true,false,"25",null,90.01,-90.01,NAN,INF,[],{}]:
		var bad := signed.duplicate(true)
		bad.source_angle.yaw=yaw
		assert(not Portable.unpack(bad,src,SIZE),str(yaw))
	for value in [true,{},[],null,"25"]:
		var bad := signed.duplicate(true)
		bad.source_angle=value
		assert(not Portable.unpack(bad,src,SIZE))
	var bad:=signed.duplicate(true)
	bad.source_angle.kind="requested"
	assert(not Portable.unpack(bad,src,SIZE))
	bad=signed.duplicate(true)
	bad.source_angle.requested=25.25
	assert(not Portable.unpack(bad,src,SIZE))
	bad=signed.duplicate(true)
	bad.source_angle.yaw=26
	assert(not Portable.unpack(bad,src,SIZE))
	bad=signed.duplicate(true)
	bad.map.guides[0].name="Иная мера"
	assert(not Portable.unpack(bad,src,SIZE))
	bad=signed.duplicate(true)
	bad.sha256=dst
	assert(not Portable.unpack(bad,dst,SIZE))
	for yaw in [-90,0,90,25.25]:
		var data:=Portable.pack(map,src,{"kind":"reference","yaw":yaw})
		assert(Portable.unpack(JSON.parse_string(JSON.stringify(data)),src,SIZE).angle.yaw==yaw)
	assert(Portable.compatibility(25,35)=="compatible")
	assert(Portable.compatibility(25,40)=="compatible")
	assert(Portable.compatibility(25,40.01)=="incompatible")
	assert(Portable.compatibility(25,-65)=="incompatible")
	assert(Portable.compatibility(25,65)=="incompatible")
	assert(Portable.compatibility(null,25)=="unverified")
	assert(Portable.compatibility(25,null)=="unverified")
	assert(Portable.compatibility(0,-10)=="compatible")
	assert(Portable.compatibility(5,-5)=="incompatible")

func sample(path: String, delta: int):
	var image := Image.create_empty(SIZE.x,SIZE.y,false,Image.FORMAT_RGBA8)
	image.fill(Color.BLACK)
	image.fill_rect(Rect2i(150+delta,115,40,40),Color.WHITE)
	assert(image.save_png(path)==OK)

func cli_report(map:Dictionary,temp:String,map_path:String,yaw,records:Dictionary) -> Dictionary:
	var src := temp+"/0.png"
	var dst := temp+"/1.png"
	var path := temp+"/cli.json"
	assert(Store.write(path,Session.pack(map,FileAccess.get_sha256(src),FileAccess.get_sha256(dst),PAIRS,records,{},yaw)))
	return CLI.run(PackedStringArray([map_path,src,dst,path]))

func cli_checks(map:Dictionary,temp:String):
	var src := FileAccess.get_sha256(temp+"/0.png")
	var signed := temp+"/signed-map.json"
	assert(Store.write(signed,Portable.pack(map,src,ANGLE)))
	var records := {0:{"status":"manual","points":POINTS},1:{"status":"expected_missing"},2:{"status":"occluded"},3:{"status":"manual","points":POINTS}}
	var rep := cli_report(map,temp,signed,35,records)
	assert(not rep.has("error") and rep.angle_compatibility=="compatible",str(rep))
	assert(rep.results[0].has("measurement") and rep.results[1].has("advice") and rep.results[3].has("measurement"))
	for yaw in [-65,65]:
		rep=cli_report(map,temp,signed,yaw,records)
		assert(not rep.has("error") and rep.angle_compatibility=="incompatible",str(rep))
		assert(rep.results[0].status=="incompatible_angle")
		assert(rep.results[1].status=="expected_missing" and rep.results[1].observation=="manual")
		assert(rep.results[2].status=="occluded" and rep.results[2].observation=="manual")
		for i in 3:
			assert(not rep.results[i].has("measurement") and not rep.results[i].has("points") and not rep.results[i].has("advice"),str(rep.results[i]))
		assert(rep.results[3].has("measurement"))
		rep=cli_report(map,temp,signed,yaw,{3:records[3]})
		for i in 3:
			assert(rep.results[i].status=="incompatible_angle" and not rep.results[i].has("points"))
	rep=cli_report(map,temp,signed,null,records)
	assert(rep.angle_compatibility.contains("unverified") and rep.results[0].has("measurement"))
	var legacy := temp+"/legacy-map.json"
	assert(Store.write(legacy,Portable.pack(map,src)))
	rep=cli_report(map,temp,legacy,-65,records)
	assert(rep.angle_compatibility.contains("unverified") and rep.results[0].has("measurement"))
	var bad := Portable.pack(map,src,ANGLE)
	bad.source_angle.yaw=-65
	assert(Store.write(signed,bad))
	assert(cli_report(map,temp,signed,-65,records).has("error"))
	assert(Store.write(signed,Portable.pack(map,src,ANGLE)))

func signed_ui(map:Dictionary,temp:String):
	var host := SignedHost.new()
	host.book.folder=temp
	var source_hash:=FileAccess.get_sha256(temp+"/0.png")
	var target_hash:=FileAccess.get_sha256(temp+"/1.png")
	var source_file:=source_hash+".png"
	var target_file:=target_hash+".png"
	assert(DirAccess.copy_absolute(temp+"/0.png",temp+"/"+source_file)==OK)
	assert(DirAccess.copy_absolute(temp+"/1.png",temp+"/"+target_file)==OK)
	host.candidate={"id":"candidate","file":target_file,"state":"pending"}
	root.add_child(host)
	var entry:={"id":"123456789","title":"Подписанная карта","source":"","key":"hero","file":source_file,"map":map,"angle":{"kind":"observed","yaw":25,"requested":-65}}
	var role:={"key":"hero","view_yaw":-65}
	var review:=Review.new(host,role,1,host.candidate,Image.load_from_file(temp+"/"+target_file),[entry])
	host.add_child(review)
	review.popup_centered(Vector2i(980,540))
	await process_frame
	await process_frame
	assert(review.observed_yaw()==null and review.active(0))
	var records := {0:{"status":"manual","points":POINTS},1:{"status":"expected_missing"},2:{"status":"occluded"},3:{"status":"manual","points":POINTS}}
	var check:=temp+"/studio-check.json"
	for yaw in [35,-65,65]:
		assert(Store.write(check,Session.pack(map,source_hash,target_hash,PAIRS,records,{},yaw)))
		review.load_session(check)
		assert(review.active(0)==(yaw==35) and review.active(3))
		assert(not review.measurement(3).is_empty())
		assert(review.measurement(0).is_empty()==(yaw!=35))
		review.show_line(1)
		assert(review.records[1].status=="expected_missing" and review.add_note.disabled==(yaw!=35))
		assert(review.records[2].status=="occluded")
		var before:=host.notes.text
		if yaw!=35:
			review.correction()
			assert(host.notes.text==before)
	review.export_map(temp)
	var exported := temp+"/Pocherk-123456789.json"
	var packed=Store.read(exported)
	assert(Portable.unpack(packed,source_hash,SIZE).angle.kind=="observed" and Portable.unpack(packed,source_hash,SIZE).angle.yaw==25)
	assert(not packed.source_angle.has("requested"))
	review.hide()
	host.queue_free()
	await process_frame
	await process_frame

func lab_checks(map:Dictionary,temp:String):
	var panel=Lab.instantiate()
	root.add_child(panel)
	await process_frame
	assert(panel.open_image(temp+"/0.png",0) and panel.open_image(temp+"/1.png",1))
	panel.read_map(temp+"/Pocherk-123456789.json")
	assert(panel.active.angle.kind=="observed" and panel.active.angle.yaw==25)
	var path:=temp+"/roundtrip.json"
	panel.write_map(path)
	assert(Portable.unpack(Store.read(path),panel.source_hash,SIZE).angle==panel.active.angle)
	panel.read_map(path)
	var prompt=panel.prompt_dialog()
	await process_frame
	var prompt_text: TextEdit
	var rows: ItemList
	for node in prompt.get_child(0).get_children():
		if node is TextEdit:
			prompt_text=node
		elif node is ItemList:
			rows=node
	assert(prompt_text and rows)
	assert(prompt_text.text.contains("+25") and prompt_text.text.contains("меры лица только при близком видимом ракурсе"))
	assert(not prompt_text.text.contains("-65"))
	for i in 3:
		rows.deselect(i)
	rows.multi_selected.emit(0,false)
	assert(not prompt_text.text.contains("+25"))
	prompt.hide()
	await process_frame
	var review=panel.compare_pair()
	await process_frame
	await process_frame
	assert(review.active(0) and review.observed_yaw()==null and review.angle_info.text.contains("+25"))
	var records := {0:{"status":"manual","points":POINTS},1:{"status":"expected_missing"},2:{"status":"occluded"},3:{"status":"manual","points":POINTS}}
	for yaw in [35,-65,65]:
		var check:=temp+"/check.json"
		assert(Store.write(check,Session.pack(map,panel.source_hash,panel.candidate_hash,PAIRS,records,{},yaw)))
		review.load_session(check)
		assert(review.observed_yaw()==yaw)
		assert(review.active(3) and not review.measurement(3).is_empty())
		assert(review.active(0)==(yaw==35))
		assert(review.measurement(0).is_empty()==(yaw!=35))
		assert(review.records[1].status=="expected_missing" and review.records[2].status=="occluded")
		review.show_line(1)
		assert(review.report().contains(review.line_status(1)))
		if yaw!=35:
			assert(review.right.read_only and review.add_note.disabled)
			assert(review.line_status(1).contains("ракурс"))
			await review.scan_all()
			assert(not review.records.has(0) and review.records[3].status=="manual")
	var legacy:=temp+"/old.json"
	assert(Store.write(legacy,Session.pack(map,panel.source_hash,panel.candidate_hash,PAIRS,records)))
	review.load_session(legacy)
	assert(review.observed_yaw()==null and review.active(0))
	review.hide()
	await process_frame
	panel.read_map(temp+"/legacy-map.json")
	assert(panel.active.get("angle",{}).is_empty())
	prompt=panel.prompt_dialog()
	await process_frame
	for node in prompt.get_child(0).get_children():
		if node is TextEdit:
			prompt_text=node
	assert(not prompt_text.text.contains("меры лица только при близком видимом ракурсе"))
	prompt.hide()
	await process_frame
	review=panel.compare_pair()
	await process_frame
	await process_frame
	review.observed_angle.value=-65
	review.observed_known.button_pressed=true
	assert(review.active(0) and review.angle_info.text.contains("не записан"))
	review.hide()
	await process_frame
	panel.read_map(path)
	assert(panel.set_map("Новая карта",map) and panel.active.get("angle",{}).is_empty())
	panel.read_map(path)
	assert(panel.open_image(temp+"/1.png",0) and panel.active.is_empty())
	panel.queue_free()
	await process_frame
	await process_frame

func run():
	var map:=map_data()
	assert(P.valid(map,SIZE))
	envelope_checks(map)
	var temp := "user://pocherk-portable-"+str(Time.get_ticks_usec())
	assert(DirAccess.make_dir_absolute(temp)==OK)
	for i in 2:
		sample(temp+"/"+str(i)+".png",i)
	cli_checks(map,temp)
	await signed_ui(map,temp)
	await lab_checks(map,temp)
	for f in DirAccess.get_files_at(temp):
		assert(DirAccess.remove_absolute(temp.path_join(f))==OK)
	assert(DirAccess.remove_absolute(temp)==OK)
	print("PASS pocherk portable")
	quit()
