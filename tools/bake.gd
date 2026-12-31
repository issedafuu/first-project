extends SceneTree

const Art = preload("res://visual/art.gd")
const Library = preload("res://sound/library.gd")

func _initialize():
	if DirAccess.make_dir_recursive_absolute("res://prepared") != OK:
		quit(1)
		return
	for id in Art.Presets:
		var picture := Art.raster(id)
		var path := "res://prepared/%s.res" % id
		if not picture or ResourceSaver.save(picture,path,ResourceSaver.FLAG_COMPRESS) != OK:
			quit(1)
			return
		var copy = ResourceLoader.load(path,"Image",ResourceLoader.CACHE_MODE_IGNORE)
		if not copy or copy.get_size() != picture.get_size() or copy.get_data() != picture.get_data():
			printerr("Incorrect pixels: ",id)
			quit(1)
			return
	for id in Library.BEDS.keys()+Library.EFFECTS.keys():
		var audio := Library.synthesize(id)
		var path := "res://prepared/%s.res" % id
		if ResourceSaver.save(audio,path) != OK:
			quit(1)
			return
		var copy = ResourceLoader.load(path,"AudioStreamWAV",ResourceLoader.CACHE_MODE_IGNORE)
		if not copy or copy.data != audio.data or copy.mix_rate != audio.mix_rate or copy.loop_mode != audio.loop_mode or copy.loop_end != audio.loop_end:
			printerr("Incorrect waveform: ",id)
			quit(1)
			return
	var file := FileAccess.open("res://GODOT-NOTICES.txt",FileAccess.WRITE)
	file.store_line(Engine.get_license_text())
	for component in Engine.get_copyright_info():
		file.store_line("\n"+component.name)
		for part in component.parts:
			file.store_line("Files: "+", ".join(part.files))
			file.store_line("Copyright: "+"\n".join(part.copyright))
			file.store_line("License: "+part.license)
	var licenses := Engine.get_license_info()
	for key in licenses:
		file.store_line("\n"+key+"\n"+licenses[key])
	file.close()
	print("Verified all built-in art and sound.")
	quit()
