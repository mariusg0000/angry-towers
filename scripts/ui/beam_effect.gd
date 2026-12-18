# WHAT: Short-lived white laser beam effect for enemy airborne tower attacks.
# HOW: Stores cell-space endpoints scaled by Constants.CELL_SIZE, draws outer/inner white lines fading over 0.15s, then frees itself.
extends Node2D

var lifetime: float = 0.15
var _p1: Vector2 = Vector2.ZERO
var _p2: Vector2 = Vector2.ZERO

func init_beam(p1: Vector2, p2: Vector2):
	_p1 = p1 * Constants.CELL_SIZE
	_p2 = p2 * Constants.CELL_SIZE

func _process(delta: float):
	lifetime -= delta
	if lifetime <= 0:
		queue_free()
	queue_redraw()

func _draw():
	var alpha := clampf(lifetime / 0.15, 0.0, 1.0)
	draw_line(_p1, _p2, Color(1.0, 1.0, 1.0, alpha * 0.5), 3.0)
	draw_line(_p1, _p2, Color(0.95, 0.98, 1.0, alpha), 1.0)
