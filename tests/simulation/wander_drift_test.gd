# WHAT: Verify ground enemies follow a spawn-time spatial wander line with a smooth analytic heading.
# HOW: Straight and arc lane fixtures; stepping _update_enemies under seed() checks drift, curve smoothness, bounds, speed independence, and airborne sanity.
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
	server.players["0"].gold = 1000
	server.players["1"].gold = 1000
	server.phase = "combat"
	_servers.append(server)
	return server

func _make_curve_server() -> GameServer:
	var server = GameServer.new()
	var dense: Array = []
	for i in range(101):
		dense.append(Vector2(float(i), 100.0))
	var center := Vector2(100.0, 112.0)
	var arc_steps := 200
	for i in range(1, arc_steps + 1):
		var theta := -PI / 2.0 + (PI / 2.0) * float(i) / float(arc_steps)
		dense.append(center + Vector2(cos(theta), sin(theta)) * 12.0)
	for i in range(1, 89):
		dense.append(Vector2(112.0, 112.0 + float(i)))
	var lane: Array = [dense[0]]
	var acc := 0.0
	var total := 0.0
	for i in range(dense.size() - 1):
		total += (dense[i + 1] as Vector2).distance_to(dense[i])
	var target := 1.0
	for i in range(dense.size() - 1):
		var a: Vector2 = dense[i]
		var b: Vector2 = dense[i + 1]
		var seg := a.distance_to(b)
		while acc + seg >= target and target < total:
			lane.append(a.lerp(b, (target - acc) / seg))
			target += 1.0
		acc += seg
	lane.append(dense[dense.size() - 1])
	server.map_data = {
		"grid": _empty_grid(),
		"lane_paths": [lane],
		"air_paths": [lane, lane, lane],
		"path_length": total,
	}
	server.players["0"].gold = 1000
	server.players["1"].gold = 1000
	server.phase = "combat"
	_servers.append(server)
	return server

func _forced_points(values: Array) -> Array[float]:
	var pts: Array[float] = []
	for v in values:
		pts.append(float(v))
	return pts

