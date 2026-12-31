extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var stage = preload("res://main.tscn").instantiate()
	stage.slot = "user://visual-%s.save" % Time.get_ticks_usec()
	root.add_child(stage)
	await process_frame
	await process_frame
	var view = stage.get_node_or_null("Picture")
	assert(view != null, "Missing picture stage")
	assert(view.layers() == ["station", "lev", "canopy"])
	var first = weakref(view.get_child(1))
	stage.advance(1)
	stage.quick_save()
	stage.advance(0)
	assert(view.layers() == ["valley", "window"])
	assert(stage.story.current == "train")
	await process_frame
	assert(first.get_ref() == null)
	stage.quick_load()
	assert(stage.story.current == "bench")
	assert(view.layers() == ["station", "lev", "canopy"])
	stage.data = {"start":{"text":"Тишина"}}
	stage.restart()
	assert(view.layers().is_empty() and not view.visible)
	assert(DirAccess.remove_absolute(stage.slot) == OK)
	stage.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	print("PASS visual stage")
	quit()
