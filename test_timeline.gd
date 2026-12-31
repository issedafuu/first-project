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
	assert(timeline.bridge.disabled)
	timeline.assign_clip("rails","air")
	timeline.numbers.delay.value = 2.0
	timeline.numbers.seconds.value = 4.0
	timeline.seek(1.0)
	timeline.add_cue()
	timeline.assign_clip("buzz","cue")
	timeline.gains.cue.value = 53
	var ruler = timeline.ruler
	# The selector and hit target describe the same sound before it is selected.
	if timeline.list.get_item_text(0) != "№ 1 · 1.00 с · Вибрация телефона":
		printerr("FAIL cue label: " + timeline.list.get_item_text(0))
		quit(1)
		return
	assert(ruler._get_tooltip(Vector2(ruler.xpos(1.0),109)) == timeline.list.get_item_text(0))
	assert(not timeline.bridge.disabled and not timeline.bridge.button_pressed)
	timeline.bridge.button_pressed = true
	assert(ruler.cues[0].bridge and timeline.list.get_item_text(0).contains("↗"))
	assert(ruler._get_tooltip(Vector2(ruler.xpos(1.0),109)).contains("следующей карточке"))
	var original = timeline.audio.duplicate(true)
	timeline.seek(0.5)
	timeline.add_cue()
	assert(timeline.list.get_item_text(1) == "№ 2 · 0.50 с · Шорох ткани")
	assert(not timeline.bridge.button_pressed and not ruler.cues[1].has("bridge"))
	timeline.assign_clip("imported.wav","cue")
	assert(timeline.list.get_item_text(1) == "№ 2 · 0.50 с · imported.wav")
	var long_name := "field-recording-with-several-takes-and-a-very-long-title.wav"
	timeline.assign_clip(long_name,"cue")
	assert(timeline.list.get_item_text(1).ends_with("…"))
	assert(timeline.list.get_popup().get_item_tooltip(1).ends_with(long_name))
	assert(timeline.list.tooltip_text.ends_with(long_name))
	timeline.assign_clip("imported.wav","cue")
	timeline.at.value = 1.0
	assert(timeline.list.get_item_text(1) == "№ 2 · 1.00 с · imported.wav")
	# Overlapping markers: hover should identify exactly the one a click would pick.
	var overlap := Vector2(ruler.xpos(1.0),109)
	assert(ruler._get_tooltip(overlap) == timeline.list.get_item_text(1))
	ruler.begin_drag(overlap)
	assert(ruler.selected == 1)
	timeline.remove_cue()
	assert(timeline.audio == original and ruler.selected == 0 and timeline.bridge.button_pressed)
	timeline.bridge.button_pressed = false
	assert(not ruler.cues[0].has("bridge"))
	original.cues[0].erase("bridge")
	assert(ruler._get_tooltip(overlap) == timeline.list.get_item_text(0))
	assert(timeline.size.x <= 1070)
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
	var original_shot = timeline.shot.duplicate(true)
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
	assert(timeline.shot == original_shot and timeline.audio == original)
	timeline.play_btn.grab_focus()
	tap(timeline, KEY_HOME)
	assert(ruler.cursor == ruler.duration)
	timeline.seek(1.0)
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
	timeline.bridge.button_pressed = true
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
	assert(editor.doc.nodes.start.audio.cues[0].bridge)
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
	var sound = preview.mixer.events[0]
	preview.advance(0)
	assert(sound in preview.mixer.events and sound.playing)
	editor.close_preview()
	editor.blank()
	editor.open_timeline()
	var empty = editor.get_child(-1)
	empty.seek(.5)
	empty.add_cue()
	empty.remove_cue()
	assert(empty.bridge.disabled and not empty.bridge.button_pressed)
	empty.commit()
	assert(not editor.doc.nodes.start.has("audio"))
	empty.hide()
	# T11's editable lane: keyboard scrubbing after selecting a camera key must
	# not retime that key (unlike dragging it with the mouse).
	var keys := [{"at":0.0,"zoom":1.0,"x":0.0,"y":0.0},{"at":2.0,"zoom":1.2,"x":0.0,"y":0.0}]
	var key_dialog = preload("res://editor/timeline.gd").new({"shot":{"back":"station","motion":{"camera":keys}}})
	root.add_child(key_dialog)
	key_dialog.popup_centered()
	await process_frame
	await process_frame
	var key_ruler = key_dialog.ruler
	key_ruler.begin_drag(Vector2(key_ruler.xpos(2),42))
	assert(key_ruler.camera_key == 1 and key_ruler.cursor == 2.0)
	key_ruler.grab_focus()
	tap(key_dialog, KEY_LEFT)
	assert(is_equal_approx(key_ruler.cursor,1.95))
	assert(key_dialog.shot.motion.camera == keys)
	key_dialog.hide()
	assert(DirAccess.remove_absolute(editor.path)==OK)
	editor.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	print("PASS timeline parity")
	quit()
