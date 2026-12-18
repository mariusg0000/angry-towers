extends RefCounted

"""
Filename: scripts/entities/tower.gd
Purpose: Pure logic class for Towers (Server-side simulation).
Context: Game Logic / Entities
Changelog:
- 2026-04-05: Initial port from Python prototype.
- 2026-04-08: Added multi-barrel logic.
- 2026-04-08: Reverted to single range system (removed detect_range) for robustness.
"""

class_name Tower

const MAX_LEVEL = 3

var id: String
var type: String
var player_id: String
var x: float # Center X (logical units)
var y: float # Center Y (logical units)
var angle: float = 0.0
var level: int = 1
var cooldown: float = 0.0
var target_id: String = ""

# Multi-barrel state
var barrel_index: int = 0
var ping_pong_dir: int = 1

var hp: float
var max_hp: float
var range: float
var damage: float
var rps: float
var rotation_speed: float
var projectile_speed: float = 12.0 # Default logical units/sec

# Laser specific
var heat: float = 0.0
var is_cooling: bool = false
var is_firing: bool = false
var MAX_HEAT: float = 4.0
var RELOAD_TIME: float = 2.0

func _init(p_id: String, p_type: String, p_player: String, p_x: float, p_y: float):
	id = p_id
	type = p_type
	player_id = p_player
	x = p_x
	y = p_y
	
	var cfg = GameConfig.TOWERS[type]
	max_hp = float(cfg.cost) # Investment-based HP
	hp = max_hp
	range = cfg.range
	damage = cfg.damage
	rps = cfg.rps
	rotation_speed = cfg.get("rotation_speed", 10.0)
	
	# Projectile speed based on tower type
	match type:
		"sniper": projectile_speed = 100.0
		"basic":  projectile_speed = 80.0
		"rapid":  projectile_speed = 100.0
		"slow":   projectile_speed = 80.0
		"mortar": projectile_speed = 80.0
		"tesla":  projectile_speed = 100.0 # Instant-ish
		"laser":  projectile_speed = 100.0

func tick(dt: float, enemies: Array) -> Dictionary:
	# 1. Cooldown Management
	if type == "laser" and is_cooling:
		cooldown -= dt
		if cooldown <= 0:
			is_cooling = false
			heat = 0.0
	elif cooldown > 0:
		cooldown -= dt
	
	var best_target: Enemy = null
	
	# 2. Persistent Targeting (Stick to target if alive and in range)
	if target_id != "":
		for e in enemies:
			if e.id == target_id:
				var dist_sq = pow(e.x - x, 2) + pow(e.y - y, 2)
				if dist_sq <= pow(range, 2):
					best_target = e
				break
	
	# 3. Find New Target (if no persistent or lost)
	if not best_target:
		var max_progress: float = -1.0
		for e in enemies:
			var dist_sq = pow(e.x - x, 2) + pow(e.y - y, 2)
			if dist_sq <= pow(range, 2):
				if e.progress > max_progress:
					max_progress = e.progress
					best_target = e
	
	if not best_target: 
		target_id = ""
		return {}
	
	target_id = best_target.id
	
	# 4. Lead Aiming & Smooth Rotation
	var tx = best_target.x; var ty = best_target.y
	var tvx = best_target.vx; var tvy = best_target.vy
	
	var dist = sqrt(pow(tx - x, 2) + pow(ty - y, 2))
	var t = dist / projectile_speed
	var ix = tx + tvx * t
	var iy = ty + tvy * t
	
	var target_angle = atan2(iy - y, ix - x)
	
	# Linear Rotation
	var angle_to = fposmod(target_angle - angle + PI, PI * 2) - PI
	var step = rotation_speed * dt
	if abs(angle_to) <= step:
		angle = target_angle
	else:
		angle += sign(angle_to) * step
	
	var angle_diff = abs(fposmod(angle - target_angle + PI, PI * 2) - PI)
	var is_pointed = angle_diff < 0.0175
	
	# 5. Action Logic
	if type == "laser":
		if not is_cooling and is_pointed:
			is_firing = true
			heat += dt
			if heat >= MAX_HEAT:
				is_cooling = true
				cooldown = RELOAD_TIME
				is_firing = false
			return {"action": "damage", "target": best_target, "damage": damage * dt}
		is_firing = false
		return {}
	
	if cooldown <= 0 and rps > 0 and is_pointed:
		cooldown = 1.0 / rps
		
		if type == "tesla":
			return {"action": "bolt", "target": best_target, "damage": damage}
			
		# Multi-Barrel Logic
		var cfg = GameConfig.TOWERS[type]
		var b_count = cfg.get("barrel_count", 1)
		var b_offset = cfg.get("barrel_offset", 0.0)
		var b_pattern = cfg.get("firing_pattern", "sequential")
		
		var spawn_x = x
		var spawn_y = y
		
		if b_count > 1:
			if b_pattern == "random":
				barrel_index = randi() % b_count
			elif b_pattern == "ping_pong":
				barrel_index += ping_pong_dir
				if barrel_index >= b_count - 1 or barrel_index <= 0:
					ping_pong_dir *= -1
			else: # Sequential
				barrel_index = (barrel_index + 1) % b_count
			
			var side_offset = 0.0
			if barrel_index == 1: side_offset = -b_offset
			elif barrel_index == 2: side_offset = b_offset
			
			var perp_x = cos(angle + PI/2)
			var perp_y = sin(angle + PI/2)
			spawn_x += perp_x * side_offset
			spawn_y += perp_y * side_offset
			
		var p_vx = cos(angle) * projectile_speed
		var p_vy = sin(angle) * projectile_speed
		var proj = load("res://scripts/entities/projectile.gd").new(str(randi() % 1000000), type, player_id, id, spawn_x, spawn_y, p_vx, p_vy, damage, projectile_speed)
		
		if type == "piercer":
			proj.piercing_power = damage
			proj.max_range = range * 5.0
		elif type == "mortar":
			proj.aoe_radius = 4.0
			proj.max_range = range * 5.0

		if type == "slow":
			proj.slow_factor = float(cfg.get("slow_factor", 0.0))
			proj.slow_duration = float(cfg.get("slow_duration", 0.0))
			
		return {"action": "projectile", "projectile": proj}
	
	return {}

