extends Control

const Art = preload("res://visual/art.gd")
const LightLayer = preload("res://visual/light.gd")
var light: LightLayer
const Camera = preload("res://visual/camera.gd")
const Frames = preload("res://visual/frames.gd")
const Roles = ["back","actors","front"]
const Folder = "user://art/"
# Only the player opts into retaining inactive images. Each stage has its own budget.
var retained := {}
var stamps := {}
var retained_bytes := 0
var reuse_limit := 0:
	set(value):
		reuse_limit = maxi(value,0)
		trim_textures()
var folder := Folder:
	set(value):
		if folder != value:
			clear_retained()
			cache.clear()
			stamps.clear()
			folder = value
var items := []
var issues := []
var cache := {}
var motion := {}
var elapsed := 0.0
var camera_offset := 0.0
var life_time := 0.0
var start_zoom := 1.0
var start_offset := 0.0
var start_vertical := 0.0
var vertical := 0.0
var zoom := 1.0
var offset := 0.0
var location := []
var fx: Node2D
var stopped := false
var animation_end := 0.0
const Defaults = {"zoom":1.0, "pan":0.0, "seconds":5.0, "life":false, "reveal":false}
const Ranges = {"entry_seconds":[.1,8.0],"delay":[0.0,45.0],"zoom":[1.0,1.65], "pan":[-1.0,1.0], "seconds":[1.0,15.0]}

static func legal(id: Variant, role: String) -> bool:
	if not id is String or id.is_empty():
		return false
	if id in Art.Presets:
		return (role == "back" and id in ["station","empty","valley"]) or (role == "actors" and id == "lev") or (role == "front" and id in ["canopy","window"])
	return id.is_valid_filename() and id.get_extension().to_lower() in ["png","jpg","jpeg","webp"]

static func check(shot: Variant) -> String:
	if not shot is Dictionary:
		return "invalid shot"
	for role in shot:
		if role == "continuous":
			if not shot.continuous is bool:
				return "invalid continuous shot"
		elif role == "light":
			if not LightLayer.valid(shot.light):
				return "invalid light"
		elif role == "motion":
			if not shot.motion is Dictionary:
				return "invalid motion"
			if shot.motion.has("entry") and shot.motion.get("reveal",false):
				return "conflicting transitions"
			for key in shot.motion:
				var v = shot.motion[key]
				if key == "camera":
					if not Camera.valid(v):
						return "invalid camera keys"
				elif key == "entry":
					if v not in ["black","white"]:
						return "invalid transition"
				elif key in Ranges:
					if not number_between(v,Ranges[key][0],Ranges[key][1]):
						return "invalid motion " + str(key)
				elif not key in ["life","reveal"] or not v is bool:
					return "invalid motion option"
		elif role == "actors":
			if not shot.actors is Array or shot.actors.size() > 8:
				return "invalid actors"
			for actor in shot.actors:
				if not actor is Dictionary or not legal(actor.get("asset"), role):
					return "invalid actor"
				if actor.has("animation") and (actor.asset in Art.Presets or not Frames.valid(actor.animation)):
					return "invalid frame animation"
				if not actor.get("flip",false) is bool:
					return "invalid mirror flag"
				for key in ["x","y","height"]:
					var value = actor.get(key, 0.5)
					if not number_between(value, 0.05 if key == "height" else 0.0, 2.0 if key == "height" else 1.0):
						return "invalid actor " + key
		elif role not in Roles or not legal(shot[role], role):
			return "invalid shot layer " + str(role)
	return ""

static func number_between(v: Variant, low: float, high: float) -> bool:
	return (v is float or v is int) and is_finite(v) and v >= low and v <= high

func _init():
	name = "Picture"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	resized.connect(arrange)

func layers() -> Array:
	return items.map(func(item): return item.id)

# Only an explicit continuation can inherit playback. elapsed stays local to
# the new line for entrance effects and for the editor's independent timeline.
static func same_camera(before: Dictionary, after: Dictionary) -> bool:
	if before.has("camera") or after.has("camera"):
		return before.get("camera") == after.get("camera")
	for key in ["pan","seconds","zoom","delay"]:
		var fallback = Defaults.get(key,0)
		if before.get(key,fallback) != after.get(key,fallback):
			return false
	return true

func actor_phases() -> Array:
	var phases := []
	for item in items:
		var clip: Dictionary = item.placement.get("animation",{})
		if clip.is_empty():
			continue
		var time: float = item.offset + elapsed
		if stopped:
			time = Frames.end(clip) if clip.get("mode") == "once" else 0.0
		phases.append({"actor":item.placement,"time":time})
	return phases

