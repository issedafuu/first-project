extends SceneTree

const Lib = preload("res://sound/library.gd")
const Schema = preload("res://validate.gd")

func _initialize():
	call_deferred("run")

func run():
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = "user://timeline-%s.json" % Time.get_ticks_usec()
	root.add_child(editor)
	editor.open_timeline()
	var timeline = editor.get_child(-1)
	await process_frame
	await process_frame
	print(timeline.size, " ", timeline.ruler.size)
	assert(timeline.size.x <= 1070 and timeline.size.y <= 610)
	assert(timeline.ruler.cues.size() == 0)
	timeline.assign_clip("rails","air")
	timeline.numbers.delay.value = 2.0
	timeline.numbers.seconds.value = 4.0
	timeline.seek(1.0)
	timeline.add_cue()
	timeline.assign_clip("buzz","cue")
	timeline.gains.cue.value = 53
	var ruler = timeline.ruler
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(ruler.xpos(3),41)
	ruler._gui_input(press)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.position = Vector2(ruler.xpos(4),41)
	ruler._gui_input(motion)
	assert(timeline.numbers.delay.value == 3 and ruler.cursor == 3)
	press.position = Vector2(ruler.xpos(7),41)
	ruler._gui_input(press)
	motion.position = Vector2(ruler.xpos(6),41)
	ruler._gui_input(motion)
	assert(timeline.numbers.seconds.value == 3 and ruler.cursor == 6)
	assert(timeline.picture.motion.delay == 3 and timeline.picture.motion.seconds == 3)
	timeline.numbers.delay.value = 2
	timeline.numbers.seconds.value = 4
	press.position = Vector2(ruler.xpos(1.0),109)
	ruler._gui_input(press)
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = Vector2(ruler.xpos(2.5),109)
	ruler._gui_input(drag)
	assert(ruler.cues[0].at == 2.5)
	assert(ruler.cues[0].clip == "buzz" and ruler.cues[0].gain == .53)
	assert(not editor.doc.nodes.start.audio.has("cues"))
	timeline.seek(0)
	timeline.toggle()
	timeline._process(1.0)
	var start_scale = timeline.picture.zoom
	timeline._process(.75)
	assert(timeline.picture.zoom == start_scale and timeline.mix.events.is_empty())
	timeline.toggle()
	timeline._process(5)
	assert(timeline.mix.suspended and ruler.cursor == 1.75)
	timeline.toggle()
	timeline._process(.75)
	assert(timeline.mix.events.size() == 1 and timeline.picture.zoom > start_scale)
	var zoom = timeline.picture.zoom
	var offset = timeline.picture.offset
	var gain = timeline.mix.channels.bed.gain
	timeline.seek(2.6)
	timeline.toggle()
	assert(timeline.mix.events.is_empty() and timeline.mix.pending.is_empty())
	timeline.commit()
	timeline.hide()
	assert(timeline.mix.get_child_count() == 0)
	assert(Schema.check(editor.doc.nodes) == "")
	editor.undo()
	assert(not editor.doc.nodes.start.audio.has("cues"))
	editor.undo(true)
	editor.save_doc()
	editor.blank()
	editor.open_doc()
	editor.play("start")
	var preview = editor.player
	preview.picture.set_process(false)
	preview.mixer.set_process(false)
	await process_frame
	await process_frame
	preview.picture._process(2.5)
	preview.mixer._process(2.5)
	assert(preview.picture.zoom == zoom and preview.picture.offset == offset)
	assert(preview.mixer.channels.bed.gain == gain and preview.mixer.events.size() == 1)
	assert(preview.mixer.channels.has("air"))
	editor.close_preview()
	editor.blank()
	editor.open_timeline()
	var empty = editor.get_child(-1)
	empty.seek(.5)
	empty.add_cue()
	empty.remove_cue()
	empty.commit()
	assert(not editor.doc.nodes.start.has("audio"))
	empty.hide()
	assert(DirAccess.remove_absolute(editor.path)==OK)
	editor.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	print("PASS timeline parity")
	quit()
