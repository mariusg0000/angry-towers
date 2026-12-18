extends Node

# WaveManager.gd - Gestionează secvențele de spawn ale inamicilor.

class_name WaveManager

class SpawnEvent:
	var enemy_type: String
	var count: int
	var interval: float
	var delay: float
	var remaining: int
	var timer: float = 0.0
	var started: bool = false
	
	func _init(p_type: String, p_count: int, p_interval: float, p_delay: float):
		enemy_type = p_type
		count = p_count
		interval = p_interval
		delay = p_delay
		remaining = p_count

class Wave:
	var events: Array = []
	var current_idx: int = 0
	var done: bool = false
	
	func tick(dt: float):
		if current_idx >= events.size():
			done = true
			return null
			
		var event = events[current_idx]
		
		if not event.started:
			event.timer += dt
			if event.timer >= event.delay:
				event.started = true
				event.timer = event.interval # Trigger imediat primul inamic din grup
			return null
			
		event.timer += dt
		if event.timer >= event.interval and event.remaining > 0:
			event.timer = 0.0
			event.remaining -= 1
			if event.remaining == 0:
				current_idx += 1
			return event.enemy_type
			
		return null

const POOLS = {
	1: [
		[{"type": "basic", "count": 8, "interval": 1.8, "delay": 0}],
		[{"type": "swarm", "count": 16, "interval": 0.4, "delay": 0}, {"type": "basic", "count": 3, "interval": 1.8, "delay": 2.0}]
	],
	2: [
		[{"type": "missile", "count": 6, "interval": 0.8, "delay": 0}, {"type": "tank", "count": 2, "interval": 4.0, "delay": 1.0}],
		[{"type": "shielded", "count": 6, "interval": 2.2, "delay": 0}, {"type": "basic", "count": 8, "interval": 1.2, "delay": 2.0}],
		[{"type": "tank", "count": 2, "interval": 4.0, "delay": 0}, {"type": "healer", "count": 2, "interval": 2.5, "delay": 1.0}]
	],
	3: [
		[{"type": "tank", "count": 4, "interval": 2.5, "delay": 0}, {"type": "armored", "count": 4, "interval": 2.2, "delay": 0}],
		[{"type": "plane", "count": 8, "interval": 0.8, "delay": 0}, {"type": "basic", "count": 10, "interval": 1.0, "delay": 2.0}],
		[{"type": "armored", "count": 3, "interval": 2.2, "delay": 0}, {"type": "healer", "count": 2, "interval": 2.5, "delay": 2.0}]
	],
	4: [
		[{"type": "boss", "count": 1, "interval": 1.0, "delay": 0}, {"type": "shielded", "count": 10, "interval": 1.5, "delay": 5.0}]
	]
}

static func create_wave(tier: int) -> Wave:
	var tier_pool = POOLS.get(tier, POOLS[1])
	var template = tier_pool[randi() % tier_pool.size()]
	
	var events = []
	for entry in template:
		# 1. Preluăm intervalul de bază din configurarea inamicului
		var base_cfg = GameConfig.ENEMIES.get(entry.type, {})
		var base_interval = base_cfg.get("spawn_interval", 1.5)
		
		# 2. Dacă evenimentul din POOLS are un interval specific (override), îl folosim pe acela
		# Altfel folosim intervalul de bază al tipului de inamic
		var target_interval = entry.get("interval", base_interval)
		
		# 3. Aplicăm varianța din GameConfig
		var var_count = GameConfig.GLOBAL.wave_count_variance
		var var_int = GameConfig.GLOBAL.wave_interval_variance
		
		var count = int(entry.count * randf_range(1.0 - var_count, 1.0 + var_count))
		count = max(1, count)
		
		var interval = target_interval * randf_range(1.0 - var_int, 1.0 + var_int)
		interval = max(0.1, interval)
		
		events.append(SpawnEvent.new(entry.type, count, interval, entry.delay))
		
	var wave = Wave.new()
	wave.events = events
	return wave
