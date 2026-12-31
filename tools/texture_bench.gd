extends SceneTree

const Picture = preload("res://visual/picture.gd")

func _initialize():
	call_deferred("run")

func clean(temp: String, sources: Array):
	for id in sources:
		var path := temp.path_join(id)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(temp)

func run():
	var temp := "user://texture-bench-"+Crypto.new().generate_random_bytes(12).hex_encode()
	if DirAccess.make_dir_absolute(temp) != OK:
		quit(1)
		return
	var image := Image.create_empty(1920,1080,false,Image.FORMAT_RGBA8)
	var sources := ["one.png","two.png","three.png"]
	for i in sources.size():
		for y in 108:
			image.fill_rect(Rect2i(0,10*y,1920,10),Color.from_hsv(y/108.0,.4,.4+i*.2))
		if image.save_png(temp.path_join(sources[i])) != OK:
			clean(temp,sources)
			quit(1)
			return
	image = null
	var reports := []
	for limit in [0,16,16,0]:
		var view := Picture.new()
		view.folder = temp+"/"
		view.size = Vector2(1100,325)
		if "reuse_limit" in view:
			view.reuse_limit = limit*1024*1024
		elif limit != 0:
			view.free()
			continue
		root.add_child(view)
		var timings := []
		var first := []
		var previous := {}
		var warm_reuses := 0
		for i in 27:
			var id: String = sources[i%3]
			var start := Time.get_ticks_usec()
			view.present({"back":id},true,true)
			var cost := Time.get_ticks_usec()-start
			if view.layers() != [id] or not view.cache.has(id):
				view.free()
				clean(temp,sources)
				quit(1)
				return
			# Instance IDs do not keep discarded images alive. Outside the timed interval.
			var instance_id: int = view.cache[id].get_instance_id()
			if previous.has(id):
				var reused: bool = previous[id] == instance_id
				if reused != (limit > 0):
					printerr("Texture reuse mismatch: budget %d MiB, %s, cut %d" % [limit,id,i])
					view.free()
					clean(temp,sources)
					quit(1)
					return
				warm_reuses += int(reused)
			previous[id] = instance_id
			if i < 3:
				first.append(cost)
			else:
				timings.append(cost)
			await process_frame
		timings.sort()
		reports.append({"budget_mib":limit,"first_us":first,"warm_p50_us":timings[11],
			"warm_p95_us":timings[22],"warm_reuses":warm_reuses,"retained":view.retained_bytes if "retained_bytes" in view else 0})
		view.queue_free()
		await process_frame
	clean(temp,sources)
	for report in reports:
		print("TEXTURES ",JSON.stringify(report))
	quit()
