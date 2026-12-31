extends SceneTree
const Lab = preload("res://tools/pocherk_lab.tscn")

func _initialize():
	call_deferred("run")

func click(view, point:Vector2):
	var event := InputEventMouseButton.new()
	event.position = view.placement()*point
	event.button_index=MOUSE_BUTTON_LEFT
	event.pressed=true
	view._gui_input(event)
	event.pressed=false
	view._gui_input(event)

func run():
	var temp := "user://lab-"+str(Time.get_ticks_usec())
	assert(DirAccess.make_dir_absolute(temp)==OK)
	var panel = Lab.instantiate()
	root.add_child(panel)
	await process_frame
	await process_frame
	assert(panel.create.disabled and panel.compare.disabled)
	for i in 2:
		var image:=Image.create_empty(480,270,false,Image.FORMAT_RGBA8)
		image.fill(Color.BLACK)
		image.fill_rect(Rect2i(105+8*i,135,40,40),Color.WHITE)
		var path:=temp+"/"+str(i)+".png"
		assert(image.save_png(path)==OK and panel.open_image(path,i))
	assert(not panel.create.disabled and panel.compare.disabled)
	var dialog=panel.create_map()
	await process_frame
	await process_frame
	dialog.title_box.text="Остановка"
	dialog.anchor.text="Опоры навеса"
	dialog.kind.select(3)
	dialog.name_box.text="Окно"
	for pos in [Vector2(80,80),Vector2(180,80),Vector2(105,155),Vector2(145,155)]:
		click(dialog.canvas,pos)
	dialog.add_line()
	dialog.commit()
	await process_frame
	assert(panel.active.map.guides[0].kind=="Окружение")
	var map_file:=temp+"/test.json"
	panel.write_map(map_file)
	var sha:=FileAccess.get_sha256(map_file)
	assert(sha)
	panel.write_map(map_file)
	assert(FileAccess.get_sha256(map_file)==sha and panel.info.text.contains("свободное"))
	assert(panel.open_image(temp+"/1.png",0))
	panel.read_map(map_file)
	assert(not panel.active and panel.compare.disabled)
	assert(panel.open_image(temp+"/0.png",0))
	panel.read_map(map_file)
	assert(not panel.compare.disabled)
	var note=panel.prompt_dialog()
	await process_frame
	assert(note and note.size.x<=1000)
	var output=note.find_children("*","TextEdit",true,false)[0]
	assert(output.text.contains("Окно ≈ 0.400"))
	note.hide()
	var review=panel.compare_pair()
	await process_frame
	await process_frame
	for pos in [Vector2(88,80),Vector2(188,80)]:
		click(review.right,pos)
	await review.scan_all()
	assert(review.records[0].status=="suggested")
	assert(review.report().contains("Окно · Подсказка"))
	assert(not review.add_note.visible)
	review.manual()
	click(review.right,Vector2(113,155))
	click(review.right,Vector2(153,155))
	assert(review.report().contains("Вручную") and review.report().contains("0.400"))
	review.clear_anchors()
	assert(review.report().is_empty())
	review.hide()
	panel.queue_free()
	await process_frame
	await process_frame
	for f in DirAccess.get_files_at(temp):
		assert(DirAccess.remove_absolute(temp.path_join(f))==OK)
	assert(DirAccess.remove_absolute(temp)==OK)
	print("PASS pocherk lab")
	quit()
