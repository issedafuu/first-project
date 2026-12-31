extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Face = preload("res://editor/face.gd")
const MarkPatch = preload("res://editor/mark_patch.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for f in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(f)) == OK)
	for d in DirAccess.get_directories_at(folder):
		clean(folder.path_join(d))
	assert(DirAccess.remove_absolute(folder) == OK)

func picture(path: String, color: Color):
	var image := Image.create_empty(160,160,false,Image.FORMAT_RGBA8)
	image.fill(color)
	assert(image.save_png(path) == OK)

func replace_bytes(path: String, bytes: PackedByteArray):
	var f := FileAccess.open(path,FileAccess.WRITE)
	assert(f != null)
	f.store_buffer(bytes)
	f.close()

func attempt(book, item: Dictionary, structurally_valid: bool):
	var next: Dictionary = book.data.duplicate(true)
	var snapshot: Dictionary = book.data.duplicate(true)
	var stamp: String = book.stamp()
	next.results.append(item)
	assert(Brief.valid(next) == structurally_valid)
	assert(not book.save(next))
	assert(book.stamp() == stamp and book.data == snapshot)

func run():
	var temp := "user://identity-mark-patch-"+Brief.uid()
	assert(DirAccess.make_dir_recursive_absolute(temp+"/project") == OK)
	var book := Brief.new(temp+"/project")
	picture(temp+"/front.png",Color.BEIGE)
	picture(temp+"/supp.png",Color.BISQUE)
	picture(temp+"/pinned.png",Color.LIGHT_BLUE)
	picture(temp+"/new.png",Color.LIGHT_PINK)
	var front := book.attach(temp+"/front.png","Анфас")
	var supp := book.attach(temp+"/supp.png","Три четверти")
	var second := book.attach(temp+"/pinned.png","Анфас")
	var newer := book.attach(temp+"/new.png","Профиль")
	var marks := {"mole":[65,60],"hidden_scar":null}
	var record := {"ref":supp,"yaw":25,"size":[160,160],"marks":marks}
	var second_record := {"ref":second,"yaw":0,"size":[160,160],"marks":marks}
	var fields := {"name":"Fixture","look":"Adult","keep":"Face"}
	var old := book.approve(fields,[front,supp],"","",{},{ "version":1,"views":[record]})
	assert(not old.is_empty() and not old.has("face"))
	var face := Face.record(Image.load_from_file(temp+"/pinned.png"),[[40,50],[100,50],[70,118]])
	face.ref = second
	var pinned := book.approve(fields,[second],"","",face,{"version":1,"views":[second_record]})
	assert(not pinned.is_empty())
	var cast := [{"key":Brief.key(old),"refs":[front],"direction":"Поза","outfit":""},
		{"key":Brief.key(pinned),"refs":[second],"direction":"Анфас","outfit":""}]
	var job := book.build("P","S","Кадр",cast)
	assert(not job.is_empty() and not job.cast[0].has("face") and supp not in job.cast[0].refs)
	assert(not book.export_job(temp,job).is_empty())
	var candidate := Image.create_empty(160,160,false,Image.FORMAT_RGBA8)
	candidate.fill(Color.GRAY)
	candidate.fill_rect(Rect2i(49,69,3,3),Color.DARK_SLATE_GRAY)
	var candidate_path := temp+"/candidate.png"
	assert(candidate.save_png(candidate_path) == OK)
	var parent_id := book.submit(job.id,candidate_path)
	assert(not parent_id.is_empty())
	var parent: Dictionary = book.data.results[0].duplicate(true)
	# A later look hides the feature and introduces a different drawing. The
	# job may still use the visible label from its original immutable view.
	var next_record := record.duplicate(true)
	next_record.marks.mole = null
	var new_record := {"ref":newer,"yaw":80,"size":[160,160],"marks":{"mole":[50,50],"new_only":[70,80]}}
	var revised := book.approve(fields,[front,supp,newer],old.character_id,old.look_id,{},
		{"version":1,"views":[next_record,new_record]})
	assert(not revised.is_empty() and revised.look_revision == 2)
	var patch := {"version":1,"ref":supp.duplicate(true),"label":"mole","size":[160,160],
		"source":[50,70],"target":[74,70],"donor":[50,94],"radius":6,
		"quad":[[26,46],[90,46],[90,112],[26,112]]}
	assert(MarkPatch.valid_patch(patch))
	assert(not Brief.mark_patch_view(patch,old).is_empty() and Brief.mark_patch_view(patch,revised).is_empty())
	var output := MarkPatch.render(candidate,patch)
	assert(output != null and not Brief.same_pixels(candidate.duplicate(),output.duplicate()))
	var file := book.save_image(output)
	assert(not file.is_empty())
	var item := {"id":Brief.uid(),"job":job.id,"file":file.file,"state":"pending","notes":"",
		"parent":parent_id,"slot":1,"mark_patch":patch.duplicate(true)}
	# Reject ambiguous or fabricated provenance before replay. A source from
	# another role or the latest look cannot substitute a historical view.
	for wrong_ref in [front,second,newer,{"file":supp.file,"view":"Профиль"}]:
		var broken := item.duplicate(true)
		broken.mark_patch.ref = wrong_ref
		attempt(book,broken,false)
	for label in ["hidden_scar","unknown","new_only"]:
		var broken := item.duplicate(true)
		broken.mark_patch.label = label
		attempt(book,broken,false)
	for slot in [0,2,3,1.5]:
		var broken := item.duplicate(true)
		broken.slot = slot
		attempt(book,broken,false)
	for missing in ["parent","slot"]:
		var broken := item.duplicate(true)
		broken.erase(missing)
		attempt(book,broken,false)
	for conflict in ["skin_patch","size","marks","keep_mouth"]:
		var broken := item.duplicate(true)
		broken[conflict] = false if conflict == "keep_mouth" else {}
		attempt(book,broken,false)
	var other := book.build("P","Other","Другой кадр",cast)
	assert(not other.is_empty() and not book.export_job(temp,other).is_empty())
	var wrong_job := item.duplicate(true)
	wrong_job.job = other.id
	attempt(book,wrong_job,false)
	# Appended mark-patch copies cannot smuggle a new manual check, even
	# if the check is structurally compatible with their pinned second role.
	var prechecked := item.duplicate(true)
	prechecked.checks = {"2":{"face":pinned.face.crop.file,"frame":item.file,"status":"manual"}}
	attempt(book,prechecked,true)
	# Arbitrary hash-valid content, or wrong decoded candidate dimensions,
	# cannot be passed off as the deterministic patch result.
	var arbitrary := item.duplicate(true)
	arbitrary.file = parent.file
	attempt(book,arbitrary,true)
	var wrong_size := item.duplicate(true)
	wrong_size.mark_patch.size = [161,160]
	assert(MarkPatch.valid_patch(wrong_size.mark_patch))
	attempt(book,wrong_size,true)
	# Both the exact parent and annotated source (which was supplemental
	# and not in the job export) are checked afresh before any write.
	var parent_path: String = book.folder.path_join(parent.file)
	var ref_path: String = book.folder.path_join(supp.file)
	var stored_path: String = book.folder.path_join(item.file)
	var parent_bytes := FileAccess.get_file_as_bytes(parent_path)
	var ref_bytes := FileAccess.get_file_as_bytes(ref_path)
	var output_bytes := FileAccess.get_file_as_bytes(stored_path)
	for path in [parent_path,ref_path,stored_path]:
		var original_bytes := FileAccess.get_file_as_bytes(path)
		replace_bytes(path,FileAccess.get_file_as_bytes(temp+"/front.png"))
		attempt(book,item,true)
		replace_bytes(path,original_bytes)
	assert(FileAccess.get_file_as_bytes(parent_path) == parent_bytes and FileAccess.get_file_as_bytes(ref_path) == ref_bytes)
	assert(FileAccess.get_file_as_bytes(stored_path) == output_bytes)
	# The one genuine replay is accepted as a new pending copy.
	var next: Dictionary = book.data.duplicate(true)
	next.results.append(item)
	assert(book.save(next))
	assert(book.data.results[0] == parent and book.data.results[-1] == item and not item.has("checks"))
	book = Brief.new(temp+"/project")
	assert(not book.locked and book.data.results[-1].mark_patch == JSON.parse_string(JSON.stringify(patch)))
	assert(DirAccess.make_dir_recursive_absolute(temp+"/copy") == OK)
	assert(book.transfer(temp+"/copy") == "")
	var copied := Brief.new(temp+"/copy")
	assert(not copied.locked and copied.data == book.data and copied.intact(item.file) and copied.intact(supp.file))
	# Replaying the exact recipe after JSON round-trip (integral numbers are
	# decoded as floats) and transfer must produce the very same stored bytes.
	var roundtrip: Dictionary = copied.data.results[-1].duplicate(true)
	roundtrip.id = Brief.uid()
	var replay: Dictionary = copied.data.duplicate(true)
	replay.results.append(roundtrip)
	assert(copied.save(replay) and copied.data.results[-1].file == item.file)
	# A newly appended replay requires a pending parent. Historical records
	# remain usable after the parent is decided and its source is lost.
	assert(book.review(parent_id,false,"Rejected parent"))
	var sibling := item.duplicate(true)
	sibling.id = Brief.uid()
	attempt(book,sibling,true)
	assert(DirAccess.remove_absolute(ref_path) == OK)
	assert(DirAccess.remove_absolute(parent_path) == OK)
	book = Brief.new(temp+"/project")
	assert(not book.locked and book.data.results[-1].state == "pending")
	assert(book.confirm_face(item.id,2,[],"manual"))
	assert(book.review(item.id,true,"Reviewed independently"))
	assert(book.data.results[-1].state == "accepted" and book.data.results[-1].mark_patch == JSON.parse_string(JSON.stringify(patch)))
	# Separate synthetic legacy catalogue with intact source bytes but stale
	# decoded annotation dimensions; structural validity is not pixel proof.
	var legacy := copied.data.duplicate(true)
	legacy.looks[0].multiview.views[0].size = [161,160]
	assert(Brief.valid(legacy))
	assert(preload("res://storage.gd").write(copied.index,legacy))
	copied = Brief.new(temp+"/copy")
	assert(copied.intact(supp.file))
	attempt(copied,sibling,true)
	clean(temp)
	print("PASS identity mark patch integrity")
	quit()
