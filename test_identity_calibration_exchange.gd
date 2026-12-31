extends SceneTree

const Projects = preload("res://editor/projects.gd")
const Brief = preload("res://editor/brief.gd")
const Publisher = preload("res://editor/publisher.gd")
const Calibration = preload("res://editor/multiview_calibration.gd")
const KNOWN := Vector3(0.23,0.42,0.31)

func _initialize():
	call_deferred("run")

func clean(folder: String):
	var dir := DirAccess.open(folder)
	dir.include_hidden = true
	for file in dir.get_files():
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for name in dir.get_directories():
		clean(folder.path_join(name))
	assert(DirAccess.remove_absolute(folder) == OK)

func draw_fixture(path: String, n: int, origin: Vector2, scale: float, yaw: float, roll := 0.0) -> Dictionary:
	# Neutral synthetic geometry with per-view scale and translation. No real
	# facial images and no claim that this estimates anatomical likeness.
	var image := Image.create_empty(400,400,false,Image.FORMAT_RGBA8)
	image.fill(Color(0.3+n*0.1,0.3+n*0.1,0.3+n*0.1))
	var a := deg_to_rad(yaw)
	var angle := deg_to_rad(roll)
	var pixel := origin + (scale*Vector2(KNOWN.x*cos(a)+KNOWN.z*sin(a),KNOWN.y)).rotated(angle)
	var lower := origin + Vector2(0,scale).rotated(angle)
	var lower_alt := origin + Vector2(0,2*scale).rotated(angle)
	image.fill_rect(Rect2i(Vector2i(pixel),Vector2i(3,3)),Color.BLACK)
	assert(image.save_png(path) == OK)
	return {"origin":[origin.x,origin.y],"lower":[lower.x,lower.y],"lower_alt":[lower_alt.x,lower_alt.y],
		"freckle":[pixel.x,pixel.y]}

func solved(report: Dictionary, expected: Vector3):
	assert(report.usable_views == 3 and report.rejected_views == 1)
	assert(report.marks.freckle.status == "ok" and report.marks.freckle.samples == 3)
	var p: Array = report.marks.freckle.point
	assert(Vector3(p[0],p[1],p[2]).distance_to(expected) < 0.0001)
	assert(report.marks.freckle.rms < 0.0001 and report.marks.freckle.cross_checked)
	# One true visible sample cannot become a 3D estimate: the explicitly
	# occluded mark, absent annotation, and rejected view count for neither.
	assert(report.marks.scar.status == "insufficient" and report.marks.scar.samples == 1 and not report.marks.scar.has("point"))

func withheld(data: Dictionary, expected_error: float) -> Array:
	# Exercise the exact ref identity rather than a mutable array index or
	# coarse view label: two approved references share the same label.
	var snapshot := data.duplicate(true)
	var reports := []
	for view in data.views:
		reports.append(Calibration.holdout(data,view.ref))
	assert(data == snapshot)
	for i in 3:
		var report: Dictionary = reports[i]
		assert(report.status == "ok" and report.marks.freckle.status == "ok")
		var point: Dictionary = report.marks.freckle
		assert(point.samples == 2 and point.error < 0.0001)
		assert(Vector2(point.predicted[0],point.predicted[1]).distance_to(
			Vector2(point.observed[0],point.observed[1])) < 0.001)
		assert(not report.marks.has(data.calibration.origin) and not report.marks.has(data.calibration.scale))
	# The target's shifted mark is excluded from training and the normalized
	# error is measured using independent target registration anchors.
	var shifted: Dictionary = reports[1].marks.check_mark
	assert(shifted.status == "ok" and shifted.samples == 2)
	assert(absf(shifted.error-expected_error) < 0.0001)
	var displacement := Vector2(shifted.observed[0]-shifted.predicted[0],shifted.observed[1]-shifted.predicted[1])
	assert(displacement.distance_to(Vector2(5,0).rotated(deg_to_rad(data.views[1].get("roll",0.0)))) < 0.001)
	assert(reports[0].marks.scar.status == "insufficient" and not reports[0].marks.scar.has("predicted"))
	assert(reports[1].marks.scar.status == "hidden" and not reports[1].marks.scar.has("predicted") and not reports[1].marks.scar.has("error"))
	assert(not reports[2].marks.has("scar"))
	assert(reports[3].status == "unavailable")
	return reports

