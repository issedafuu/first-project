extends Control

signal edited(at: float, gain: float, index: int)
signal picked(index: int)
const MARGIN = Vector2(59,25)
var points := []
var selected := -1
var duration := 10.0
var cursor := 0.0
var dragging := false

func _init():
	custom_minimum_size = Vector2(690,225)
	mouse_default_cursor_shape = CURSOR_CROSS

func point(at: float, gain: float) -> Vector2:
	return MARGIN + (size-MARGIN*2)*Vector2(at/duration,1.0-gain)

func values(pos: Vector2) -> Vector2:
	var unit := ((pos-MARGIN)/(size-MARGIN*2)).clamp(Vector2.ZERO,Vector2.ONE)
	return Vector2(snappedf(duration*unit.x,.05),snappedf(1.0-unit.y,.01))

func _gui_input(event):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = false
		if event.pressed:
			for i in range(points.size()-1,-1,-1):
				if point(points[i].at,points[i].gain).distance_to(event.position) <= 10:
					picked.emit(i)
					dragging = true
					return
			var value := values(event.position)
			edited.emit(value.x,value.y,-1)
			dragging = selected >= 0
	elif event is InputEventMouseMotion and dragging and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var value := values(event.position)
		edited.emit(value.x,value.y,selected)

func _get_tooltip(pos: Vector2) -> String:
	var v := values(pos)
	return "%.2f с   ·   %d%%" % [v.x,roundi(v.y*100)]

func _draw():
	var font := ThemeDB.fallback_font
	var ink := Color("bdc9dc")
	draw_rect(Rect2(Vector2.ZERO,size),Color("151b29"))
	for i in 5:
		var p := point(0,i*.25)
		draw_line(p,point(duration,i*.25),Color("344054"))
		draw_string(font,Vector2(7,p.y+5),"%d%%" % (i*25),HORIZONTAL_ALIGNMENT_LEFT,-1,14,ink)
	var tick := 1 if duration < 12 else 2 if duration <= 24 else 5
	for i in range(0,int(duration)+1,tick):
		var p := point(i,0)
		draw_line(p,point(i,1),Color("344054"))
		draw_string(font,p+Vector2(-6,18),str(i),HORIZONTAL_ALIGNMENT_LEFT,-1,13,ink)
	var previous := point(0,points[0].gain if points and points[0].at == 0 else 1.0)
	var color := Color("88ceba")
	for item in points:
		var target := point(item.at,item.gain)
		draw_line(previous,target,color,2,true)
		previous = target
	draw_line(previous,Vector2(point(duration,0).x,previous.y),color,2,true)
	draw_line(point(cursor,0),point(cursor,1),Color.WHITE,1.0)
	for i in points.size():
		draw_circle(point(points[i].at,points[i].gain),7 if i == selected else 5,Color("ffce88") if i == selected else color,true,-1,true)
