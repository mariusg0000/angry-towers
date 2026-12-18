extends Node

"""
Filename: scripts/game/map_generator.gd
Purpose: Generates orthogonal maps with rounded corners (filleted arcs) whose main lane meets the selected difficulty's length interval and minimum corner count.
Context: Game logic, map generation.
Changelog:
- 2026-04-09: Switched from Catmull-Rom to Orthogonal + Fillet Arc system.
- 2026-04-09: Refined concentric lane logic and airborne path resampling.
- 2026-04-09: Restricted map generation to visible area (left of sidebar).
- Removed the unused outer ground lanes; only the central lane is generated.
"""

class_name MapGenerator

const MACRO_COLS = 5
const MACRO_ROWS = 6
const ARC_SAMPLES = 24

enum CellType {
	BUILDABLE = 0,
	ROAD = 1
}

static func generate_map(seed_val: int = -1, difficulty: String = "normal") -> Dictionary:
	var width = Constants.GRID_WIDTH
	var height = Constants.GRID_HEIGHT

	var difficulty_table: Dictionary = GameConfig.GLOBAL.get("map_difficulty", {})
	var effective_difficulty := difficulty if difficulty_table.has(difficulty) else "normal"
	var difficulty_cfg: Dictionary = difficulty_table.get(effective_difficulty, {"min_length": 340.0, "max_length": 440.0, "min_corners": 5})
	var min_length := float(difficulty_cfg["min_length"])
	var max_length := float(difficulty_cfg["max_length"])
	var min_corners := int(difficulty_cfg["min_corners"])

	var base_seed := seed_val
	if base_seed == -1:
		base_seed = randi() % 1000000

	# Candidate selection: try deterministic successor seeds, building only the
	# skeleton and filleted main lane, until one meets the difficulty ranges.
	var accepted_seed := base_seed
	var accepted_skeleton: Array = []
	var accepted_length := 0.0
	var accepted_corners := 0
	var best_distance := INF
	var best_corners := -1
	var best_seed := base_seed
	var best_skeleton: Array = []
	var best_length := 0.0
	var found := false
	for candidate_index in range(200):
		var candidate_seed := base_seed + candidate_index
		seed(candidate_seed)
		var skeleton := _generate_orthogonal_skeleton(8)
		var corners := maxi(0, skeleton.size() - 2)
		var raw_lane := _generate_filleted_lane(skeleton, Constants.ROAD_RADIUS, 0.0)
		var main_lane := _resample_path(raw_lane, 1.0)
		var length := _path_length(main_lane)
		var distance := 0.0
		if length < min_length:
			distance = min_length - length
		elif length > max_length:
			distance = length - max_length
		if distance < best_distance or (is_equal_approx(distance, best_distance) and corners > best_corners):
			best_distance = distance
			best_corners = corners
			best_seed = candidate_seed
			best_skeleton = skeleton
			best_length = length
		if distance == 0.0 and corners >= min_corners:
			accepted_seed = candidate_seed
			accepted_skeleton = skeleton
			accepted_length = length
			accepted_corners = corners
			found = true
			break
	if not found:
		accepted_seed = best_seed
		accepted_skeleton = best_skeleton
		accepted_length = best_length
		accepted_corners = best_corners

	# Re-seed with the accepted candidate and replay its skeleton so the
	# remaining RNG-driven generation (air paths) matches the original flow.
	seed(accepted_seed)
	_generate_orthogonal_skeleton(8)

	# 2. Generare Lane-uri cu Arcuri
	var lane_paths = [_resample_path(_generate_filleted_lane(accepted_skeleton, Constants.ROAD_RADIUS, 0.0), 1.0)]
	
	# 3. Generare Căi Aeriene (Resantillonat)
	var air_paths = []
	for _a in range(3):
		var start_pt = lane_paths[0][0]
		var end_pt = lane_paths[0][-1]
		var raw_air = [start_pt]
		# Adăugăm puncte intermediare cu noise
		var mid1 = Vector2(randf_range(10.0, width - 10.0), height*0.33)
		var mid2 = Vector2(randf_range(10.0, width - 10.0), height*0.66)
		raw_air.append(mid1)
		raw_air.append(mid2)
		raw_air.append(end_pt)
		
		var smooth_air = _catmull_rom_smooth(raw_air, 10)
		air_paths.append(_resample_path(smooth_air, 1.0))
		
	# 4. Inițializare Grid și Marcare Drum
	var grid = []
	for y in range(height):
		var row = []
		row.resize(width)
		row.fill(CellType.BUILDABLE)
		grid.append(row)
				
	_mark_path(grid, lane_paths[0])
	
	# 5. Calcul Distance Field
	var dist_field = _calculate_distance_field(grid)
			
	return {
		"seed": accepted_seed,
		"biome": ["temperate", "desert", "arctic", "tropical", "savanna", "volcanic", "swamp", "alpine"][accepted_seed % 8],
		"grid": grid,
		"dist_field": dist_field,
		"lane_paths": lane_paths,
		"air_paths": air_paths,
		"path_length": accepted_length,
		"corners": accepted_corners,
		"difficulty": effective_difficulty
	}

