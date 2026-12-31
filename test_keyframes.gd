extends SceneTree

const Picture = preload("res://visual/picture.gd")
const Camera = Picture.Camera

func _initialize():
	call_deferred("run")

func run():
	var keys := [{"at":0,"zoom":1,"x":0,"y":0,"ease":"linear"},
		{"at":2,"zoom":1.4,"x":-1,"y":1,"ease":"hold"},
		{"at":4,"zoom":1.25,"x":1,"y":-1},
		{"at":12,"zoom":1.1,"x":0,"y":0}]
	var shot := {"back":"station","motion":{"camera":keys},"light":{"x":.5,"y":.5}}
	assert(Picture.check(shot) == "")
	for bad in [{"at":0},{"zoom":.9},{"x":1.1},{"ease":"jump"},{"y":INF}]:
		var broken := keys.duplicate(true)
		broken[1].merge(bad,true)
		assert(not Camera.valid(broken))
	assert(not Camera.valid([]) and not Camera.valid([keys[1],keys[2]]))
	var view := Picture.new()
	view.size = Vector2(940,320)
	root.add_child(view)
	view.present(shot)
	view.set_process(false)
	view._process(1)
	assert(is_equal_approx(view.vertical,.2) and is_equal_approx(view.offset,-.2))
	assert(view.light.center.is_equal_approx(Vector2(376,192)))
	assert(view.light.center.is_equal_approx(view.items[0].sprite.position))
	for i in 121:
		view.elapsed = i*.1
		view.arrange()
		var sprite = view.items[0].sprite
		var rect = sprite.transform * sprite.get_rect()
		assert(rect.grow(.01).encloses(Rect2(Vector2.ZERO,view.size)))
	assert(Camera.sample(keys,2) == Camera.sample(keys,3.99))
	assert(Camera.sample(keys,4) == Camera.pose(keys[2]))
	view.present(shot)
	view.skip()
	assert(view.elapsed == 12 and is_equal_approx(view.zoom,1.1))
	var motion := {"zoom":1.5,"pan":.25,"seconds":4,"delay":1}
	var converted := Camera.from_simple(motion)
	view.present({"back":"station","motion":motion})
	for i in 51:
		view.elapsed = i*.1
		view.arrange()
		assert(Camera.sample(converted,view.elapsed).is_equal_approx(Vector3(view.zoom,view.offset,0)))
	var dialog = preload("res://editor/timeline.gd").new({"shot":shot})
	root.add_child(dialog)
	dialog.popup_centered()
	await process_frame
	await process_frame
	assert(dialog.ruler.duration == 12 and not dialog.numbers.has("delay"))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(dialog.ruler.xpos(2),42)
	dialog.ruler._gui_input(press)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = Vector2(dialog.ruler.xpos(3),42)
	dialog.ruler._gui_input(drag)
	assert(dialog.shot.motion.camera[1].at == 3 and keys[1].at == 2)
	assert(dialog.ruler.cursor == 3 and is_equal_approx(dialog.picture.zoom,1.4))
	dialog.hide()
	var composer = preload("res://editor/composer.gd").new({"back":"station","motion":motion})
	root.add_child(composer)
	composer.popup_centered()
	var edit = composer.edit_keys()
	await process_frame
	await process_frame
	assert(edit.size.x < 1070 and edit.size.y < 575)
	assert(not edit.preview.is_processing() and not composer.shot.motion.has("camera"))
	edit.seek(2.5)
	var before := Camera.sample(converted,2.5)
	edit.insert()
	assert(edit.selected == 2 and edit.keys.size() == 4)
	assert(before.is_equal_approx(Camera.sample(edit.keys,2.5)))
	edit.fields.zoom.value = 1.4
	edit.fields.y.value = -.5
	edit.change_ease(2)
	edit.toggle()
	edit._process(.5)
	assert(is_equal_approx(edit.preview.vertical,-.2) and is_equal_approx(edit.preview.zoom,1.4))
	edit.seek(2.5)
	edit.insert()
	assert(edit.keys.size() == 4)
	edit.confirmed.emit()
	edit.hide()
	assert(Camera.valid(composer.shot.motion.camera) and not composer.timeline.get_child(1).editable)
	edit = composer.edit_keys()
	edit.select(2)
	edit.erase()
	assert(edit.keys.size() == 3 and composer.shot.motion.camera.size() == 4)
	edit.applied.emit([])
	edit.hide()
	assert(composer.shot.motion == motion and composer.timeline.get_child(1).editable)
	composer.hide()
	view.queue_free()
	await process_frame
	await process_frame
	print("PASS camera keys")
	quit()
