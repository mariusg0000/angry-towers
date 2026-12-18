extends Node2D

# MapEngine.gd - Nodul principal care coordonează generarea și randarea hărții.

class_name MapEngine

signal map_ready(map_data: Dictionary)

var map_data: Dictionary
var background: MapBackground
var roads: MapRoad
var debug_layer: Node2D

func _ready():
	pass

func generate_and_display(seed_val: int = -1, difficulty: String = "normal"):
	# 1. Generare Matematică
	map_data = MapGenerator.generate_map(seed_val, difficulty)
	
	# 2. Curățare (dacă există deja o hartă)
	for child in get_children():
		child.queue_free()
		
	# 3. Adăugare Fundal (Shader)
	background = MapBackground.new()
	add_child(background)
	background.setup(map_data)
	
	# 4. Adăugare Drumuri (Line2D)
	roads = MapRoad.new()
	add_child(roads)
	roads.setup(map_data)
	
	# 5. Debug Layer
	debug_layer = Node2D.new()
	add_child(debug_layer)
	
	emit_signal("map_ready", map_data)

func show_debug_grid(enabled: bool):
	if not debug_layer: return
	
	for child in debug_layer.get_children():
		child.queue_free()
		
	if enabled:
		for y in range(map_data.grid.size()):
			for x in range(map_data.grid[0].size()):
				if map_data.grid[y][x] != 0: # Road or Gap
					var color = Color.WHITE if map_data.grid[y][x] == 1 else Color.BLACK
					var rect = ColorRect.new()
					rect.color = color
					rect.color.a = 0.2
					rect.size = Vector2(Constants.CELL_SIZE, Constants.CELL_SIZE)
					rect.position = Vector2(x * Constants.CELL_SIZE, y * Constants.CELL_SIZE)
					debug_layer.add_child(rect)
	
func is_buildable(gx: float, gy: float) -> bool:
	return MapGenerator.is_buildable(map_data.grid, gx, gy)
