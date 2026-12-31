extends SceneTree

const Picture = preload("res://visual/picture.gd")

func _initialize():
	call_deferred("run")

func run():
	var temp := "user://texture-test-%d" % Time.get_ticks_usec()
	assert(DirAccess.make_dir_absolute(temp) == OK)
	var image := Image.create_empty(16,16,false,Image.FORMAT_RGBA8)
	for id in ["a.png","b.png","c.png","d.png"]:
		assert(image.save_png(temp+"/"+id) == OK)
	var view := Picture.new()
	view.folder = temp+"/"
	view.reuse_limit = 2048
	root.add_child(view)
	view.present({"back":"a.png"})
	var first = view.cache["a.png"]
	view.present({"back":"b.png"})
	view.present({"back":"c.png"})
	assert(view.retained_bytes == 2048 and view.retained.size() == 2)
	view.present({"back":"a.png"})
	assert(view.cache["a.png"] == first and view.retained_bytes == 2048)
	view.present({"back":"d.png"})
	assert(not view.retained.has("b.png") and view.retained.has("a.png"))
	view.reuse_limit = 1024
	assert(view.retained.size() == 1 and view.retained.has("a.png"))
	assert(DirAccess.remove_absolute(temp+"/a.png") == OK)
	view.present({"back":"a.png"})
	assert(view.issues == ["a.png"] and not view.retained_bytes)
	view.present({"back":"c.png"})
	view.present({"back":"b.png"})
	assert(view.retained_bytes == 1024)
	view.notification(Node.NOTIFICATION_OS_MEMORY_WARNING)
	assert(view.retained_bytes == 0 and view.cache.has("b.png"))
	view.present({"back":"d.png"})
	view.folder = temp+"/other/"
	assert(view.cache.is_empty() and not view.retained_bytes)
	view.present({"back":"b.png"})
	assert(view.issues == ["b.png"])
	view.folder = temp+"/"
	view.reuse_limit = 512
	view.present({"back":"b.png"})
	view.present({"back":"d.png"})
	assert(view.retained.is_empty())
	view.queue_free()
	await process_frame
	for id in DirAccess.get_files_at(temp):
		assert(DirAccess.remove_absolute(temp+"/"+id) == OK)
	assert(DirAccess.remove_absolute(temp) == OK)
	print("PASS texture budget")
	quit()
