extends Node2D

# MapRoad.gd - Randează drumurile folosind Line2D cu efect de bordură și culori biome.

class_name MapRoad

func setup(map_data: Dictionary):
	var biome = BiomeManager.get_biome_data(map_data.biome)
	
	# Randăm drumul principal folosind singurul lane (index 0)
	_draw_road(map_data.lane_paths[0], biome)

func _draw_road(path: Array, biome: Dictionary):
	if path.size() < 2: return
	
	var road_width_px = Constants.ROAD_WIDTH * Constants.CELL_SIZE
	
	# 1. Bordura (mai lată)
	var border = Line2D.new()
	border.width = road_width_px + 4.0
	border.default_color = biome.road_border
	border.joint_mode = Line2D.LINE_JOINT_ROUND
	border.begin_cap_mode = Line2D.LINE_CAP_ROUND
	border.end_cap_mode = Line2D.LINE_CAP_ROUND
	border.antialiased = true
	
	# 2. Drumul Principal
	var main = Line2D.new()
	main.width = road_width_px
	main.default_color = biome.road_main
	main.joint_mode = Line2D.LINE_JOINT_ROUND
	main.begin_cap_mode = Line2D.LINE_CAP_ROUND
	main.end_cap_mode = Line2D.LINE_CAP_ROUND
	main.antialiased = true
	
	for p in path:
		var px = p * Constants.CELL_SIZE
		border.add_point(px)
		main.add_point(px)
		
	add_child(border)
	add_child(main)
