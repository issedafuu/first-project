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
	var nodes := {"start":{"text":"A","shot":{"back":"a.png","actors":[actor]},
		"audio":{"bed":{"clip":"a.wav"},"cues":[{"clip":"a.wav","at":1}]},
		"choices":[{"id":"go","label":"A","to":"b"}]},
		"b":{"text":"B","shot":{"front":"a.png"},"audio":{"music":{"clip":"a.wav"}}}}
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
	for dir in ["art","audio"]:
		for file in DirAccess.get_files_at(temp+"/"+dir):
			assert(DirAccess.remove_absolute(temp+"/"+dir+"/"+file) == OK)
		assert(DirAccess.remove_absolute(temp+"/"+dir) == OK)
	assert(DirAccess.remove_absolute(temp) == OK)
	print("PASS media relinking")
	quit()
