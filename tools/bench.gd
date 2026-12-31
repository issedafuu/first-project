extends SceneTree

# Use a private, disposable path so a benchmark cannot touch a player's saves.
func _initialize():
	call_deferred("run")

func percentile(values: Array, p: float) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return snappedf(sorted[clampi(ceili(sorted.size()*p)-1,0,sorted.size()-1)]/1000.0,.001)

func run():
	var start := Time.get_ticks_usec()
	var stage = load("res://main.tscn").instantiate()
	stage.slot = "user://probe-%d.save" % Time.get_ticks_usec()
	root.add_child(stage)
	var ready := Time.get_ticks_usec()
	await process_frame
	await process_frame
	var data := {"start_ms":ready/1000.0,"create_ms":(ready-start)/1000.0,
		"first_frame_ms":Time.get_ticks_usec()/1000.0}
	var frames := []
	var cuts := []
	var cold := []
	var resources := []
	for i in 12:
		for choice in [i%2,0,0,-1]:
			var t := Time.get_ticks_usec()
			if choice < 0:
				stage.restart()
			else:
				stage.advance(choice)
			var cost := Time.get_ticks_usec()-t
			if i == 0:
				cold.append(cost/1000.0)
			else:
				cuts.append(cost)
			await process_frame
			for j in 3:
				var previous := Time.get_ticks_usec()
				await process_frame
				frames.append(Time.get_ticks_usec()-previous)
		resources.append([get_node_count(),OS.get_static_memory_usage(),Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)])
	data.cold_ms = cold
	data.cut_p50_ms = percentile(cuts,.5)
	data.cut_p95_ms = percentile(cuts,.95)
	data.frame_p50_ms = percentile(frames,.5)
	data.frame_p95_ms = percentile(frames,.95)
	data.warm = resources[3]
	data.end = resources.back()
	data.peak_bytes = OS.get_static_memory_peak_usage()
	if "--layers" in OS.get_cmdline_user_args():
		data.layers = measure_layers(stage.picture)
		if data.layers.is_empty():
			printerr("Layer benchmark could not run")
			quit(1)
			return
	print("BENCH ",JSON.stringify(data))
	stage.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	quit()

# Same sheet used eight times, with independent animation phases. No GPU throughput claim.
func measure_layers(view) -> Dictionary:
	var folder := "user://probe-"+Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(folder) != OK:
		return {}
	var image := Image.create_empty(1024,512,false,Image.FORMAT_RGBA8)
	for i in 8:
		image.fill_rect(Rect2i(i%4*256,floori(i/4.0)*256,256,256),Color.from_hsv(i/8.0,.4,.7))
	var path := folder+"/sheet.png"
	if image.save_png(path) != OK:
		DirAccess.remove_absolute(folder)
		return {}
	var actors := []
	for i in 8:
		actors.append({"asset":"sheet.png","x":(i+.5)/8.0,"height":.3,
			"animation":{"columns":4,"rows":2,"count":8,"fps":8+i,"delay":i*.1,"mode":"pingpong"}})
	view.folder = folder+"/"
	view.present({"back":"station","actors":actors,"light":{"pulse":.5},"motion":{"zoom":1.1,"pan":.25}})
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)
	if view.items.size() != 9 or view.cache.size() != 2 or not view.light:
		return {}
	var timings := []
	var initial: int = view.get_child_count()
	for i in 610:
		var tick := Time.get_ticks_usec()
		view._process(1.0/60)
		if i >= 10:
			timings.append(Time.get_ticks_usec()-tick)
	if view.get_child_count() != initial or view.cache.size() != 2:
		return {}
	return {"p50_ms":percentile(timings,.5),"p95_ms":percentile(timings,.95),"children":initial,
		"textures":view.cache.size(),"ticks":timings.size(),"peak_bytes":OS.get_static_memory_peak_usage()}
