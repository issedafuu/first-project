extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Face = preload("res://editor/face.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for file in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for dir in DirAccess.get_directories_at(folder):
		clean(folder.path_join(dir))
	assert(DirAccess.remove_absolute(folder) == OK)

func run():
	var temp := "user://identity-face-integrity-"+Brief.uid()
	assert(DirAccess.make_dir_recursive_absolute(temp) == OK)
	var portrait := Image.create_empty(160,160,false,Image.FORMAT_RGB8)
	portrait.fill(Color.GOLD)
	portrait.fill_rect(Rect2i(55,49,10,3),Color.DARK_RED)
	portrait.fill_rect(Rect2i(89,80,5,7),Color.DARK_BLUE)
	var source := temp.path_join("portrait.png")
	assert(portrait.save_png(source) == OK)
	var book := Brief.new(temp)
	var ref := book.attach(source,"Анфас")
	var face := Face.record(portrait,[[65,50],[95,50],[80,100]])
	face.ref = ref
	face.skin = {"shape":{"version":1,"yaw":0,"pitch":0},
		"zones":{"Лоб":[[72,35],[87,35],[87,43],[72,43]]}}
	var approved := book.approve({"name":"Fixture","look":"Adult","keep":"Face"},[ref],"","",face)
	assert(not approved.is_empty())
	var old := book.find(Brief.key(approved))
	var stamp := book.stamp()
	var next := book.data.duplicate(true)
	var revision: Dictionary = old.duplicate(true)
	revision.look_revision = 2
	revision.face.size = [161,160]
	next.looks.append(revision)
	assert(Brief.valid(next))
	assert(not book.save(next))
	assert(book.stamp() == stamp)
	# Valid metadata and a real hash are insufficient: even a crop with the
	# exact dimensions must contain the selected portrait's actual pixels.
	var crop := Face.crop(portrait,old.face)
	crop.fill(Color.BLACK)
	var alternate := book.save_image(crop)
	assert(not alternate.is_empty() and book.intact(alternate.file))
	revision.face.size = old.face.size.duplicate()
	revision.face.crop = alternate
	assert(Brief.valid(next))
	assert(not book.save(next))
	assert(book.stamp() == stamp)
	# Landmarks can also drift while preserving plausible dimensions.
	revision.face.crop = old.face.crop.duplicate()
	revision.face.marks = [[66,50],[96,50],[81,100]]
	assert(Brief.valid(next))
	assert(not book.save(next))
	assert(book.stamp() == stamp)
	# A corrected revision generated through approve must still work.
	var revised := book.approve({"name":"Fixture","look":"Adult","keep":"Face"},[ref],old.character_id,old.look_id,face)
	assert(revised.look_revision == 2 and revised.face.crop == old.face.crop)
	book = Brief.new(temp)
	assert(book.data.looks.size() == 2 and book.data.looks[0].face.skin == book.data.looks[1].face.skin)
	clean(temp)
	print("PASS identity face integrity")
	quit()