static func _path_length(path: Array) -> float:
	var length := 0.0
	for i in range(path.size() - 1):
		length += path[i].distance_to(path[i + 1])
	return length

static func _generate_orthogonal_skeleton(complexity: int) -> Array:
	var width = Constants.GRID_WIDTH
	var height = Constants.GRID_HEIGHT
	
	# Restricționăm generarea drumului la zona vizibilă (fără sidebar)
	# 1040px / 4.0 = 260 cells
	var visible_width = width - (Constants.SIDEBAR_WIDTH / Constants.CELL_SIZE)
	
	var cell_w = float(visible_width) / MACRO_COLS
	var cell_h = float(height) / MACRO_ROWS
	
	var max_steps = int(complexity * 2.0)
	
	var macro_path = []
	var current = Vector2i(randi() % MACRO_COLS, 0)
	macro_path.append(current)
	
	var visited = {current: true}
	var steps = 0
	
	while steps < max_steps and current.y < MACRO_ROWS - 1:
		var neighbors = []
		var dirs = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1)]
		for d in dirs:
			var n = current + d
			if n.x >= 0 and n.x < MACRO_COLS and n.y >= 0 and n.y < MACRO_ROWS:
				if not n in visited:
					neighbors.append(n)
		
		if neighbors.is_empty(): break
		
		current = neighbors[randi() % neighbors.size()]
		macro_path.append(current)
		visited[current] = true
		steps += 1
		
	while current.y < MACRO_ROWS - 1:
		current.y += 1
		macro_path.append(current)
		
	var waypoints = []
	waypoints.append(Vector2(macro_path[0].x * cell_w + cell_w/2.0, 0.0))
	for p in macro_path:
		waypoints.append(Vector2(p.x * cell_w + cell_w/2.0, p.y * cell_h + cell_h/2.0))
	waypoints.append(Vector2(macro_path[-1].x * cell_w + cell_w/2.0, float(height)))
	
	var optimized = [waypoints[0]]
	for i in range(1, waypoints.size() - 1):
		var p_prev = waypoints[i-1]
		var p_curr = waypoints[i]
		var p_next = waypoints[i+1]
		if abs((p_curr.x - p_prev.x) * (p_next.y - p_curr.y) - (p_curr.y - p_prev.y) * (p_next.x - p_curr.x)) > 0.1:
			optimized.append(p_curr)
	optimized.append(waypoints[-1])
	
	return optimized

static func _generate_filleted_lane(skeleton: Array, base_r: float, offset: float) -> Array:
	if skeleton.size() < 2: return skeleton
	
	var final_points = []
	var arcs = [] 
	
	for i in range(1, skeleton.size() - 1):
		var p_prev = skeleton[i-1]
		var p_curr = skeleton[i]
		var p_next = skeleton[i+1]
		
		var v1 = (p_prev - p_curr).normalized()
		var v2 = (p_next - p_curr).normalized()
		
		var v_in = -v1
		var cross = v_in.x * v2.y - v_in.y * v2.x
		
		var d1 = p_prev.distance_to(p_curr)
		var d2 = p_curr.distance_to(p_next)
		var actual_r = min(base_r, min(d1, d2) * 0.4)
		
		var turn_r = actual_r
		if cross > 0: # Stânga
			turn_r = actual_r - offset
		else: # Dreapta
			turn_r = actual_r + offset
		
		turn_r = max(1.0, turn_r)
		
		var center = p_curr + v1 * actual_r + v2 * actual_r
		var s_ang = (p_curr + v1 * actual_r - center).angle()
		var e_ang = (p_curr + v2 * actual_r - center).angle()
		var diff = fposmod(e_ang - s_ang + PI, TAU) - PI
		
		var arc_pts = []
		for j in range(ARC_SAMPLES + 1):
			var a = s_ang + diff * (float(j) / ARC_SAMPLES)
			arc_pts.append(center + Vector2(cos(a), sin(a)) * turn_r)
		arcs.append(arc_pts)
		
	var v_start = (skeleton[1] - skeleton[0]).normalized()
	var perp_start = Vector2(-v_start.y, v_start.x) * offset
	final_points.append(skeleton[0] + perp_start)
	
	for arc in arcs:
		for p in arc:
			final_points.append(p)
			
	var v_end = (skeleton[-1] - skeleton[-2]).normalized()
	var perp_end = Vector2(-v_end.y, v_end.x) * offset
	final_points.append(skeleton[-1] + perp_end)
	
	return final_points

