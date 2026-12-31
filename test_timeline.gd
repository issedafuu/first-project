extends SceneTree

const Lib = preload("res://sound/library.gd")
const Schema = preload("res://validate.gd")

func _initialize():
	call_deferred("run")

func tap(window: Window, key: Key, shift := false):
	var input := InputEventKey.new()
	input.keycode = key
	input.shift_pressed = shift
	input.pressed = true
	window.push_input(input)
	input.pressed = false
	window.push_input(input)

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
	# Route keys through the actual editor timeline window, not directly to the control.
	if ruler.focus_mode != Control.FOCUS_ALL:
		printerr("FAIL timeline cannot receive keyboard focus")
		quit(1)
		return
	timeline.play_btn.grab_focus()
	for _i in range(48):
		tap(timeline, KEY_TAB)
		if timeline.gui_get_focus_owner() == ruler:
			break
	assert(timeline.gui_get_focus_owner() == ruler)
	timeline.toggle()
	assert(timeline.running)
	tap(timeline, KEY_RIGHT)
	assert(not timeline.running and is_equal_approx(ruler.cursor, 1.05))
	tap(timeline, KEY_LEFT, true)
	assert(is_equal_approx(ruler.cursor, .05))
	tap(timeline, KEY_HOME)
	tap(timeline, KEY_LEFT)
	assert(ruler.cursor == 0)
	tap(timeline, KEY_END)
	tap(timeline, KEY_RIGHT, true)
	assert(ruler.cursor == ruler.duration)
	assert(ruler.selected == 0 and ruler.cues[0].at == 1.0)
	timeline.play_btn.grab_focus()
	tap(timeline, KEY_HOME)
	assert(ruler.cursor == ruler.duration)
	timeline.seek(1.0)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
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