# Actors have no persistent layer IDs. Reserve unchanged placements first:
# a newly inserted copy must not steal a surviving copy's animation clock.
# For moved/indistinguishable copies retain the legacy stable-order fallback.
static func phase_offsets(phases: Array, actors: Array) -> PackedFloat64Array:
	var offsets := PackedFloat64Array()
	offsets.resize(actors.size())
	offsets.fill(-1)
	for pass_id in 3:
		for i in actors.size():
			var actor: Dictionary = actors[i]
			if offsets[i] >= 0 or not actor.has("animation"):
				continue
			for j in phases.size():
				var old: Dictionary = phases[j].actor
				if old.asset != actor.asset or old.animation != actor.animation:
					continue
				if pass_id < 2 and (old.get("x",.5) != actor.get("x",.5) or old.get("y",.92) != actor.get("y",.92)):
					continue
				if pass_id == 0 and (old.get("flip",false) != actor.get("flip",false) or old.get("height",.65) != actor.get("height",.65)):
					continue
				offsets[i] = phases.pop_at(j).time
				break
	return offsets

func present(shot: Dictionary, animate := true, advancing := false):
	set_process(false)
	var before := motion
	motion = shot.get("motion", {}) if animate else {}
	var background: String = shot.get("back","")
	var next := ["station" if background == "empty" else background, shot.get("front","")]
	var same_set: bool = advancing and shot.get("continuous",true) and location == next and not motion.get("reveal",false) and not motion.has("entry")
	var continuous: bool = animate and same_set and shot.get("continuous",false)
	var phases := actor_phases() if continuous else []
	var carry_camera := continuous and same_camera(before,motion)
	camera_offset = elapsed+camera_offset if carry_camera else 0.0
	if not same_set or (motion.is_empty() and not continuous) or (continuous and stopped):
		life_time = 0.0
	elapsed = 0.0
	stopped = false
	# A matching camera needs its original starting pose as well as its clock.
	if not carry_camera:
		if same_set and not motion.is_empty():
			start_zoom = zoom
			start_offset = offset
			start_vertical = vertical
		else:
			var pan: float = motion.get("pan",0)
			start_zoom = 1.0 + (target_zoom()-1.0)*absf(pan)*.55
			start_offset = (start_zoom-1.0)*pan
			start_vertical = 0.0
	location = next
	if light != null:
		remove_child(light)
		light.queue_free()
		light = null
	if fx != null:
		remove_child(fx)
		fx.queue_free()
		fx = null
	for item in items:
		remove_child(item.sprite)
		item.sprite.queue_free()
	items.clear()
	animation_end = 0
	issues.clear()
	for role in Roles:
		if role == "actors":
			var actors: Array = shot.get("actors",[])
			var offsets := phase_offsets(phases,actors) if not phases.is_empty() else PackedFloat64Array()
			for i in actors.size():
				add_art(actors[i].asset, actors[i], maxf(0,offsets[i]) if not offsets.is_empty() else 0.0)
		elif shot.has(role):
			add_art(shot[role], {})
	var active := layers()
	for id in cache.keys():
		if id not in active:
			if reuse_limit and not active.is_empty():
				retain(id,cache[id])
			cache.erase(id)
			stamps.erase(id)
	if active.is_empty():
		clear_retained()
	visible = not items.is_empty()
	if visible and not shot.get("light",{}).is_empty():
		light = LightLayer.new(shot.light)
		add_child(light)
		if light.config.pulse > 0 and light.config.power > 0:
			animation_end = INF
	if visible and animate and (not motion.is_empty() or animation_end > 0):
		fx = preload("res://visual/effects.gd").new()
		add_child(fx)
		if shot.has("front") and items.back().id == shot.front:
			fx.foreground = items.back().sprite
			fx.preset = shot.front
		if motion.get("life",false) and background in ["station","empty"] and items[0].id == background and fx.preset != "window":
			fx.attach_station_air(items[0].sprite)
		set_process(true)
	mouse_filter = Control.MOUSE_FILTER_STOP if fx else Control.MOUSE_FILTER_IGNORE
	arrange()

func clear_retained():
	retained.clear()
	retained_bytes = 0

func trim_textures():
	while retained_bytes > reuse_limit or retained.size() > 24:
		var oldest = retained.keys()[0]
		retained_bytes -= retained[oldest].bytes
		retained.erase(oldest)

func retain(id: String, texture: Texture2D):
	var bytes := texture.get_width()*texture.get_height()*4
	if bytes > reuse_limit:
		return
	retained[id] = {"texture":texture,"bytes":bytes,"stamp":stamps.get(id,[])}
	retained_bytes += bytes
	trim_textures()

func file_stamp(id: String) -> Array:
	if id in Art.Presets:
		return []
	var path := folder + id
	var file := FileAccess.open(path,FileAccess.READ)
	if not file:
		return [-1]
	var length := file.get_length()
	file.close()
	return [length,FileAccess.get_modified_time(path)]

