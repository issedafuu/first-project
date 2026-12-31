extends SceneTree

const Media = preload("res://editor/media.gd")
const Document = preload("res://editor/document.gd")

func _initialize():
	call_deferred("run")

func run():
	var temp := "user://media-%d" % Time.get_ticks_usec()
	for dir in ["art","audio"]:
		assert(DirAccess.make_dir_recursive_absolute(temp+"/"+dir) == OK)
	var actor := {"asset":"a.png","animation":{"columns":2,"rows":1,"count":2,"fps":5}}
	var nodes := {"start":{"title":"Старая пристань","text":"A","shot":{"back":"a.png","actors":[actor]},
		"audio":{"bed":{"clip":"a.wav"},"cues":[{"clip":"a.wav","at":1}]},
		"choices":[{"id":"go","label":"A","to":"b"}]},
		"b":{"title":"Утренний поезд","text":"B","shot":{"front":"a.png"},"audio":{"music":{"clip":"a.wav"}}}}
	var doc := Document.new(nodes)
	doc.selected = "b"
	assert(Media.inventory(nodes,temp).size() == 2)
	var image := Image.create_empty(8,8,false,Image.FORMAT_RGBA8)
	assert(image.save_png(temp+"/art/new.png") == OK)
	var odd := Image.create_empty(9,8,false,Image.FORMAT_RGBA8)
	assert(odd.save_png(temp+"/art/odd.png") == OK)
	assert(Media.Audio.synthesize("cloth").save_to_wav(temp+"/audio/new.wav") == OK)
	var all := Media.inventory(doc.nodes,temp)
	assert(all.size() == 5 and all[0].missing and all[0].scenes == ["start","b"])
	assert(all[1].scenes.is_empty() and not all[1].missing)
	for name in ["odd.png","missing.png","new.wav","../new.png"]:
		assert(Media.relink(doc,temp,"art/a.png",name) != "")
		assert(doc.nodes == nodes and doc.past.is_empty())
	assert(Media.relink(doc,temp,"art/a.png","new.png") == "")
	assert(doc.nodes.start.shot.actors[0].asset == "new.png" and doc.nodes.start.shot.back == "new.png")
	assert(doc.nodes.b.shot.front == "new.png" and doc.selected == "b")
	assert(Media.relink(doc,temp,"audio/a.wav","new.wav") == "")
	assert(doc.nodes.start.audio.cues[0].clip == "new.wav" and doc.nodes.start.audio.bed.clip == "new.wav")
	assert(doc.nodes.b.audio.music.clip == "new.wav")
	assert(Media.inventory(doc.nodes,temp).size() == 3)
	doc.undo()
	assert(doc.nodes.b.audio.music.clip == "a.wav" and doc.nodes.b.shot.front == "new.png")
	doc.undo()
	assert(doc.nodes == nodes and doc.selected == "b")
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.path = temp+"/dummy.json"
	editor.asset_root = temp
	editor.doc = doc
	root.add_child(editor)
	var dialog = editor.show_library()
	await process_frame
	await process_frame
	assert(dialog.size.x <= 1070 and dialog.size.y < 580)
	assert(dialog.files.item_count == 5 and dialog.current.ref == "art/a.png")
	# Both cards share this asset. The library jump must follow the actual search.
	doc.selected = "start"
	dialog.query.text = "png ПОЕЗД"
	dialog.query.text_changed.emit(dialog.query.text)
	if dialog.scenes.get_item_metadata(dialog.scenes.selected) != "b":
		printerr("Library search matched train but selected the pier")
		quit(1)
		return
	assert(dialog.scenes.item_count == 2 and dialog.files.item_count == 1)
	dialog.jump.pressed.emit()
	assert(doc.selected == "b" and not dialog.visible)
	dialog = editor.show_library()
	await process_frame
	await process_frame
	dialog.query.text = "поезд"
	dialog.query.text_changed.emit(dialog.query.text)
	dialog.files.select(1)
	dialog.files.item_selected.emit(1)
	assert(dialog.current.ref == "audio/a.wav" and dialog.scenes.get_item_metadata(dialog.scenes.selected) == "b")
	# Clearing the scene terms must not undo an explicit choice of usage.
	dialog.query.text = "wav"
	dialog.query.text_changed.emit(dialog.query.text)
	assert(dialog.scenes.get_item_metadata(dialog.scenes.selected) == "b")
	dialog.scenes.select(0)
	dialog.query.text = "a.wav"
	dialog.query.text_changed.emit(dialog.query.text)
	assert(dialog.scenes.get_item_metadata(dialog.scenes.selected) == "start")
	# Drive the same signal as typing in the real library window.
	for search_case in [
		["  ПРИСТ   PnG ",["art/a.png"]], ["wav поезд",["audio/a.wav"]],
		["пристань поезд",[]], ["  NeW   ",["art/new.png","audio/new.wav"]], ["",[]]]:
		dialog.query.text = search_case[0]
		dialog.query.text_changed.emit(dialog.query.text)
		if search_case[0] != "":
			var refs := []
			for i in dialog.files.item_count:
				refs.append(dialog.files.get_item_metadata(i).ref)
			if refs != search_case[1]:
				push_error("Search %s: expected %s, got %s" % [search_case[0],search_case[1],refs])
				quit(1)
				return
		else:
			assert(dialog.files.item_count == 5)
	dialog.group.select(3)
	dialog.filter()
	assert(dialog.files.item_count == 2 and dialog.scenes.item_count == 2)
	dialog.replacements.select(1)
	dialog.replace_selected()
	assert(doc.nodes.b.shot.front == "new.png" and dialog.files.item_count == 1)
	dialog.group.select(1)
	dialog.filter()
	assert(dialog.preview.texture.get_size() == Vector2(8,8))
	dialog.group.select(2)
	dialog.filter()
	dialog.files.select(1)
	dialog.select(1)
	dialog.toggle()
	assert(dialog.audio.playing and dialog.listen.visible)
	var same_stream = dialog.audio.stream
	dialog.query.text = "wav"
	dialog.query.text_changed.emit(dialog.query.text)
	if dialog.current.ref != "audio/new.wav" or not dialog.audio.playing or dialog.audio.stream != same_stream or dialog.files.get_selected_items() != PackedInt32Array([1]):
		push_error("Refining the search switched the selected playing sound")
		quit(1)
		return
	dialog.query.text = "a.wav"
	dialog.filter()
	assert(not dialog.audio.playing and dialog.files.item_count == 1)
	dialog.import_files(PackedStringArray([temp+"/art/new.png",temp+"/audio/new.wav"]))
	assert(FileAccess.file_exists(temp+"/art/new-1.png") and FileAccess.file_exists(temp+"/audio/new-1.wav"))
	dialog.scenes.select(0)
	dialog.locate()
	assert(doc.selected == "start" and not dialog.visible)
	editor.undo()
	assert(doc.nodes == nodes)
	editor.queue_free()
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	for dir in ["art","audio"]:
		for file in DirAccess.get_files_at(temp+"/"+dir):
			assert(DirAccess.remove_absolute(temp+"/"+dir+"/"+file) == OK)
		assert(DirAccess.remove_absolute(temp+"/"+dir) == OK)
	assert(DirAccess.remove_absolute(temp) == OK)
	print("PASS media relinking")
	quit()
