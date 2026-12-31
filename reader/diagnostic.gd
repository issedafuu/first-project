extends RefCounted

# Optional release self-check. No editor assertions, external scripts or user drafts.
static func run(stage):
	var tree: SceneTree = stage.get_tree()
	await tree.process_frame
	await tree.process_frame
	var success := await exercise(stage)
	var folder: String = stage.slot.get_base_dir()
	for filename in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(filename))
	DirAccess.remove_absolute(folder)
	stage.queue_free()
	await tree.process_frame
	await tree.process_frame
	await tree.create_timer(.4).timeout
	if success:
		print("RELEASE_OK ",OS.get_name()," ",Engine.get_version_info().string)
	else:
		printerr("RELEASE_FAILED")
	tree.quit(0 if success else 1)

static func exercise(stage) -> bool:
	if not stage.story or stage.picture.layers() != ["station","lev","canopy"]:
		return false
	if not stage.mixer.channels.has("bed") or stage.mixer.channels.bed.clip != "wind":
		return false
	var tree: SceneTree = stage.get_tree()
	for path in 2:
		stage.advance(path)
		stage.advance(0)
		if stage.story.current != "train" or stage.picture.layers() != ["valley","window"]:
			return false
		stage.quick_save()
		stage.advance(0)
		if stage.story.current != ["left","right"][path]:
			return false
		stage.quick_load()
		if stage.story.current != "train" or stage.story.flags.kept != (path == 0):
			return false
		stage.open_menu(1)
		await tree.process_frame
		if stage.menu.tabs.current_tab != 1 or not stage.mixer.suspended:
			return false
		stage.menu.hide()
		stage.restart()
	var editor = stage.open_editor(stage.slot + ".draft")
	await tree.process_frame
	editor.save_doc()
	editor.blank()
	editor.open_doc()
	if editor.doc.nodes.size() != 6:
		return false
	editor.play("train")
	await tree.process_frame
	if not editor.player or editor.player.story.current != "train" or not editor.player.slot.is_empty():
		return false
	editor.close_preview()
	if "--verify-publish" in OS.get_cmdline_user_args() and not exercise_publication(editor):
		return false
	editor.leave()
	await tree.process_frame
	return stage.visible and not stage.mixer.suspended

# Invoked by the Studio packager in a disposable distribution directory only.
static func exercise_publication(editor) -> bool:
	var root := OS.get_executable_path().get_base_dir().path_join("publish-check")
	if DirAccess.make_dir_absolute(root) != OK:
		return false
	for dir in ["art","audio"]:
		if DirAccess.make_dir_absolute(root.path_join(dir)) != OK:
			return false
	var sheet := Image.create_empty(32,16,false,Image.FORMAT_RGBA8)
	sheet.fill(Color.GRAY)
	sheet.fill_rect(Rect2i(16,0,16,16),Color.WHITE)
	if sheet.save_png(root+"/art/sheet.png") != OK:
		return false
	var effect := preload("res://sound/library.gd").synthesize("cloth")
	if effect.save_to_wav(root+"/audio/test.wav") != OK:
		return false
	var nodes := {"start":{"text":"A","title":"Draft","pos":[10,20],
		"shot":{"back":"empty","light":{"tone":"warm"},"motion":{"entry":"black"},
			"actors":[{"asset":"sheet.png","animation":{"columns":2,"rows":1,"count":2,"fps":5}}]},
		"audio":{"bed":{"clip":"test.wav"}},
		"choices":[{"id":"a","label":"A","to":"mid","counter":{"n":{"by":1,"min":0,"max":2}}}]},
		"mid":{"text":"B","choices":[{"id":"b","label":"B","to":"end","at_least":{"n":1}}]},
		"end":{"text":"C"}}
	editor.projects = preload("res://editor/projects.gd").new(root+"/projects")
	var id: String = editor.projects.create("Studio QA",nodes,root)
	if not id or editor.switch_project(id):
		return false
	var catalog = editor.show_projects()
	catalog.publish(root)
	var ok: bool = catalog.publisher.error.is_empty()
	catalog.hide()
	return ok
