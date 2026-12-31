extends SceneTree

func _initialize():
	call_deferred("run")

func run():
	var validate = preload("res://validate.gd")
	var data = preload("res://demo.json").data.duplicate(true)
	assert(validate.check(data) == "")
	assert(validate.check({}) == "missing start")
	data.start.choices[0].to = "bad"
	assert(validate.check(data).contains("missing target"))
	data.start.choices[0].to = "pocket"
	data.start.choices[1].id = "go_pocket"
	assert(validate.check(data).contains("duplicate"))
	data.start.choices = []
	assert(validate.check(data).contains("empty"))
	var blocked = preload("res://story.gd").new(data)
	blocked.current = "train"
	assert(blocked.status() == "blocked")
	assert(not blocked.choose(0))
	blocked.current = "left"
	assert(blocked.status() == "end")
	var stage = preload("res://main.tscn").instantiate()
	root.add_child(stage)
	for i in 2:
		assert(stage.story.flags.is_empty())
		assert(not stage.story.choose(-1))
		stage.box.get_child(2+i).pressed.emit()
		stage.box.get_child(2).pressed.emit()
		assert(stage.story.current == "train")
		assert(stage.story.options().size() == 1)
		stage.box.get_child(2).pressed.emit()
		assert(stage.story.current == ["left","right"][i])
		assert(stage.story.options().is_empty())
		stage.box.get_child(2).pressed.emit()
		assert(stage.story.current == "start")
	stage.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	print("PASS both routes and restart")
	quit()
