extends SceneTree

const Lib = preload("res://sound/library.gd")
const Mixer = preload("res://sound/mixer.gd")

func _initialize():
	call_deferred("run")

func run():
	var points := [{"at":2,"gain":.25},{"at":3,"gain":.75},{"at":4,"gain":0}]
	var config := {"bed":{"clip":"wind","curve":points,"gain":.8},"fade":1.0}
	assert(Lib.check(config) == "")
	for bad in [null,[null],[{"at":-1,"gain":0}],[{"at":0,"gain":2}],[points[0],points[0]],[points[1],points[0]]]:
		assert(Lib.check({"bed":{"clip":"wind","curve":bad}}) != "")
	assert(Lib.check({"cues":[{"clip":"buzz","at":1,"curve":points}]}) != "")
	assert(Lib.level(points,1) == .625 and Lib.level(points,2.5) == .5)
	assert(Lib.level([{"at":0,"gain":.25}],0) == .25)
	var mix := Mixer.new()
	var probe := Mixer.new()
	root.add_child(mix)
	root.add_child(probe)
	mix.enter(config)
	var player = mix.channels.bed.player
	var previous := 0.0
	for at in [.5,1.0,2.0,2.5,3.0,4.5]:
		mix._process(at-previous)
		probe.audition(config,at)
		assert(is_equal_approx(mix.channels.bed.gain,probe.channels.bed.gain))
		assert(is_equal_approx(player.volume_linear,.8*Lib.level(points,at)*smoothstep(0,1,at)*Mixer.HEADROOM))
		previous = at
	mix._process(.5)
	assert(not mix.is_processing())
	mix.enter({"bed":{"clip":"wind","gain":.8},"fade":1})
	assert(mix.channels.bed.player == player and mix.channels.bed.gain == 0)
	mix._process(.5)
	assert(is_equal_approx(mix.channels.bed.gain,.4))
	mix.enter(config)
	mix.pause_all(true)
	mix._process(2)
	assert(mix.time == 0)
	mix.pause_all(false)
	mix._process(2)
	mix.silence(true)
	assert(player.volume_linear < .0001)
	mix.silence(false)
	assert(is_equal_approx(player.volume_linear,.2*Mixer.HEADROOM))
	mix.enter({"bed":{"clip":"rails"},"fade":2})
	mix._process(1)
	assert(is_equal_approx(mix.outgoing.bed.gain,.1))
	var timeline = preload("res://editor/timeline.gd").new({"audio":config})
	root.add_child(timeline)
	timeline.popup_centered()
	var dialog = timeline.edit_volume()
	await process_frame
	await process_frame
	assert(dialog.size.x <= 1070 and dialog.size.y < 580)
	var plot = dialog.plot
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = plot.point(1,.5)
	plot._gui_input(click)
	assert(plot.selected == 0 and plot.points.size() == 4)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = plot.point(1.5,.4)
	plot._gui_input(drag)
	assert(plot.points[0].at == 1.5 and is_equal_approx(plot.points[0].gain,.4))
	assert(timeline.audio.bed.curve.size() == 3)
	dialog.rewind()
	dialog.toggle()
	dialog._process(1.5)
	assert(is_equal_approx(dialog.mixer.channels.bed.gain,.32))
	dialog.stop()
	dialog.commit()
	dialog.hide()
	timeline.assign_clip("rails","bed")
	assert(timeline.audio.bed.curve.size() == 4)
	timeline.seek(1.5)
	timeline.toggle()
	assert(is_equal_approx(timeline.mix.channels.bed.gain,.32))
	dialog = timeline.edit_volume()
	dialog.erase()
	dialog.hide()
	assert(timeline.audio.bed.curve.size() == 4)
	timeline.hide()
	mix.reset()
	probe.reset()
	mix.queue_free()
	probe.queue_free()
	await process_frame
	await create_timer(.35).timeout
	print("PASS volume automation")
	quit()
