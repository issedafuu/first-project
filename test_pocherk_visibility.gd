extends SceneTree

const P = preload("res://editor/pocherk.gd")
const Session = preload("res://editor/pocherk_session.gd")
const CLI = preload("res://tools/pocherk.gd")
const Lab = preload("res://tools/pocherk_lab.tscn")
const Review = preload("res://editor/pocherk_review.gd")
const Store = preload("res://storage.gd")
const SIZE := Vector2i(320,256)
const BASE := [[75,75],[180,75]]
const REGION := [[45,40],[250,40],[250,225],[45,225]]
const STATES := ["occluded","out_of_frame","expected_missing","unknown","removed"]
const POINTS := [[150,135],[190,135]]

# Minimal host for the real signed-review UI, with files/hash checks intact.
# Does not require the novel editor or resources excluded from standalone.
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
	for i in 6:
		guides.append({"name":"Мера "+str(i),"kind":"Лицо" if i==0 or i==2 else "Фигура","piece":0,"points":POINTS,"frame":0})
	return {"version":2,"size":[320,256],"frames":[{"anchor":"Опора","base":BASE}],"guides":guides}

func all_records() -> Dictionary:
	var records := {}
	for i in STATES.size():
		records[i]={"status":STATES[i]}
	records[5]={"status":"manual","points":POINTS}
	return records

func session_checks(map:Dictionary):
	var src := "a".repeat(64)
	var dst := "b".repeat(64)
	var pairs := {0:BASE}
	var r := all_records()
	var legacy := Session.pack(map,src,dst,pairs,{0:r[0],5:r[5]})
	assert(legacy.size()==7 and legacy.skip==["Мера 0"] and not legacy.has("observed_yaw"))
	var before := Session.unpack(legacy,map,src,dst,SIZE)
	assert(before.records=={0:r[0],5:r[5]} and not before.has("observed_yaw"))
	var saved := Session.pack(map,src,dst,pairs,r,{0:REGION},-35.5)
	assert(saved.skip==["Мера 0"] and saved.visibility.size()==4 and saved.observed_yaw==-35.5)
	for i in range(1,5):
		assert(saved.visibility["Мера "+str(i)]==STATES[i])
	var restored := Session.unpack(JSON.parse_string(JSON.stringify(saved)),map,src,dst,SIZE)
	assert(restored and restored.records.size()==r.size() and restored.observed_yaw==-35.5)
	for i in STATES.size():
		assert(restored.records[i]==r[i])
	assert(P.pair(restored.records[5].points[0])==P.pair(POINTS[0]) and P.pair(restored.records[5].points[1])==P.pair(POINTS[1]))
	assert(restored.regions[0].size()==REGION.size())
	for i in REGION.size():
		assert(P.pair(restored.regions[0][i])==P.pair(REGION[i]))
	assert(not Session.unpack(saved,map,dst,src,SIZE))
	var another := map.duplicate(true)
	another.guides[1].name="Иная мера"
	assert(not Session.unpack(saved,another,src,dst,SIZE))
	for yaw in [-90,0,90,25.25]:
		var data := Session.pack(map,src,dst,pairs,r,{},yaw)
		assert(Session.unpack(data,map,src,dst,SIZE).observed_yaw==yaw)
	for bad in [true,false,"25",null,90.01,-90.01,NAN,INF,[],{}]:
		var data := saved.duplicate(true)
		data.observed_yaw=bad
		assert(not Session.unpack(data,map,src,dst,SIZE),str(bad))
	for invalid in [[],{},{"Чужая мера":"unknown"},{"Мера 1":"weak"},{"Мера 1":"manual"},{"Мера 1":"occluded"},{"Мера 1":true},{"Мера 0":"unknown"},{"Мера 5":"removed"}]:
		var data := saved.duplicate(true)
		data.visibility=invalid
		assert(not Session.unpack(data,map,src,dst,SIZE),str(invalid))
	var malformed := saved.duplicate(true)
	malformed.skip.append("Мера 0")
	assert(not Session.unpack(malformed,map,src,dst,SIZE))
	malformed=saved.duplicate(true)
	malformed.skip.append("Мера 5")
	assert(not Session.unpack(malformed,map,src,dst,SIZE))
	malformed=saved.duplicate(true)
	malformed.region_typo=malformed.regions
	malformed.erase("regions")
	assert(not Session.unpack(malformed,map,src,dst,SIZE))
	malformed=saved.duplicate(true)
	malformed.manual["Мера 5"]=[[190,135],[260,135]]
	assert(not Session.unpack(malformed,map,src,dst,SIZE))
	# Unknown and unverified search result are intentionally distinct.
	var untrusted := Session.pack(map,src,dst,pairs,{0:{"status":"weak"},1:{"status":"suggested","points":POINTS}})
	assert(untrusted.skip.is_empty() and untrusted.manual.is_empty() and not untrusted.has("visibility"))