func run():
	var temp := "user://calibration-exchange-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var nodes := {"start":{"text":"A"}}
	var id := projects.create("Calibration fixture",nodes)
	assert(id != "")
	var book := Brief.new(projects.folder_for(id))
	var refs := []
	var views := []
	for i in 4:
		var yaw: float = [-60.0,0.0,60.0,85.0][i]
		var scale: float = [80.0,100.0,120.0,70.0][i]
		var origin := Vector2(150+i*9,70+i*5)
		var path := temp+"/view-%d.png" % i
		var marks := draw_fixture(path,i,origin,scale,yaw)
		# An independently scored annotation, moved only in the held-out
		# middle view. Its five-pixel discrepancy must survive author transfer.
		marks["check_mark"] = [marks.freckle[0]+(5.0 if i == 1 else 0.0),marks.freckle[1]+4.0*scale/100.0]
		if i == 0:
			marks["scar"] = [origin.x-10,origin.y+20]
		elif i == 1:
			marks["scar"] = null
		elif i == 3:
			marks["scar"] = [origin.x+6,origin.y+20]
			# A view missing both anchor baselines is retained in history,
			# but must not be used by the calibration solver.
			marks.lower = null
			marks.lower_alt = null
		var ref := book.attach(path,["Три четверти","Анфас","Три четверти","Профиль"][i])
		refs.append(ref)
		views.append({"ref":ref,"yaw":yaw,"size":[400,400],"marks":marks})
	var data := {"version":1,"views":views,"calibration":{"origin":"origin","scale":"lower"}}
	var fields := {"name":"Fixture person","look":"Calibration","keep":"Neutral stable marks"}
	var first := book.approve(fields,refs,"","",{},data)
	assert(not first.is_empty() and first.multiview == data)
	var baseline := Calibration.estimate(first.multiview)
	solved(baseline,KNOWN)
	# The author changes the choice of baseline only. Older look, fitted
	# point and selected labels remain immutable, including hidden marks.
	var revised := data.duplicate(true)
	revised.calibration.scale = "lower_alt"
	var second := book.approve(fields,refs,first.character_id,first.look_id,{},revised)
	assert(not second.is_empty() and second.look_revision == 2)
	var later := Calibration.estimate(second.multiview)
	solved(later,KNOWN/2.0)
	assert(Calibration.estimate(book.find(book.key(first)).multiview) == baseline)
	# Real source pixels at known clockwise and counter-clockwise rolls, not
	# values inferred by minimizing the error of the measured mark. A third
	# revision contains new exact bytes, retaining legacy records unchanged.
	var rolled := revised.duplicate(true)
	var rolled_refs := refs.duplicate(true)
	for i in 2:
		var old: Dictionary = revised.views[i]
		var roll: float = [14.0,-18.0][i]
		var scale: float = [80.0,100.0][i]
		var origin := Vector2(150+i*9,70+i*5)
		var path := temp+"/rolled-%d.png" % i
		var marks := draw_fixture(path,i,origin,scale,old.yaw,roll)
		var displacement := Vector2(5.0 if i == 1 else 0.0,4.0*scale/100.0).rotated(deg_to_rad(roll))
		marks["check_mark"] = [marks.freckle[0]+displacement.x,marks.freckle[1]+displacement.y]
		if i == 0:
			var scar := origin+Vector2(-10,20).rotated(deg_to_rad(roll))
			marks["scar"] = [scar.x,scar.y]
		else:
			marks["scar"] = null
		var ref := book.attach(path,old.ref.view)
		assert(not ref.is_empty() and ref.file != old.ref.file)
		rolled_refs[i] = ref
		rolled.views[i] = {"ref":ref,"yaw":old.yaw,"roll":roll,"size":[400,400],"marks":marks}
	# A declared zero on a record with hidden anchors stays a declaration,
	# while the absent key in the unrotated old third view stays absent.
	rolled.views[3]["roll"] = 0.0
	var third := book.approve(fields,rolled_refs,first.character_id,first.look_id,{},rolled)
	assert(not third.is_empty() and third.look_revision == 3 and third.multiview == rolled)
	solved(Calibration.estimate(third.multiview),KNOWN/2.0)
	assert(book.find(book.key(first)).multiview == data and book.find(book.key(second)).multiview == revised)
	assert(not book.find(book.key(first)).multiview.views[0].has("roll"))
	var exact_index := FileAccess.get_file_as_bytes(book.index)
	withheld(first.multiview,0.05)
	withheld(second.multiview,0.025)
	withheld(third.multiview,0.025)
	# Use the persisted revision as the deterministic baseline of the exchange;
	# JSON round-trip may round the unsaved in-memory float coordinates.
	var before: Dictionary = Projects.Storage.read(book.index)
	var first_diagnostics := withheld(before.looks[0].multiview,0.05)
	var second_diagnostics := withheld(before.looks[1].multiview,0.025)
	var third_diagnostics := withheld(before.looks[2].multiview,0.025)
	assert(FileAccess.get_file_as_bytes(book.index) == exact_index)
	assert(book.find(book.key(first)).multiview == data and book.find(book.key(second)).multiview == revised)
	# Include an accepted runtime frame, then hand the editable project to
	# a new author and recompute from the preserved exact observations.
	var job := book.build(id,"start","Fixture frame",[{ "key":book.key(third),"direction":"Анфас","outfit":"","view_yaw":0,"refs":[rolled_refs[1]]}])
	assert(not job.is_empty() and job.cast[0].multiview_reference == rolled.views[1] and book.export_job(temp,job) != "")
	draw_fixture(temp+"/candidate.png",4,Vector2(190,90),90,15)
	var result := book.submit(job.id,temp+"/candidate.png")
	assert(result != "" and book.review(result,true,"Neutral test acceptance"))
	var frame := Brief.asset(book.data.results.back())
	nodes.start.shot = {"back":frame}
	var handoff := projects.send(temp,"Handoff",nodes,book.root)
	assert(handoff != "")
	var other := projects.receive(handoff.path_join("project.json"))
	assert(other != "" and other != id)
	var restored := Brief.new(projects.folder_for(other))
	for ref in refs+rolled_refs:
		assert(restored.intact(ref.file))
		assert(FileAccess.get_file_as_bytes(book.folder.path_join(ref.file)) == FileAccess.get_file_as_bytes(restored.folder.path_join(ref.file)))
	var old_data: Dictionary = restored.find(book.key(first)).multiview
	var new_data: Dictionary = restored.find(book.key(second)).multiview
	var rolled_data: Dictionary = restored.find(book.key(third)).multiview
	assert(rolled_data.views[0].roll == 14.0 and rolled_data.views[1].roll == -18.0)
	assert(not rolled_data.views[2].has("roll") and rolled_data.views[3].has("roll") and rolled_data.views[3].roll == 0.0)
	for old_view in old_data.views+new_data.views:
		assert(not old_view.has("roll"))
	assert(rolled_data.views[0].ref == rolled_refs[0] and rolled_data.views[1].ref == rolled_refs[1])
	assert(restored.data.jobs.back().cast[0].multiview_reference == rolled_data.views[1])
	assert(old_data.calibration.scale == "lower" and new_data.calibration.scale == "lower_alt")
	assert(old_data.views[1].marks.has("scar") and old_data.views[1].marks["scar"] == null)
	assert(not old_data.views[2].marks.has("scar") and old_data.views[3].marks.scar != null)
	var copied_baseline := Calibration.estimate(old_data)
	var copied_later := Calibration.estimate(new_data)
	solved(copied_baseline,KNOWN)
	solved(copied_later,KNOWN/2.0)
	solved(Calibration.estimate(rolled_data),KNOWN/2.0)
	var saved: Dictionary = Projects.Storage.read(book.index)
	assert(old_data == saved.looks[0].multiview and new_data == saved.looks[1].multiview and rolled_data == saved.looks[2].multiview)
	assert(copied_baseline == Calibration.estimate(saved.looks[0].multiview))
	assert(copied_later == Calibration.estimate(saved.looks[1].multiview))
	var copied_index := FileAccess.get_file_as_bytes(restored.index)
	assert(withheld(old_data,0.05) == first_diagnostics)
	assert(withheld(new_data,0.025) == second_diagnostics)
	assert(withheld(rolled_data,0.025) == third_diagnostics)
	assert(FileAccess.get_file_as_bytes(restored.index) == copied_index)
	assert(restored.data == saved)
	var publisher := Publisher.new()
	publisher.template = temp+"/template"
	assert(DirAccess.make_dir_absolute(publisher.template) == OK)
	for name in Publisher.FILES:
		assert(Projects.Storage.write(publisher.template.path_join(name),{"fixture":true}))
	var release := publisher.publish(temp,projects,other,nodes)
	assert(release != "")
	var novel := release.path_join("novel")
	assert(not DirAccess.dir_exists_absolute(novel.path_join("identity")))
	assert(DirAccess.get_files_at(novel.path_join("art")) == PackedStringArray([frame]))
	assert(FileAccess.get_sha256(novel.path_join("art/"+frame)) == FileAccess.get_sha256(temp+"/candidate.png"))
	assert(not refs.any(func(ref): return ref.file.get_basename() == FileAccess.get_sha256(temp+"/candidate.png")))
	assert(not FileAccess.get_file_as_string(novel.path_join("story.json")).contains("calibration"))
	assert(not FileAccess.get_file_as_string(novel.path_join("story.json")).contains("lower_alt"))
	for json in ["project.json","story.json"]:
		var runtime_text := FileAccess.get_file_as_string(novel.path_join(json))
		for author_only in ["check_mark","holdout","predicted","author_identity","\"roll\""]:
			assert(not runtime_text.contains(author_only))
	clean(temp)
	print("PASS calibration author exchange")
	quit()
