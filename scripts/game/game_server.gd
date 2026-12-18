extends Node

# GameServer.gd - Nucleul de simulare a jocului la 20Hz (Headless Logic).

class_name GameServer

signal state_updated(state: Dictionary)
signal game_over(result: String)

var tick_rate: float = 1.0 / 20.0
var accumulator: float = 0.0

var map_data: Dictionary

var enemies: Array = []
var towers: Array = []
var projectiles: Array = []

var players: Dictionary = {
	"0": {"gold": 200, "lives": 20, "score": 0, "kills": 0, "airstrike_cooldown": 0.0, "icestrike_cooldown": 0.0},
	"1": {"gold": 200, "lives": 20, "score": 0, "kills": 0, "airstrike_cooldown": 0.0, "icestrike_cooldown": 0.0}
}

var current_stage: int = 0
var stage_wave: int = 0
var total_wave: int = 0
var wave_manager: RefCounted # WaveManager.Wave
var wave_delay_timer: float = 0.0
var phase: String = "waiting"

# --- Spatial Hash (Integrated Logic) ---
var grid_hash: Dictionary = {}
var hash_cell_size: float = 4.0

# Synchronization of visual events (short-lived)
var effects: Array = []
var pending_strikes: Array = []
var passive_gold_accumulator: float = 0.0

func _hash_clear(): 
	grid_hash.clear()
	# Note: We don't clear effects here, we clear them in _get_full_state after sending.
func _hash_insert(entity):
	var key = Vector2i(int(entity.x / hash_cell_size), int(entity.y / hash_cell_size))
	if not grid_hash.has(key): grid_hash[key] = []
	grid_hash[key].append(entity)

func initialize(p_map_data: Dictionary):
	map_data = p_map_data
	players["0"].gold = GameConfig.GLOBAL.starting_gold
	players["0"].lives = GameConfig.GLOBAL.starting_lives
	current_stage = 0
	stage_wave = 0
	total_wave = 0
	_start_next_wave()

func _process(dt: float):
	if phase == "game_over": return
	accumulator += dt
	while accumulator >= tick_rate:
		_tick(tick_rate)
		accumulator -= tick_rate

func _tick(dt: float):
	# Passive Gold Accumulation
	var pg = GameConfig.GLOBAL.get("passive_gold_per_sec", 0)
	if pg > 0 and phase != "game_over":
		passive_gold_accumulator += pg * dt
		if passive_gold_accumulator >= 1.0:
			var amount = int(passive_gold_accumulator)
			for pid in players:
				players[pid].gold += amount
			passive_gold_accumulator -= amount

	if phase == "wave_delay" or phase == "stage_transition":
		wave_delay_timer -= dt
		if wave_delay_timer <= 0:
			if phase == "stage_transition": _start_next_stage()
			else: _start_next_wave()
		_update_enemies(dt)
		_update_towers(dt)
		_update_projectiles(dt)
	elif phase == "combat":
		if wave_manager:
			var etype = wave_manager.tick(dt)
			if etype:
				spawn_enemy(etype)
		_update_enemies(dt)
		_update_towers(dt)
		_update_projectiles(dt)
		if wave_manager and wave_manager.done and enemies.size() == 0:
			_on_wave_completed()

	if phase != "game_over":
		for pid in players:
			players[pid].airstrike_cooldown = maxf(0.0, float(players[pid].get("airstrike_cooldown", 0.0)) - dt)
			players[pid].icestrike_cooldown = maxf(0.0, float(players[pid].get("icestrike_cooldown", 0.0)) - dt)
		_update_pending_strikes(dt)

	state_updated.emit(_get_full_state())

func _start_next_wave():
	stage_wave += 1
	total_wave += 1
	var stage_cfg = GameConfig.SESSION_STAGES[current_stage]
	var tier = stage_cfg.pools[randi() % stage_cfg.pools.size()]
	wave_manager = WaveManager.create_wave(tier)
	phase = "combat"