func _notification(what):
	if what == NOTIFICATION_OS_MEMORY_WARNING:
		clear_retained()

func add_art(id: String, placement: Dictionary, phase := 0.0):
	if reuse_limit:
		var stamp := file_stamp(id)
		if stamps.get(id) != stamp:
			cache.erase(id)
		if retained.has(id):
			var old: Dictionary = retained[id]
			retained.erase(id)
			retained_bytes -= old.bytes
			if old.stamp == stamp:
				cache[id] = old.texture
		stamps[id] = stamp
	if not cache.has(id):
		var image: Image
		if id in Art.Presets:
			var path := "res://prepared/%s.res" % id
			image = ResourceLoader.load(path,"Image") if ResourceLoader.exists(path) else Art.raster(id)
		elif FileAccess.file_exists(folder + id):
			image = Image.load_from_file(folder + id)
		if image == null or image.is_empty():
			issues.append(id)
			stamps.erase(id)
			return
		cache[id] = ImageTexture.create_from_image(image)
	var animation: Dictionary = placement.get("animation",{})
	if not animation.is_empty() and not Frames.fits(animation,Vector2i(cache[id].get_size())):
		issues.append(id + " · сетка кадров")
		return
	var sprite := Sprite2D.new()
	sprite.texture = cache[id]
	if animation:
		sprite.hframes = int(animation.columns)
		sprite.vframes = int(animation.rows)
		animation_end = maxf(animation_end,Frames.end(animation)-phase) if animation.get("mode") == "once" else INF
	sprite.flip_h = placement.get("flip",false)
	add_child(sprite)
	items.append({"sprite":sprite, "placement":placement, "id":id, "offset":phase})

func target_zoom() -> float:
	# Leave enough overscan for a pan even when the author leaves zoom at 1.
	return maxf(motion.get("zoom",1.0),1.0+absf(motion.get("pan",0))*.08)

func arrange():
	if size.x <= 0 or size.y <= 0:
		return
	var camera_time := elapsed + camera_offset
	var u := smoothstep(0.0, float(motion.get("seconds",5)), camera_time - motion.get("delay",0))
	var target := target_zoom()
	var pan: float = motion.get("pan",0)
	zoom = lerpf(start_zoom,target,u)
	var center := size*.5
	offset = lerpf(start_offset,-(target-1.0)*pan,u)
	vertical = lerpf(start_vertical,0,u)
	if motion.has("camera"):
		var pose := Camera.sample(motion.camera,camera_time)
		zoom = pose.x
		offset = pose.y
		vertical = pose.z
	for item in items:
		var sprite: Sprite2D = item.sprite
		var dimensions := sprite.texture.get_size()
		var p: Dictionary = item.placement
		if p.is_empty():
			sprite.position = size * .5
			sprite.scale = Vector2.ONE * maxf(size.x/dimensions.x, size.y/dimensions.y)
		else:
			var h: float = size.y * p.get("height",.65)
			sprite.position = size * Vector2(p.get("x",.5),p.get("y",.92)) - Vector2(0,h*.5)
			sprite.scale = Vector2.ONE * h * sprite.vframes / dimensions.y
			if p.has("animation"):
				sprite.frame = Frames.frame(p.animation,elapsed+item.offset,stopped)

		sprite.position = center + (sprite.position-center)*zoom + Vector2(center.x*offset,center.y*vertical)
		sprite.scale *= zoom
	if light:
		light.sample(size,zoom,offset,0.0 if stopped else life_time,vertical)
	if fx:
		fx.bounds = size
		fx.seconds = life_time
		fx.entry = motion.get("entry","")
		fx.reveal = minf(elapsed/motion.get("entry_seconds",1.1),1.0) if motion.get("reveal",false) or fx.entry != "" else 1.0
		fx.atmosphere = motion.get("life",false) and not stopped
		fx.redraw_frame()

func end_time() -> float:
	var end: float = motion.camera.back().at if motion.has("camera") else motion.get("seconds",5)+motion.get("delay",0)
	return maxf(motion.get("entry_seconds",1.1),end)

func _process(delta):
	if not is_visible_in_tree() or not fx or stopped:
		return
	life_time += delta
	elapsed += delta
	var camera_end := 0.0 if motion.is_empty() else end_time()-camera_offset
	if not motion.get("life",false) and elapsed >= maxf(camera_end,animation_end):
		set_process(false)
	arrange()

func skip():
	if fx and not stopped:
		elapsed = maxf(elapsed, end_time())
		stopped = true
		set_process(false)
		arrange()

func _gui_input(event):
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		skip()
		accept_event()
