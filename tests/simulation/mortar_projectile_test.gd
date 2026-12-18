# WHAT: Verify mortar projectiles hit targets beyond 40 logical units and explode with AoE.
# HOW: Frozen GameServer on an empty-grid fixture with a stationary enemy on a controlled path; stepping _tick captures the heavy_impact effect from the state signal.
extends SceneTree

var failures: Array[String] = []
var _servers: Array = []
var _seen_effects: Array = []

func _initialize():
	call_deferred("_run")

func _check(condition: bool, message: String):
	if not condition:
		failures.append(message)
		push_error(message)

func _check_close(actual: float, expected: float, message: String):
	_check(is_equal_approx(actual, expected), "%s (got %s, expected %s)" % [message, actual, expected])

func _empty_grid() -> Array:
	var grid: Array = []
	for y in range(Constants.GRID_HEIGHT):
		var row: Array = []
		row.resize(Constants.GRID_WIDTH)
		row.fill(0)
		grid.append(row)
	return grid

func _make_server(enemy_start: Vector2) -> GameServer:
	var server = GameServer.new()
	var lane: Array = [enemy_start, enemy_start + Vector2(10.0, 0.0)]
	server.map_data = {"grid": _empty_grid(), "lane_paths": [lane]}
	server.players["0"].gold = 500
	server.players["1"].gold = 200
	server.phase = "combat"
	_servers.append(server)
	return server

func _on_state(state: Dictionary):
	for eff in state.get("effects", []):
		_seen_effects.append(eff)

func _has_heavy_impact() -> bool:
	for eff in _seen_effects:
		if eff is Dictionary and str(eff.get("type", "")) == GameConfig.TOWERS["mortar"].hit_effect:
			return true
	return false

func _run_case(case_name: String, tower_pos: Vector2, enemy_pos: Vector2, expect_survive_past_40: bool):
	_seen_effects.clear()
	var server = _make_server(enemy_pos)
	server.state_updated.connect(_on_state)
	var tower = Tower.new(case_name + "_tower", "mortar", "0", tower_pos.x, tower_pos.y)
	server.towers.append(tower)
	var enemy = Enemy.new(case_name + "_enemy", "basic", "left")
	enemy.x = enemy_pos.x
	enemy.y = enemy_pos.y
	enemy.vx = 0.0
	enemy.vy = 0.0
	enemy.speed = 0.0
	enemy.hp = 100.0
	enemy.max_hp = 100.0
	enemy.hitbox_radius = 1.0
	enemy.set_meta("sprite_scale", 1.0)
	server.enemies.append(enemy)

	var survived_past_40 := false
	for i in range(500):
		server._tick(0.01)
		for p in server.projectiles:
			if p.distance_traveled > 40.0:
				survived_past_40 = true
		if not server.enemies.has(enemy) or enemy.hp < enemy.max_hp or _has_heavy_impact():
			break

	_check(_has_heavy_impact(), "%s: heavy_impact effect emitted" % case_name)
	_check(not server.enemies.has(enemy) or enemy.hp < enemy.max_hp, "%s: enemy took damage or died" % case_name)
	_check_close(enemy.hp, 20.0, "%s: enemy hp 100 -> 20 after 80-damage mortar hit" % case_name)
	if expect_survive_past_40:
		_check(survived_past_40, "%s: projectile survived past 40 units of travel" % case_name)

func _run():
	seed(42)

	# Enemy ~50 units away: beyond the default 40-unit projectile cap, within mortar range 56.
	_run_case("beyond40", Vector2(10.0, 10.0), Vector2(60.0, 10.0), true)
	# Regression: enemy within 40 units is still hit and exploded.
	_run_case("within40", Vector2(10.0, 10.0), Vector2(40.0, 10.0), false)

	for s in _servers:
		s.free()
	_servers.clear()
	print("PASS: mortar projectile simulation" if failures.is_empty() else "FAIL: " + str(failures.size()) + " mortar projectile assertions")
	quit(0 if failures.is_empty() else 1)
