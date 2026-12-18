extends RefCounted

"""
Filename: scripts/entities/projectile.gd
Purpose: Pure logic class for Projectiles (Server-side simulation).
Context: Game Logic / Entities
Changelog:
- 2026-04-05: Initial implementation with circular collision.
- 2026-04-05: Fixed parser error (extra brace).
"""

class_name Projectile

var id: String
var type: String
var x: float
var y: float
var vx: float
var vy: float
var damage: float
var speed: float
var player_id: String
var tower_id: String

var life_time: float = 5.0 # Max 5 seconds
var distance_traveled: float = 0.0
var max_range: float = 40.0 # Standard safety cap

# Special Mechanics
var piercing_power: float = 0.0
var hit_enemies: Array = [] # List of enemy IDs already hit (for piercing)
var aoe_radius: float = 0.0
var slow_factor: float = 0.0
var slow_duration: float = 0.0
var source: String = "tower"
var target_tower_id: String = ""
var tower_splash_radius: float = 0.0

func _init(p_id: String, p_type: String, p_player: String, p_tower: String, p_x: float, p_y: float, p_vx: float, p_vy: float, p_dmg: float, p_speed: float):
	id = p_id
	type = p_type
	player_id = p_player
	tower_id = p_tower
	x = p_x
	y = p_y
	vx = p_vx
	vy = p_vy
	damage = p_dmg
	speed = p_speed

	if type == "sniper": max_range = 100.0

func tick(dt: float) -> bool:
	x += vx * dt
	y += vy * dt
	life_time -= dt
	distance_traveled += speed * dt
	return life_time > 0 and distance_traveled < max_range

func to_dict() -> Dictionary:
	return {
		"id": id,
		"type": type,
		"x": snapped(x, 0.1),
		"y": snapped(y, 0.1),
		"angle": atan2(vy, vx),
		"is_piercer": piercing_power > 0
	}
