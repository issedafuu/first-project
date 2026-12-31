extends SceneTree

const Profile = preload("res://reader/profile.gd")
const Storage = preload("res://storage.gd")

func _initialize():
	call_deferred("run")

func press(stage, key):
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	stage._unhandled_key_input(event)

func run():
	var stage = preload("res://main.tscn").instantiate()
	var dir := "user://reader-%d" % Time.get_ticks_usec()
	assert(DirAccess.make_dir_absolute(dir) == OK)
	stage.slot = dir + "/test.save"
	root.add_child(stage)
	current_scene = stage
	stage.autosave = true
	await process_frame
	await process_frame
	var profile = stage.profile
	assert(not profile.occupied(0) and not profile.occupied(1))
	press(stage,KEY_1)
	assert(profile.occupied(0) and stage.story.current == "pocket")
	stage.advance(0)
	var first = stage.story.snapshot()
	press(stage,KEY_H)
	var panel = stage.menu
	await process_frame
	await process_frame
	print("Menu ",panel.size," page ",panel.tabs.current_tab)
	assert(panel.size.x <= 1070 and panel.size.y <= 610)
	assert(stage.mixer.suspended and not stage.picture.is_processing())
	assert(panel.tabs.current_tab == 1)
	assert(panel.transcript.get_parsed_text().contains("Убрать в карман"))
	assert(not panel.transcript.get_parsed_text().contains("Оставить на скамье"))
	panel.title_input.text = "Первый путь"
	panel.ask(1)
	assert(profile.describe(1).contains("Первый путь"))
	panel.hide()
	await process_frame
	assert(not stage.mixer.suspended and stage.menu == null)
	stage.restart()
	press(stage,KEY_2)
	press(stage,KEY_1)
	assert(stage.story.current == "train" and not stage.story.flags.kept)
	assert(profile.write_slot(2,"Второй путь",stage.story))
	assert(stage.load_path(profile.file(1)) and first == stage.story.snapshot())
	assert(stage.story.options()[0].to == "left")
	assert(stage.load_path(profile.file(2)) and stage.story.options()[0].to == "right")
	assert(stage.load_path(profile.file(0)) and not stage.story.flags.kept)
	assert(Storage.write(profile.file(1),{"version":99}))
	assert(stage.load_path(profile.file(1)) and stage.story.flags.kept)
	assert(not stage.load_path(profile.file(6)) and stage.story.snapshot() == first)
	stage.open_menu(2)
	panel = stage.menu
	panel.prefs = {"size":32,"spacing":14,"auto":true,"speed":40,"still":true}
	panel.apply_settings()
	panel.hide()
	await process_frame
	assert(Profile.new(stage.slot).settings == panel_settings())
	assert(stage.picture.stopped and not stage.auto_allowed())
	stage.restart()
	stage._process(99)
	assert(stage.story.current == "start")
	stage.advance(0)
	assert(stage.auto_allowed())
	stage.open_menu()
	stage._process(99)
	assert(stage.story.current == "pocket")
	stage.menu.hide()
	stage._process(99)
	assert(stage.story.current == "train")
	stage._process(99)
	assert(stage.story.current == "train")
	stage.advance(0)
	assert(Profile.transcript(stage.story).back().who == "Мама")
	assert(not Profile.new("").write_slot(1,"Нельзя",stage.story))
	stage.data = {"start":{"text":"Снова","continue":true,"choices":[{"id":"loop","label":"Ещё","to":"start"}]}}
	stage.restart()
	stage._process(99)
	stage._process(99)
	assert(stage.story.history.size() == 1 and not stage.auto_allowed())
	stage.data = {"start":{"text":"Строка. ".repeat(600)}}
	stage.restart()
	for i in 8:
		await process_frame
	assert(stage.scroll.get_v_scroll_bar().max_value > stage.scroll.size.y)
	assert(stage.size.y <= 640)
	stage.queue_free()
	for file in DirAccess.get_files_at(dir):
		assert(DirAccess.remove_absolute(dir+"/"+file) == OK)
	assert(DirAccess.remove_absolute(dir) == OK)
	await process_frame
	await process_frame
	await create_timer(.35).timeout
	print("PASS reader slots history preferences")
	quit()

func panel_settings():
	return {"size":32.0,"spacing":14.0,"auto":true,"speed":40.0,"still":true}
