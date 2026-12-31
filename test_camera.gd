extends SceneTree

const Picture = preload("res://visual/picture.gd")

func _initialize():
	call_deferred("run")

func run():
	var player = preload("res://main.tscn").instantiate()
	root.add_child(player)
	await process_frame
	await process_frame
	var view = player.picture
	assert(view.size.x == 1100 and player.size.y <= 640)
	var initial = player.story.snapshot()
	for direction in [-1,0,1]:
		var shot = player.data.start.shot.duplicate(true)
		shot.motion.pan = direction
		shot.motion.zoom = 1.65
		view.present(shot)
		var back = view.items[0].sprite
		var air: Node2D = back.get_node("StationAir")
		assert(air == view.fx.station_air and air.visible)
		assert(back.get_index() < view.items[1].sprite.get_index())
		assert(view.items[1].sprite.get_index() < view.items[2].sprite.get_index())
		assert(view.fx.get_index() > view.items[2].sprite.get_index())
		assert(air.position.is_equal_approx(back.get_rect().position))
		var sample := Vector2(700,150)
		var initial_point := air.to_global(sample)
		var initial_scale = back.scale.x
		assert(view.fx.reveal == 0 and view.fx.atmosphere)
		view._process(.55)
		assert(is_equal_approx(view.fx.reveal,.5))
		view._process(.55)
		assert(view.fx.reveal == 1)
		for i in 32:
			view._process(.2)
			var rect = back.transform * back.get_rect()
			assert(rect.grow(0.01).encloses(Rect2(Vector2.ZERO,view.size)))
		assert(air.to_global(sample).distance_to(initial_point) > 1)
		assert(air.to_global(sample).is_equal_approx(back.to_global(back.get_rect().position+sample)))
		assert(back.scale.x > initial_scale)
		assert(signf(view.size.x*.5 - back.position.x) == direction)
		var end = back.transform
		view.present(shot)
		var click := InputEventMouseButton.new()
		click.pressed = true
		click.button_index = MOUSE_BUTTON_LEFT
		view._gui_input(click)
		assert(view.stopped and not view.is_processing() and not view.fx.atmosphere)
		assert(view.items[0].sprite.transform.is_equal_approx(end))
		assert(not view.fx.station_air.visible)
		assert(player.story.snapshot() == initial)
	player.restart()
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_K
	player._unhandled_key_input(key)
	assert(view.stopped and view.fx.reveal == 1)
	var cut = view.items[0].sprite.transform
	player.advance(0)
	assert(view.items[0].sprite.transform.is_equal_approx(cut))
	assert(view.layers()[0] == "empty")
	assert(view.fx.station_air.visible and view.fx.station_air.get_parent() == view.items[0].sprite)
	player.advance(0)
	assert(view.fx.preset == "window" and not view.stopped)
	assert(not view.fx.station_air)
	for i in 4:
		await process_frame
	view._process(2.5)
	var clock = view.life_time
	var train_cut = view.items[0].sprite.transform
	player.advance(0)
	assert(view.life_time == clock and view.items[0].sprite.transform.is_equal_approx(train_cut))
	player.restart()
	assert(view.fx.reveal == 0 and view.fx.preset == "canopy")
	view.present({})
	assert(not view.is_processing() and view.fx == null and view.get_child_count() == 0)
	for bad in [{"pan":-2},{"seconds":0},{"life":"true"},{"reveal":1},{"zoom":INF}]:
		assert(Picture.check({"motion":bad}) != "")
	player.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	print("PASS camera and replay")
	quit()
