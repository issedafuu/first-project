extends SceneTree

const Picture = preload("res://visual/picture.gd")

func _initialize():
	call_deferred("run")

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
			quit(1)
			return
	image = null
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
		for i in 27:
			var id: String = sources[i%3]
			var start := Time.get_ticks_usec()
			view.present({"back":id},true,true)
			var cost := Time.get_ticks_usec()-start
			if view.layers() != [id]:
				quit(1)
				return
			if i < 3:
				first.append(cost)
			else:
				timings.append(cost)
			await process_frame
		timings.sort()
		print("TEXTURES ",JSON.stringify({"budget_mib":limit,"first_us":first,"warm_p50_us":timings[11],
			"warm_p95_us":timings[22],"retained":view.retained_bytes if "retained_bytes" in view else 0}))
		view.queue_free()
		await process_frame
	for id in sources:
		DirAccess.remove_absolute(temp.path_join(id))
	DirAccess.remove_absolute(temp)
	quit()
