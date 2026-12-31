extends Control

const Art = preload("res://visual/art.gd")
const Roles = ["back","actors","front"]
const Folder = "user://art/"
var items := []
var issues := []
var cache := {}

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
		if role == "actors":
			if not shot.actors is Array or shot.actors.size() > 8:
				return "invalid actors"
			for actor in shot.actors:
				if not actor is Dictionary or not legal(actor.get("asset"), role):
					return "invalid actor"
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

func present(shot: Dictionary):
	for item in items:
		remove_child(item.sprite)
		item.sprite.queue_free()
	items.clear()
	issues.clear()
	for role in Roles:
		if role == "actors":
			for actor in shot.get("actors", []):
				add_art(actor.asset, actor)
		elif shot.has(role):
			add_art(shot[role], {})
	for id in cache.keys():
		if not id in layers():
			cache.erase(id)
	visible = not items.is_empty()
	arrange()

func add_art(id: String, placement: Dictionary):
	if not cache.has(id):
		var image: Image
		if id in Art.Presets:
			image = Art.raster(id)
		elif FileAccess.file_exists(Folder + id):
			image = Image.load_from_file(Folder + id)
		if image == null or image.is_empty():
			issues.append(id)
			return
		cache[id] = ImageTexture.create_from_image(image)
	var sprite := Sprite2D.new()
	sprite.texture = cache[id]
	sprite.flip_h = placement.get("flip",false)
	add_child(sprite)
	items.append({"sprite":sprite, "placement":placement, "id":id})

func arrange():
	if size.x <= 0 or size.y <= 0:
		return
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
			sprite.scale = Vector2.ONE * h / dimensions.y
