extends RefCounted

# Enemy.gd - Clasa de bază pentru inamici (Logică pură, fără Node2D).
# Folosită de GameServer pentru simulare la 20Hz.

class_name Enemy

var id: String
var type: String = "basic"
var side: String = "left" # "left" sau "right"
var path_idx: int = 0
var progress: float = 0.0
var lane: int = 0 # (Păstrăm pentru backward compatibility, deși folosim offset continuu)

# Continuous Offset System
# WHAT: Spatial wander line sampled by distance traveled, bounded by max_offset.
# HOW: wander_points are generated at spawn; offset_at_distance() interpolates between them.
var max_offset: float = 0.0
var current_offset: float = 0.0
var wander_points: Array[float] = []
var wander_spacing: float = 35.0
var distance_traveled: float = 0.0
# WHAT: Whether the analytic heading has been initialized for this enemy.
# HOW: Set on the first positioned tick; no previous position is stored.
var has_prev_pos: bool = false

var x: float = 0.0
var y: float = 0.0
var vx: float = 0.0
var vy: float = 0.0
var angle: float = 0.0

var hp: float = 100.0
var max_hp: float = 100.0
var speed: float = 1.0
var reward: int = 10
var lives_drain: int = 1
var hitbox_radius: float = 1.0
var is_airborne: bool = false
var air_path_idx: int = -1

var slow_timer: float = 0.0
var slow_factor: float = 1.0
var attack_range: float = 0.0
var attack_dmg: float = 0.0
var attack_cooldown: float = 0.0
var attack_timer: float = 0.0
var splash_radius: float = 0.0
var heal_rate: float = 0.0
var heal_range: float = 0.0

func _init(p_id: String, p_type: String, p_side: String):
	id = p_id
	type = p_type
	side = p_side
	
# WHAT: Fill wander_points with independent random lateral offsets spanning path_length.
# HOW: Point count is path_length / wander_spacing + 2; every point is clamped to [-max_offset, max_offset].
func generate_wander_line(path_length: float):
	wander_points.clear()
	var count := int(maxf(path_length, 0.0) / wander_spacing) + 2
	for i in range(count):
		wander_points.append(clampf(randf_range(-max_offset, max_offset), -max_offset, max_offset))

# WHAT: Return the lateral offset at travelled distance s along the wander line.
# HOW: Smoothstep interpolation between surrounding points; beyond the last point returns its value; empty line returns 0.0.
func offset_at_distance(s: float) -> float:
	if wander_points.is_empty():
		return 0.0
	if wander_points.size() == 1 or s >= float(wander_points.size() - 1) * wander_spacing:
		return clampf(wander_points[wander_points.size() - 1], -max_offset, max_offset)
	var clamped_s := maxf(s, 0.0)
	var idx := int(clamped_s / wander_spacing)
	var t := (clamped_s - float(idx) * wander_spacing) / wander_spacing
	var smooth_t := t * t * (3.0 - 2.0 * t)
	var value := lerpf(wander_points[idx], wander_points[idx + 1], smooth_t)
	return clampf(value, -max_offset, max_offset)

# WHAT: Return d(offset)/ds, the lateral slope of the wander line at travelled distance s.
# HOW: Analytic derivative of the smoothstep segment; 0.0 for empty/single-point lines or outside the line.
func wander_slope_at_distance(s: float) -> float:
	if wander_points.size() < 2:
		return 0.0
	if s < 0.0 or s >= float(wander_points.size() - 1) * wander_spacing:
		return 0.0
	var idx := int(s / wander_spacing)
	var t := (s - float(idx) * wander_spacing) / wander_spacing
	return (wander_points[idx + 1] - wander_points[idx]) * (6.0 * t * (1.0 - t)) / wander_spacing

func tick(dt: float):
	if slow_timer > 0:
		slow_timer -= dt
		if slow_timer <= 0:
			slow_factor = 1.0

func apply_damage(amount: float):
	hp -= amount
	return hp <= 0

func apply_slow(factor: float, duration: float):
	slow_factor = min(slow_factor, factor)
	slow_timer = max(slow_timer, duration)

func to_dict() -> Dictionary:
	return {
		"id": id,
		"type": type,
		"side": side,
		"x": snapped(x, 0.1),
		"y": snapped(y, 0.1),
		"hp": snapped(hp, 0.1),
		"max_hp": max_hp,
		"progress": snapped(progress, 0.01),
		"angle": snapped(angle, 0.01),
		"is_airborne": is_airborne,
		"slowed": slow_timer > 0
	}
