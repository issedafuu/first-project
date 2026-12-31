extends SceneTree

const Picture = preload("res://visual/picture.gd")
const Frames = Picture.Frames
const Projects = preload("res://editor/projects.gd")

func _initialize():
	call_deferred("run")

func run():
	var config := {"columns":3,"rows":2,"count":5,"fps":4,"delay":.5,"mode":"pingpong"}
	var actor := {"asset":"frames.png","animation":config,"height":.5}
	var shot := {"actors":[actor]}
	assert(Picture.check(shot) == "")
	for bad in [{"count":7},{"columns":0},{"rows":1.5},{"count":1},{"delay":-1},{"fps":0},{"mode":"bad"},{"fps":INF},{"delay":60}]:
		var broken := config.duplicate()
		broken.merge(bad,true)
		assert(not Frames.valid(broken))
	assert(Picture.check({"actors":[{"asset":"lev","animation":config}]}) != "")
	for i in 10:
		assert(Frames.frame(config,.5+i*.25) == [0,1,2,3,4,3,2,1,0,1][i])
	var temp := "user://frames-%d" % Time.get_ticks_usec()
	assert(DirAccess.make_dir_recursive_absolute(temp+"/art") == OK)
	var image := Image.create_empty(36,16,false,Image.FORMAT_RGBA8)
	assert(image.save_png(temp+"/art/frames.png") == OK)
	var view := Picture.new()
	view.folder = temp+"/art/"
	view.size = Vector2(600,200)
	root.add_child(view)
	view.present(shot)
	var sprite: Sprite2D = view.items[0].sprite
	assert(view.is_processing() and sprite.frame == 0)
	assert(sprite.get_rect().size == Vector2(12,8) and sprite.scale.y == 12.5)
	view._process(.49)
	assert(sprite.frame == 0)
	view._process(1.01)
	assert(sprite.frame == 4)
	view._process(10.25)
	assert(sprite.frame == 3 and view.is_processing())
	view.skip()
	assert(sprite.frame == 0 and not view.is_processing())
	config.mode = "once"
	view.present(shot)
	view._process(2)
	assert(view.items[0].sprite.frame == 4 and not view.is_processing())
	view.present(shot)
	view.skip()
	assert(view.items[0].sprite.frame == 4)
	config.mode = "loop"
	config.delay = 12.0
	view.present(shot)
	view._process(13.5)
	assert(view.items[0].sprite.frame == 1)
	var dialog = preload("res://editor/timeline.gd").new({"shot":shot},temp)
	root.add_child(dialog)
	dialog.popup_centered()
	dialog.seek(13.5)
	assert(dialog.ruler.duration == 14 and dialog.picture.items[0].sprite.frame == 1)
	dialog.seek(12.5)
	assert(dialog.picture.items[0].sprite.frame == 2)
	dialog.hide()
	config.columns = 5
	view.present(shot)
	assert(view.items.is_empty() and view.issues.size() == 1)
	var projects := Projects.new(temp+"/projects")
	assert(projects.create("Сетка",{"start":{"text":"A","shot":shot}},temp) == "")
	assert(projects.error.contains("сетку"))
	view.queue_free()
	await process_frame
	assert(DirAccess.remove_absolute(temp+"/art/frames.png") == OK)
	assert(DirAccess.remove_absolute(temp+"/art") == OK)
	assert(DirAccess.remove_absolute(temp) == OK)
	print("PASS frame animation")
	quit()