func _on_wave_completed():
	var stage_cfg = GameConfig.SESSION_STAGES[current_stage]
	if stage_wave >= stage_cfg.waves:
		if current_stage + 1 >= GameConfig.SESSION_STAGES.size():
			phase = "game_over"
			game_over.emit("VICTORY")
		else:
			phase = "stage_transition"
			wave_delay_timer = GameConfig.GLOBAL.stage_transition_time
	else:
		phase = "wave_delay"
		wave_delay_timer = GameConfig.GLOBAL.intra_wave_delay

func _start_next_stage():
	current_stage += 1
	stage_wave = 0
	_start_next_wave()

func _update_enemies(dt: float):
	_hash_clear()
	var dead_towers: Array = []
	for i in range(enemies.size() - 1, -1, -1):
		var e = enemies[i]
		var old_x = e.x; var old_y = e.y
		e.tick(dt)
		
		var path: Array
		
		if e.is_airborne:
			# Airborne enemies follow their fixed generated spline precisely
			path = map_data.air_paths[e.lane]
			e.current_offset = 0.0
		else:
			# Folosim mereu drumul central (index 0) si aplicam offset perpendicular
			path = map_data.lane_paths[0]
		
		if e.path_idx >= path.size() - 1:
			_apply_life_loss(e.lives_drain)
			enemies.remove_at(i); continue
		
		# WHAT: Ground attackers stop while a tower is in attack range.
		# HOW: Decide blocking from the last computed position before consuming distance; position is still recomputed below with unchanged path_idx/progress.
		var attack_target = null
		var is_blocking := false
		if e.attack_dmg > 0 and e.has_prev_pos and not e.is_airborne:
			attack_target = _nearest_tower_in_range(e.x, e.y, e.attack_range)
			is_blocking = attack_target != null

		var effective_speed = e.speed * e.slow_factor
		var distance_to_move = 0.0 if is_blocking else effective_speed * dt
		var initial_distance_to_move = distance_to_move
		
		while distance_to_move > 0 and e.path_idx < path.size() - 1:
			var p1 = path[e.path_idx]
			var p2 = path[e.path_idx + 1]
			var seg_dist = p1.distance_to(p2)
			
			if seg_dist <= 0.0001:
				e.path_idx += 1
				e.progress = 0.0
				continue
				
			var remaining_in_seg = seg_dist * (1.0 - e.progress)
			
			if distance_to_move >= remaining_in_seg:
				distance_to_move -= remaining_in_seg
				e.progress = 0.0
				e.path_idx += 1
			else:
				e.progress += distance_to_move / seg_dist
				distance_to_move = 0.0
				
		if e.path_idx >= path.size() - 1:
			_apply_life_loss(e.lives_drain)
			enemies.remove_at(i); continue
			
		var p1 = path[e.path_idx]
		var p2 = path[e.path_idx + 1]

		var base_x = lerp(p1.x, p2.x, e.progress)
		var base_y = lerp(p1.y, p2.y, e.progress)

		var angle_current = (p2 - p1).angle()
		var angle_next = angle_current
		var theta_smoothed = angle_current
		if e.path_idx < path.size() - 2:
			var p3 = path[e.path_idx + 2]
			angle_next = (p3 - p2).angle()
			theta_smoothed = lerp_angle(angle_current, angle_next, e.progress)

		# WHAT: Offset position is continuous across segment boundaries on arcs.
		# HOW: Ground enemies use the smoothed lane angle for the normal; airborne enemies keep the raw segment angle (offset is 0).
		var normal_angle = angle_current if e.is_airborne else theta_smoothed
		var normal = Vector2(-sin(normal_angle), cos(normal_angle))

		if e.is_airborne:
			e.angle = theta_smoothed
		else:
			e.distance_traveled += initial_distance_to_move - distance_to_move
			e.current_offset = e.offset_at_distance(e.distance_traveled)
		e.x = base_x + normal.x * e.current_offset
		e.y = base_y + normal.y * e.current_offset

		# WHAT: Ground heading follows the analytic parallel-curve direction, including wander slope and curvature.
		# HOW: First tick initializes the heading directly; later ticks smooth persistently toward the analytic target heading.
		if not e.is_airborne:
			var seg_dist_current: float = p1.distance_to(p2)
			var kappa := 0.0
			if e.path_idx < path.size() - 2 and seg_dist_current > 0.0001:
				kappa = wrapf(angle_next - angle_current, -PI, PI) / seg_dist_current
			var tangent := Vector2(cos(theta_smoothed), sin(theta_smoothed))
			var slope: float = e.wander_slope_at_distance(e.distance_traveled)
			var dir: Vector2 = tangent * maxf(1.0 - e.current_offset * kappa, 0.2) + normal * slope
			var target_heading: float = dir.angle()
			if not e.has_prev_pos:
				e.angle = target_heading
			else:
				e.angle = lerp_angle(e.angle, target_heading, minf(1.0, dt * 12.0))
		e.has_prev_pos = true
		
		e.vx = (e.x - old_x) / dt; e.vy = (e.y - old_y) / dt

		# Enemy-vs-tower attacks: ground attackers use the pre-move target, airborne attackers search at their new position and never stop.
		if e.attack_dmg > 0:
			var victim = attack_target
			if e.is_airborne:
				victim = _nearest_tower_in_range(e.x, e.y, e.attack_range)
			if victim != null and victim.hp > 0:
				e.attack_timer -= dt
				if e.attack_timer <= 0:
					if e.is_airborne:
						effects.append({"type": "enemy_laser", "tx": e.x, "ty": e.y, "ex": victim.x, "ey": victim.y})
						_apply_enemy_tower_attack(e, victim, dead_towers)
					else:
						_fire_enemy_shell(e, victim)
					e.attack_timer = e.attack_cooldown
		_hash_insert(e)

	for t in dead_towers:
		towers.erase(t)

	# Healer: living healers heal every other living enemy in range, capped at max_hp.
	for healer in enemies:
		if healer.heal_rate > 0 and healer.hp > 0:
			for ally in enemies:
				if ally == healer or ally.hp <= 0:
					continue
				if Vector2(ally.x - healer.x, ally.y - healer.y).length() <= healer.heal_range:
					ally.hp = minf(ally.max_hp, ally.hp + healer.heal_rate * dt)