func stats_at_level(p_level: int) -> Dictionary:
	var cfg = GameConfig.TOWERS[type]
	if p_level <= 1:
		return {"damage": int(cfg.damage), "range": float(cfg.range), "rps": float(cfg.rps)}
	var upgrades: Array = cfg.get("upgrades", [])
	var tier: Dictionary = upgrades[clampi(p_level - 2, 0, upgrades.size() - 1)]
	return {
		"damage": int(float(cfg.damage) * float(tier.damage_mult)),
		"range": float(cfg.range) * float(tier.range_mult),
		"rps": float(cfg.rps) * float(tier.get("rps_mult", 1.0)),
	}

func get_upgrade_cost() -> int:
	if level >= MAX_LEVEL:
		return -1
	var cfg = GameConfig.TOWERS[type]
	var upgrades: Array = cfg.get("upgrades", [])
	if level - 1 >= upgrades.size():
		return -1
	return int(float(cfg.cost) * float(upgrades[level - 1].cost_mult))

func apply_upgrade() -> bool:
	if level >= MAX_LEVEL:
		return false
	var cost = get_upgrade_cost()
	if cost < 0:
		return false
	level += 1
	var stats = stats_at_level(level)
	damage = float(stats.damage)
	range = float(stats.range)
	rps = float(stats.rps)
	max_hp += cost
	hp += cost
	return true

func get_sell_value() -> int:
	if max_hp <= 0:
		return 0
	var ratio = clampf(hp / max_hp, 0.0, 1.0)
	return int(max_hp * (0.25 + 0.25 * ratio))

func to_dict() -> Dictionary:
	var d = {
		"id": id,
		"type": type,
		"player": player_id,
		"x": snapped(x, 0.1),
		"y": snapped(y, 0.1),
		"angle": snapped(angle, 0.001),
		"level": level,
		"hp": snapped(hp, 1),
		"max_hp": max_hp,
		"range": range,
		"damage": int(damage),
		"rps": rps,
		"upgrade_cost": get_upgrade_cost(),
		"sell_value": get_sell_value(),
		"target_id": target_id
	}
	if type == "laser":
		d["heat_pct"] = snapped(heat / MAX_HEAT, 0.01)
		d["is_cooling"] = is_cooling
		d["is_firing"] = is_firing
	return d
