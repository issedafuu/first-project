extends SceneTree

const Doc = preload("res://editor/document.gd")
const Picture = preload("res://visual/picture.gd")

func _initialize():
	call_deferred("run")

func edge(id: String, target: String) -> Dictionary:
	return {"id":id,"label":"Дальше","to":target}

func run():
	var temp := "user://transfer-%d" % Time.get_ticks_usec()
	assert(DirAccess.make_dir_recursive_absolute(temp+"/art") == OK)
	var image := Image.create_empty(32,8,false,Image.FORMAT_RGBA8)
	assert(image.save_png(temp+"/art/loop.png") == OK)
	var clip := {"columns":4,"rows":1,"count":4,"fps":4,"delay":0.25}
	var shot := {"actors":[{"asset":"loop.png","animation":clip}],
		"motion":{"zoom":1.4,"pan":0.6,"seconds":4,"reveal":true},"light":{"pulse":0.5}}
	var sound := {"bed":{"clip":"wind","gain":0.6,"curve":[{"at":2,"gain":0.5}]},
		"cues":[{"clip":"buzz","at":1}]}
	var nodes := {
		"start":{"text":"A","choices":[edge("step_a","b")],"shot":shot,"audio":sound},
		"b":{"text":"B","choices":[edge("step_b","choice")],"continue":true},
		"choice":{"text":"C","speaker":"Друг","choices":[edge("left","one"),edge("right","two")],
			"audio":{"cues":[{"clip":"cloth","at":0}]}},
		"one":{"text":"D","choices":[edge("x","shared")]},
		"two":{"text":"E","choices":[edge("y","shared")]},
		"shared":{"text":"F","choices":[edge("return","start")]}}
	nodes.choice.choices[0].set = {"went_left":true}
	var doc := Doc.new(nodes)
	assert(doc.linear_followers() == ["b","choice"])
	doc.selected = "one"
	assert(doc.linear_followers().is_empty())
	doc.selected = "shared"
	assert(doc.linear_followers().is_empty())
	doc.selected = "start"
	assert(doc.transfer_presentation(["b","missing"],false,true,true) == 0 and doc.past.is_empty())
	assert(doc.transfer_presentation(["start"],false,true,true) == 0)
	assert(Picture.check({"continuous":1}) != "")
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = temp+"/draft.json"
	editor.asset_root = temp
	editor.doc = doc
	root.add_child(editor)
	var dialog = editor.transfer_dialog()
	await process_frame
	await process_frame
	assert(dialog.size.x <= 1070 and dialog.size.y <= 575 and dialog.get_ok_button().disabled)
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = dialog.cards.global_position + dialog.cards.get_item_rect(0).get_center()
	dialog.push_input(press,true)
	var release := press.duplicate()
	release.pressed = false
	dialog.push_input(release,true)
	assert(dialog.chosen.keys() == ["b"])
	dialog.select_chain()
	assert(dialog.cards.get_selected_items().size() == 2 and not dialog.get_ok_button().disabled)
	dialog.sound.button_pressed = true
	assert(dialog.replace.visible and dialog.get_ok_button().disabled)
	dialog.commit()
	assert(doc.nodes == nodes)
	dialog.search.text = "Друг"
	dialog.fill()
	assert(dialog.cards.item_count == 1 and dialog.chosen.size() == 2)
	dialog.replace.button_pressed = true
	dialog.confirmed.emit()
	await process_frame
	assert(doc.past.size() == 1 and doc.nodes.start == nodes.start)
	assert(doc.nodes.b.shot.continuous and not doc.nodes.b.shot.motion.has("reveal"))
	assert(not is_same(doc.nodes.b.shot.actors,doc.nodes.choice.shot.actors))
	assert(not doc.nodes.b.audio.has("cues") and doc.nodes.choice.audio.cues == nodes.choice.audio.cues)
	assert(doc.nodes.b.audio.bed.gain == 0.3 and not doc.nodes.b.audio.bed.has("curve"))
	assert(doc.nodes.choice.choices == nodes.choice.choices and doc.nodes.b["continue"])
	assert(doc.nodes.one == nodes.one and doc.nodes.shared == nodes.shared)
	assert(doc.transfer_presentation(["b","choice"],false,true,true) == 0)
	editor.undo()
	assert(doc.nodes == nodes)
	editor.undo(true)
	assert(doc.save_to(editor.path) == "")
	var copy := Doc.new({})
	assert(copy.open_from(editor.path) == "" and copy.nodes.b.shot.continuous)
	assert(copy.transfer_presentation(["choice"],true,false,true) == 1)
	assert(copy.nodes.choice.audio == copy.nodes.start.audio and copy.nodes.choice.shot.continuous)
	assert(copy.transfer_presentation(["choice"],true,true,false) == 1)
	assert(not copy.nodes.choice.shot.continuous and copy.nodes.choice.shot.motion.reveal)

	# Compare the live reader against an uninterrupted playback at the same time.
	editor.play("start")
	await process_frame
	await process_frame
	var view: Picture = editor.player.picture
	var control := Picture.new()
	control.folder = view.folder
	control.size = view.size
	root.add_child(control)
	view.present(shot)
	control.present(shot)
	for delta in [0.83,0.64]:
		view._process(delta)
		control._process(delta)
		var frame: int = view.items[0].sprite.frame
		var strength: float = view.light.strength
		editor.player.advance(0)
		assert(view.elapsed == 0 and view.items[0].sprite.frame == frame)
		assert(view.fx.reveal == 1 and view.light.strength == strength)
		assert(view.items[0].sprite.transform.is_equal_approx(control.items[0].sprite.transform))
	assert(editor.player.story.current == "choice")
	view._process(0.61)
	control._process(0.61)
	assert(view.items[0].sprite.frame == control.items[0].sprite.frame)
	assert(is_equal_approx(view.offset,control.offset))
	var continuation: Dictionary = doc.nodes.b.shot.duplicate(true)
	var incoming := continuation.duplicate(true)
	incoming.motion = {}
	incoming.front = "loop.png"
	view.present(incoming,true,true)
	assert(view.items[0].sprite.frame == 0 and view.life_time == 0)
	view._process(0.7)
	incoming.actors.append(incoming.actors[0].duplicate(true))
	view.present(incoming,true,true)
	assert(view.items[0].sprite.frame == 1 and view.items[1].sprite.frame == 0)
	var clean := continuation.duplicate(true)
	clean.erase("continuous")
	view.present(clean,true,true)
	assert(view.items[0].sprite.frame == 0)
	view._process(0.8)
	var repeated := Doc.presentation({"shot":clean},true)
	view.present(repeated.shot,true,true)
	assert(view.items[0].sprite.frame == 0 and view.life_time == 0 and view.offset > 0)
	var keys := [{"at":0,"zoom":1,"x":0,"y":0},{"at":3,"zoom":1.5,"x":1,"y":-1}]
	continuation.motion = {"camera":keys}
	view.present(continuation)
	view._process(1.0)
	var pose := Vector3(view.zoom,view.offset,view.vertical)
	view.present(continuation,true,true)
	assert(Vector3(view.zoom,view.offset,view.vertical).is_equal_approx(pose))
	view._process(0.5)
	assert(Picture.Camera.sample(keys,1.5).is_equal_approx(Vector3(view.zoom,view.offset,view.vertical)))
	var changed := continuation.duplicate(true)
	changed.actors[0].animation.fps = 3
	view.present(changed,true,true)
	assert(view.items[0].sprite.frame == 0)
	view._process(0.8)
	changed.motion.entry = "black"
	view.present(changed,true,true)
	assert(view.items[0].sprite.frame == 0 and view.fx.reveal == 0)
	continuation.erase("motion")
	continuation.actors[0].animation.mode = "once"
	view.present(continuation)
	view._process(0.53)
	view.present(continuation,true,true)
	assert(view.items[0].sprite.frame == 1)
	view._process(1.0)
	view.present(continuation,true,true)
	assert(view.items[0].sprite.frame == 3)
	view.present(continuation)
	view.skip()
	view.present(continuation,true,true)
	assert(view.items[0].sprite.frame == 3)
	view.present(continuation)
	assert(view.items[0].sprite.frame == 0)
	editor.close_preview()
	editor.queue_free()
	control.queue_free()
	await process_frame
	await process_frame
	assert(DirAccess.remove_absolute(temp+"/art/loop.png") == OK)
	assert(DirAccess.remove_absolute(temp+"/art") == OK)
	assert(DirAccess.remove_absolute(temp+"/draft.json") == OK)
	assert(DirAccess.remove_absolute(temp) == OK)
	await create_timer(.4).timeout
	print("PASS presentation transfer")
	quit()