# WHAT: attack_range is the gap measured from the tower edge (prototype semantics), so the effective center range grows with tower size.
# HOW: Per-tower threshold = attack_range + Constants.TOWER_SIZE / 2.0; a tower matches when center distance <= its threshold.
func _nearest_tower_in_range(x: float, y: float, attack_range: float):
	var best = null
	var best_dist_sq := INF
	for t in towers:
		if t.hp <= 0:
			continue
		var threshold := attack_range + Constants.TOWER_SIZE / 2.0
		var dist_sq := pow(t.x - x, 2) + pow(t.y - y, 2)
		if dist_sq <= threshold * threshold and dist_sq <= best_dist_sq:
			best_dist_sq = dist_sq
			best = t
	return best

func _damage_tower(victim, dmg: float, splash_radius: float, dead_towers: Array):
	victim.hp -= dmg
	effects.append({"type": "explosion", "x": victim.x, "y": victim.y, "scale": 0.8})
	if victim.hp <= 0 and not dead_towers.has(victim):
		dead_towers.append(victim)
	if splash_radius > 0:
		for t in towers:
			if t == victim or t.hp <= 0:
				continue
			if Vector2(t.x - victim.x, t.y - victim.y).length() <= splash_radius:
				t.hp -= dmg
				if t.hp <= 0 and not dead_towers.has(t):
					dead_towers.append(t)

func _apply_enemy_tower_attack(e: Enemy, victim, dead_towers: Array):
	_damage_tower(victim, e.attack_dmg, e.splash_radius, dead_towers)

func _fire_enemy_shell(e: Enemy, victim):
	var is_boss := e.type == "boss"
	var shell_type := "boss_shell" if is_boss else "enemy_shell"
	var shell_speed := 60.0 if is_boss else 50.0
	var to_victim := Vector2(victim.x - e.x, victim.y - e.y)
	var dist := to_victim.length()
	var dir := to_victim.normalized() if dist > 0.0001 else Vector2.RIGHT
	var proj := Projectile.new(str(randi() % 1000000), shell_type, "", "", e.x, e.y, dir.x * shell_speed, dir.y * shell_speed, e.attack_dmg, shell_speed)
	proj.source = "enemy"
	proj.target_tower_id = victim.id
	proj.tower_splash_radius = e.splash_radius
	proj.max_range = dist + 1.0
	projectiles.append(proj)

