extends Node2D

# EnemyRenderer.gd - Gestionează vizualizarea inamicilor cu interpolare pentru fluiditate.

class_name EnemyRenderer

const HP_BAR_MAX_WIDTH = 16.0
const HP_BAR_HEIGHT = 1.0
const HP_BAR_OFFSET_Y = 2.0

var enemy_nodes: Dictionary = {} # id -> Node2D (Container)
var target_states: Dictionary = {} # id -> Dictionary (Data de la server)

func _process(dt: float):
	# Interpolare vizuală pe client pentru mișcare fluidă la 60+ FPS
	for id in enemy_nodes.keys():
		if target_states.has(id):
			var container = enemy_nodes[id]
			var e = target_states[id]
			
			# Interpolare Poziție
			var target_pos = Vector2(e.x, e.y) * Constants.CELL_SIZE
			# Dacă distanța e prea mare (ex: teleport/spawn), sărim direct
			if container.position.distance_to(target_pos) > 100.0:
				container.position = target_pos
			else:
				container.position = container.position.lerp(target_pos, dt * 15.0)
			
			# Interpolare Rotație Sprite
			var sprite = container.get_node("Sprite")
			sprite.rotation = lerp_angle(sprite.rotation, e.angle, dt * 15.0)

func update_view(enemies_data: Array):
	var active_ids = []
	for e in enemies_data:
		active_ids.append(e.id)
		var container = _get_or_create_enemy_node(e)
		target_states[e.id] = e # Salvăm starea țintă pentru interpolare în _process
		
		# Update Bară de Viață (Starea curentă e suficient de rapidă)
		var hp_bar = container.get_node("HPBar")
		
		if hp_bar.has_node("BG"):
			hp_bar.get_node("BG").queue_free()
			
		var visual_diameter = Constants.TOWER_SIZE * GameConfig.GLOBAL.visual_scale_enemy * e.sprite_scale * Constants.CELL_SIZE
		hp_bar.position = Vector2(0, -(visual_diameter / 2.0) - HP_BAR_OFFSET_Y)
		
		var fill = hp_bar.get_node("Fill")
		fill.size.y = HP_BAR_HEIGHT
		
		var pct = clamp(e.hp / e.max_hp, 0.0, 1.0)
		var current_width = HP_BAR_MAX_WIDTH * pct
		fill.size.x = current_width
		fill.position.x = -current_width / 2.0
		
		if pct > 0.5:
			fill.color = Color.GREEN
		elif pct > 0.2:
			fill.color = Color.YELLOW
		else:
			fill.color = Color.RED

	# Cleanup inamici morți
	for id in enemy_nodes.keys():
		if not id in active_ids:
			enemy_nodes[id].queue_free()
			enemy_nodes.erase(id)
			target_states.erase(id)

func _get_or_create_enemy_node(e: Dictionary) -> Node2D:
	if enemy_nodes.has(e.id):
		return enemy_nodes[e.id]
		
	var container = Node2D.new()
	container.name = e.id
	# Poziție inițială pentru a evita lerp din (0,0)
	container.position = Vector2(e.x, e.y) * Constants.CELL_SIZE
	
	var sprite = Sprite2D.new()
	sprite.name = "Sprite"
	var tex_path = "res://assets/sprites/enemy_" + e.type + ".png"
	var texture: Texture2D
	if FileAccess.file_exists(tex_path):
		texture = load(tex_path)
	else:
		texture = load("res://icon.svg")
	sprite.texture = texture
	sprite.rotation = e.angle
	
	var visual_diameter = Constants.TOWER_SIZE * GameConfig.GLOBAL.visual_scale_enemy * e.sprite_scale * Constants.CELL_SIZE
	var tex_size = texture.get_size()
	if tex_size.x > 0:
		var s = visual_diameter / tex_size.x
		sprite.scale = Vector2(s, s)
	
	container.add_child(sprite)
	
	var hp_container = Node2D.new()
	hp_container.name = "HPBar"
	hp_container.z_index = 100
	hp_container.position = Vector2(0, -(visual_diameter / 2.0) - HP_BAR_OFFSET_Y)
	
	var fill = ColorRect.new()
	fill.name = "Fill"
	fill.size = Vector2(HP_BAR_MAX_WIDTH, HP_BAR_HEIGHT)
	fill.position = Vector2(-HP_BAR_MAX_WIDTH / 2.0, 0)
	fill.color = Color.GREEN
	hp_container.add_child(fill)
	
	container.add_child(hp_container)
	
	if e.get("is_airborne", false):
		container.z_index = 30
	else:
		container.z_index = 0
	
	add_child(container)
	enemy_nodes[e.id] = container
	return container
