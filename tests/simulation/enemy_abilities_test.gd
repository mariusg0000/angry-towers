# WHAT: Verify slow-on-hit, healer aura, and ground/air/splash enemy attacks on towers.
# HOW: Straight-lane GameServer fixtures; stepping _update_enemies/_update_towers/_update_projectiles under seed().
extends SceneTree

var failures: Array[String] = []
var _servers: Array = []

func _initialize():
	call_deferred("_run")

func _check(condition: bool, message: String):
	if not condition:
		failures.append(message)
		push_error(message)

func _empty_grid() -> Array:
	var grid: Array = []
	for y in range(Constants.GRID_HEIGHT):
		var row: Array = []
		row.resize(Constants.GRID_WIDTH)
		row.fill(0)
		grid.append(row)
	return grid

func _make_server() -> GameServer:
	var server = GameServer.new()
	var lane: Array = []
	for i in range(401):
		lane.append(Vector2(float(i), 100.0))
	server.map_data = {
		"grid": _empty_grid(),
		"lane_paths": [lane],
		"air_paths": [lane, lane, lane],
		"path_length": 400.0,
	}
	server.players["0"].gold = 10000
	server.players["1"].gold = 10000
	server.phase = "combat"
	_servers.append(server)
	return server

func _place_tower_at(server: GameServer, tower_type: String, cx: float, cy: float):
	var half := Constants.TOWER_SIZE / 2.0
	var res := server.request_place_tower("0", tower_type, cx - half, cy - half)
	_check(res.success, "Place %s tower at (%s,%s): %s" % [tower_type, cx, cy, res])
	if server.towers.is_empty():
		return null
	return server.towers[server.towers.size() - 1]

func _position_enemy(e: Enemy, along: float):
	e.path_idx = int(along)
	e.progress = along - float(int(along))
	e.distance_traveled = along
	e.has_prev_pos = false
	if e.is_airborne:
		e.current_offset = 0.0
	else:
		e.current_offset = e.offset_at_distance(along)

func _step3(server: GameServer, dt: float):
	server._update_enemies(dt)
	server._update_towers(dt)
	server._update_projectiles(dt)

