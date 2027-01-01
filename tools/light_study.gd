extends SceneTree
# Run with godot --headless -s tools/light_study.gd [-- output-directory]
const Model = preload("res://editor/blocking.gd")
const Volume = preload("res://editor/volume.gd")
const Proof = preload("res://editor/ink_proof.gd")

func _initialize():
	var args := OS.get_cmdline_user_args()
	var state := Model.fresh()
	state.set_id = 1
	state.relief = true
	state.actors[0].fabric = Model.fabric_settings(1)
	state.view.merge({"orbit":0,"elevation":0,"aim_y":1.35,"distance":2.4,"altitude":26},true)
	for shot in ["window","portrait"]:
		if shot == "portrait":
			Model.focus(state,0)
		var prev := Volume.new()
		for angle in [-68,68]:
			state.view.azimuth = angle
			var v := Volume.new()
			var stamp := Time.get_ticks_usec()
			var img := v.study(state,512,1,prev.panels)
			var ms := (Time.get_ticks_usec()-stamp)*.001
			if angle > 0:
				assert(v.depth == prev.depth and v.normals_buffer == prev.normals_buffer)
				assert(v.eye_ids == prev.eye_ids and v.visible_eyes() == prev.visible_eyes())
			var stats := Proof.planes(Proof.page_copy(img),{"near":[.30,.76,.70,1.],"focus":[.40,.1,.60,.55],"far":[.12,.10,.26,.72]})
			print(shot," ",angle," ms=",roundi(ms)," MiB=",snappedf(OS.get_static_memory_usage()/1048576.,.1)," A01 edges=",Vector3(stats.near.edges,stats.focus.edges,stats.far.edges)," lids=",v.visible_eyes())
			regions(v)
			if args:
				assert(img.save_png(args[0].path_join(shot+str(angle)+".png")) == OK)
			prev = v
	quit()

# Regions in metres relative to the neutral head. Count only visible samples.
func regions(v: Volume):
	var inv := v.camera.inverse()
	var totals := {}
	for i in v.depth.size():
		var d := v.depth[i]
		var x := i%v.width
		var y := i/v.width
		var p := inv*Vector3((x+.5-v.width*.5)*d/v.lens,(v.height*.5-y-.5)*d/v.lens,-d)-Vector3(0,1.654,0)
		var key := ""
		match v.surfaces[i]:
			Volume.Surface.SKIN:
				if absf(p.x) > .098 and absf(p.y)<.04: key="ear"
				elif p.y < -.125: key="neck"
				elif p.y < -.01 and p.y > -.04:
					if absf(p.x)<.016: key="nose"
					elif absf(p.x)>.032 and absf(p.x)<.068: key="cheek"
			Volume.Surface.CLOTH: key="collar" if p.y>-.22 and absf(p.x)<.14 else "cloth"
			Volume.Surface.ROOM: key="frame" if absf(p.x)<.028 and p.y>-.7 else "wall"
			Volume.Surface.EYE: key="lid"
		if not key:
			continue
		key += "-" if p.x<0 else "+"
		var data: Vector3 = totals.get(key,Vector3.ZERO)
		totals[key] = data + Vector3(1,v.image.get_pixel(x,y).r8,int(v.shadow[i]==2))
	totals.sort()
	var parts := PackedStringArray()
	for key in totals:
		var t: Vector3 = totals[key]
		parts.append("%s %.1f (%d/%d)"%[key,t.y/t.x,t.z,t.x])
	print(", ".join(parts))
