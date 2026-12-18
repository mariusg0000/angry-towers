extends Node2D

"""
Filename: scripts/game/tower_renderer.gd
Purpose: Visual representation of towers with dynamic, centered health bars.
Context: Game / Rendering
Changelog:
- 2026-04-05: Initial implementation.
- 2026-04-05: Added dynamic scaling and coloring for health bars.
- 2026-04-05: Removed background, fixed z-index, centered relative to sprite.
- 2026-04-08: Added client-side interpolation for smooth rotation and movement.
"""

class_name TowerRenderer

const HP_BAR_WIDTH = 16.0
const HP_BAR_HEIGHT = 4.0
const HP_BAR_EDGE_DISTANCE = 30.0
const LEVEL_PIP_SIZE = 5.0
const LEVEL_PIP_STEP = 4.0
const LEVEL_PIP_OFFSET_Y = 30.0
const LEVEL_PIP_FILL = Color("#6fd3e7")

var tower_nodes: Dictionary = {} # id -> Node2D
var target_states: Dictionary = {} # id -> Dictionary (target data from server)

func _process(dt: float):
	# Interpolare vizuală pe client pentru o experiență fluidă
	for id in tower_nodes.keys():
		if target_states.has(id):
			var container = tower_nodes[id]
			var t = target_states[id]
			
			# Interpolare Poziție (lerp)
			var target_pos = Vector2(t.x, t.y) * Constants.CELL_SIZE
			if container.position.distance_to(target_pos) > 50.0:
				container.position = target_pos # Teleport if too far
			else:
				container.position = container.position.lerp(target_pos, dt * 15.0)
			
			# Interpolare Rotație (lerp_angle gestionează trecerea peste 360/0 grade)
			var sprite = container.get_node("Sprite")
			sprite.rotation = lerp_angle(sprite.rotation, t.angle, dt * 15.0)

func update_view(towers_data: Array):
	var active_ids = []
	for t in towers_data:
		active_ids.append(t.id)
		var container = _get_or_create_tower_node(t)
		target_states[t.id] = t

		# HP bar: 16x4 outlined box centered on the tower, bottom edge 30 px above center (y -34..-30);
		# interior fill is 2 px tall, anchored at the left interior edge, width pct * 14, rest transparent.
		var hp_bar = container.get_node("HPBar")
		if hp_bar.has_node("BG"):
			hp_bar.get_node("BG").queue_free()
		hp_bar.position = Vector2(-HP_BAR_WIDTH / 2.0, -(HP_BAR_EDGE_DISTANCE + HP_BAR_HEIGHT))

		var fill = hp_bar.get_node("Fill")
		var pct = clamp(t.hp / t.max_hp, 0.0, 1.0)
		fill.size = Vector2(pct * (HP_BAR_WIDTH - 2.0), HP_BAR_HEIGHT - 2.0)
		fill.position = Vector2(1, 1)
		
		# Level pips: always 3 outlined squares; squares below the level are blue-filled, centered under the sprite.
		var level_pips = container.get_node("LevelPips")
		var level = int(t.get("level", 1))
		level_pips.visible = true
		var row_width = LEVEL_PIP_SIZE + LEVEL_PIP_STEP * 2.0
		level_pips.position = Vector2(-row_width / 2.0, LEVEL_PIP_OFFSET_Y)
		for i in range(3):
			var pip = level_pips.get_node("Pip%d" % (i + 1))
			pip.visible = true
			pip.position = Vector2(i * LEVEL_PIP_STEP, 0)
			pip.get_node("Fill").visible = i < level

		# Color selection
		if pct > 0.5:
			fill.color = Color.GREEN
		elif pct > 0.2:
			fill.color = Color.YELLOW
		else:
			fill.color = Color.RED

	# Cleanup turnuri distruse/vândute
	for id in tower_nodes.keys():
		if not id in active_ids:
			tower_nodes[id].queue_free()
			tower_nodes.erase(id)
			target_states.erase(id)

