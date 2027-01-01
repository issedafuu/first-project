extends Control

signal changed
signal owner_changed

# Owner region capture is independent of ordinary landmark/measure input.
const MAX_OWNER_VERTICES := 8
var marks := []
var artwork: Texture2D
var zoom := 1.0
var shift := Vector2.ZERO
var drag := -1
var zone_mode := false
var measure_mode := false
var fixed_count := 0
var guide := []
var read_only := false
var owner_region: Array = []
var owner_draft: Array = []
var owner_editing := false
var owner_drag := -1

func _init():
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(365,270)

func show_image(image: Image, points: Array):
	artwork = ImageTexture.create_from_image(image)
	marks = points.duplicate(true)
	drag = -1
	owner_drag = -1
	owner_editing = false
	owner_region.clear()
	owner_draft.clear()
	fit()

# The caller validates and commits geometry explicitly. Editing never mutates
# a committed polygon, and the landmarks remain untouched.
func set_owner_region(points: Array):
	owner_region = points.duplicate(true)
	queue_redraw()

func begin_owner_edit():
	owner_draft = owner_region.duplicate(true)
	owner_editing = true
	owner_drag = -1
	drag = -1
	queue_redraw()

func clear_owner_draft():
	if not owner_editing:
		return
	owner_draft.clear()
	owner_drag = -1
	owner_changed.emit()
	queue_redraw()

func end_owner_edit():
	owner_editing = false
	owner_draft.clear()
	owner_drag = -1
	queue_redraw()

func fit():
	zoom = 1.0
	shift = Vector2.ZERO
	queue_redraw()

func placement() -> Transform2D:
	var dims := artwork.get_size()
	var factor := minf(size.x/dims.x,size.y/dims.y)*zoom
	return Transform2D(Vector2.RIGHT*factor,Vector2.DOWN*factor,(size-dims*factor)*0.5+shift)

func _draw():
	draw_rect(Rect2(Vector2.ZERO,size),Color("101520"))
	if not artwork:
		return
	var tr := placement()
	draw_texture_rect(artwork,Rect2(tr.origin,artwork.get_size()*tr.x.x),false)
	_draw_owner_polygon(tr,owner_draft if owner_editing else owner_region,owner_editing)
	if guide.size()==2:
		var start := tr*Vector2(guide[0][0],guide[0][1])
		var end := tr*Vector2(guide[1][0],guide[1][1])
		draw_dashed_line(start,end,Color("f371be"),2.5,5)
		for p in [start,end]:
			draw_arc(p,11,0,TAU,32,Color("f371be"),2,true)
	if measure_mode:
		for i in range(1,marks.size(),2):
			var a := tr*Vector2(marks[i-1][0],marks[i-1][1])
			var b := tr*Vector2(marks[i][0],marks[i][1])
			draw_line(a,b,Color("65e9db") if i == 1 else Color("ffc458"),1.5,true)
	if zone_mode and marks.size() > 1:
		var path := PackedVector2Array()
		for mark in marks:
			path.append(tr*Vector2(mark[0],mark[1]))
		if marks.size() == 4:
			path.append(path[0])
		draw_polyline(path,Color("65e9db"),1.5,true)
	for i in marks.size():
		var p := tr*Vector2(marks[i][0],marks[i][1])
		draw_arc(p,7,0,TAU,32,Color.BLACK,4,true)
		draw_arc(p,7,0,TAU,32,Color("65e9db") if i < 2 else Color("ffc458"),2,true)
		draw_circle(p,1.3,Color.WHITE)
		if zone_mode or (measure_mode and i<2):
			draw_string(ThemeDB.fallback_font,p+Vector2(7,-6),str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,15)

func _draw_owner_polygon(tr: Transform2D, points: Array, editing: bool):
	if points.is_empty():
		return
	var color := Color("ea84ff") if editing else Color("96d85f")
	var path := PackedVector2Array()
	for point in points:
		path.append(tr*Vector2(point[0],point[1]))
	if path.size()>=3:
		path.append(path[0])
	if path.size()>1:
		draw_polyline(path,Color.BLACK,4.0,true)
		draw_polyline(path,color,2.0,true)
	for i in points.size():
		var p := path[i]
		draw_circle(p,6.0,Color.BLACK)
		draw_circle(p,4.0,color)
		draw_string(ThemeDB.fallback_font,p+Vector2(7,-6),str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,15,color)

func _gui_input(event):
	if not artwork:
		return
	var tr := placement()
	if event is InputEventMouseMotion:
		if event.button_mask & (MOUSE_BUTTON_MASK_RIGHT | MOUSE_BUTTON_MASK_MIDDLE):
			shift += event.relative
			queue_redraw()
		elif owner_editing:
			if owner_drag >= 0 and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
				var p: Vector2 = tr.affine_inverse()*event.position
				if Rect2(Vector2.ZERO,artwork.get_size()).has_point(p):
					owner_draft[owner_drag] = [p.x,p.y]
					owner_changed.emit()
					queue_redraw()
		elif drag >= 0 and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			var p: Vector2 = tr.affine_inverse()*event.position
			if Rect2(Vector2.ZERO,artwork.get_size()).has_point(p):
				marks[drag] = [p.x,p.y]
				changed.emit()
				queue_redraw()
		return
	if not event is InputEventMouseButton:
		return
	if not event.pressed:
		drag = -1
		owner_drag = -1
		return
	var point: Vector2 = tr.affine_inverse()*event.position
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		zoom = clampf(zoom*(1.25 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.8),1.0,64.0)
		shift += event.position-placement()*point
		if zoom == 1:
			shift = Vector2.ZERO
		queue_redraw()
	elif event.button_index == MOUSE_BUTTON_LEFT and owner_editing:
		for i in owner_draft.size():
			if event.position.distance_to(tr*Vector2(owner_draft[i][0],owner_draft[i][1])) < 9:
				owner_drag = i
				return
		if owner_draft.size() < MAX_OWNER_VERTICES and Rect2(Vector2.ZERO,artwork.get_size()).has_point(point):
			owner_drag = owner_draft.size()
			owner_draft.append([point.x,point.y])
			owner_changed.emit()
			queue_redraw()
	elif event.button_index == MOUSE_BUTTON_LEFT and not read_only:
		for i in range(fixed_count,marks.size()):
			if event.position.distance_to(tr*Vector2(marks[i][0],marks[i][1])) < 9:
				drag = i
				return
		if marks.size() < (4 if zone_mode or measure_mode else 3) and Rect2(Vector2.ZERO,artwork.get_size()).has_point(point):
			drag = marks.size()
			marks.append([point.x,point.y])
			changed.emit()
			queue_redraw()
