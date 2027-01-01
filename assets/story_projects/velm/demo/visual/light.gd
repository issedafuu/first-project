extends Node2D

const COLORS = {"warm":Color("ffb164"),"cool":Color("90c3ff"),"neutral":Color("fff1d2")}
const RANGES = {"x":[0,1],"y":[0,1],"power":[0,1],"radius":[.05,1.5],"shade":[0,1],"pulse":[0,1]}
const DEFAULTS = {"x":.5,"y":.4,"power":.35,"radius":.4,"shade":.25,"pulse":0.0,"tone":"warm"}
static var glow: GradientTexture2D
static var vignette: GradientTexture2D
var config := {}
var center := Vector2.ZERO
var bounds := Vector2.ZERO
var strength := 0.0

static func valid(data: Variant) -> bool:
	if not data is Dictionary:
		return false
	for key in data:
		var value = data[key]
		if key == "tone":
			if not value is String or not COLORS.has(value):
				return false
		elif not RANGES.has(key) or typeof(value) not in [TYPE_FLOAT,TYPE_INT] or not is_finite(value) or value < RANGES[key][0] or value > RANGES[key][1]:
			return false
	return true

static func radial(dark: bool) -> GradientTexture2D:
	var texture := GradientTexture2D.new()
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(.5,.5)
	texture.fill_to = Vector2(1,1) if dark else Vector2(1,.5)
	texture.width = 256
	texture.height = 256
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0,.28,.65,1])
	var values := [0,.02,.28,1] if dark else [1,.5,.08,0]
	var colors := PackedColorArray()
	for alpha in values:
		colors.append(Color(1,1,1,alpha))
	ramp.colors = colors
	texture.gradient = ramp
	return texture

func _init(data: Dictionary):
	config = DEFAULTS.duplicate()
	config.merge(data,true)
	if glow == null:
		glow = radial(false)
		vignette = radial(true)

func sample(size: Vector2, camera_scale: float, shift: float, time: float, vertical := 0.0):
	bounds = size
	center = size*(Vector2(config.x,config.y)-Vector2(.5,.5))*camera_scale + size*Vector2(.5+shift*.5,.5+vertical*.5)
	scale_radius = size.y*config.radius*camera_scale
	var wave := sin(time*2.9)*.13 + sin(time*5.7)*.055
	strength = config.power*.52*(1+config.pulse*wave)
	queue_redraw()

var scale_radius := 0.0

func _draw():
	if config.shade > 0:
		draw_texture_rect(vignette,Rect2(Vector2.ZERO,bounds),false,Color(.02,.03,.09,config.shade*.9))
	if strength > 0:
		var radius := Vector2.ONE*scale_radius
		draw_texture_rect(glow,Rect2(center-radius,radius*2),false,Color(COLORS[config.tone],strength))
