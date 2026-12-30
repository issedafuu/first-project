extends SceneTree

func _initialize():
	var nodes: Dictionary = preload("res://demo.json").data
	var problem := preload("res://validate.gd").check(nodes)
	if not problem.is_empty():
		printerr(problem)
		quit(1)
		return
	var story = preload("res://story.gd").new(nodes)
	print(JSON.stringify(story.summary()))
	for id in OS.get_cmdline_user_args():
		var i: int = story.summary().choices.find(id)
		if i < 0 or not story.choose(i):
			printerr("Unavailable: ", id, " at ", story.current)
			quit(1)
			return
		print(JSON.stringify(story.summary()))
	quit(1 if story.status() == "blocked" else 0)