func _run():
	seed(42)

	# --- Slow tower slows on hit; slowed advance beats an unslowed control over 1s. ---
	var slow_server := _make_server()
	var slow_tower = _place_tower_at(slow_server, "slow", 106.0, 92.0)
	slow_server.spawn_enemy("basic")
	var slowed: Enemy = slow_server.enemies[0]
	slowed.speed = 4.0
	slowed.hp = 10000.0
	slowed.max_hp = 10000.0
	_position_enemy(slowed, 90.0)
	var slow_captured := false
	var slow_dist_at_capture := 0.0
	for i in range(400):
		_step3(slow_server, 0.05)
		if slowed.slow_timer > 0 and not slow_captured:
			slow_captured = true
			slow_dist_at_capture = slowed.distance_traveled
			_check(absf(slowed.slow_factor - 0.4) <= 0.001, "Slow: slow_factor ~0.4 on hit (got %s)" % slowed.slow_factor)
			_check(slowed.slow_timer > 0, "Slow: slow_timer > 0 on hit")
			break
	_check(slow_captured, "Slow: enemy was slowed")
	var slowed_advance := 0.0
	if slow_captured:
		for i in range(20):
			_step3(slow_server, 0.05)
		slowed_advance = slowed.distance_traveled - slow_dist_at_capture

	var control_server := _make_server()
	control_server.spawn_enemy("basic")
	var control: Enemy = control_server.enemies[0]
	control.speed = 4.0
	control.hp = 10000.0
	control.max_hp = 10000.0
	_position_enemy(control, 90.0)
	control_server._update_enemies(0.05)
	var control_start := control.distance_traveled
	for i in range(20):
		control_server._update_enemies(0.05)
	var control_advance := control.distance_traveled - control_start
	_check(slow_captured and slowed_advance < control_advance, "Slow: slowed advance %.3f < control %.3f over 1s" % [slowed_advance, control_advance])
	_check(slow_captured and slowed.slow_timer > 0, "Slow: still slowed after 1s (timer %s)" % slowed.slow_timer)

	# --- Healer heals nearby others, capped, no self-heal, far ally unchanged. ---
	var heal_server := _make_server()
	heal_server.spawn_enemy("healer")
	heal_server.spawn_enemy("basic")
	heal_server.spawn_enemy("basic")
	var healer: Enemy = heal_server.enemies[0]
	var ally: Enemy = heal_server.enemies[1]
	var far: Enemy = heal_server.enemies[2]
	for e in heal_server.enemies:
		e.speed = 0.0
	_position_enemy(healer, 50.0)
	_position_enemy(ally, 55.0)
	_position_enemy(far, 120.0)
	_check(is_equal_approx(healer.heal_rate, 8.0) and is_equal_approx(healer.heal_range, 14.0), "Healer: cfg copied (rate %s range %s)" % [healer.heal_rate, healer.heal_range])
	ally.hp = 20.0
	healer.hp = 30.0
	far.hp = 20.0
	heal_server._update_enemies(0.05)
	var ally_after_first := ally.hp
	for i in range(9):
		heal_server._update_enemies(0.05)
	_check(ally.hp > 20.0, "Healer: nearby ally gained hp (got %s)" % ally.hp)
	_check(ally_after_first > 20.0, "Healer: ally gained hp on first tick")
	_check(is_equal_approx(healer.hp, 30.0), "Healer: own hp unchanged (got %s)" % healer.hp)
	_check(is_equal_approx(far.hp, 20.0), "Healer: far ally unchanged (got %s)" % far.hp)
	ally.hp = ally.max_hp - 1.0
	for i in range(20):
		heal_server._update_enemies(0.05)
	_check(is_equal_approx(ally.hp, ally.max_hp), "Healer: ally capped at max_hp (got %s max %s)" % [ally.hp, ally.max_hp])

	# --- Tank stops in range, deals 15 per cooldown, eventually removes the tower. ---
	var tank_server := _make_server()
	var tank_tower = _place_tower_at(tank_server, "basic", 120.0, 92.0)
	var tank_tower_hp := 30.0
	tank_tower.hp = tank_tower_hp
	tank_tower.max_hp = 50.0
	var full_sell: int = tank_tower.get_sell_value()
	tank_server.spawn_enemy("tank")
	var tank: Enemy = tank_server.enemies[0]
	_check(is_equal_approx(tank.attack_range, 12.0) and is_equal_approx(tank.attack_dmg, 15.0) and is_equal_approx(tank.attack_cooldown, 2.0), "Tank: cfg copied (range %s dmg %s cd %s)" % [tank.attack_range, tank.attack_dmg, tank.attack_cooldown])
	tank.speed = 5.0
	tank.hp = 10000.0
	tank.max_hp = 10000.0
	_position_enemy(tank, 90.0)
	var hit_seen := false
	var shell_seen := false
	for i in range(1000):
		_step3(tank_server, 0.05)
		if tank_tower.hp == tank_tower_hp:
			for p in tank_server.projectiles:
				if p.source == "enemy" and p.type == "enemy_shell":
					shell_seen = true
		if tank_tower.hp < tank_tower_hp:
			hit_seen = true
			break
	_check(shell_seen, "Tank: enemy shell seen in flight before first hp drop")
	_check(hit_seen, "Tank: tower lost hp (tank dist %s tower hp %s)" % [tank.distance_traveled, tank_tower.hp])
	var dist_at_hit := tank.distance_traveled
	var hp_at_hit: float = tank_tower.hp
	_check(is_equal_approx(hp_at_hit, tank_tower_hp - 15.0), "Tank: first hit deals 15 (hp %s)" % hp_at_hit)
	for i in range(20):
		_step3(tank_server, 0.05)
	_check(is_equal_approx(tank.distance_traveled, dist_at_hit), "Tank: distance stopped while tower alive (dist %s vs %s)" % [tank.distance_traveled, dist_at_hit])
	_check(tank_server.towers.has(tank_tower), "Tank: tower still present after 1s of attacks")
	var removed := false
	for i in range(1000):
		_step3(tank_server, 0.05)
		if not tank_server.towers.has(tank_tower):
			removed = true
			break
	_check(removed, "Tank: tower removed after repeated hits")
	_check(tank_tower.get_sell_value() < full_sell, "Sell: damaged tower sell value %s < full %s" % [tank_tower.get_sell_value(), full_sell])

	# --- Plane keeps moving and damages the tower from the air. ---
	var plane_server := _make_server()
	var plane_tower = _place_tower_at(plane_server, "basic", 106.0, 92.0)
	plane_tower.hp = 1000.0
	plane_server.spawn_enemy("plane")
	var plane: Enemy = plane_server.enemies[0]
	_check(is_equal_approx(plane.attack_range, 10.0) and is_equal_approx(plane.attack_dmg, 3.0) and is_equal_approx(plane.attack_cooldown, 1.0), "Plane: cfg copied (range %s dmg %s cd %s)" % [plane.attack_range, plane.attack_dmg, plane.attack_cooldown])
	plane.speed = 4.0
	plane.hp = 10000.0
	plane.max_hp = 10000.0
	_position_enemy(plane, 90.0)
	plane_server._update_enemies(0.05)
	var plane_x0 := plane.x
	var laser_seen := false
	for i in range(40):
		_step3(plane_server, 0.05)
		for eff in plane_server.effects:
			if eff.type == "enemy_laser":
				laser_seen = true
	_check(laser_seen, "Plane: enemy_laser effect emitted on tower strike")
	_check(plane.x > plane_x0 + 1.0, "Plane: keeps moving (x %s -> %s)" % [plane_x0, plane.x])
	_check(plane_tower.hp < 1000.0, "Plane: tower hp dropped (got %s)" % plane_tower.hp)

	# --- Boss splash damages the victim and a nearby tower. ---
	var boss_server := _make_server()
	var victim = Tower.new("boss_victim", "basic", "0", 120.0, 92.0)
	var bystander = Tower.new("boss_bystander", "basic", "0", 128.0, 92.0)
	victim.hp = 1000.0
	bystander.hp = 1000.0
	boss_server.towers.append(victim)
	boss_server.towers.append(bystander)
	boss_server.spawn_enemy("boss")
	var boss: Enemy = boss_server.enemies[0]
	_check(is_equal_approx(boss.attack_range, 16.0) and is_equal_approx(boss.attack_dmg, 50.0) and is_equal_approx(boss.attack_cooldown, 4.0) and is_equal_approx(boss.splash_radius, 10.0), "Boss: cfg copied (range %s dmg %s cd %s splash %s)" % [boss.attack_range, boss.attack_dmg, boss.attack_cooldown, boss.splash_radius])
	boss.speed = 0.0
	boss.hp = 10000.0
	boss.max_hp = 10000.0
	_position_enemy(boss, 105.0)
	for i in range(20):
		_step3(boss_server, 0.05)
	_check(is_equal_approx(victim.hp, 950.0), "Boss: victim lost 50 (got %s)" % victim.hp)
	_check(is_equal_approx(bystander.hp, 950.0), "Boss: bystander within splash lost 50 (got %s)" % bystander.hp)

	# --- Regression: tank engages a legitimately adjacent (off-lane) tower via edge-based range. ---
	# Tower center (120, 81) is 19.0 perpendicular from lane y=100: unreachable under old tank range 16, reachable under new effective 20 (12 + 8).
	var adj_server := _make_server()
	var adj_tower = _place_tower_at(adj_server, "basic", 120.0, 81.0)
	var adj_tower_hp := 1000.0
	adj_tower.hp = adj_tower_hp
	adj_tower.max_hp = adj_tower_hp
	adj_server.spawn_enemy("tank")
	var tank_adj: Enemy = adj_server.enemies[0]
	tank_adj.speed = 5.0
	tank_adj.hp = 10000.0
	tank_adj.max_hp = 10000.0
	tank_adj.max_offset = 0.0
	tank_adj.generate_wander_line(400.0)
	_position_enemy(tank_adj, 90.0)
	var adj_hit_seen := false
	for i in range(1000):
		_step3(adj_server, 0.05)
		if adj_tower.hp < adj_tower_hp:
			adj_hit_seen = true
			break
	_check(adj_hit_seen, "Adjacent tank: tower lost hp from shell impact (tank dist %s tower hp %s)" % [tank_adj.distance_traveled, adj_tower.hp])
	var adj_dist_at_hit := tank_adj.distance_traveled
	for i in range(20):
		_step3(adj_server, 0.05)
	_check(is_equal_approx(tank_adj.distance_traveled, adj_dist_at_hit), "Adjacent tank: distance stopped while tower alive (dist %s vs %s)" % [tank_adj.distance_traveled, adj_dist_at_hit])
	_check(adj_server.towers.has(adj_tower) and adj_tower.hp > 0, "Adjacent tank: tower still alive after 1s of attacks")

	# --- Sell value sanity independent of tank fight. ---
	var sell_tower = Tower.new("sell_sanity", "basic", "0", 10.0, 10.0)
	var sell_full := sell_tower.get_sell_value()
	sell_tower.hp = sell_tower.max_hp * 0.5
	_check(sell_tower.get_sell_value() < sell_full, "Sell: half-hp value %s < full %s" % [sell_tower.get_sell_value(), sell_full])

	for s in _servers:
		s.free()
	_servers.clear()
	print("PASS: enemy abilities simulation" if failures.is_empty() else "FAIL: " + str(failures.size()) + " enemy abilities assertions")
	quit(0 if failures.is_empty() else 1)
