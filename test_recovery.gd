extends SceneTree

const Editor = preload("res://editor/editor.tscn")
const Store = preload("res://storage.gd")
const Recovery = preload("res://editor/recovery.gd")

func _initialize():
	call_deferred("run")

func open(path: String):
	var editor = Editor.instantiate()
	editor.path = path
	root.add_child(editor)
	return editor

func run():
	var temp := "user://recovery-%d" % Time.get_ticks_usec()
	assert(DirAccess.make_dir_absolute(temp) == OK)
	var path := temp+"/draft.json"
	var pending := path+".pending"
	var editor = open(path)
	editor.doc.edit("text","A")
	editor.recovery_timer.timeout.emit()
	assert(Store.read(pending).nodes.start.text == "A" and not FileAccess.file_exists(path))
	editor.checkpoint()
	assert(not FileAccess.file_exists(pending+".bak"))
	editor.doc.edit("text","AB")
	editor.checkpoint()
	assert(Store.read(pending).nodes.start.text == "AB")
	editor.queue_free()
	await process_frame
	editor = open(path)
	assert(editor.doc.nodes.start.text == "AB" and editor.doc.saved != editor.doc.nodes)
	editor.undo()
	assert(editor.doc.saved == editor.doc.nodes)
	editor.undo(true)
	editor.save_doc()
	assert(not FileAccess.file_exists(pending) and not FileAccess.file_exists(pending+".bak"))
	assert(Store.read(path).start.text == "AB")
	editor.doc.edit("label","",0)
	editor.checkpoint()
	editor.doc.edit("label","X",0)
	editor.checkpoint()
	editor.queue_free()
	await process_frame
	assert(DirAccess.remove_absolute(pending) == OK)
	editor = open(path)
	assert(editor.doc.nodes.start.choices[0].label == "")
	editor.doc.edit("label","A",0)
	editor.checkpoint()
	assert(Store.write(path,{"start":{"text":"Другая запись"}}))
	editor.save_doc()
	assert(Store.read(path).start.text == "Другая запись")
	editor.queue_free()
	await process_frame
	editor = open(path)
	assert(editor.recovered and editor.doc.nodes.start.text == "AB")
	var original_nodes = Store.read(path+".bak")
	var external_hash := FileAccess.get_sha256(path)
	var original_base: String = Store.read(pending).base
	assert(original_base != external_hash)
	editor.doc.edit("text","Продолжение после восстановления")
	editor.recovery_timer.timeout.emit()
	editor.queue_free()
	await process_frame
	editor = open(path)
	if not editor.recovered or editor.doc.nodes.start.text != "Продолжение после восстановления":
		printerr("Lost edits after a second interruption of a conflicted draft")
		quit(1)
		return
	assert(Store.read(pending).base == original_base and FileAccess.get_sha256(path) == external_hash)
	editor.save_doc()
	assert(FileAccess.get_sha256(path) == external_hash)
	# Reverting the external file to its old base does not approve an overwrite.
	assert(Store.write(path,original_nodes) and FileAccess.get_sha256(path) == original_base)
	editor.queue_free()
	await process_frame
	editor = open(path)
	assert(editor.recovered and editor.doc.nodes.start.text == "Продолжение после восстановления")
	editor.save_doc()
	assert(FileAccess.get_sha256(path) == original_base)
	# A different editor replaces the sidecar: neither autosave nor reload may erase its work.
	var other = Store.read(pending)
	other.nodes.start.text = "Другая копия"
	assert(Store.write(pending,other))
	var other_hash := FileAccess.get_sha256(pending)
	editor.doc.edit("text","Ещё правки")
	editor.recovery_timer.timeout.emit()
	assert(FileAccess.get_sha256(pending) == other_hash)
	editor.open_doc()
	assert(not editor.recovered and FileAccess.get_sha256(pending) == other_hash)
	editor.queue_free()
	await process_frame
	editor = open(path)
	assert(editor.recovered and editor.doc.nodes.start.text == "Другая копия")
	editor.open_doc()
	assert(not editor.recovered and not FileAccess.file_exists(pending))
	editor.doc.edit("text","C")
	editor.checkpoint()
	assert(FileAccess.file_exists(pending))
	editor.leave()
	editor.get_node("Unsaved").confirmed.emit()
	assert(not FileAccess.file_exists(pending))
	editor.queue_free()
	await process_frame
	assert(Store.write(pending,{"version":1,"base":"old","nodes":{"start":{"text":"Резерв"}},"selected":"start"}))
	assert(Store.write(path,{"corrupt":true}))
	assert(DirAccess.remove_absolute(path+".bak") == OK)
	editor = open(path)
	assert(editor.recovered and editor.doc.nodes.start.text == "Резерв")
	assert(editor.doc.past.is_empty())
	editor.projects = preload("res://editor/projects.gd").new(temp+"/projects")
	var id: String = editor.projects.create("1",editor.doc.nodes,temp)
	assert(editor.switch_project(id) == "" and not editor.recovered)
	assert(not FileAccess.file_exists(pending))
	editor.doc.edit("text","Изменение")
	editor.checkpoint()
	var second: String = editor.path
	assert(editor.switch_project("invalid") != "" and FileAccess.file_exists(second+".pending"))
	editor.queue_free()
	await process_frame
	editor = open(second)
	assert(editor.doc.nodes.start.text == "Изменение")
	editor.save_doc()
	editor.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(second.get_base_dir()):
		assert(DirAccess.remove_absolute(second.get_base_dir().path_join(file)) == OK)
	assert(DirAccess.remove_absolute(second.get_base_dir()) == OK)
	assert(DirAccess.remove_absolute(temp+"/projects") == OK)
	assert(not Recovery.usable({"version":1,"base":"","selected":"start","nodes":{"start":{"text":"X","pos":[1]}}}))
	for file in DirAccess.get_files_at(temp):
		assert(DirAccess.remove_absolute(temp.path_join(file)) == OK)
	assert(DirAccess.remove_absolute(temp) == OK)
	print("PASS editor recovery")
	quit()
