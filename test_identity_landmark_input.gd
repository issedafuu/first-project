extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Face = preload("res://editor/face.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for f in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(f)) == OK)
	for d in DirAccess.get_directories_at(folder):
		clean(folder.path_join(d))
	assert(DirAccess.remove_absolute(folder) == OK)

func picture(path: String, color: Color, size := Vector2i(320,400)):
	var image := Image.create_empty(size.x,size.y,false,Image.FORMAT_RGBA8)
	image.fill(color)
	assert(image.save_png(path) == OK)

func replace_bytes(path: String, bytes: PackedByteArray):
	var f := FileAccess.open(path,FileAccess.WRITE)
	assert(f != null)
	f.store_buffer(bytes)
	f.close()

func run():
	var temp := "user://landmark-input-"+Brief.uid()
	assert(DirAccess.make_dir_recursive_absolute(temp+"/project") == OK)
	var book := Brief.new(temp+"/project")
	picture(temp+"/front.png",Color.GOLD)
	picture(temp+"/supp.png",Color.BEIGE)
	picture(temp+"/pinned.png",Color.LIGHT_BLUE)
	picture(temp+"/candidate.png",Color.CORAL,Vector2i(640,480))
	picture(temp+"/new.png",Color.PURPLE)
	var front := book.attach(temp+"/front.png","Анфас")
	var supp := book.attach(temp+"/supp.png","Три четверти")
	var second := book.attach(temp+"/pinned.png","Анфас")
	var newer := book.attach(temp+"/new.png","Профиль")
	var marks := {"a":[120,110],"b":[204,110],"c":[176,238],"mole":[205,180],"scar":null}
	var record := {"ref":supp,"yaw":25,"roll":8,"size":[320,400],"marks":marks}
	var second_record := {"ref":second,"yaw":0,"size":[320,400],"marks":marks}
	var fields := {"name":"Fixture","look":"Adult","keep":"Face"}
	var old := book.approve(fields,[front,supp],"","",{},{"version":1,"views":[record]})
	assert(not old.is_empty())
	var face := Face.record(Image.load_from_file(temp+"/pinned.png"),[[100,150],[220,150],[160,320]])
	face.ref = second
	var pinned := book.approve(fields,[second],"","",face,{"version":1,"views":[second_record]})
	assert(not pinned.is_empty())
	var cast := [{"key":Brief.key(old),"refs":[front],"direction":"Поза","outfit":""},{"key":Brief.key(pinned),"refs":[second],"direction":"Анфас","outfit":""}]
	var job := book.build("P","S","Кадр",cast)
	assert(not job.is_empty() and supp not in job.cast[0].refs)
	assert(not job.files.any(func(f): return f.file == supp.file))
	assert(not book.export_job(temp,job).is_empty())
	var result := book.submit(job.id,temp+"/candidate.png")
	assert(not result.is_empty())
	# Attach another revision with different annotations. This cannot alter
	# the historical job's approved source even when the file is unchanged.
	var next_record := record.duplicate(true)
	next_record.marks.mole = [250,300]
	var new_record := {"ref":newer,"yaw":80,"size":[320,400],"marks":marks}
	var revised := book.approve(fields,[front,supp,newer],old.character_id,old.look_id,{},{"version":1,"views":[next_record,new_record]})
	assert(not revised.is_empty() and revised.look_revision == 2)
	book = Brief.new(temp+"/project")
	var stamp := book.stamp()
	var snapshot := book.data.duplicate(true)
	var historical_record: Dictionary = book.find(Brief.key(old)).multiview.views[0]
	var historical_second: Dictionary = book.find(Brief.key(pinned)).multiview.views[0]
	assert(historical_record.marks.mole[0] == 205 and historical_record.roll == 8)
	# Cheap availability is exact structurally and never changes the error.
	book.error = "Keep previous error"
	assert(book.landmark_review_available(result,1,supp) and book.error == "Keep previous error")
	assert(book.landmark_review_available(result,2,second))
	assert(not book.landmark_review_available(result,1,second))
	assert(not book.landmark_review_available(result,2,supp))
	assert(not book.landmark_review_available(result,1,front)) # unannotated ref
	assert(not book.landmark_review_available(result,1,newer)) # newer revision only
	assert(not book.landmark_review_available(result,2,pinned.face.crop)) # crop isn't annotated
	assert(not book.landmark_review_available(result,0,supp))
	assert(not book.landmark_review_available(result,3,supp))
	assert(not book.landmark_review_available(Brief.uid(),1,supp))
	assert(not book.landmark_review_available(result,1,{"file":supp.file,"view":"Профиль"}))
	assert(not book.landmark_review_available(result,1,{"file":supp.file,"view":supp.view,"slot":1}))
	var pair := book.landmark_review_input(result,1,supp)
	assert(not pair.is_empty() and book.error == "")
	assert(pair.item.id == result and pair.item.state == "pending" and not pair.item.has("checks"))
	assert(pair.role.key == Brief.key(old) and pair.record == historical_record)
	assert(pair.reference.get_size() == Vector2i(320,400) and pair.frame.get_size() == Vector2i(640,480))
	assert(pair.reference.get_pixel(0,0).to_rgba32() == Color.BEIGE.to_rgba32() and pair.frame.get_pixel(0,0).to_rgba32() == Color.CORAL.to_rgba32())
	assert(book.landmark_review_input(result,2,second).record == historical_second)
	assert(book.landmark_review_input(result,1,second).is_empty() and not book.error.is_empty())
	# Diagnostic returned dictionaries and decoded images are isolated copies;
	# mutation cannot confirm the result or modify an approved mark.
	var candidate_file: String = pair.item.file
	pair.item.state = "accepted"
	pair.role.key = Brief.key(revised)
	pair.record.marks.mole = [0,0]
	pair.reference.fill(Color.BLACK)
	pair.frame.fill(Color.BLACK)
	assert(book.data == snapshot and book.stamp() == stamp)
	# The public catalogue can be temporarily modified by editor panels. Use
	# committed job/result/revision metadata, not these mutable drafts.
	book.data.results[0].file = front.file
	book.data.jobs[0].cast[0].key = Brief.key(revised)
	book.data.looks[0].multiview.views[0].marks.mole = [0,0]
	pair = book.landmark_review_input(result,1,supp)
	assert(pair.item.file == candidate_file and pair.role.key == Brief.key(old) and pair.record == historical_record)
	assert(pair.reference.get_pixel(0,0).to_rgba32() == Color.BEIGE.to_rgba32())
	book.data = snapshot.duplicate(true)
	# Structural availability remains true when bytes disappear/change, but
	# actual diagnostic input fails closed; no other angle may substitute.
	var candidate_path := book.folder.path_join(candidate_file)
	var reference_path := book.folder.path_join(supp.file)
	var candidate_bytes := FileAccess.get_file_as_bytes(candidate_path)
	var reference_bytes := FileAccess.get_file_as_bytes(reference_path)
	replace_bytes(candidate_path,reference_bytes)
	assert(book.landmark_review_available(result,1,supp))
	assert(book.landmark_review_input(result,1,supp).is_empty() and not book.error.is_empty())
	replace_bytes(candidate_path,candidate_bytes)
	replace_bytes(reference_path,candidate_bytes)
	assert(book.landmark_review_available(result,1,supp))
	assert(book.landmark_review_input(result,1,supp).is_empty() and not book.error.is_empty())
	assert(not book.landmark_review_input(result,2,second).is_empty())
	assert(DirAccess.remove_absolute(reference_path) == OK)
	assert(book.landmark_review_input(result,1,supp).is_empty())
	replace_bytes(reference_path,reference_bytes)
	assert(not book.landmark_review_input(result,1,supp).is_empty())
	assert(book.data == snapshot and book.stamp() == stamp)
	# Historical decisions remain visible to the read-only diagnostic; it
	# neither accepts nor clears review notes or existing per-role checks.
	assert(book.review(result,false,"Manual rejection"))
	stamp = book.stamp()
	snapshot = book.data.duplicate(true)
	pair = book.landmark_review_input(result,1,supp)
	assert(pair.item.state == "rejected" and pair.item.notes == "Manual rejection")
	assert(book.stamp() == stamp and book.data == snapshot)
	var accepted := book.submit(job.id,temp+"/candidate.png")
	assert(not accepted.is_empty() and book.confirm_face(accepted,2,[],"manual"))
	assert(book.review(accepted,true,"Manual acceptance"))
	stamp = book.stamp()
	snapshot = book.data.duplicate(true)
	pair = book.landmark_review_input(accepted,2,second)
	assert(pair.item.state == "accepted" and pair.item.notes == "Manual acceptance" and pair.item.checks["2"].status == "manual")
	assert(book.stamp() == stamp and book.data == snapshot)
	# A structurally valid legacy catalogue may have stale image dimensions.
	# Bypass the writer only on these synthetic fixtures to prove the reader
	# rejects stale metadata even when the approved source SHA is correct.
	var malformed := book.data.duplicate(true)
	malformed.looks[0].multiview.views[0].size = [321,400]
	assert(Brief.valid(malformed))
	assert(preload("res://storage.gd").write(book.index,malformed))
	book = Brief.new(temp+"/project")
	assert(book.landmark_review_available(result,1,supp) and book.intact(supp.file))
	assert(book.landmark_review_input(result,1,supp).is_empty() and not book.error.is_empty())
	clean(temp)
	print("PASS identity landmark review input integrity")
	quit()