static func _calculate_distance_field(grid: Array) -> Array:
	var height = grid.size()
	var width = grid[0].size()
	var dist_field = []
	var queue = []
	for y in range(height):
		var row = []
		row.resize(width)
		row.fill(99.0)
		for x in range(width):
			if grid[y][x] == CellType.ROAD:
				row[x] = 0.0
				queue.append(Vector2i(x, y))
		dist_field.append(row)
	var dirs = [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]
	var head = 0
	while head < queue.size():
		var curr = queue[head]
		head += 1
		var d = dist_field[curr.y][curr.x]
		if d >= 10.0: continue
		for dir in dirs:
			var nx = curr.x + dir.x
			var ny = curr.y + dir.y
			if ny >= 0 and ny < height and nx >= 0 and nx < width:
				if dist_field[ny][nx] > d + 1.0:
					dist_field[ny][nx] = d + 1.0
					queue.append(Vector2i(nx, ny))
	return dist_field

static func _mark_path(grid: Array, path: Array) -> void:
	var radius = Constants.ROAD_WIDTH / 2.0
	var radius_sq = radius * radius
	var height = grid.size()
	var width = grid[0].size()
	for p in path:
		var cx = round(p.x)
		var cy = round(p.y)
		var r_int = int(radius) + 1
		for dx in range(-r_int, r_int + 1):
			for dy in range(-r_int, r_int + 1):
				if pow(dx, 2) + pow(dy, 2) <= radius_sq:
					var nx = int(cx + dx)
					var ny = int(cy + dy)
					if ny >= 0 and ny < height and nx >= 0 and nx < width:
						grid[ny][nx] = CellType.ROAD

static func is_buildable(grid: Array, gx: float, gy: float) -> bool:
	var ix = int(gx)
	var iy = int(gy)
	if iy < 0 or iy >= grid.size() or ix < 0 or ix >= grid[0].size(): return false
	return grid[iy][ix] == CellType.BUILDABLE

static func _catmull_rom_smooth(pts: Array, samples: int) -> Array:
	var n = pts.size()
	if n < 4: return pts
	var res = [pts[0]]
	for i in range(n - 1):
		var p1 = pts[i]; var p2 = pts[i+1]
		var p0 = pts[i-1] if i > 0 else p1 - (p2 - p1)
		var p3 = pts[i+2] if i < n - 2 else p2 + (p2 - p1)
		for s in range(1, samples + 1):
			var t = float(s) / samples
			var t2 = t * t; var t3 = t2 * t
			var f1 = -0.5*t3 + t2 - 0.5*t
			var f2 = 1.5*t3 - 2.5*t2 + 1.0
			var f3 = -1.5*t3 + 2.0*t2 + 0.5*t
			var f4 = 0.5*t3 - 0.5*t2
			res.append(p0*f1 + p1*f2 + p2*f3 + p3*f4)
	return res

static func _resample_path(pts: Array, spacing: float) -> Array:
	if pts.size() < 2: return pts
	var new_pts = [pts[0]]; var accum = 0.0
	for i in range(pts.size() - 1):
		var p1 = pts[i]; var p2 = pts[i+1]
		var d = p1.distance_to(p2)
		if d == 0: continue
		while accum + d >= spacing:
			var ratio = (spacing - accum) / d
			var np = p1.lerp(p2, ratio)
			new_pts.append(np); p1 = np; d = p1.distance_to(p2); accum = 0.0
		accum += d
	return new_pts