func _update_towers(dt: float):
	for t in towers:
		var res = t.tick(dt, enemies)
		if res.is_empty(): continue
		
		match res.action:
			"projectile":
				projectiles.append(res.projectile)
			"damage": # Continuous Laser
				if res.target.apply_damage(res.damage):
					_on_enemy_died(res.target, t.player_id)
				if randf() > 0.5:
					effects.append({"type": GameConfig.TOWERS[t.type].hit_effect, "x": res.target.x, "y": res.target.y, "vx": 0, "vy": 0})
			"bolt": # Tesla Instant Bolt
				if res.target.apply_damage(res.damage):
					_on_enemy_died(res.target, t.player_id)
				effects.append({
					"type": "tesla_bolt",
					"tx": t.x, "ty": t.y,
					"ex": res.target.x, "ey": res.target.y
				})
				effects.append({"type": GameConfig.TOWERS[t.type].hit_effect, "x": res.target.x, "y": res.target.y, "vx": 0, "vy": 0})

func _update_projectiles(dt: float):
	var dead_towers: Array = []
	for i in range(projectiles.size() - 1, -1, -1):
		var p = projectiles[i]
		if not p.tick(dt):
			projectiles.remove_at(i); continue
		
		if p.source == "enemy":
			var victim = null
			for t in towers:
				if t.id == p.target_tower_id:
					victim = t
					break
			if victim == null or victim.hp <= 0:
				projectiles.remove_at(i); continue
			var dist_to_victim := Vector2(victim.x - p.x, victim.y - p.y).length()
			if dist_to_victim <= 8.0 or p.distance_traveled >= p.max_range:
				_damage_tower(victim, p.damage, p.tower_splash_radius, dead_towers)
				projectiles.remove_at(i); continue
			continue

		# Collision Check (Spatial Hash)
		var cell_x = int(p.x / hash_cell_size)
		var cell_y = int(p.y / hash_cell_size)
		var hit = false
		
		# Check current and 8 neighbors
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var key = Vector2i(cell_x + dx, cell_y + dy)
				if grid_hash.has(key):
					for e in grid_hash[key]:
						var dist_sq = pow(e.x - p.x, 2) + pow(e.y - p.y, 2)
						if dist_sq <= pow(e.hitbox_radius, 2):
							if p.piercing_power > 0:
								if not e.id in p.hit_enemies:
									var dmg = min(e.hp, p.piercing_power)
									if e.apply_damage(dmg):
										_on_enemy_died(e, p.player_id)
									elif p.slow_factor > 0:
										e.apply_slow(p.slow_factor, p.slow_duration)
									effects.append({"type": GameConfig.TOWERS[p.type].hit_effect, "x": p.x, "y": p.y, "vx": p.vx, "vy": p.vy})
									p.piercing_power -= dmg
									p.hit_enemies.append(e.id)
									p.vx *= 0.85; p.vy *= 0.85 # Lose momentum
									if p.piercing_power <= 0:
										projectiles.remove_at(i)
										hit = true; break
							elif p.aoe_radius > 0:
								# Area of Effect Impact
								var nearby = _get_nearby_enemies(p.x, p.y, p.aoe_radius)
								for ne in nearby:
									if ne.apply_damage(p.damage):
										_on_enemy_died(ne, p.player_id)
								effects.append({"type": GameConfig.TOWERS[p.type].hit_effect, "x": p.x, "y": p.y, "vx": p.vx, "vy": p.vy})
								projectiles.remove_at(i)
								hit = true; break
							else:
								if e.apply_damage(p.damage):
									_on_enemy_died(e, p.player_id)
								elif p.slow_factor > 0:
									e.apply_slow(p.slow_factor, p.slow_duration)
								effects.append({"type": GameConfig.TOWERS[p.type].hit_effect, "x": p.x, "y": p.y, "vx": p.vx, "vy": p.vy})
								projectiles.remove_at(i)
								hit = true; break
				if hit: break
			if hit: break

	for t in dead_towers:
		towers.erase(t)

