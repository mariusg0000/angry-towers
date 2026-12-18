# WHAT: Verify AIR/ICE tactical strikes launch along a path corridor with delayed detonations and correct rejections.
# HOW: Frozen GameServer on an empty-grid fixture with a stationary manually placed enemy; stepping _tick past the max delay under seed() captures effects from the state signal.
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

func _make_server(gold_0: int = 1000) -> GameServer:
	var server = GameServer.new()
	var lane: Array = [Vector2(44.0, 44.0), Vector2(54.0, 44.0)]
	server.map_data = {"grid": _empty_grid(), "lane_paths": [lane]}
	server.players["0"].gold = gold_0
	server.players["1"].gold = 200
	server.phase = "combat"
	server.state_updated.connect(_on_state)
	_servers.append(server)
	return server

func _add_enemy(server: GameServer, enemy_id: String) -> Enemy:
	var enemy = Enemy.new(enemy_id, "basic", "left")
	enemy.x = 44.0
	enemy.y = 44.0
	enemy.vx = 0.0
	enemy.vy = 0.0
	enemy.speed = 0.0
	enemy.hp = 1000.0
	enemy.max_hp = 1000.0
	enemy.hitbox_radius = 1.0
	enemy.set_meta("sprite_scale", 1.0)
	server.enemies.append(enemy)
	return enemy

func _on_state(state: Dictionary):
	for eff in state.get("effects", []):
		_seen_effects.append(eff)

func _has_effect(type_name: String) -> bool:
	for eff in _seen_effects:
		if eff is Dictionary and str(eff.get("type", "")) == type_name:
			return true
	return false

func _step_until_detonation(server: GameServer, kind: String):
	var cfg: Dictionary = GameConfig.GLOBAL[kind]
	var max_delay := float(cfg.flyby_duration) * 0.5 + float(cfg.explosion_duration)
	var steps := int(max_delay / 0.05) + 10
	var effect_type := "ice_explosion" if kind == "icestrike" else "explosion"
	for i in range(steps):
		server._tick(0.05)
		for e in server.enemies:
			if e.hp < 1000.0:
				return

