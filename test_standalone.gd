extends SceneTree

const Player = preload("res://reader/standalone.tscn")
const Store = preload("res://storage.gd")

func _initialize():
	call_deferred("run")

# Mute is a per-novel reading preference, not a global Godot audio-bus change.
func check_mute(folder: String, descriptor: Dictionary) -> bool:
	var project := descriptor.duplicate()
	# Start from an older preferences record that predates the mute field.
	project.id = (folder+"mute").md5_text()
	var prefs_path: String = "user://novel-"+project.id+".save.prefs"
	if not Store.write(folder+"/project.json",project) or not Store.write(prefs_path,preload("res://reader/profile.gd").DEFAULTS):
		return false
	var player = Player.instantiate()
	player.folder = folder
	root.add_child(player)
	if player.mixer.muted: return false
	var toggle: Button = player.box.get_child(-1).get_child(-1)
	toggle.pressed.emit()
	if not player.mixer.muted or toggle.text != "Включить звук": return false
	player.open_menu(2)
	player.menu.prefs.size = 28
	player.menu.apply_settings()
	player.menu.hide()
	player.queue_free()
	await process_frame
	player = Player.instantiate()
	player.folder = folder
	var on_first_page := []
	player.page_changed.connect(func(): on_first_page.append(player.mixer.muted))
	root.add_child(player)
	if on_first_page != [true] or not player.mixer.muted or player.profile.settings.size != 28:
		printerr("Muted novel reopened with sound enabled")
		player.queue_free()
		return false
	toggle = player.box.get_child(-1).get_child(-1)
	if toggle.text != "Включить звук": return false
	toggle.pressed.emit()
	player.queue_free()
	await process_frame
	player = Player.instantiate()
	player.folder = folder
	root.add_child(player)
	if player.mixer.muted: return false
	player.box.get_child(-1).get_child(-1).pressed.emit()
	player.queue_free()
	await process_frame
	project.id = (folder+"other").md5_text()
	if not Store.write(folder+"/project.json",project): return false
	player = Player.instantiate()
	player.folder = folder
	root.add_child(player)
	var isolated := not bool(player.mixer.muted)
	player.queue_free()
	await process_frame
	return isolated

func run():
	var temp := "user://player-%d" % Time.get_ticks_usec()
	assert(DirAccess.make_dir_absolute(temp) == OK)
	var meta := {"title":"Проверка","id":"a".repeat(32),"version":1}
	var nodes := {"start":{"text":"A","choices":[{"id":"one","label":"→","to":"b"}]},"b":{"text":"B"}}
	var stage = Player.instantiate()
	stage.folder = temp
	assert(stage.prepare() != "")
	assert(Store.write(temp+"/project.json",meta))
	assert(Store.write(temp+"/story.json",nodes))
	assert(stage.prepare() == "")
	var first: String = stage.slot
	meta.id = "b".repeat(32)
	assert(Store.write(temp+"/project.json",meta))
	assert(stage.prepare() == "" and stage.slot != first)
	meta.id = "../"+"b".repeat(29)
	assert(Store.write(temp+"/project.json",meta))
	assert(stage.prepare() != "")
	meta.id = "a".repeat(32)
	assert(Store.write(temp+"/project.json",meta))
	root.add_child(stage)
	await process_frame
	assert(stage.slot == first and not stage.has_method("open_editor"))
	assert(stage.caption == "Проверка" and stage.line.text == "A")
	assert(stage.picture.folder == temp+"/art/" and stage.mixer.folder == temp+"/audio/")
	# The separated player uses the same reveal-clock behavior as editor/preview.
	stage.data = {"start":{"text":"A".repeat(90),"choices":[{"id":"one","label":"→","to":"b"}]},"b":{"text":"B"}}
	var prefs = stage.profile.settings.duplicate()
	prefs.merge({"speed":20,"auto":false},true)
	assert(stage.profile.configure(prefs))
	stage.restart()
	stage._process(.55)
	assert(stage.line.visible_characters == 11)
	stage.open_menu(2)
	stage.menu.prefs.speed = 65
	stage.menu.apply_settings()
	assert(stage.line.visible_characters == 11)
	stage.menu.hide()
	stage._process(.2)
	assert(stage.line.visible_characters == 24)
	# Inside-app window changes (including the reader menu) are not OS focus loss.
	stage.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	stage._process(.2)
	assert(stage.line.visible_characters == 37)
	stage.open_menu(2)
	stage.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	stage.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	stage._process(30)
	stage._process(30)
	assert(stage.line.visible_characters == 37 and stage.menu != null)
	stage.menu.hide()
	stage.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN) # duplicate: already active
	stage._process(.2)
	assert(stage.line.visible_characters == 50)
	stage.advance(0)
	assert(stage.story.current == "b" and stage.line.text == "B")
	# Real standalone viewport: paging must work with a selected answer, and
	# modal/short pages must not forward those keys to the reading viewport.
	stage.data = {"start":{"text":"Long line. ".repeat(600),"choices":[{"id":"one","label":"→","to":"b"}]},"b":{"text":"B"}}
	stage.restart()
	for i in 8:
		await process_frame
	var down := InputEventKey.new()
	down.keycode = KEY_PAGEDOWN
	down.pressed = true
	root.push_input(down,true)
	var offset: int = stage.scroll.scroll_vertical
	assert(offset > 0 and offset < stage.scroll.size.y)
	stage.open_menu(2)
	root.push_input(down,true)
	assert(stage.scroll.scroll_vertical == offset and stage.menu != null and stage.story.current == "start")
	stage.menu.hide()
	await process_frame
	# Key repeat safely reaches the bottom without ever choosing the answer.
	down.echo = true
	for i in 200:
		root.push_input(down,true)
	var bar: VScrollBar = stage.scroll.get_v_scroll_bar()
	assert(stage.scroll.scroll_vertical == roundi(bar.max_value - bar.page))
	assert(stage.story.current == "start" and stage.box.get_child(2).has_focus())
	stage.advance(0)
	for i in 8:
		await process_frame
	root.push_input(down,true)
	assert(stage.scroll.scroll_vertical == 0 and stage.story.current == "b")
	stage.queue_free()
	await process_frame
	await create_timer(.35).timeout
	if not await check_mute(temp,meta):
		quit(1)
		return
	for file in DirAccess.get_files_at(temp):
		assert(DirAccess.remove_absolute(temp.path_join(file)) == OK)
	assert(DirAccess.remove_absolute(temp) == OK)
	print("PASS standalone player")
	quit()
