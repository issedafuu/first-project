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
	assert(center.is_equal_approx(Vector2(800*(.5-.2*1.3-.15),300*(.5+.2*1.3))))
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
	view.queue_free()
	await process_frame
	await process_frame
	print("PASS light and transitions")
	quit()