func _get_or_create_tower_node(t: Dictionary) -> Node2D:
	if tower_nodes.has(t.id):
		return tower_nodes[t.id]

	var container = Node2D.new()
	container.name = t.id
	# Set initial position to avoid lerp from (0,0)
	container.position = Vector2(t.x, t.y) * Constants.CELL_SIZE

	var sprite = Sprite2D.new()
	sprite.name = "Sprite"
	var tex_path = "res://assets/sprites/tower_" + t.type + ".png"
	var texture: Texture2D
	if FileAccess.file_exists(tex_path):
		texture = load(tex_path)
	else:
		texture = load("res://icon.svg")
	sprite.texture = texture
	sprite.rotation = t.angle # Set initial rotation

	# Scalare vizuală
	var visual_size = Constants.TOWER_SIZE * Constants.CELL_SIZE * GameConfig.GLOBAL.visual_scale_tower
	var tex_size = texture.get_size()
	if tex_size.x > 0:
		var s = visual_size / tex_size.x
		sprite.scale = Vector2(s, s)

	container.add_child(sprite)

	# HP bar (container separat, sa nu fie afectata de rotatia sprite-ului): 16x4 box, 1 px black edge-strip
	# outline with transparent middle; Fill inset 1 px, 2 px tall, anchored at the left interior edge.
	var hp_container = Node2D.new()
	hp_container.name = "HPBar"
	hp_container.z_index = 100 # Forțează randarea deasupra tuturor elementelor
	hp_container.position = Vector2(-HP_BAR_WIDTH / 2.0, -(HP_BAR_EDGE_DISTANCE + HP_BAR_HEIGHT))
	for edge in [["Top", Vector2(0, 0), Vector2(HP_BAR_WIDTH, 1)], ["Bottom", Vector2(0, HP_BAR_HEIGHT - 1.0), Vector2(HP_BAR_WIDTH, 1)], ["Left", Vector2(0, 1), Vector2(1, HP_BAR_HEIGHT - 2.0)], ["Right", Vector2(HP_BAR_WIDTH - 1.0, 1), Vector2(1, HP_BAR_HEIGHT - 2.0)]]:
		var strip = ColorRect.new()
		strip.name = edge[0]
		strip.position = edge[1]
		strip.size = edge[2]
		strip.color = Color.BLACK
		hp_container.add_child(strip)
	var fill = ColorRect.new()
	fill.name = "Fill"
	fill.size = Vector2(HP_BAR_WIDTH - 2.0, HP_BAR_HEIGHT - 2.0)
	fill.position = Vector2(1, 1)
	fill.color = Color.GREEN
	hp_container.add_child(fill)

	container.add_child(hp_container)

	# Level pips under the sprite, created once with the tower node and updated in update_view.
	# Each pip: transparent 5x5 square whose 1 px black outline is four edge strips (middle stays transparent,
	# terrain shows through); a blue 3x3 Fill inset 1 px marks filled squares. Neighbors step 4 px (shared outline).
	var level_pips = Node2D.new()
	level_pips.name = "LevelPips"
	level_pips.z_index = 100
	level_pips.position = Vector2(-(LEVEL_PIP_SIZE + LEVEL_PIP_STEP * 2.0) / 2.0, LEVEL_PIP_OFFSET_Y)
	for i in range(3):
		var pip = ColorRect.new()
		pip.name = "Pip%d" % (i + 1)
		pip.size = Vector2(LEVEL_PIP_SIZE, LEVEL_PIP_SIZE)
		pip.position = Vector2(i * LEVEL_PIP_STEP, 0)
		pip.color = Color(0, 0, 0, 0)
		for edge in [["Top", Vector2(0, 0), Vector2(LEVEL_PIP_SIZE, 1)], ["Bottom", Vector2(0, LEVEL_PIP_SIZE - 1.0), Vector2(LEVEL_PIP_SIZE, 1)], ["Left", Vector2(0, 1), Vector2(1, LEVEL_PIP_SIZE - 2.0)], ["Right", Vector2(LEVEL_PIP_SIZE - 1.0, 1), Vector2(1, LEVEL_PIP_SIZE - 2.0)]]:
			var strip = ColorRect.new()
			strip.name = edge[0]
			strip.position = edge[1]
			strip.size = edge[2]
			strip.color = Color.BLACK
			pip.add_child(strip)
		var pip_fill = ColorRect.new()
		pip_fill.name = "Fill"
		pip_fill.size = Vector2(LEVEL_PIP_SIZE - 2.0, LEVEL_PIP_SIZE - 2.0)
		pip_fill.position = Vector2(1, 1)
		pip_fill.color = LEVEL_PIP_FILL
		pip.add_child(pip_fill)
		level_pips.add_child(pip)
	container.add_child(level_pips)
	
	container.z_index = 20 # Deasupra inamicilor terestri si proiectilelor

	add_child(container)
	tower_nodes[t.id] = container
	return container
