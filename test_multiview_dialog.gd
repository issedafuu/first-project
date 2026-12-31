extends SceneTree

const Brief = preload("res://editor/brief.gd")
const Projects = preload("res://editor/projects.gd")

func _initialize():
	call_deferred("run")

func clean(folder: String):
	for file in DirAccess.get_files_at(folder):
		assert(DirAccess.remove_absolute(folder.path_join(file)) == OK)
	for dir in DirAccess.get_directories_at(folder):
		clean(folder.path_join(dir))
	assert(DirAccess.remove_absolute(folder) == OK)

func make_image(folder: String, name: String, color: Color) -> String:
	var path := folder.path_join(name+".png")
	var image := Image.create_empty(160,160,false,Image.FORMAT_RGBA8)
	image.fill(color)
	assert(image.save_png(path)==OK)
	return path

func run():
	var temp := "user://multi-ui-"+Brief.uid()
	var projects := Projects.new(temp+"/projects")
	var editor = preload("res://editor/editor.tscn").instantiate()
	editor.projects = projects
	editor.path = temp+"/draft.json"
	root.add_child(editor)
	assert(editor.switch_project(projects.create("Проба",{"start":{"text":"X"}})) == "")
	var panel = editor.show_characters()
	await process_frame
	panel.fields.name.text = "Герой"
	panel.fields.look.text = "Основной"
	panel.fields.keep.text = "Контур"
	panel.attach(make_image(temp,"front",Color.GOLD))
	panel.view.select(3)
	panel.attach(make_image(temp,"side",Color.GREEN))
	panel.images.select(0)
	var dialog = panel.edit_multiview()
	await process_frame
	await process_frame
	assert(dialog.size.x <= 1070 and dialog.size.y <= 590)
	assert(dialog.reference_picker.selected == 0)
	dialog.yaw.value = 0
	dialog.register_view()
	dialog.mark_name.text = "Родинка"
	dialog.set_point(Vector2(50,60))
	dialog.save_mark(false)
	assert(dialog.selected_view().marks == {"Родинка":[50.0,60.0]})
	dialog.select_mark(0)
	dialog.mark_name.text = "Родинка на щеке"
	dialog.save_mark(false)
	assert(not dialog.selected_view().marks.has("Родинка"))
	dialog.select_reference(1)
	dialog.register_view()
	assert(dialog.selected_view().is_empty()) # same yaw prohibited
	dialog.yaw.value = -75
	dialog.roll.value = 12.25
	dialog.register_view()
	assert(dialog.selected_view().roll == 12.25)
	dialog.select_reference(0)
	assert(dialog.roll.value == 0 and not dialog.selected_view().has("roll"))
	dialog.select_reference(1)
	assert(dialog.roll.value == 12.25)
	dialog.mark_name.text = "Родинка на щеке"
	dialog.save_mark(true)
	assert(dialog.selected_view().marks.has("Родинка на щеке") and dialog.selected_view().marks["Родинка на щеке"] == null)
	dialog.apply()
	await process_frame
	assert(panel.multiview.views.size()==2)
	panel.approve()
	assert(panel.book.data.looks.size()==1)
	var old: Dictionary = panel.book.data.looks[0]
	assert(old.multiview.views.size()==2)
	assert(not old.multiview.views[0].has("roll") and old.multiview.views[1].roll == 12.25)
	panel.fields.keep.text = "Новая версия описания"
	panel.approve()
	assert(panel.book.data.looks[1].multiview == old.multiview)
	panel.images.select(1)
	dialog = panel.edit_multiview()
	await process_frame
	assert(dialog.roll.value == 12.25)
	dialog.remove_view()
	dialog.hide() # cancel draft changes
	await process_frame
	assert(panel.multiview.views.size()==2)
	dialog = panel.edit_multiview()
	await process_frame
	dialog.remove_view()
	dialog.select_reference(0)
	dialog.remove_view()
	dialog.apply()
	await process_frame
	assert(panel.multiview.is_empty())
	panel.approve()
	assert(not panel.book.data.looks.back().has("multiview"))
	assert(panel.book.data.looks[0].multiview.views.size()==2)
	panel.show_look(0)
	assert(panel.multiview.views.size()==2)
	panel.new_look()
	assert(panel.multiview.is_empty())
	panel.choices.select(0)
	panel.fill_picker(0)
	panel.exact_view.button_pressed = true
	panel.view_yaw.value = -75
	panel.direction.text = "Профиль"
	panel.add_role()
	assert(panel.cast[0].view_yaw == -75 and not panel.exact_view.button_pressed)
	panel.direction.text = "Анфас"
	panel.add_role()
	assert(not panel.cast[1].has("view_yaw"))
	# T16 can choose an actual approved angle even without a pinned skin mesh.
	panel.cast.clear()
	panel.roles.clear()
	var model = preload("res://editor/blocking.gd")
	var surface = preload("res://editor/skin.gd")
	var state: Dictionary = model.fresh()
	state.actors[0].key = Brief.key(old)
	state.view.orbit = 75
	state.view.elevation = 0
	state.view.aim_y = model.head_center(state.actors[0]).y
	var angle: Dictionary = surface.stage_pose(state,state.actors[0])
	assert(not angle.is_empty() and absf(angle.yaw + 75) < 3)
	var stage_ref: Dictionary = panel.book.attach(temp+"/front.png","Композиция")
	panel.receive_stage(stage_ref,state)
	assert(panel.cast.size() == 1 and panel.cast[0].view_yaw == angle.yaw and not panel.cast[0].has("turn"))
	var packet: Dictionary = panel.book.build(editor.project_id,"start","Проба",panel.cast,panel.extras)
	assert(not packet.is_empty() and packet.cast[0].multiview_reference.yaw == -75)
	panel.reset()
	assert(panel.multiview.is_empty())
	panel.hide()
	editor.queue_free()
	await process_frame
	await process_frame
	clean(temp)
	print("PASS multiview author UI draft revision and angle controls")
	quit()
