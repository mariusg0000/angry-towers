# WHAT: Verify generated maps guarantee main-lane length and minimum corners per difficulty.
# HOW: Headless SceneTree; generate maps for >=30 seeds per difficulty and check measured fields, lane endpoints, road marking, determinism, unknown-difficulty fallback, and GameServer usability.
extends SceneTree

var failures: Array[String] = []

func _initialize():
	call_deferred("_run")

func _check(condition: bool, message: String):
	if not condition:
		failures.append(message)
		push_error(message)

func _path_length(path: Array) -> float:
	var length := 0.0
	for i in range(path.size() - 1):
		length += path[i].distance_to(path[i + 1])
	return length

func _run():
	var difficulty_table: Dictionary = GameConfig.GLOBAL.get("map_difficulty", {})
	_check(difficulty_table.has("easy") and difficulty_table.has("normal") and difficulty_table.has("hard"), "map_difficulty has easy/normal/hard")
	for stage in GameConfig.SESSION_STAGES:
		_check(not stage.has("complexity"), "SESSION_STAGES entry has no complexity key")
		_check(stage.has("waves") and stage.has("pools"), "SESSION_STAGES entry keeps waves/pools")

	for difficulty in ["easy", "normal", "hard"]:
		var cfg: Dictionary = difficulty_table[difficulty]
		var min_length := float(cfg["min_length"])
		var max_length := float(cfg["max_length"])
		var min_corners := int(cfg["min_corners"])
		for seed_index in range(30):
			var base_seed: int = 10000 + seed_index * 977 + String(difficulty).length() * 131
			var map_data: Dictionary = MapGenerator.generate_map(base_seed, difficulty)
			var label := "%s seed %d" % [difficulty, base_seed]
			_check(map_data.has("path_length") and map_data.has("corners") and map_data.has("difficulty") and map_data.has("seed"), label + " has measured fields")
			var length := float(map_data.get("path_length", -1.0))
			var corners := int(map_data.get("corners", -1))
			_check(length >= min_length and length <= max_length, "%s length %.2f inside [%.1f, %.1f]" % [label, length, min_length, max_length])
			_check(corners >= min_corners, "%s corners %d >= %d" % [label, corners, min_corners])
			_check(map_data.get("difficulty") == difficulty, label + " reports difficulty")
			_check(map_data.has("biome") and map_data.has("grid") and map_data.has("dist_field") and map_data.has("lane_paths") and map_data.has("air_paths"), label + " keeps existing fields")
			var lane_paths: Array = map_data.get("lane_paths", [])
			_check(lane_paths.size() == 1, label + " has 1 lane")
			if lane_paths.size() == 1:
				var main_lane: Array = lane_paths[0]
				_check(main_lane.size() >= 2, label + " main lane non-empty")
				if main_lane.size() >= 2:
					_check(is_equal_approx(main_lane[0].y, 0.0), "%s starts at top edge (y=%s)" % [label, main_lane[0].y])
					# Resampling keeps 1.0 spacing and may drop a <1.0 final remainder, so the last point lies within 1.0 of the bottom edge.
					_check(main_lane[-1].y >= float(Constants.GRID_HEIGHT) - 1.0 and main_lane[-1].y <= float(Constants.GRID_HEIGHT), "%s ends at bottom edge (y=%s)" % [label, main_lane[-1].y])
					_check(is_equal_approx(_path_length(main_lane), length), label + " measured length matches main lane")
					var grid: Array = map_data.get("grid", [])
					_check(grid.size() == Constants.GRID_HEIGHT and grid[0].size() == Constants.GRID_WIDTH, label + " grid dimensions")
					var road_cells_ok := true
					for sample_index in range(1, 20):
						var point: Vector2 = main_lane[int(main_lane.size() * float(sample_index) / 20.0)]
						var gx := clampi(int(round(point.x)), 0, Constants.GRID_WIDTH - 1)
						var gy := clampi(int(round(point.y)), 0, Constants.GRID_HEIGHT - 1)
						if grid[gy][gx] != MapGenerator.CellType.ROAD:
							road_cells_ok = false
							break
					_check(road_cells_ok, label + " grid marks lane cells ROAD")
			# Same seed+difficulty twice -> identical accepted seed/length/corners.
			var again: Dictionary = MapGenerator.generate_map(base_seed, difficulty)
			_check(int(again.get("seed", -2)) == int(map_data.get("seed", -1)), label + " deterministic seed")
			_check(int(again.get("corners", -2)) == corners, label + " deterministic corners")
			_check(is_equal_approx(float(again.get("path_length", -1.0)), length), label + " deterministic length")

	# Unknown difficulty behaves as normal.
	var unknown_map: Dictionary = MapGenerator.generate_map(424242, "unknown-difficulty")
	var normal_map: Dictionary = MapGenerator.generate_map(424242, "normal")
	_check(unknown_map.get("difficulty") == "normal", "Unknown difficulty reports normal")
	_check(int(unknown_map.get("seed", -2)) == int(normal_map.get("seed", -1)), "Unknown difficulty deterministic seed matches normal")
	_check(int(unknown_map.get("corners", -2)) == int(normal_map.get("corners", -1)), "Unknown difficulty corners match normal")
	_check(is_equal_approx(float(unknown_map.get("path_length", -1.0)), float(normal_map.get("path_length", -2.0))), "Unknown difficulty length matches normal")

	# Output usable by GameServer.initialize.
	var server_map: Dictionary = MapGenerator.generate_map(777, "normal")
	var server = GameServer.new()
	server.initialize(server_map)
	_check(server.map_data == server_map, "GameServer.initialize stores generated map")
	_check(server.map_data.has("grid") and server.map_data.grid.size() == Constants.GRID_HEIGHT, "GameServer map grid usable")
	server.free()

	print("PASS: map length/corners simulation" if failures.is_empty() else "FAIL: " + str(failures.size()) + " map length/corners assertions")
	quit(0 if failures.is_empty() else 1)
