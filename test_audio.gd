extends SceneTree

const Lib = preload("res://sound/library.gd")

func _initialize():
	call_deferred("run")

func bridge_test(stage):
	var mix = stage.mixer
	var cues := [{"at":0.0,"clip":"buzz","bridge":true,"gain":0.52},
		{"at":0.1,"clip":"cloth"},{"at":5.0,"clip":"buzz","bridge":true}]
	stage.data = {
		"start":{"text":"A","audio":{"cues":cues},"choices":[{"id":"go","label":"A","to":"cut"}]},
		"cut":{"text":"B","audio":{"cues":[{"at":0.0,"clip":"cloth"}]},"choices":[{"id":"go","label":"B","to":"end"}]},
		"end":{"text":"C"}}
	stage.restart()
	mix._process(.12)
	assert(mix.events.size()==2 and mix.pending.size()==1)
	var ringing = mix.events[0]
	var other = mix.events[1]
	stage.advance(0)
	assert(mix.events.size()==2 and mix.events[0]==ringing and ringing.playing)
	assert(not other.is_inside_tree() and mix.pending.is_empty())
	assert(not ringing.has_meta("bridge") and cues[0].bridge)
	mix.pause_all(true)
	assert(ringing.stream_paused)
	mix.pause_all(false)
	mix.silence(true)
	assert(ringing.volume_linear < .0001)
	mix.silence(false)
	assert(is_equal_approx(ringing.volume_linear,.52*mix.HEADROOM))
	stage.advance(0,true)
	assert(mix.events.is_empty() and not ringing.is_inside_tree())
	stage.restart()
	stage.quick_save()
	stage.advance(0)
	stage.quick_load()
	assert(mix.events.is_empty() and mix.pending.is_empty())
	stage.restart()
	var first = mix.events[0]
	stage.restart()
	assert(mix.events.size()==1 and mix.events[0]!=first and not first.is_inside_tree())
	mix.enter({},true,true)
	assert(mix.events.is_empty())
	mix.enter({"cues":cues})
	mix.audition({},0.0)
	assert(mix.events.is_empty() and mix.pending.is_empty())
	assert(Lib.check({"cues":[{"clip":"buzz","at":0.0,"bridge":1}]}) != "")
	assert(Lib.check({"bed":{"clip":"wind","bridge":true}}) != "")

func run():
	var cap := AudioEffectCapture.new()
	AudioServer.add_bus_effect(0,cap)
	var stage = preload("res://main.tscn").instantiate()
	stage.slot = "user://audio-test-%s.save" % Time.get_ticks_usec()
	root.add_child(stage)
	var mix = stage.mixer
	var wind = mix.channels.bed.player
	mix._process(.6)
	assert(is_equal_approx(mix.channels.bed.gain,.29))
	mix._process(.6)
	while wind.get_playback_position() < .08:
		await process_frame
	cap.clear_buffer()
	while cap.get_frames_available() < 2048:
		await process_frame
	var peak := 0.0
	for frame in cap.get_buffer(cap.get_frames_available()):
		peak = maxf(peak,absf(frame.x))
	print("Captured wind peak ",peak)
	assert(peak > .0001 and peak < .9)
	AudioServer.remove_bus_effect(0,0)
	var pos: float = wind.get_playback_position()
	stage.advance(0)
	assert(wind == mix.channels.bed.player and wind.get_playback_position() >= pos)
	assert(mix.pending.size() == 1)
	mix._process(.07)
	assert(mix.events.size() == 1)
	stage.advance(0)
	assert(mix.events.is_empty() and mix.outgoing.bed.player == wind)
	var rails = mix.channels.bed.player
	assert(rails != wind)
	mix._process(.6)
	assert(is_equal_approx(mix.channels.bed.gain,mix.outgoing.bed.gain))
	stage.quick_save()
	var overlay = stage.open_editor(stage.slot + ".draft")
	assert(rails.stream_paused and wind.stream_paused)
	mix._process(2)
	assert(mix.time == .6)
	overlay.play("train")
	var preview = overlay.player.mixer
	assert(preview.channels.bed.player != rails and not preview.suspended)
	assert(preview.outgoing.is_empty() and preview.get_child_count() == 1)
	overlay.close_preview()
	assert(preview.get_child_count() == 0)
	overlay.leave()
	assert(not rails.stream_paused and not mix.suspended)
	mix._process(.8)
	assert(mix.outgoing.is_empty() and mix.events.size() == 1)
	stage.quick_load()
	assert(mix.pending.is_empty() and mix.events.is_empty())
	mix.silence(true)
	mix._process(2.0)
	assert(mix.channels.bed.player.volume_linear < .0001)
	mix.silence(false)
	assert(mix.channels.bed.player.volume_linear > .1)
	var old = mix.channels.bed.player
	mix.enter({"bed":{"clip":"wind"}})
	mix.enter({"bed":{"clip":"rails"}})
	assert(mix.channels.bed.player == old)
	for i in 12:
		mix.enter({"bed":{"clip":"wind" if i%2 else "rails"}})
		assert(mix.get_child_count() <= 2)
	mix.enter({"fade":0.0})
	mix._process(1)
	assert(mix.get_child_count() == 0)
	mix.enter({"music":{"clip":"absent-test-file.wav"}})
	assert(mix.missing.size() == 1 and mix.channels.is_empty())
	for bad in [null,{"fade":-1},{"music":{"clip":"../file.ogg"}},{"bed":{"clip":"buzz"}},{"cues":[{"clip":"buzz","at":-1}]}]:
		assert(Lib.check(bad) != "")
	var source = stage.slot + ".wav"
	assert(Lib.synthesize("wind").save_to_wav(source) == OK)
	var id = Lib.import_file(source)
	var second = Lib.import_file(source)
	assert(id != "" and second != "" and second != id)
	var config := {"music":{"clip":id},"bed":{"clip":"wind"},"air":{"clip":"rails"}}
	mix.enter(config)
	var music = mix.channels.music.player
	assert(music.stream.loop_end > 0 and mix.channels.size() == 3)
	mix.enter({"music":{"clip":id,"gain":.25},"fade":0})
	assert(music == mix.channels.music.player and mix.channels.music.gain == .25)
	mix.reset()
	bridge_test(stage)
	for path in [source,Lib.FOLDER + id,Lib.FOLDER + second,stage.slot]:
		assert(DirAccess.remove_absolute(path) == OK)
	stage.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	print("PASS audio transitions")
	quit()