func sample(path: String, delta: int):
	var image := Image.create_empty(SIZE.x,SIZE.y,false,Image.FORMAT_RGBA8)
	image.fill(Color.BLACK)
	image.fill_rect(Rect2i(150+delta,115,40,40),Color.WHITE)
	assert(image.save_png(path)==OK)

func cli_checks(map: Dictionary, temp: String):
	var src := temp+"/0.png"
	var dst := temp+"/1.png"
	var a := FileAccess.get_sha256(src)
	var b := FileAccess.get_sha256(dst)
	var map_path := temp+"/map.json"
	assert(Store.write(map_path,{"sha256":a,"map":map}))
	var path := temp+"/cli.json"
	assert(Store.write(path,Session.pack(map,a,b,{0:BASE},all_records(),{0:REGION},27.5)))
	var report := CLI.run(PackedStringArray([map_path,src,dst,path]))
	assert(not report.has("error") and report.observed_yaw==27.5,str(report))
	assert(report.angle_compatibility.contains("unverified"))
	for i in STATES.size():
		var rec: Dictionary=report.results[i]
		assert(rec.status==STATES[i] and rec.observation=="manual")
		assert(not rec.has("points") and not rec.has("measurement"))
		assert(rec.has("advice")== (STATES[i]=="expected_missing"))
	assert(report.results[5].has("measurement"))

func click(view, point:Vector2):
	var event := InputEventMouseButton.new()
	event.position=view.placement()*point
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=true
	view._gui_input(event)
	event.pressed=false
	view._gui_input(event)

