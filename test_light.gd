extends SceneTree

const Picture = preload("res://visual/picture.gd")

func _initialize():
	call_deferred("run")

func run():
	for light in [{"power":-1},{"x":2},{"tone":"bad"},{"pulse":INF},{"shade":"1"},{"radius":0},{"invalid":1},[]]:
		assert(Picture.check({"light":light}) != "")
	for motion in [{"entry":"bad"},{"entry":"black","reveal":true},{"entry_seconds":0}]:
		assert(Picture.check({"motion":motion}) != "")
	var view := Picture.new()
	view.size = Vector2(800,300)
	root.add_child(view)
	var shot := {"back":"station","light":{"tone":"cool","x":.3,"y":.7,"pulse":1.0},
		"motion":{"zoom":1.3,"pan":.5,"seconds":2,"entry":"black","entry_seconds":8}}
	assert(Picture.check(shot) == "")
	view.present(shot)
	var gain: float = view.light.strength
	assert(view.fx.entry == "black" and view.fx.reveal == 0)
	view._process(4)
	assert(view.light.strength != gain and view.fx.reveal == .5 and view.is_processing())
	var center := view.light.center
	assert(center.is_equal_approx(Vector2(800*(.5-.2*1.3-.075),300*(.5+.2*1.3))))
	var dialog = preload("res://editor/timeline.gd").new({"shot":shot})
	root.add_child(dialog)
	dialog.popup_centered()
	dialog.seek(4)
	assert(dialog.picture.light.strength == view.light.strength)
	assert(dialog.picture.fx.reveal == view.fx.reveal)
	dialog.hide()
	view.skip()
	assert(view.light.strength == gain and view.fx.reveal == 1 and not view.is_processing())
	shot.motion.entry = "white"
	shot.light.pulse = 0
	view.present(shot)
	view._process(7)
	assert(view.is_processing() and view.fx.entry == "white")
	view._process(1)
	assert(not view.is_processing() and view.fx.reveal == 1)
	view.present({"back":"station","light":{"shade":.4}})
	assert(view.light and not view.fx and not view.is_processing())
	view.present({})
	assert(not view.light and not view.fx and view.get_child_count() == 0)
	var composer = preload("res://editor/composer.gd").new({"back":"station","motion":{"pan":.25,"reveal":true}})
	root.add_child(composer)
	composer.popup_centered()
	var look = composer.edit_look()
	await process_frame
	await process_frame
	assert(look.size.x <= 1070 and look.size.y <= 590)
	assert(look.entry.selected == 1 and not look.controls.x.editable)
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = look.overlay.size*Vector2(.6,.3)
	look.position_light(click)
	assert(look.shot.light.x == .6 and look.shot.light.y == .3)
	assert(look.controls.x.editable and not composer.shot.has("light"))
	look.controls.radius.value = 25
	assert(look.preview.light.config.radius == .25)
	look.entry.select(2)
	look.transition()
	look.duration.value = 3.0
	look.play()
	assert(look.preview.fx.entry == "black" and look.preview.fx.reveal == 0)
	look.preview._process(1.5)
	assert(look.preview.fx.reveal == .5)
	look.confirmed.emit()
	look.hide()
	assert(Picture.check(composer.shot) == "")
	assert(composer.shot.motion.pan == .25 and not composer.shot.motion.has("reveal"))
	assert(composer.shot.light.radius == .25)
	look = composer.edit_look()
	look.entry.select(0)
	look.transition()
	look.source.select(0)
	look.change_light(0)
	assert(look.shot.motion == {"pan":.25} and not look.shot.has("light"))
	look.hide()
	assert(composer.shot.has("light"))
	composer.hide()
	view.queue_free()
	await process_frame
	await process_frame
	print("PASS light and transitions")
	quit()
