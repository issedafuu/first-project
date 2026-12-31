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
	# Keyframed vertical movement and lighting must not flatten the station air.
	var keys := [{"at":0,"x":0,"y":0,"zoom":1},{"at":2,"x":.4,"y":-.6,"zoom":1.5}]
	var depth_shot := {"back":"station","actors":[{"asset":"lev"}],"front":"canopy","motion":{"camera":keys,"life":true},"light":{"power":.2}}
	view.present(depth_shot)
	view._process(2)
	var backdrop: Sprite2D = view.items[0].sprite
	var dust = view.fx.station_air
	assert(dust.get_parent() == backdrop and dust.visible)
	assert(dust.to_global(Vector2(700,150)).is_equal_approx(backdrop.to_global(backdrop.get_rect().position+Vector2(700,150))))
	assert(view.items[2].sprite.get_index() < view.light.get_index() and view.light.get_index() < view.fx.get_index())
	# The steam-to-cup width ratio must survive a two-axis zoom and panel resize.
	var preview := Picture.new()
	root.add_child(preview)
	var train := {"back":"valley","front":"window","motion":{"camera":keys,"life":true}}
	for width in [600,1200,1800]:
		preview.size = Vector2(width,width*.35)
		preview.present(train)
		for at in [0.0,2.0]:
			preview.elapsed = at
			preview.arrange()
			assert(not preview.fx.station_air and preview.fx.atmosphere)
			var window: Sprite2D = preview.fx.foreground
			var rim_px := window.to_global(Vector2(16,66)).distance_to(window.to_global(Vector2(-57,66)))
			assert(is_equal_approx(preview.fx.steam_width(.5)/rim_px,3.0/73.0))
	# Preview and player use one brush; framing, reveal time and skip are unchanged.
	var paint := {"back":"station","motion":{"reveal":true,"entry_seconds":2}}
	for extent in [Vector2(446,175),Vector2(1100,325),Vector2(2200,650),Vector2(1100,162.5)]:
		preview.size = extent
		preview.present(paint)
		var scale_factor := minf(extent.x/1100,extent.y/325)
		assert(is_equal_approx(preview.fx.paint_scale(),scale_factor) and preview.fx.reveal == 0)
		preview._process(1)
		assert(preview.fx.reveal == .5)
		preview.skip()
		assert(preview.fx.reveal == 1 and not preview.is_processing())
		preview.present(paint,false)
		assert(not preview.fx and not preview.is_processing())
	preview.queue_free()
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
