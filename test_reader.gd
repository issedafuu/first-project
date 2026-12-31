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

# Exercise the real options dialog while a line is partially revealed.
func check_reading_continuity(stage) -> bool:
	stage.data = {
		"start":{"text":"А".repeat(90), "continue":true,
			"choices":[{"id":"go","label":"Дальше","to":"next"}]},
		"next":{"text":"Б".repeat(30)}
	}
	var settings = stage.profile.settings.duplicate()
	settings.merge({"speed":20,"auto":false},true)
	assert(stage.profile.configure(settings))
	stage.restart()
	stage._process(.55)
	var partial: int = stage.line.visible_characters
	assert(partial == 11)
	stage.open_menu(2)
	var panel = stage.menu
	stage._process(20)
	panel.prefs.speed = 65
	panel.prefs.size = 29
	panel.apply_settings()
	assert(stage.line.visible_characters == partial, "Applying typography or speed rewound a partial line")
	panel.hide()
	stage._process(.2)
	assert(stage.line.visible_characters == 24, "New speed should apply only to unread characters")
	stage.open_menu(2)
	panel = stage.menu
	panel.prefs.speed = 20
	panel.apply_settings()
	panel.hide()
	stage._process(.5)
	assert(stage.line.visible_characters == 34)
	# Delay well past the auto threshold with auto off, then enable it:
	# the finished line must stay visible and get a fresh dwell period.
	stage._process(10)
	assert(stage.line.visible_characters == -1)
	stage.open_menu(2)
	panel = stage.menu
	panel.prefs.auto = true
	panel.apply_settings()
	assert(stage.line.visible_characters == -1)
	panel.hide()
	stage._process(1)
	assert(stage.story.current == "start", "Enabling auto should not immediately turn the page")
	stage.open_menu(2)
	panel = stage.menu
	panel.prefs.spacing = 12
	panel.apply_settings()
	panel.hide()
	stage._process(7.1)
	assert(stage.story.current == "next", "Unrelated preferences should not restart an active auto timer")
	assert(stage.line.visible_characters == 0, "A new scene should start a fresh reveal")
	stage._process(.3)
	assert(stage.line.visible_characters == 6)
	stage.open_menu(2)
	panel = stage.menu
	panel.prefs.speed = 0
	panel.apply_settings()
	assert(stage.line.visible_characters == -1)
	panel.prefs.speed = 40
	panel.apply_settings()
	assert(stage.line.visible_characters == -1, "Turning the typewriter back on should not hide read text")
	panel.hide()
	return true

# Use the actual popup viewport: its focused Control, not the underlying stage, receives keys.
func history_key(window: Window, key: Key):
	var press_event := InputEventKey.new()
	press_event.keycode = key
	press_event.pressed = true
	window.push_input(press_event,true)
	var release_event := InputEventKey.new()
	release_event.keycode = key
	window.push_input(release_event,true)

func check_history_navigation(stage) -> bool:
	stage.data = {"start":{"text":"A","choices":[{"id":"read","label":"Read","to":"long"}]},
		"long":{"text":"Middle passage. ".repeat(600),"choices":[{"id":"next","label":"Next","to":"last"}]},
		"last":{"text":"Latest line."}}
	stage.restart()
	# Short history with no previous choices still opens, closes and leaves the route alone.
	stage.open_menu(0)
	var panel = stage.menu
	panel.tabs.current_tab = 1
	for i in 4: await process_frame
	if not panel.transcript.has_focus() or panel.transcript.get_v_scroll_bar().value != 0:
		return false
	panel.hide()
	await process_frame
	stage.advance(0)
	stage.advance(0)
	var previous: Dictionary = stage.story.snapshot()
	var stage_y: int = stage.scroll.scroll_vertical
	var prior_focus: Control = root.gui_get_focus_owner()
	history_key(root,KEY_H)
	panel = stage.menu
	for i in 6: await process_frame
	var bar: VScrollBar = panel.transcript.get_v_scroll_bar()
	var bottom := bar.max_value-bar.page
	if bottom < bar.page or not is_equal_approx(bar.value,bottom) or not panel.transcript.has_focus():
		return false
	history_key(panel,KEY_PAGEUP)
	await process_frame
	if bar.value >= bottom or bar.value <= 0:
		return false
	history_key(panel,KEY_HOME)
	await process_frame
	if bar.value != 0:
		return false
	# Switching tabs must not bounce a reader back to the end of the backlog.
	panel.tabs.current_tab = 2
	panel.tabs.current_tab = 1
	for i in 3: await process_frame
	if bar.value != 0 or not panel.transcript.has_focus():
		return false
	history_key(panel,KEY_END)
	await process_frame
	if not is_equal_approx(bar.value,bottom):
		return false
	panel.get_ok_button().grab_focus()
	history_key(panel,KEY_ENTER)
	for i in 3: await process_frame
	return stage.menu == null and stage.story.snapshot() == previous and stage.scroll.scroll_vertical == stage_y and root.gui_get_focus_owner() == prior_focus

# Simulate OS application focus changes on the real reader; do not treat an internal
# popup/editor window as leaving the application.
func check_background_reading(stage) -> bool:
	stage.data = {"start":{"text":"A".repeat(75),"continue":true,
		"choices":[{"id":"go","label":"Continue","to":"next"}]},
		"next":{"text":"B"}}
	var prefs: Dictionary = stage.profile.settings.duplicate()
	prefs.merge({"speed":20,"auto":true},true)
	if not stage.profile.configure(prefs):
		return false
	stage.restart()
	stage._process(.5)
	if stage.line.visible_characters != 10:
		return false
	stage.picture.set_process(true)
	stage.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	stage.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert(stage.mixer.suspended and not stage.picture.is_processing())
	stage._process(30.0)
	if stage.story.current != "start" or stage.line.visible_characters != 10:
		printerr("Inactive app moved the reader: ",stage.story.current," / ",stage.line.visible_characters)
		return false
	stage.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert(not stage.mixer.suspended and stage.picture.is_processing())
	stage.open_menu()
	stage.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	stage.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert(stage.mixer.suspended and not stage.picture.is_processing())
	stage.menu.hide()
	assert(not stage.mixer.suspended and stage.picture.is_processing())
	stage._process(30.0) # A suspended window can return with a stale frame delta.
	stage._process(.5)
	if stage.story.current != "start" or stage.line.visible_characters != 20:
		return false
	stage._process(6.1)
	return stage.story.current == "next"