func _get_nearby_enemies(x: float, y: float, radius: float) -> Array:
	var result = []
	var min_cx = int((x - radius) / hash_cell_size)
	var max_cx = int((x + radius) / hash_cell_size)
	var min_cy = int((y - radius) / hash_cell_size)
	var max_cy = int((y + radius) / hash_cell_size)
	for cx in range(min_cx, max_cx + 1):
		for cy in range(min_cy, max_cy + 1):
			var key = Vector2i(cx, cy)
			if grid_hash.has(key):
				for e in grid_hash[key]:
					var dist_sq = pow(e.x - x, 2) + pow(e.y - y, 2)
					if dist_sq <= pow(radius + e.hitbox_radius, 2):
						result.append(e)
	return result

func _on_enemy_died(e: Enemy, killer_id: String):
	players[killer_id].gold += e.reward
	players[killer_id].score += e.reward # Basic score for now
	players[killer_id].kills += 1
	
	# Death Explosion (1.5x enemy scale)
	var e_cfg = GameConfig.ENEMIES.get(e.type, {"sprite_scale": 1.0})
	effects.append({
		"type": "explosion",
		"x": e.x, "y": e.y,
		"scale": e_cfg.sprite_scale * 0.5
	})
	
	enemies.erase(e)

func _apply_life_loss(amount: int):
	var pid = "0"
	players[pid].lives = max(0, players[pid].lives - amount)
	if players[pid].lives <= 0:
		phase = "game_over"
		game_over.emit("DEFEAT")

func spawn_enemy(type: String):
	var e = Enemy.new(str(randi() % 1000000), type, "left")
	e.lane = randi() % 3 # Atribuim un culoar aleatoriu
	
	var base = GameConfig.ENEMIES.get(type, GameConfig.ENEMIES.basic)
	var g = GameConfig.GLOBAL
	var hp_mult = g.enemy_hp_multiplier * (1.0 + g.enemy_hp_scale_per_wave * (total_wave - 1))
	var speed_mult = g.enemy_speed_multiplier * (1.0 + g.enemy_speed_scale_per_wave * (total_wave - 1))
	
	# Aplicăm variația individuală de viteză (RNG +/- variance)
	var variance = g.get("enemy_speed_variance", 0.0)
	var individual_mult = randf_range(1.0 - variance, 1.0 + variance)
	
	e.max_hp = base.hp * hp_mult; e.hp = e.max_hp
	e.speed = base.speed * speed_mult * individual_mult
	e.reward = base.reward; e.lives_drain = base.lives
	# Hitbox linkat direct cu scala vizuală globală
	e.hitbox_radius = base.hitbox_radius * g.visual_scale_enemy
	e.attack_range = float(base.get("attack_range", 0.0))
	e.attack_dmg = float(base.get("attack_dmg", 0.0))
	e.attack_cooldown = float(base.get("attack_cooldown", 0.0))
	e.attack_timer = 0.0
	e.splash_radius = float(base.get("splash_radius", 0.0))
	e.heal_rate = float(base.get("heal_rate", 0.0))
	e.heal_range = float(base.get("heal_range", 0.0))
	e.set_meta("sprite_scale", base.sprite_scale)
	if type == "plane" or type == "missile":
		e.is_airborne = true; e.air_path_idx = e.lane
		e.max_offset = 0.0 # Airborne enemies do not wander laterally
	else:
		e.max_offset = 2.5
		
	e.distance_traveled = 0.0
	e.has_prev_pos = false
	if e.is_airborne:
		e.current_offset = 0.0
	else:
		var central_length := 0.0
		if map_data.has("path_length"):
			central_length = float(map_data.path_length)
		elif map_data.has("lane_paths") and (map_data.lane_paths as Array).size() > 0:
			var central_lane: Array = map_data.lane_paths[0]
			for j in range(central_lane.size() - 1):
				central_length += (central_lane[j] as Vector2).distance_to(central_lane[j + 1])
		e.generate_wander_line(central_length)
		e.current_offset = e.offset_at_distance(0.0)
	
	enemies.append(e)