func _run():
	# Drift angle and lateral increase within the first wander segment.
	var drift_server := _make_server()
	drift_server.spawn_enemy("basic")
	_check(drift_server.enemies.size() == 1, "Drift: enemy spawned")
	var drift_enemy: Enemy = drift_server.enemies[0]
	drift_enemy.speed = 2.0
	drift_enemy.max_offset = 2.5
	drift_enemy.wander_points = _forced_points([0.0, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5, 2.5])
	drift_enemy.wander_spacing = 20.0
	drift_enemy.distance_traveled = 0.0
	drift_enemy.current_offset = drift_enemy.offset_at_distance(0.0)
	drift_enemy.has_prev_pos = false
	var prev_y := drift_enemy.y
	var y_strictly_increasing := true
	var y_checked := false
	var angle_at_mid := 0.0
	var angle_captured := false
	for i in range(400):
		drift_server._update_enemies(0.05)
		if drift_enemy.distance_traveled >= 2.0 and drift_enemy.distance_traveled <= 18.0:
			if drift_enemy.has_prev_pos and i > 0:
				y_checked = true
				if not (drift_enemy.y > prev_y):
					y_strictly_increasing = false
			_check(drift_enemy.y - 100.0 >= -0.000001 and drift_enemy.y - 100.0 <= 2.5 + 0.000001, "Drift: lateral offset within [0, 2.5]")
		prev_y = drift_enemy.y
		if not angle_captured and drift_enemy.distance_traveled >= 10.0:
			angle_at_mid = drift_enemy.angle
			angle_captured = true
		if angle_captured and drift_enemy.distance_traveled >= 18.0:
			break
	_check(angle_captured, "Drift: reached mid-segment distance")
	_check(angle_at_mid > 0.03, "Drift: heading tilts toward +y (got %s)" % angle_at_mid)
	_check(y_checked and y_strictly_increasing, "Drift: lateral offset strictly increasing in first segment")

	# Bounds over many spawned enemies.
	seed(42)
	var bounds_server := _make_server()
	for i in range(20):
		bounds_server.spawn_enemy("basic")
	_check(bounds_server.enemies.size() == 20, "Bounds: 20 enemies spawned")
	var bounds_ok := true
	for tick_i in range(400):
		bounds_server._update_enemies(0.05)
		for e in bounds_server.enemies:
			if absf(e.current_offset) > 2.5 + 0.000001:
				bounds_ok = false
			if absf(e.y - 100.0) > 2.5 + 0.000001:
				bounds_ok = false
	_check(bounds_ok, "Bounds: offsets and lateral deviation stay within 2.5")
	_check(bounds_server.enemies.size() == 20, "Bounds: no enemy left the lane early")

	# Speed independence: same distance travelled gives same offset.
	var line_values := [0.0, 2.5, -1.0, 1.0, -2.0, 2.0, 0.5, -0.5, 1.5, -1.5, 0.0]
	var offsets: Array[float] = []
	var distances: Array[float] = []
	for speed_value in [1.0, 3.0]:
		var s_server := _make_server()
		s_server.spawn_enemy("basic")
		var s_enemy: Enemy = s_server.enemies[0]
		s_enemy.speed = speed_value
		s_enemy.max_offset = 2.5
		s_enemy.wander_points = _forced_points(line_values)
		s_enemy.wander_spacing = 20.0
		s_enemy.distance_traveled = 0.0
		s_enemy.current_offset = s_enemy.offset_at_distance(0.0)
		s_enemy.has_prev_pos = false
		for i in range(2000):
			s_server._update_enemies(0.05)
			if s_enemy.distance_traveled >= 30.0:
				break
		offsets.append(s_enemy.current_offset)
		distances.append(s_enemy.distance_traveled)
	_check(absf(distances[0] - distances[1]) <= 0.2, "Speed independence: stepped to same distance (%s vs %s)" % [distances, distances])
	_check(absf(offsets[0] - offsets[1]) <= 0.15, "Speed independence: offsets equal within 0.15 (got %s vs %s)" % [offsets[0], offsets[1]])

	# Airborne sanity.
	var air_server := _make_server()
	air_server.spawn_enemy("plane")
	_check(air_server.enemies.size() == 1, "Airborne: plane spawned")
	var plane: Enemy = air_server.enemies[0]
	_check(plane.max_offset == 0.0, "Airborne: max_offset stays 0.0")
	for i in range(100):
		air_server._update_enemies(0.05)
	_check(plane.current_offset == 0.0, "Airborne: offset stays 0")
	_check(is_equal_approx(plane.y, 100.0), "Airborne: position stays on air lane (y=%s)" % plane.y)

	# Curve smoothness: heading must not spike where wander drift overlaps the arc.
	var curve_server := _make_curve_server()
	curve_server.spawn_enemy("basic")
	_check(curve_server.enemies.size() == 1, "Curve: enemy spawned")
	var curve_enemy: Enemy = curve_server.enemies[0]
	curve_enemy.speed = 2.0
	curve_enemy.max_offset = 2.5
	curve_enemy.wander_points = _forced_points([0.0, 0.0, 0.0, 0.0, 0.0, 2.5, -2.5, 2.5, -2.5, 2.5, -2.5, 2.5])
	curve_enemy.wander_spacing = 20.0
	curve_enemy.distance_traveled = 0.0
	curve_enemy.current_offset = curve_enemy.offset_at_distance(0.0)
	curve_enemy.has_prev_pos = false
	var arc_end_distance := 100.0 + PI / 2.0 * 12.0
	var max_angle_step := 0.0
	var prev_angle := curve_enemy.angle
	var has_prev_angle := false
	var pre_arc_angle := 0.0
	var post_arc_angle := 0.0
	var post_arc_captured := false
	var reached_south := false
	for i in range(3000):
		curve_server._update_enemies(0.05)
		if has_prev_angle:
			max_angle_step = maxf(max_angle_step, absf(wrapf(curve_enemy.angle - prev_angle, -PI, PI)))
		prev_angle = curve_enemy.angle
		has_prev_angle = true
		if curve_enemy.distance_traveled < 100.0:
			pre_arc_angle = curve_enemy.angle
		if not post_arc_captured and curve_enemy.distance_traveled >= arc_end_distance:
			post_arc_angle = curve_enemy.angle
			post_arc_captured = true
		if curve_enemy.distance_traveled >= arc_end_distance + 2.0 and curve_enemy.y > 112.0:
			reached_south = true
		if curve_enemy.distance_traveled >= 135.0:
			break
	_check(max_angle_step < 0.05, "Curve: max consecutive heading change < 0.05 rad (got %s)" % max_angle_step)
	_check(reached_south, "Curve: enemy completes the arc onto the south straight")
	_check(post_arc_captured, "Curve: captured post-arc heading")
	var arc_rotation := wrapf(post_arc_angle - pre_arc_angle, -PI, PI)
	_check(absf(arc_rotation - PI / 2.0) <= 0.2, "Curve: heading rotates ~90 degrees over arc (got %s)" % arc_rotation)

	for s in _servers:
		s.free()
	_servers.clear()
	print("PASS: wander drift simulation" if failures.is_empty() else "FAIL: " + str(failures.size()) + " wander drift assertions")
	quit(0 if failures.is_empty() else 1)