# Autoplay must not discard the lower half of a long passage before it can be read.
func check_auto_long_page(stage) -> bool:
	stage.data = {"start":{"text":"Long line with a tail. ".repeat(80),"continue":true,
		"choices":[{"id":"continue","label":"Continue","to":"finish"}]},"finish":{"text":"Done."}}
	var prefs: Dictionary = stage.profile.settings.duplicate()
	prefs.merge({"auto":true,"speed":0,"size":32,"spacing":14},true)
	if not stage.profile.configure(prefs):
		return false
	stage.restart()
	for i in 6: await process_frame
	var viewport_bottom: float = stage.scroll.get_global_rect().end.y
	if stage.line.get_global_rect().end.y <= viewport_bottom or stage.scroll.scroll_vertical != 0:
		return false
	var elapsed: float = 2.0+stage.line.get_total_character_count()/15.0
	stage._process(elapsed+3.0)
	if stage.story.current != "start":
		printerr("Auto advanced before the last line entered the reading viewport")
		return false
	for i in 80:
		if stage.line.get_global_rect().end.y <= viewport_bottom+1:
			break
		history_key(root,KEY_PAGEDOWN)
		await process_frame
	if stage.line.get_global_rect().end.y > viewport_bottom+1:
		return false
	# Expose exactly the text tail, not the footer or the bottom of the whole panel.
	stage.scroll.scroll_vertical += ceili(stage.line.get_global_rect().end.y-viewport_bottom)
	await process_frame
	var bar: VScrollBar = stage.scroll.get_v_scroll_bar()
	if bar.value >= bar.max_value-bar.page or stage.line.get_global_rect().end.y > viewport_bottom+1:
		return false
	stage._process(.5)
	if stage.story.current != "start":
		return false
	# Re-reading a previous screen must suspend the timer again.
	var tail_y: int = stage.scroll.scroll_vertical
	history_key(root,KEY_PAGEUP)
	await process_frame
	stage._process(5)
	if stage.story.current != "start":
		return false
	stage.scroll.scroll_vertical = tail_y
	await process_frame
	stage._process(1.0)
	if stage.story.current != "start":
		return false
	stage._process(1.1)
	if stage.story.current != "finish":
		return false
	stage.restart()
	for i in 4: await process_frame
	history_key(root,KEY_1) # Explicit choices must not require scrolling.
	return stage.story.current == "finish"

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
	# Looking up the history shouldn't alter a pending keyboard choice.
	var second: Button = stage.box.get_child(3)
	second.grab_focus()
	assert(second.has_focus())
	var h := InputEventKey.new()
	h.keycode = KEY_H
	h.pressed = true
	root.push_input(h,true)
	assert(stage.menu != null and stage.menu.tabs.current_tab == 1)
	stage.menu.hide()
	await process_frame
	assert(second.has_focus(),"Closing history lost the selected response")
	var history_button: Button = stage.box.get_child(-1).get_child(1)
	history_button.grab_focus()
	history_button.pressed.emit()
	stage.menu.hide()
	await process_frame
	assert(history_button.has_focus(),"The toolbar that opened the menu lost focus")
	second.grab_focus()
	press(stage,KEY_H)
	second.disabled = true
	stage.menu.hide()
	await process_frame
	assert(stage.box.get_child(2).has_focus(),"A disabled response cannot regain focus")
	second.disabled = false
	press(stage,KEY_H)
	stage.box.get_child(2).disabled = true
	stage.menu.hide()
	await process_frame
	assert(second.has_focus(),"Fallback must choose an available response")
	stage.box.get_child(2).disabled = false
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
	stage.open_menu()
	stage.menu.restore(1)
	await process_frame
	assert(stage.menu == null and first == stage.story.snapshot())
	assert(stage.box.get_child(2).has_focus(),"Loading a slot must focus the new scene")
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
	# Page through a long line without moving focus onto an action or using a mouse.
	var choice: Button = stage.box.get_child(2)
	choice.grab_focus()
	stage.scroll.scroll_vertical = 0
	for key in [KEY_PAGEDOWN,KEY_PAGEUP]:
		var paging := InputEventKey.new()
		paging.keycode = key
		paging.pressed = true
		root.push_input(paging,true)
		await process_frame
		if key == KEY_PAGEDOWN and stage.scroll.scroll_vertical <= 0:
			printerr("FAIL: Page Down did not scroll the long dialogue from the focused choice")
			quit(1)
			return
		assert(stage.scroll.scroll_vertical == 0 if key == KEY_PAGEUP else stage.scroll.scroll_vertical < stage.scroll.size.y)
		assert(choice.has_focus() and stage.story.history.is_empty())
	assert(check_reading_continuity(stage))
	if not await check_history_navigation(stage):
		printerr("FAIL: history opening, native keyboard navigation or focus restoration")
		quit(1)
		return
	if not check_background_reading(stage):
		printerr("FAIL background reading continuity")
		quit(1)
		return
	if not await check_auto_long_page(stage):
		printerr("FAIL: autoplay on a multi-screen passage")
		quit(1)
		return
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