func group_review(host, role, entry, temp):
	var original: Dictionary=entry.duplicate(true)
	var who: Dictionary=role.duplicate(true)
	who.wear[0].state="Виден"
	var names:=["Родинка справа","Силуэт плеч","Асимметрия брови","Локоть","Застёжка слева","Манжета"]
	for i in names.size():
		original.map.guides[i].name=names[i]
	var img:=Image.load_from_file(temp+"/"+host.candidate.file)
	var one:=Review.new(host,who,1,host.candidate,img,[original],false,2)
	host.add_child(one)
	one.popup_centered(Vector2i(980,540))
	await process_frame
	one.observed_angle.value=25
	one.observed_known.button_pressed=true
	one.right.marks=BASE.duplicate(true)
	one.marked()
	assert(one.scan.disabled and one.owner_hint.visible)
	one.set_region(REGION)
	assert(not one.scan.disabled)
	one.show_line(0)
	one.set_visibility("occluded")
	one.show_line(4)
	one.set_visibility("out_of_frame")
	one.show_line(2)
	one.right.marks.append_array(POINTS)
	one.marked()
	assert(not one.add_note.disabled and one.expression.visible)
	one.expression.button_pressed=true
	assert(one.add_note.disabled and one.measurement(2) and one.report().contains("Мимика"))
	one.show_line(1)
	assert(not one.expression.visible)
	one.right.marks.append_array([[170,135],[269,135]])
	one.marked()
	assert(not one.records.has(1) and one.add_note.disabled)
	assert(one.report().contains("Роль №1") and one.report().contains("вручную"))
	var path:String=temp+"/slot.json"
	one.save_session(path)
	one.hide()
	await process_frame
	# Same source, target, key and calibration. Only the slot differs.
	var two:=Review.new(host,who,2,host.candidate,img,[original],false,2)
	host.add_child(two)
	two.popup_centered(Vector2i(980,540))
	await process_frame
	two.load_session(path)
	assert(two.records.is_empty() and two.pairs.is_empty() and two.readout.text.contains("другой роли"))
	two.hide()
	await process_frame
	var back:=Review.new(host,who,1,host.candidate,img,[original],false,2)
	host.add_child(back)
	back.popup_centered(Vector2i(980,540))
	await process_frame
	back.load_session(path)
	assert(back.records[0].status=="occluded" and back.records[4].status=="out_of_frame")
	assert(back.measurement(0).is_empty() and back.measurement(4).is_empty() and back.measurement(2))
	var old:Dictionary=Store.read(path)
	back.show_line(2)
	assert(back.expression.button_pressed and back.add_note.disabled)
	back.expression.button_pressed=false
	assert(not back.add_note.disabled)
	for bad in [["Силуэт плеч"],["Застёжка слева"],["Асимметрия брови","Асимметрия брови"],[null],{}]:
		var broken:Dictionary=old.duplicate(true)
		broken.expression=bad
		assert(not Session.unpack(broken,original.map,back.source_id(),back.target_id(),SIZE))
	old.erase("role_scope")
	assert(Store.write(temp+"/unbound.json",old))
	back.load_session(temp+"/unbound.json")
	assert(back.regions.is_empty() and back.scan.disabled and back.readout.text.contains("без номера"))
	back.show_line(2)
	assert(back.add_note.disabled)
	back.hide()
	await process_frame
	var other: Dictionary=who.duplicate(true)
	other.key="lookalike"
	for line in original.map.guides:
		assert(not Review.Maps.owns(original,line,other))
	assert(host.candidate.state=="pending")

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
	map=map.duplicate(true)
	map.guides[4].kind="Вещь"
	map.guides[4].piece=1
	var entry:={"kit":"kit","id":"123456789","title":"Подписанная карта","source":"","key":"hero","file":source_file,"map":map,"angle":{"kind":"reference","yaw":25}}
	var role:={"key":"hero","view_yaw":-65,"kit":{"id":"kit"},"wear":[{"state":"Снят"}]}
	var review:=Review.new(host,role,1,host.candidate,Image.load_from_file(temp+"/"+target_file),[entry])
	host.add_child(review)
	review.popup_centered(Vector2i(980,540))
	await process_frame
	await process_frame
	assert(review.observed_yaw()==null and review.active(0))
	review.observed_angle.value=25.25
	review.observed_known.button_pressed=true
	assert(review.active(0) and review.observed_yaw()==25.25)
	host.notes.text="Авторский текст."
	assert(not review.active(4) and review.visibility_allowed(4))
	review.show_line(4)
	review.set_visibility("expected_missing")
	assert(not review.records.has(4) and review.add_note.disabled)
	for i in STATES.size():
		review.show_line(i)
		review.set_visibility(STATES[i])
		assert(review.measurement(i).is_empty())
		assert(review.add_note.disabled==(STATES[i]!="expected_missing"))
		if STATES[i]=="expected_missing":
			review.correction()
			assert(host.notes.text.contains("Мера 2") and not host.notes.text.contains("0."))
	assert(review.line_status(4).contains("Снят") and review.records[4].status=="removed")
	assert(host.candidate.state=="pending")
	var path:=temp+"/signed.json"
	review.save_session(path)
	assert(Store.read(path).observed_yaw==25.25)
	review.observed_angle.value=-65
	assert(not review.active(0) and not review.active(2) and review.active(1))
	assert(not review.records.has(0) and not review.records.has(2) and review.records[1].status=="out_of_frame")
	assert(host.notes.text=="Авторский текст.")
	review.load_session(path)
	assert(review.active(0) and review.active(2) and review.observed_yaw()==25.25)
	assert(review.records[0].status=="occluded" and review.records[2].status=="expected_missing" and review.records[4].status=="removed")
	# Preserve author edits, even when the previous recommendation is stale.
	review.show_line(2)
	review.correction()
	host.notes.text+=" Дополнение автора."
	var authored:=host.notes.text
	review.observed_angle.value=-25
	assert(host.notes.text==authored)
	review.hide()
	await process_frame
	await group_review(host,role,entry,temp)
	role.kit={"id":"other"}
	var wrong:=Review.new(host,role,1,host.candidate,Image.load_from_file(temp+"/"+target_file),[entry])
	host.add_child(wrong)
	wrong.popup_centered(Vector2i(980,540))
	await process_frame
	await process_frame
	wrong.show_line(4)
	assert(not wrong.active(4) and not wrong.visibility_allowed(4) and wrong.visibility_picker.disabled)
	for state in STATES:
		wrong.set_visibility(state)
		assert(not wrong.records.has(4) and wrong.add_note.disabled)
	wrong.hide()
	host.queue_free()
	await process_frame
	await process_frame