func _run():
	seed(42)
	var path: Array = [Vector2(44.0, 44.0)]

	# AIR: costs, cooldown, delayed damage, explosion effect.
	_seen_effects.clear()
	var s_air := _make_server(1000)
	var e_air := _add_enemy(s_air, "air_enemy")
	var air_res := s_air.request_airstrike("0", path)
	_check(air_res.success and air_res.reason == "Launched", "Airstrike launches")
	_check(s_air.players["0"].gold == 750, "Airstrike deducts 250 gold")
	_check_close(float(s_air.players["0"].airstrike_cooldown), 60.0, "Airstrike cooldown set to 60")
	_check_close(e_air.hp, 1000.0, "Enemy undamaged immediately after airstrike")
	_check(s_air.pending_strikes.size() > 0, "Airstrike schedules pending strikes")
	var air_launch_found := false
	for eff in s_air.effects:
		if eff is Dictionary and str(eff.get("type", "")) == "airstrike_launch":
			air_launch_found = true
			_check(eff.has("duration") and eff.has("bezier") and eff.has("spots"), "Airstrike launch effect fields")
			_check((eff.bezier as Array).size() == 3, "Airstrike bezier has 3 points")
	_check(air_launch_found, "Airstrike launch effect appended")
	_step_until_detonation(s_air, "airstrike")
	_check_close(e_air.hp, 900.0, "Enemy HP -100 after airstrike detonation")
	_check(_has_effect("explosion"), "Explosion effect seen")
	# Cooldown ticks down.
	var cd_before := float(s_air.players["0"].airstrike_cooldown)
	s_air._tick(0.05)
	_check(float(s_air.players["0"].airstrike_cooldown) < cd_before, "Airstrike cooldown ticks down")
	_check(float(s_air.players["0"].airstrike_cooldown) > 0.0, "Airstrike cooldown still positive after one tick")

	# ICE: costs, separate cooldown, delayed damage and slow.
	_seen_effects.clear()
	var s_ice := _make_server(1000)
	var e_ice := _add_enemy(s_ice, "ice_enemy")
	var ice_res := s_ice.request_icestrike("0", path)
	_check(ice_res.success and ice_res.reason == "Launched", "Icestrike launches")
	_check(s_ice.players["0"].gold == 850, "Icestrike deducts 150 gold")
	_check_close(float(s_ice.players["0"].icestrike_cooldown), 45.0, "Icestrike cooldown set to 45")
	_check_close(e_ice.hp, 1000.0, "Enemy undamaged immediately after icestrike")
	_check_close(e_ice.slow_factor, 1.0, "Enemy not slowed immediately after icestrike")
	var ice_launch_found := false
	for eff in s_ice.effects:
		if eff is Dictionary and str(eff.get("type", "")) == "icestrike_launch":
			ice_launch_found = true
	_check(ice_launch_found, "Icestrike launch effect appended")
	_step_until_detonation(s_ice, "icestrike")
	_check_close(e_ice.hp, 970.0, "Enemy HP -30 after icestrike detonation")
	_check_close(e_ice.slow_factor, 0.35, "Icestrike applies slow_factor 0.35")
	_check(e_ice.slow_timer > 0.0, "Icestrike slow_timer positive")
	_check(_has_effect("ice_explosion"), "Ice explosion effect seen")

	# Separate cooldowns: AIR does not block ICE.
	var s_sep1 := _make_server(1000)
	_add_enemy(s_sep1, "sep1_enemy")
	_check(s_sep1.request_airstrike("0", path).success, "AIR launches on fresh server (separation 1)")
	var after_air_ice := s_sep1.request_icestrike("0", path)
	_check(after_air_ice.success and after_air_ice.reason == "Launched", "ICE launches while AIR on cooldown")

	# Separate cooldowns: ICE does not block AIR.
	var s_sep2 := _make_server(1000)
	_add_enemy(s_sep2, "sep2_enemy")
	_check(s_sep2.request_icestrike("0", path).success, "ICE launches on fresh server (separation 2)")
	var after_ice_air := s_sep2.request_airstrike("0", path)
	_check(after_ice_air.success and after_ice_air.reason == "Launched", "AIR launches while ICE on cooldown")

	# Rejection: insufficient gold.
	var s_poor := _make_server(100)
	var poor_res := s_poor.request_airstrike("0", path)
	_check(not poor_res.success and poor_res.reason == "No Gold", "Airstrike insufficient gold rejected")
	_check(s_poor.players["0"].gold == 100, "Insufficient-gold airstrike keeps gold")
	_check_close(float(s_poor.players["0"].airstrike_cooldown), 0.0, "Insufficient-gold airstrike keeps cooldown")
	var s_poor_ice := _make_server(100)
	var poor_ice_res := s_poor_ice.request_icestrike("0", path)
	_check(not poor_ice_res.success and poor_ice_res.reason == "No Gold", "Icestrike insufficient gold rejected")
	_check(s_poor_ice.players["0"].gold == 100, "Insufficient-gold icestrike keeps gold")
	_check_close(float(s_poor_ice.players["0"].icestrike_cooldown), 0.0, "Insufficient-gold icestrike keeps cooldown")

	# Rejection: second launch while on cooldown.
	var s_cd := _make_server(1000)
	var first := s_cd.request_airstrike("0", path)
	_check(first.success, "First airstrike launches (cooldown rejection setup)")
	var gold_after_first := int(s_cd.players["0"].gold)
	var cd_after_first := float(s_cd.players["0"].airstrike_cooldown)
	var second := s_cd.request_airstrike("0", path)
	_check(not second.success and second.reason == "On Cooldown", "Airstrike on cooldown rejected")
	_check(int(s_cd.players["0"].gold) == gold_after_first, "On-cooldown airstrike keeps gold")
	_check_close(float(s_cd.players["0"].airstrike_cooldown), cd_after_first, "On-cooldown airstrike keeps cooldown")
	var s_cd_ice := _make_server(1000)
	_check(s_cd_ice.request_icestrike("0", path).success, "First icestrike launches (cooldown rejection setup)")
	var gold_ice := int(s_cd_ice.players["0"].gold)
	var ice_second := s_cd_ice.request_icestrike("0", path)
	_check(not ice_second.success and ice_second.reason == "On Cooldown", "Icestrike on cooldown rejected")
	_check(int(s_cd_ice.players["0"].gold) == gold_ice, "On-cooldown icestrike keeps gold")
	_check_close(float(s_cd_ice.players["0"].icestrike_cooldown), 45.0, "On-cooldown icestrike keeps cooldown")

	# Rejection: empty path.
	var s_empty := _make_server(1000)
	var empty_res := s_empty.request_airstrike("0", [])
	_check(not empty_res.success and empty_res.reason == "No Target Path", "Airstrike empty path rejected")
	_check(s_empty.players["0"].gold == 1000, "Empty-path airstrike keeps gold")
	_check_close(float(s_empty.players["0"].airstrike_cooldown), 0.0, "Empty-path airstrike keeps cooldown")
	var s_empty_ice := _make_server(1000)
	var empty_ice_res := s_empty_ice.request_icestrike("0", [])
	_check(not empty_ice_res.success and empty_ice_res.reason == "No Target Path", "Icestrike empty path rejected")
	_check(s_empty_ice.players["0"].gold == 1000, "Empty-path icestrike keeps gold")
	_check_close(float(s_empty_ice.players["0"].icestrike_cooldown), 0.0, "Empty-path icestrike keeps cooldown")

	# Rejection: 61-point path.
	var long_path: Array = []
	for i in range(61):
		long_path.append(Vector2(float(i), 44.0))
	var s_long := _make_server(1000)
	var long_res := s_long.request_airstrike("0", long_path)
	_check(not long_res.success and long_res.reason == "Path Too Long", "Airstrike 61-point path rejected")
	_check(s_long.players["0"].gold == 1000, "Too-long airstrike keeps gold")
	_check_close(float(s_long.players["0"].airstrike_cooldown), 0.0, "Too-long airstrike keeps cooldown")
	var s_long_ice := _make_server(1000)
	var long_ice_res := s_long_ice.request_icestrike("0", long_path)
	_check(not long_ice_res.success and long_ice_res.reason == "Path Too Long", "Icestrike 61-point path rejected")
	_check(s_long_ice.players["0"].gold == 1000, "Too-long icestrike keeps gold")
	_check_close(float(s_long_ice.players["0"].icestrike_cooldown), 0.0, "Too-long icestrike keeps cooldown")

	# Rejection: unknown player.
	var s_unknown := _make_server(1000)
	var unknown_res := s_unknown.request_airstrike("99", path)
	_check(not unknown_res.success and unknown_res.reason == "Invalid Player", "Airstrike unknown player rejected")
	_check(s_unknown.players["0"].gold == 1000 and s_unknown.players["1"].gold == 200, "Unknown-player airstrike keeps gold")
	var unknown_ice_res := s_unknown.request_icestrike("99", path)
	_check(not unknown_ice_res.success and unknown_ice_res.reason == "Invalid Player", "Icestrike unknown player rejected")

	# Rejection: game_over phase.
	var s_over := _make_server(1000)
	s_over.phase = "game_over"
	var over_res := s_over.request_airstrike("0", path)
	_check(not over_res.success and over_res.reason == "Game Over", "Airstrike game-over rejected")
	_check(s_over.players["0"].gold == 1000, "Game-over airstrike keeps gold")
	_check_close(float(s_over.players["0"].airstrike_cooldown), 0.0, "Game-over airstrike keeps cooldown")
	var over_ice_res := s_over.request_icestrike("0", path)
	_check(not over_ice_res.success and over_ice_res.reason == "Game Over", "Icestrike game-over rejected")
	_check(s_over.players["0"].gold == 1000, "Game-over icestrike keeps gold")
	_check_close(float(s_over.players["0"].icestrike_cooldown), 0.0, "Game-over icestrike keeps cooldown")

	for s in _servers:
		s.free()
	_servers.clear()
	print("PASS: tactical strikes simulation" if failures.is_empty() else "FAIL: " + str(failures.size()) + " tactical strikes assertions")
	quit(0 if failures.is_empty() else 1)
