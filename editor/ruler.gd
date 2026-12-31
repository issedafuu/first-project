extends Control

signal scrubbed(at: float)
signal picked(index: int)
signal moved(index: int, at: float)
const TIME_STEP := 0.05
const LEFT = 110.0
const RIGHT = 18.0
var cursor := 0.0
var duration := 10.0
var motion := {}
var cues := []
var selected := -1
var dragging := -2

func _init():
	custom_minimum_size.y = 136
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	focus_mode = FOCUS_ALL
	accessibility_name = "Шкала времени"
	tooltip_text = "← и →: 0,05 с; с Shift: 1 с. Home / End: начало / конец."
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func xpos(t: float) -> float:
	return LEFT + (size.x-LEFT-RIGHT)*t/duration

func seconds(x: float) -> float:
	return snappedf(clampf((x-LEFT)/(size.x-LEFT-RIGHT),0,1)*duration,TIME_STEP)

func _gui_input(event):
	if event is InputEventKey and has_focus() and event.pressed:
		if event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
			return
		var step := 1.0 if event.shift_pressed else TIME_STEP
		var target := cursor
		match event.keycode:
			KEY_LEFT: target = cursor - step
			KEY_RIGHT: target = cursor + step
			KEY_HOME: target = 0.0
			KEY_END: target = duration
			_: return
		accept_event()
		scrubbed.emit(clampf(snappedf(target,TIME_STEP),0.0,duration))
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = -2
		if event.pressed:
			dragging = -1
			if event.position.y >= 95:
				for i in range(cues.size()-1,-1,-1):
					if absf(xpos(cues[i].at)-event.position.x) < 9:
						dragging = i
						picked.emit(i)
						return
			scrubbed.emit(seconds(event.position.x))
	elif event is InputEventMouseMotion and dragging != -2 and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if dragging >= 0:
			moved.emit(dragging,seconds(event.position.x))
		else:
			scrubbed.emit(seconds(event.position.x))

func _draw():
	var font := ThemeDB.fallback_font
	var ink := Color("bdc9dc")
	draw_rect(Rect2(Vector2.ZERO,size),Color("151b29"))
	var tick := 1 if duration < 16 else 2 if duration <= 30 else 5
	for i in range(0,int(duration)+1,tick):
		var x := xpos(i)
		draw_line(Vector2(x,26),Vector2(x,131),Color("304057"))
		draw_string(font,Vector2(x-8,20),str(i),HORIZONTAL_ALIGNMENT_LEFT,-1,13,ink)
	for i in 3:
		draw_string(font,Vector2(12,48+i*33),["Камера","Кисть","Эффекты"][i],HORIZONTAL_ALIGNMENT_LEFT,-1,14,ink)
	if not motion.is_empty():
		var delay: float = motion.get("delay",0)
		if motion.get("zoom",1) > 1 or motion.get("pan",0) != 0:
			draw_rect(Rect2(xpos(delay),32,xpos(delay+motion.get("seconds",5))-xpos(delay),20),Color("487995"))
		if motion.get("reveal",false):
			draw_rect(Rect2(LEFT,65,xpos(1.1)-LEFT,20),Color("a77763"))
	var head := xpos(cursor)
	draw_line(Vector2(head,24),Vector2(head,132),Color.WHITE,1.5)
	for i in cues.size():
		var p := Vector2(xpos(cues[i].at),109)
		draw_circle(p,8 if selected == i else 6,Color("ffce88") if selected == i else Color("94d6cb"),true,-1,true)
	if has_focus():
		draw_style_box(get_theme_stylebox("focus","Button"), Rect2(Vector2.ZERO,size))
