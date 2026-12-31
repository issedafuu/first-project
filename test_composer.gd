extends SceneTree

const Picture = preload("res://visual/picture.gd")

func _initialize():
	call_deferred("run")

func run():
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = "user://test-composer-%s.json" % Time.get_ticks_usec()
	root.add_child(editor)
	editor.compose()
	var dialog = editor.get_child(-1)
	await process_frame
	await process_frame
	print("Composer ", dialog.size, dialog.assets.size, dialog.controls.size, dialog.overlay.size)
	assert(dialog.size.x <= 1070 and dialog.size.y <= 590)
	assert(dialog.picture.layers() == ["station","lev","canopy"])
	assert(dialog.picture.size == dialog.overlay.size)
	dialog.timeline.get_child(1).value = 1.25
	dialog.preview_motion()
	assert(dialog.picture.motion.zoom == 1.25)
	dialog.stop_preview()
	assert(dialog.picture.fx == null)
	var event = InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	event.position = dialog.picture.items[1].sprite.position
	dialog.drag(event)
	assert(dialog.dragging)
	var move = InputEventMouseMotion.new()
	move.position = event.position - Vector2(dialog.overlay.size.x * .1,0)
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	dialog.drag(move)
	assert(is_equal_approx(dialog.shot.actors[0].x,.45))
	assert(editor.doc.nodes.start.shot.actors[0].x == .55)
	dialog.mirror()
	assert(dialog.picture.items[1].sprite.flip_h)
	dialog.assign_asset("actors","lev")
	dialog.reorder(-1)
	assert(dialog.active == 0 and dialog.shot.actors[1].flip)
	dialog.remove_actor()
	dialog.sliders.height.value = 83
	dialog.confirmed.emit()
	dialog.hide()
	var doc = editor.doc
	assert(doc.nodes.start.shot.actors[0].height == .83)
	editor.undo()
	assert(doc.nodes.start.shot.actors[0].height == .65)
	editor.undo(true)
	editor.save_doc()
	editor.blank()
	editor.open_doc()
	editor.play("start")
	assert(editor.player.picture.layers() == ["station","lev","canopy"])
	assert(editor.player.picture.items[1].sprite.flip_h)
	editor.close_preview()
	editor.compose()
	var next = editor.get_child(-1)
	next.clear_shot()
	var file = editor.path + ".png"
	var sample := Image.create_empty(8,12,false,Image.FORMAT_RGBA8)
	sample.fill(Color.BLUE)
	assert(sample.save_png(file) == OK)
	next.file_role = "back"
	next.import_file(file)
	var first: String = next.shot.back
	next.import_file(file)
	assert(first != next.shot.back)
	assert(next.picture.items[0].sprite.texture.get_size() == Vector2(8,12))
	for path in [file,Picture.Folder + first,Picture.Folder + next.shot.back,editor.path]:
		assert(DirAccess.remove_absolute(path) == OK)
	next.picture.present({})
	next.picture.present(next.shot)
	assert(next.picture.issues == [next.shot.back])
	next.hide()
	assert(doc.nodes.start.shot.back == "station")
	for bad in [{"back":"../x.png"},{"actors":[null]}, {"front":"user://x.jpg"},{"actors":[{"asset":"lev","x":"1"}]}]:
		assert(Picture.check(bad) != "")
	await process_frame
	editor.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	print("PASS shot composer")
	quit()
