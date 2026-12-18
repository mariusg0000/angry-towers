extends Node2D

"""
Filename: scripts/ui/tesla_bolt.gd
Purpose: Random multi-segment lightning bolt visual.
"""

var lifetime: float = 0.15
var points: Array = []

func init_bolt(p1: Vector2, p2: Vector2):
	var segments = randi_range(4, 6)
	var dir = (p2 - p1) / float(segments)
	var length = p1.distance_to(p2)
	var normal = Vector2(-dir.y, dir.x).normalized() if length > 0 else Vector2.UP
	
	points.append(p1 * Constants.CELL_SIZE)
	for i in range(1, segments):
		var offset = randf_range(-0.8, 0.8) * Constants.CELL_SIZE
		points.append((p1 + dir * i + normal * offset) * Constants.CELL_SIZE)
	points.append(p2 * Constants.CELL_SIZE)

func _process(delta: float):
	lifetime -= delta
	if lifetime <= 0:
		queue_free()
	queue_redraw()

func _draw():
	if points.size() < 2: return
	var alpha = clamp(lifetime / 0.15, 0.0, 1.0)
	draw_polyline(points, Color(0.2, 0.4, 1.0, alpha), 4.0)
	draw_polyline(points, Color(0.8, 0.9, 1.0, alpha), 1.0)