func request_place_tower(player_id: String, tower_type: String, gx: float, gy: float) -> Dictionary:
	var val = can_place_tower(player_id, tower_type, gx, gy)
	if not val.success: return val
	
	var cost = GameConfig.TOWERS[tower_type].cost
	if players[player_id].gold < cost: return {"success": false, "reason": "No Gold"}
	
	var ts = Constants.TOWER_SIZE; var half = ts / 2.0
	var cx = gx + half; var cy = gy + half
	
	players[player_id].gold -= cost
	towers.append(Tower.new(str(randi() % 1000000), tower_type, player_id, cx, cy))
	return {"success": true, "reason": "Placed"}

func request_airstrike(player_id: String, path: Array) -> Dictionary:
	return _request_strike(player_id, path, "airstrike")

func request_icestrike(player_id: String, path: Array) -> Dictionary:
	return _request_strike(player_id, path, "icestrike")

func _request_strike(player_id: String, path: Array, kind: String) -> Dictionary:
	if phase == "game_over": return {"success": false, "reason": "Game Over"}
	if not players.has(player_id): return {"success": false, "reason": "Invalid Player"}
	var cfg: Dictionary = GameConfig.GLOBAL[kind]
	var cooldown_key := kind + "_cooldown"
	if players[player_id].gold < int(cfg.cost): return {"success": false, "reason": "No Gold"}
	if float(players[player_id].get(cooldown_key, 0.0)) > 0.0: return {"success": false, "reason": "On Cooldown"}
	if path.is_empty(): return {"success": false, "reason": "No Target Path"}
	if path.size() > int(cfg.max_cells): return {"success": false, "reason": "Path Too Long"}

	players[player_id].gold -= int(cfg.cost)
	players[player_id][cooldown_key] = float(cfg.cooldown)

	var spots: Array = []
	var seen: Dictionary = {}
	for point in path:
		var p: Vector2 = point
		var min_lx := int(floor((p.x - 8.0) / 8.0))
		var max_lx := int(floor((p.x + 8.0) / 8.0))
		var min_ly := int(floor((p.y - 8.0) / 8.0))
		var max_ly := int(floor((p.y + 8.0) / 8.0))
		for lx in range(min_lx, max_lx + 1):
			for ly in range(min_ly, max_ly + 1):
				var spot := Vector2(float(lx) * 8.0 + 4.0, float(ly) * 8.0 + 4.0)
				if spot.distance_to(p) <= 8.0 and not seen.has(spot):
					seen[spot] = true
					spots.append(spot)

	var flyby_duration := float(cfg.flyby_duration)
	for spot in spots:
		var pending := {
			"timer": flyby_duration * 0.5 + randf() * float(cfg.explosion_duration),
			"damage": float(cfg.damage),
			"player_id": player_id,
			"kind": kind,
			"x": spot.x,
			"y": spot.y,
		}
		if kind == "icestrike":
			pending["slow_factor"] = float(cfg.slow_factor)
			pending["slow_duration"] = float(cfg.slow_duration)
		pending_strikes.append(pending)

	var target := Vector2.ZERO
	for point in path:
		target += point
	target /= float(path.size())
	var p0: Vector2
	var p2: Vector2
	match randi() % 4:
		0:
			p0 = Vector2(-10.0, randf() * float(Constants.GRID_HEIGHT))
			p2 = Vector2(float(Constants.GRID_WIDTH) + 10.0, randf() * float(Constants.GRID_HEIGHT))
		1:
			p0 = Vector2(float(Constants.GRID_WIDTH) + 10.0, randf() * float(Constants.GRID_HEIGHT))
			p2 = Vector2(-10.0, randf() * float(Constants.GRID_HEIGHT))
		2:
			p0 = Vector2(randf() * float(Constants.GRID_WIDTH), -10.0)
			p2 = Vector2(randf() * float(Constants.GRID_WIDTH), float(Constants.GRID_HEIGHT) + 10.0)
		_:
			p0 = Vector2(randf() * float(Constants.GRID_WIDTH), float(Constants.GRID_HEIGHT) + 10.0)
			p2 = Vector2(randf() * float(Constants.GRID_WIDTH), -10.0)
	var p1 := 2.0 * target - 0.5 * (p0 + p2)
	effects.append({"type": kind + "_launch", "duration": flyby_duration, "bezier": [p0, p1, p2], "spots": spots})
	return {"success": true, "reason": "Launched"}