func run():
	var map:=map_data()
	assert(P.valid(map,SIZE))
	session_checks(map)
	var temp := "user://pocherk-visibility-"+str(Time.get_ticks_usec())
	assert(DirAccess.make_dir_absolute(temp)==OK)
	for i in 2:
		sample(temp+"/"+str(i)+".png",i)
	cli_checks(map,temp)
	var panel = Lab.instantiate()
	root.add_child(panel)
	await process_frame
	for i in 2:
		assert(panel.open_image(temp+"/"+str(i)+".png",i))
	assert(panel.set_map("Видимость",map))
	var review=panel.compare_pair()
	await process_frame
	await process_frame
	assert(review.size.x<=1070 and review.size.y<=590)
	for pos in BASE:
		click(review.right,Vector2(pos[0],pos[1]))
	assert(review.pairs.has(0))
	for i in STATES.size():
		review.show_line(i)
		var choice: int=review.VISIBILITY_CHOICES.find(STATES[i])
		assert(choice>0)
		review.visibility_picker.select(choice)
		review.visibility_picker.item_selected.emit(choice)
		assert(review.records[i].status==STATES[i] and review.right.read_only)
		assert(review.measurement(i).is_empty())
		assert(not review.add_note.visible)
	review.show_line(5)
	await review.scan_all()
	for i in STATES.size():
		assert(review.records[i]=={"status":STATES[i]})
		assert(review.report().contains(review.line_status(i)))
	review.set_region(REGION)
	review.clear_anchors()
	for i in STATES.size():
		assert(review.records[i].status==STATES[i])
	review.show_line(1)
	review.set_visibility("")
	assert(not review.records.has(1))
	review.set_visibility("out_of_frame")
	review.observed_angle.value=25.25
	review.observed_known.button_pressed=true
	# Face observations made under an old angle are invalidated, while
	# the torso observations remain. A standalone unknown source cannot gate.
	assert(review.observed_yaw()==25.25)
	assert(review.active(0))
	assert(not review.records.has(0) and not review.records.has(2))
	assert(review.records[1].status=="out_of_frame" and review.records[3].status=="unknown" and review.records[4].status=="removed")
	review.show_line(2)
	review.set_visibility("expected_missing")
	var yaw_path:=temp+"/known.json"
	review.save_session(yaw_path)
	assert(Store.read(yaw_path).observed_yaw==25.25)
	review.observed_angle.value=-65
	assert(not review.records.has(2))
	review.load_session(yaw_path)
	assert(review.observed_yaw()==25.25 and review.records[2].status=="expected_missing")
	var legacy_path:=temp+"/legacy.json"
	assert(Store.write(legacy_path,Session.pack(map,panel.source_hash,panel.candidate_hash,{0:BASE},{0:{"status":"occluded"}})))
	review.load_session(legacy_path)
	assert(review.observed_yaw()==null and review.records[0].status=="occluded")
	assert(not review.records.has(2))
	review.hide()
	panel.queue_free()
	await process_frame
	await process_frame
	await signed_ui(map,temp)
	for f in DirAccess.get_files_at(temp):
		assert(DirAccess.remove_absolute(temp.path_join(f))==OK)
	assert(DirAccess.remove_absolute(temp)==OK)
	print("PASS pocherk visibility")
	quit()
