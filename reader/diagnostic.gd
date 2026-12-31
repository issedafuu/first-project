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
	editor.leave()
	await tree.process_frame
	return stage.visible and not stage.mixer.suspended
