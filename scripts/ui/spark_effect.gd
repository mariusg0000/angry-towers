extends Node2D

"""
Filename: scripts/ui/spark_effect.gd
Purpose: Renders various high-visibility impact effects (sparks, plasma, heavy debris).
Context: UI / FX
Changelog:
- 2026-04-08: Initial implementation.
- 2026-04-08: Added multi-style support (heavy, plasma, red, etc).
"""

var particles = []
var life = 0.5
var max_life = 0.5

func init_effect(pos: Vector2, dir: Vector2, style: String):
	position = pos
	var base_angle = dir.angle()
	
	var count = 15
	var color = Color.GOLD
	var speed_min = 30.0
	var speed_max = 80.0
	var size = 1.5
	var spread = 1.2
	var random_back_ratio = 0.3
	
	match style:
		"heavy_impact":
			count = 35
			color = Color(0.8, 0.4, 0.1) # Dust/Debris
			speed_min = 40.0
			speed_max = 140.0
			size = 2.5
			life = 0.7
			spread = 2.5 # Huge spread
		"sparks_red":
			color = Color(1.0, 0.1, 0.1)
			count = 12
			speed_max = 60.0
		"sparks_plasma":
			color = Color(0.5, 0.7, 1.0) # Light blue
			count = 25
			speed_min = 50.0
			speed_max = 120.0
			random_back_ratio = 0.6 # Erratic
		"sparks_cyan":
			color = Color(0.2, 0.9, 1.0)
		"sparks_orange":
			color = Color(1.0, 0.6, 0.0)
		"sparks_yellow":
			color = Color(1.0, 1.0, 0.0)
		"sparks_ember":
			color = Color(1.0, 0.4, 0.1)
			count = 20
			
	max_life = life
	
	for i in range(count):
		var s_angle = 0.0
		if randf() > random_back_ratio and dir.length() > 0:
			s_angle = base_angle + randf_range(-spread, spread)
		else:
			s_angle = randf_range(-PI, PI)
			
		var s_speed = randf_range(speed_min, speed_max)
		var s_len = randf_range(3.0, 8.0)
		
		var s_color = color
		# Variability for "hot" look
		if style == "sparks_plasma":
			if randf() > 0.5: s_color = Color(0.8, 0.9, 1.0) # White-ish blue
			elif randf() > 0.8: s_color = Color(0.7, 0.3, 1.0) # Violet
		elif style == "heavy_impact":
			if randf() > 0.7: s_color = Color(0.3, 0.2, 0.1) # Dark debris
		else:
			if randf() > 0.7: s_color = Color(1.0, 1.0, 1.0) # White hot
			
		particles.append({
			"pos": Vector2.ZERO,
			"vel": Vector2(cos(s_angle), sin(s_angle)) * s_speed,
			"len": s_len,
			"color": s_color,
			"size": size,
			"friction": randf_range(0.88, 0.96)
		})

func _process(dt):
	life -= dt
	if life <= 0:
		queue_free()
		return
		
	for p in particles:
		p.pos += p.vel * dt
		p.vel *= p.friction
		
	queue_redraw()

func _draw():
	var alpha = life / max_life
	for p in particles:
		var color = p.color
		color.a = alpha
		draw_line(p.pos, p.pos - p.vel.normalized() * p.len, color, p.size)
		if alpha > 0.6:
			draw_circle(p.pos, p.size * 0.7, color)
