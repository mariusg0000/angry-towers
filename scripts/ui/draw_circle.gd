extends Node2D

# draw_circle.gd - Helper pentru desenarea cercurilor de preview (Range/Footprint).

var radius: float = 0.0
var color: Color = Color.WHITE

func setup(p_radius: float):
	radius = p_radius
	queue_redraw()

func set_color(p_color: Color):
	color = p_color
	queue_redraw()

func _draw():
	if radius > 0:
		# Bordură subțire neagră pentru contrast
		draw_arc(Vector2.ZERO, radius, 0, TAU, 64, Color.BLACK, 3.0, true)
		# Cercul principal
		draw_arc(Vector2.ZERO, radius, 0, TAU, 64, color, 2.0, true)
		
		# Umplere transparentă
		var fill_color = color
		fill_color.a = clamp(color.a * 0.5, 0.1, 0.4)
		draw_circle(Vector2.ZERO, radius, fill_color)
