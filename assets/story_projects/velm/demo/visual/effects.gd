extends Node2D

# Procedural accents, evaluated at an absolute time for repeatable playback.
var seconds := 0.0
var entry := ""
var reveal := 1.0
var bounds := Vector2.ZERO
var atmosphere := false
var foreground: Sprite2D
var preset := ""
var station_air: Node2D

# Backlit dust belongs to the platform, not the lens. Parent its canvas to
# the painted backdrop: it inherits the shot transform and draws beneath
# the actor and canopy. Lamp bloom, cup steam and the reveal remain on top.
func attach_station_air(backdrop: Sprite2D):
	station_air = Node2D.new()
	station_air.name = "StationAir"
	var area := backdrop.get_rect()
	station_air.position = area.position
	backdrop.add_child(station_air)
	station_air.draw.connect(func(): draw_motes(station_air, area.size))

func redraw_frame():
	if station_air:
		station_air.visible = atmosphere
		if atmosphere:
			station_air.queue_redraw()
	queue_redraw()

func _draw():
	if atmosphere:
		if preset == "window":
			draw_steam()
		else:
			draw_air()
	if reveal < 1:
		if entry == "":
			draw_paint()
		else:
			var color := Color.WHITE if entry == "white" else Color.BLACK
			color.a = 1.0 - smoothstep(0,1,reveal)
			draw_rect(Rect2(Vector2.ZERO,bounds),color)

func draw_air():
	if not station_air:
		draw_motes(self,bounds)
	if preset == "canopy":
		var center := foreground.transform * Vector2(491,-77)
		for j in 16:
			draw_circle(center, foreground.scale.x*(27+j*3), Color(1,.64,.32,(.024+.004*sin(seconds*2.7))*(1.0-j/16.0)))

func draw_motes(canvas: Node2D, extent: Vector2):
	for i in 37:
		var t := seconds * (.14 + (i % 5)*.02) + i * 7.1
		var point := Vector2(fposmod(i*.618 + t*.035,1), fposmod(i*.377-t*.055,1))
		point.y += sin(t*1.7)*.016
		canvas.draw_circle(extent*point, .55 + (i%4)*.36, Color(1,.87,.63,.24+.19*sin(t*3)), true, -1, true)

# Width is authored in the same cup-local units as the centerline.
func steam_width(u: float) -> float:
	return foreground.scale.x*(1.5+u*3)

func draw_steam():
	for strand in 3:
		var prev := Vector2.ZERO
		for j in 28:
			var u := float(j)/27
			var wave := sin(7*u - 1.6*seconds + strand*2)
			var pos := Vector2(-33+strand*11+wave*(2+u*7)+u*u*10, 65-u*(56+6*strand))
			var point := foreground.transform * pos
			if j > 0:
				draw_line(prev,point,Color(1,.94,.87,.33*sin(PI*u)),steam_width(u),true)
			prev = point

# Keep the dry bristles proportional in both the timeline and the player.
# A very short/wide panel must not stretch the brush into a thick stripe.
func paint_scale() -> float:
	return minf(bounds.x/1100.0,bounds.y/325.0)

# A moving opaque matte with uneven bristle lengths and separated dry strokes.
func draw_paint():
	var ink := Color("111525")
	var speed := smoothstep(0.0,1.0,reveal)
	var h := bounds.y / 180.0
	var brush := paint_scale()
	for i in 180:
		var t := i/180.0
		var phase := sin(t*22)*.039 + cos(t*50)*.017 + sin(i*91.3)*.016
		var x := bounds.x * (speed*1.62 - .19 - t*.24 + phase)
		var y := h*i
		if x > bounds.x + 54*brush:
			continue
		draw_rect(Rect2(x,y,maxf(0,bounds.x-x+1),h+1),ink)
		draw_line(Vector2(x-39*brush,y),Vector2(x,y),Color(.08,.09,.17,.48),h+.5*brush)
		if i % 4 == 0:
			draw_line(Vector2(x-54*brush,y),Vector2(x-8*brush,y),Color(.97,.73,.53,.44),.9*brush,true)
