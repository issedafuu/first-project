extends Control

signal scrubbed(at: float)
signal picked(index: int)
signal moved(index: int, at: float)
signal retimed(at: float)
const Lib = preload("res://sound/library.gd")
const Camera = preload("res://visual/camera.gd")
var camera_key := -1
const Frames = preload("res://visual/frames.gd")
const LEFT = 110.0
const RIGHT = 18.0
const ROW = 33.0
const TIME_STEP := 0.05
var cursor := 0.0
var duration := 10.0
var motion := {}
var cues := []
var animations := []
var selected := -1
var dragging := ""
var grab_time := 0.0
var layer := -1

func _init():
	custom_minimum_size.y = 136
	size_flags_horizontal = SIZE_EXPAND_FILL
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	focus_mode = FOCUS_ALL
	accessibility_name = "Шкала времени"
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)

func set_layers(actors: Array):
	animations.clear()
	for i in actors.size():
		if actors[i].has("animation"):
			animations.append({"number":i+1,"asset":actors[i].asset,"config":actors[i].animation})
	custom_minimum_size.y = 136 + animations.size()*ROW

func xpos(t: float) -> float:
	return LEFT + (size.x-LEFT-RIGHT)*t/duration

func seconds(x: float) -> float:
	return snappedf(clampf((x-LEFT)/maxf(1,size.x-LEFT-RIGHT),0,1)*duration,TIME_STEP)

func has_camera() -> bool:
	return motion.has("camera") or motion.get("zoom",1) > 1 or motion.get("pan",0) != 0

func cue_at(pos: Vector2) -> int:
	if pos.y >= 95 and pos.y < 126:
		for i in range(cues.size()-1,-1,-1):
			if absf(xpos(cues[i].at)-pos.x) < 9:
				return i
	return -1

func cue_label(i: int, compact := false) -> String:
	var clip: String = cues[i].clip
	var name_text: String = Lib.EFFECTS.get(clip,clip)
	if compact and name_text.length() > 36:
		name_text = name_text.left(33) + "…"
	var flag := ""
	if cues[i].get("bridge",false):
		flag = " ↗" if compact else " · доигрывает на следующей карточке"
	return "№ %d%s · %.2f с · %s" % [i+1,flag,cues[i].at,name_text]

func _get_tooltip(pos: Vector2) -> String:
	var cue := cue_at(pos)
	if cue >= 0:
		return cue_label(cue)
	var index := floori((pos.y-126)/ROW)
	if index >= 0 and index < animations.size():
		var entry: Dictionary = animations[index]
		return "%s   ·   %.2f с   ·   %d кадр/с" % [entry.asset,entry.config.get("delay",0),entry.config.fps]
	if pos.y >= 28 and pos.y < 60 and has_camera():
		if motion.has("camera"):
			return "Перетащите ключ по времени. Первый ключ закреплён."
		return "Перетащите полосу для сдвига, правый край для изменения длительности"
	return "%.2f с" % seconds(pos.x)

func begin_drag(pos: Vector2):
	var t := seconds(pos.x)
	var start: float = motion.get("delay",0)
	if pos.y >= 28 and pos.y < 60 and motion.has("camera"):
		for i in range(motion.camera.size()-1,-1,-1):
			if absf(xpos(motion.camera[i].at)-pos.x) < 8:
				camera_key = i
				dragging = "key"
				scrubbed.emit(motion.camera[i].at)
				return
	elif pos.y >= 28 and pos.y < 60 and has_camera():
		var finish := xpos(start + motion.get("seconds",5))
		if absf(pos.x-finish) <= 6:
			dragging = "trim"
			return
		if pos.x >= xpos(start)-3 and pos.x < finish:
			dragging = "camera"
			grab_time = t-start
			return
	var cue := cue_at(pos)
	if cue >= 0:
		dragging = "cue"
		picked.emit(cue)
		return
	layer = floori((pos.y-126)/ROW)
	if layer >= 0 and layer < animations.size():
		var config: Dictionary = animations[layer].config
		start = config.get("delay",0)
		if pos.x >= xpos(start)-4 and pos.x <= maxf(xpos(start)+8,xpos(Frames.end(config))):
			dragging = "animation"
			grab_time = t-start
			return
	dragging = "cursor"
	scrubbed.emit(t)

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
		dragging = ""
		if event.pressed:
			begin_drag(event.position)
	elif event is InputEventMouseMotion and dragging and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var t := seconds(event.position.x)
		match dragging:
			"cue": moved.emit(selected,t)
			"cursor": scrubbed.emit(t)
			"key":
				Camera.retime(motion.camera,camera_key,t)
				retimed.emit(motion.camera[camera_key].at)
			"camera":
				motion.delay = snappedf(clampf(t-grab_time,0,45),.1)
				retimed.emit(motion.delay)
			"trim":
				var start: float = motion.get("delay",0)
				motion.seconds = snappedf(clampf(t-start,1,15),.1)
				retimed.emit(start+motion.seconds)
			"animation":
				var config: Dictionary = animations[layer].config
				var latest: float = 60.0 - (Frames.end(config)-config.get("delay",0))
				config.delay = clampf(snappedf(t-grab_time,.05),0,floorf(latest*20)/20)
				retimed.emit(config.delay)

