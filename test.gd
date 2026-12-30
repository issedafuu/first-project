extends SceneTree

func _initialize():
	call_deferred("run")

func run():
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
	print("PASS both routes and restart")
	quit()
