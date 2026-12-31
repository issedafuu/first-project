extends SceneTree

const Picture = preload("res://visual/picture.gd")
const Frames = Picture.Frames
const Projects = preload("res://editor/projects.gd")

func _initialize():
	call_deferred("run")

# Drive actual reader choices with a shared animation atlas. The same visible
# object should not restart or borrow a neighbour's phase when the draw order changes.
func check_shared_atlas(folder: String) -> bool:
	var clip := {"columns":3,"rows":2,"count":5,"fps":4,"mode":"loop"}
	var left := {"asset":"frames.png","x":.2,"animation":clip}
	var right := {"asset":"frames.png","x":.8,"animation":clip}
	var turned := right.duplicate()
	turned.flip = true
	turned.height = .7
	var moved := turned.duplicate()
	moved.x = .7
	var stage = preload("res://reader/stage.gd").new()
	stage.picture.folder = folder
	var shots := [[left],[right,left],[left,right],[turned],[moved],[moved]]
	var ids := ["start","join","reorder","leave","move","cut"]
	for i in ids.size():
		var node := {"text":"Test","shot":{"actors":shots[i],"continuous":i > 0 and i < 5}}
		if i+1 < ids.size():
			node.choices = [{"label":"Next","to":ids[i+1],"id":"next"}]
		stage.data[ids[i]] = node
	root.add_child(stage)
	var view = stage.picture
	view.size = Vector2(800,325)
	view._process(.75)
	var frames := []
	for i in range(1,ids.size()):
		stage.advance(0)
		frames.append(view.items.map(func(it): return it.sprite.frame))
		if i == 1:
			view._process(.25)
	stage.queue_free()
	var expected := [[0,3],[4,1],[1],[1],[0]]
	if frames != expected:
		printerr("Shared atlas phases ",frames," expected ",expected)
		return false
	return true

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
	for i in 5:
		image.fill_rect(Rect2i((i%3)*12,floori(i/3.)*8,12,8),Color.from_hsv(i/5.,1,1))
	assert(image.save_png(temp+"/art/frames.png") == OK)
	if not check_shared_atlas(temp+"/art/"):
		quit(1)
		return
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
	await process_frame
	await process_frame
	var ruler = dialog.ruler
	assert(ruler.animations.size() == 1 and ruler.size.x > 600)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(ruler.xpos(12.5),142)
	ruler._gui_input(press)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = Vector2(ruler.xpos(2.5),142)
	ruler._gui_input(drag)
	assert(dialog.shot.actors[0].animation.delay == 2 and config.delay == 12)
	dialog.seek(2.75)
	assert(dialog.picture.items[0].sprite.frame == 3)
	dialog.hide()
	config.columns = 5
	view.present(shot)
	assert(view.items.is_empty() and view.issues.size() == 1)
	var projects := Projects.new(temp+"/projects")
	assert(projects.create("Сетка",{"start":{"text":"A","shot":shot}},temp) == "")
	assert(projects.error.contains("сетку"))
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = temp+"/dummy.json"
	editor.asset_root = temp
	root.add_child(editor)
	editor.blank()
	editor.compose()
	var composer = editor.get_child(-1)
	assert(composer.animation_button.disabled)
	composer.assign_asset("actors","frames.png")
	assert(not composer.animation_button.disabled)
	var animation = composer.edit_animation()
	await process_frame
	await process_frame
	assert(not animation.is_processing())
	print("Frames dialog ", animation.size, " minimum ", animation.get_contents_minimum_size())
	assert(animation.size.x <= 720 and animation.size.y <= 560)
	animation.fields.columns.value = 5
	assert(animation.get_ok_button().disabled)
	animation.fields.columns.value = 3
	animation.fields.rows.value = 2
	animation.fields.count.value = 5
	animation.fields.fps.value = 4
	animation.playback.select(2)
	animation.playback.item_selected.emit(2)
	assert(not animation.get_ok_button().disabled)
	animation.cursor.value = 4
	assert(animation.preview.region == Rect2(0,8,12,8))
	animation.toggle()
	animation._process(.6)
	assert(animation.cursor.value == 5 and not animation.is_processing())
	animation.confirmed.emit()
	animation.hide()
	assert(composer.shot.actors[0].animation.mode == "once")
	assert(not editor.doc.nodes.start.has("shot"))
	composer.confirmed.emit()
	composer.hide()
	editor.save_doc()
	editor.blank()
	editor.open_doc()
	editor.play("start")
	editor.player.picture.set_process(false)
	await process_frame
	await process_frame
	editor.player.picture._process(.75)
	assert(editor.player.picture.items[0].sprite.frame == 3)
	editor.close_preview()
	editor.queue_free()
	view.queue_free()
	await process_frame
	assert(DirAccess.remove_absolute(temp+"/art/frames.png") == OK)
	assert(DirAccess.remove_absolute(temp+"/art") == OK)
	assert(DirAccess.remove_absolute(temp+"/dummy.json") == OK)
	assert(DirAccess.remove_absolute(temp) == OK)
	print("PASS frame animation")
	quit()