func _update_pending_strikes(dt: float):
	for i in range(pending_strikes.size() - 1, -1, -1):
		var pending: Dictionary = pending_strikes[i]
		pending["timer"] = float(pending.timer) - dt
		if float(pending.timer) > 0.0:
			continue
		pending_strikes.remove_at(i)
		var kind := str(pending.kind)
		var cfg: Dictionary = GameConfig.GLOBAL[kind]
		var x := float(pending.x)
		var y := float(pending.y)
		for e in _get_nearby_enemies(x, y, float(cfg.range)):
			var died: bool = e.apply_damage(float(pending.damage))
			if died:
				_on_enemy_died(e, str(pending.player_id))
			elif kind == "icestrike":
				e.apply_slow(float(pending.slow_factor), float(pending.slow_duration))
		effects.append({"type": "ice_explosion" if kind == "icestrike" else "explosion", "x": x, "y": y})

func _find_owned_tower(player_id: String, tower_id: String):
	for t in towers:
		if t.id == tower_id and t.player_id == player_id:
			return t
	return null

func request_upgrade_tower(player_id: String, tower_id: String) -> Dictionary:
	if phase == "game_over": return {"success": false, "reason": "Game Over"}
	var tower = _find_owned_tower(player_id, tower_id)
	if tower == null: return {"success": false, "reason": "Tower Not Found"}
	if tower.level >= Tower.MAX_LEVEL: return {"success": false, "reason": "Max Level"}
	var cost = tower.get_upgrade_cost()
	if cost < 0: return {"success": false, "reason": "Max Level"}
	if players[player_id].gold < cost: return {"success": false, "reason": "No Gold"}
	players[player_id].gold -= cost
	tower.apply_upgrade()
	return {"success": true, "reason": "Upgraded"}

func request_sell_tower(player_id: String, tower_id: String) -> Dictionary:
	if phase == "game_over": return {"success": false, "reason": "Game Over", "refund": 0}
	var tower = _find_owned_tower(player_id, tower_id)
	if tower == null: return {"success": false, "reason": "Tower Not Found", "refund": 0}
	var refund = tower.get_sell_value()
	players[player_id].gold += refund
	towers.erase(tower)
	return {"success": true, "reason": "Sold", "refund": refund}

func can_place_tower(player_id: String, tower_type: String, gx: float, gy: float) -> Dictionary:
	if phase == "game_over": return {"success": false, "reason": "Game Over"}
	var ts = Constants.TOWER_SIZE; var half = ts / 2.0
	
	# 1. Verificare Limită
	var count = 0
	for t in towers: if t.player_id == player_id: count += 1
	if count >= GameConfig.GLOBAL.max_towers_per_player: return {"success": false, "reason": "Limit Reached"}
	
	# 2. Bounds
	if gx < 0 or gx + ts > Constants.GRID_WIDTH or gy < 0 or gy + ts > Constants.GRID_HEIGHT:
		return {"success": false, "reason": "Out of Bounds"}
	
	# 3. Path Collision
	var ix = int(gx); var iy = int(gy); var radius_sq = pow(half, 2)
	for dy in range(int(ts)):
		for dx in range(int(ts)):
			if pow(dx + 0.5 - half, 2) + pow(dy + 0.5 - half, 2) <= radius_sq:
				if map_data.grid[iy + dy][ix + dx] != 0: return {"success": false, "reason": "On Path"}
	
	# 4. Occupied
	var cx = gx + half; var cy = gy + half
	for t in towers:
		if pow(t.x - cx, 2) + pow(t.y - cy, 2) < pow(ts, 2): return {"success": false, "reason": "Occupied"}
		
	return {"success": true, "reason": "OK"}

func _get_full_state() -> Dictionary:
	var res = {"phase": phase, "stage": current_stage + 1, "wave": stage_wave, "total_wave": total_wave, "players": players, "enemies": [], "towers": [], "projectiles": [], "effects": effects.duplicate()}
	effects.clear()
	for e in enemies:
		var d = e.to_dict(); d["hitbox_radius"] = e.hitbox_radius; d["sprite_scale"] = e.get_meta("sprite_scale")
		res.enemies.append(d)
	for t in towers: res.towers.append(t.to_dict())
	for p in projectiles: res.projectiles.append(p.to_dict())
	return res