func _draw():
	var font := ThemeDB.fallback_font
	var ink := Color("bdc9dc")
	draw_rect(Rect2(Vector2.ZERO,size),Color("151b29"))
	var tick := 1 if duration < 16 else 2 if duration <= 30 else 5
	for i in range(0,int(duration)+1,tick):
		var x := xpos(i)
		draw_line(Vector2(x,26),Vector2(x,size.y-5),Color("304057"))
		draw_string(font,Vector2(x-8,20),str(i),HORIZONTAL_ALIGNMENT_LEFT,-1,13,ink)
	for i in 3:
		draw_string(font,Vector2(12,48+i*ROW),["Камера","Вход","Эффекты"][i],HORIZONTAL_ALIGNMENT_LEFT,-1,14,ink)
	if motion.has("camera"):
		for i in motion.camera.size():
			var key: Dictionary = motion.camera[i]
			var x := xpos(key.at)
			if i+1 < motion.camera.size():
				var color := Color("344054") if key.get("ease") == "hold" else Color("487995")
				draw_rect(Rect2(x,36,xpos(motion.camera[i+1].at)-x,12),color)
			draw_circle(Vector2(x,42),6,Color("afe4ff"),true,-1,true)
	elif has_camera():
		var begin := xpos(motion.get("delay",0))
		var finish := xpos(motion.get("delay",0)+motion.get("seconds",5))
		draw_rect(Rect2(begin,32,finish-begin,20),Color("487995"))
		draw_rect(Rect2(finish-4,32,4,20),Color("93d9ed"))
	if motion.get("reveal",false) or motion.has("entry"):
		draw_rect(Rect2(LEFT,65,xpos(motion.get("entry_seconds",1.1))-LEFT,20),Color("a77763"))
	for i in animations.size():
		var config: Dictionary = animations[i].config
		var y := 131+i*ROW
		var start := xpos(config.get("delay",0))
		var end := xpos(Frames.end(config))
		draw_string(font,Vector2(12,y+16),"Слой %d" % animations[i].number,HORIZONTAL_ALIGNMENT_LEFT,-1,14,ink)
		if config.get("mode") != "once":
			draw_rect(Rect2(end,y,xpos(duration)-end,20),Color("223d42"))
		draw_rect(Rect2(start,y,maxf(3,end-start),20),Color("42796f"))
		var step: float = (xpos(1)-LEFT)/config.fps
		if step > 5:
			var x := start + step
			while x < end-.01:
				draw_line(Vector2(x,y),Vector2(x,y+20),Color("2b5851"))
				x += step
	for i in cues.size():
		var p := Vector2(xpos(cues[i].at),109)
		draw_circle(p,8 if selected == i else 6,Color("ffce88") if selected == i else Color("94d6cb"),true,-1,true)
	var head := xpos(cursor)
	draw_line(Vector2(head,24),Vector2(head,size.y-4),Color.WHITE,1.5)
	if has_focus():
		draw_style_box(get_theme_stylebox("focus","Button"), Rect2(Vector2.ZERO,size))
