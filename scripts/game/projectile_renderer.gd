extends Node2D

"""
Filename: scripts/game/projectile_renderer.gd
Purpose: Visual representation of projectiles with interpolation for smooth motion.
Context: Game / Rendering
Changelog:
- 2026-04-05: Initial implementation.
- 2026-04-08: Added procedural high-fidelity visuals.
- 2026-04-08: Added interpolation for 60+ FPS fluid motion.
"""

class_name ProjectileRenderer

var projectile_nodes: Dictionary = {} # id -> Node2D
var target_states: Dictionary = {} # id -> Dictionary (Server data)
var transient_effects: Array = []

var enemies_cache = []
var towers_cache = []
var _bombers: Array = [] # [{node, bezier (px), duration, timer}] visual-only flybys
var _bomber_seq: int = 0

func _init():
	z_index = 10 # Peste inamici terestri, sub turnuri

func _process(dt: float):
	_update_bombers(dt)
	# Interpolare vizuală pentru proiectile
	for id in projectile_nodes.keys():
		if target_states.has(id):
			var node = projectile_nodes[id]
			var p = target_states[id]
			
			var target_pos = Vector2(p.x, p.y) * Constants.CELL_SIZE
			# Proiectilele sunt foarte rapide, folosim un lerp factor mare (ex: 25.0)
			# sau teleportare dacă distanța e prea mare
			if node.position.distance_to(target_pos) > 100.0:
				node.position = target_pos
			else:
				node.position = node.position.lerp(target_pos, dt * 25.0)
			
			# Rotația (nu necesită lerp_angle de obicei pentru proiectile liniare, dar e mai sigur)
			node.rotation = lerp_angle(node.rotation, p.angle, dt * 25.0)

func update_view(projectiles_data: Array, towers_data: Array, enemies_data: Array, effects_data: Array):
	var active_ids = []
	for p in projectiles_data:
		active_ids.append(p.id)
		var node = _get_or_create_projectile_node(p)
		target_states[p.id] = p
		
		# Specialized Piercer Visual (Flicker/Glow) - stays real-time
		if p.type == "piercer":
			var glow = node.get_node_or_null("Sprite/Glow") # Safe check
			if not glow: glow = node.get_node_or_null("Glow")
			if glow:
				var flicker = randf_range(0.85, 1.15)
				glow.scale = Vector2(flicker, flicker)

	# Cleanup Projectiles
	for id in projectile_nodes.keys():
		if not id in active_ids:
			projectile_nodes[id].queue_free()
			projectile_nodes.erase(id)
			target_states.erase(id)
			
	# Update Laser Beams
	self.enemies_cache = enemies_data
	self.towers_cache = towers_data
	queue_redraw()
	
	# Process Effects
	for eff in effects_data:
		_spawn_transient_effect(eff)

func _draw():
	# Laser Beams
	for t in towers_cache:
		if t.type == "laser" and t.target_id != "":
			if t.get("is_firing", false):
				var target = _find_enemy(t.target_id)
				if target:
					var p1 = Vector2(t.x, t.y) * Constants.CELL_SIZE
					var p2 = Vector2(target.x, target.y) * Constants.CELL_SIZE
					draw_line(p1, p2, Color(1.0, 0.1, 0.1), 3.0)
					draw_line(p1, p2, Color(1.0, 0.8, 0.8), 1.0)

func _find_enemy(id: String):
	for e in enemies_cache:
		if e.id == id: return e
	return null

# WHAT: Visual-only bomber flyby along a quadratic Bezier; no damage logic here.
# HOW: Quadratic Bezier per effect duration, oriented to tangent, freed at end.
func _bezier_point(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return u * u * p0 + 2.0 * u * t * p1 + t * t * p2

func _bezier_tangent(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	return 2.0 * (1.0 - t) * (p1 - p0) + 2.0 * t * (p2 - p1)

func _update_bombers(dt: float):
	for i in range(_bombers.size() - 1, -1, -1):
		var b: Dictionary = _bombers[i]
		var node: Node2D = b.get("node")
		if not is_instance_valid(node):
			_bombers.remove_at(i)
			continue
		var dur := float(b.get("duration", 2.5))
		var timer := float(b.get("timer", 0.0)) + dt
		b["timer"] = timer
		_bombers[i] = b
		var bez: Array = b.get("bezier", [])
		if bez.size() < 3:
			node.queue_free()
			_bombers.remove_at(i)
			continue
		var t := 1.0 if dur <= 0.0 else clampf(timer / dur, 0.0, 1.0)
		var p0: Vector2 = bez[0]
		var p1: Vector2 = bez[1]
		var p2: Vector2 = bez[2]
		node.position = _bezier_point(p0, p1, p2, t)
		var tangent := _bezier_tangent(p0, p1, p2, t)
		if tangent.length() > 0.0001:
			node.rotation = tangent.angle()
		node.set_meta("flyby_t", t)
		if timer >= dur:
			node.queue_free()
			_bombers.remove_at(i)

func _spawn_bomber(eff: Dictionary):
	var bez_raw = eff.get("bezier", [])
	if not (bez_raw is Array) or bez_raw.size() < 3:
		return
	var bez: Array = []
	for pt in bez_raw:
		if pt is Vector2:
			bez.append(pt * Constants.CELL_SIZE)
		elif pt is Array and pt.size() >= 2:
			bez.append(Vector2(float(pt[0]), float(pt[1])) * Constants.CELL_SIZE)
		else:
			return
	if bez.size() < 3:
		return
	var dur := maxf(float(eff.get("duration", 2.5)), 0.01)
	var node := Node2D.new()
	_bomber_seq += 1
	node.name = "BomberFlyby_%d" % _bomber_seq
	node.z_index = 20
	var sprite := Sprite2D.new()
	sprite.name = "Sprite"
	var tex = load("res://assets/sprites/enemy_plane.png")
	sprite.texture = tex
	if tex != null and tex.get_size().x > 0.0:
		var plane_cfg: Dictionary = GameConfig.ENEMIES.get("plane", {})
		var enemy_diameter: float = Constants.TOWER_SIZE * float(GameConfig.GLOBAL.get("visual_scale_enemy", 0.9)) * float(plane_cfg.get("sprite_scale", 1.0)) * Constants.CELL_SIZE
		var s: float = enemy_diameter * 3.0 / float(tex.get_size().x)
		sprite.scale = Vector2(s, s)
	node.add_child(sprite)
	var p0: Vector2 = bez[0]
	var p1: Vector2 = bez[1]
	var p2: Vector2 = bez[2]
	node.position = _bezier_point(p0, p1, p2, 0.0)
	var tangent := _bezier_tangent(p0, p1, p2, 0.0)
	if tangent.length() > 0.0001:
		node.rotation = tangent.angle()
	node.set_meta("flyby_t", 0.0)
	node.set_meta("duration", dur)
	add_child(node)
	_bombers.append({"node": node, "bezier": bez, "duration": dur, "timer": 0.0})

func _spawn_transient_effect(eff: Dictionary):
	if eff.type == "airstrike_launch" or eff.type == "icestrike_launch":
		_spawn_bomber(eff)
	elif eff.type == "enemy_laser":
		var beam = Node2D.new()
		beam.script = load("res://scripts/ui/beam_effect.gd")
		beam.init_beam(Vector2(eff.tx, eff.ty), Vector2(eff.ex, eff.ey))
		add_child(beam)
	elif eff.type == "tesla_bolt":
		var bolt = Node2D.new()
		bolt.script = load("res://scripts/ui/tesla_bolt.gd")
		bolt.init_bolt(Vector2(eff.tx, eff.ty), Vector2(eff.ex, eff.ey))
		add_child(bolt)
	elif eff.type == "explosion" or eff.type == "ice_explosion":
		var exp = Node2D.new()
		exp.script = load("res://scripts/ui/explosion_effect.gd")
		var sc = eff.get("scale", 1.0)
		if not eff.has("scale") and eff.has("radius"):
			sc = eff.radius / 8.0 # Rough conversion if old format persists
		if eff.type == "ice_explosion":
			exp.init_explosion(Vector2(eff.x, eff.y), sc, "res://assets/sprites/ice_explosion.png")
		else:
			exp.init_explosion(Vector2(eff.x, eff.y), sc)
		add_child(exp)
	elif eff.type == "sparks" or eff.type.begins_with("sparks_") or eff.type == "heavy_impact":
		var spk = Node2D.new()
		spk.script = load("res://scripts/ui/spark_effect.gd")
		spk.init_effect(Vector2(eff.x, eff.y) * Constants.CELL_SIZE, Vector2(eff.vx, eff.vy), eff.type)
		add_child(spk)

func _get_or_create_projectile_node(p: Dictionary) -> Node2D:
	if projectile_nodes.has(p.id):
		return projectile_nodes[p.id]

	var node = Node2D.new()
	node.name = "P_" + p.id
	# Set initial pos
	node.position = Vector2(p.x, p.y) * Constants.CELL_SIZE
	node.rotation = p.angle
	
	var sprite = Sprite2D.new()
	sprite.name = "Sprite"
	var tex_path = "res://assets/sprites/proj_" + p.type + ".png"
	
	if FileAccess.file_exists(tex_path):
		sprite.texture = load(tex_path)
		var target_width = 8.0
		if p.type == "mortar": target_width = 16.0
		elif p.type == "sniper": target_width = 20.0
		var s = target_width / sprite.texture.get_size().x
		sprite.scale = Vector2(s, s)
		node.add_child(sprite)
	else:
		var container = Node2D.new()
		node.add_child(container)
		match p.type:
			"piercer":
				var c1 = load("res://scripts/ui/draw_circle.gd").new()
				c1.radius = 4.5; c1.color = Color(0.7, 0.2, 0.0, 0.4); container.add_child(c1)
				var c2 = load("res://scripts/ui/draw_circle.gd").new()
				c2.radius = 2.5; c2.color = Color(1.0, 0.5, 0.0, 0.8); container.add_child(c2)
				var c3 = load("res://scripts/ui/draw_circle.gd").new()
				c3.radius = 1.0; c3.color = Color(1.0, 0.9, 0.5, 1.0); container.add_child(c3)
			"mortar":
				var out = load("res://scripts/ui/draw_circle.gd").new()
				out.radius = 3.5; out.color = Color(0.15, 0.15, 0.15); container.add_child(out)
				var core = load("res://scripts/ui/draw_circle.gd").new()
				core.radius = 2.0; core.color = Color(0.3, 0.3, 0.3); container.add_child(core)
				var fuse = load("res://scripts/ui/draw_circle.gd").new()
				fuse.radius = 1.0; fuse.color = Color(1.0, 0.2, 0.0); fuse.position = Vector2(1, -1); container.add_child(fuse)
			"sniper":
				var line = Line2D.new()
				line.points = [Vector2(-10, 0), Vector2(2, 0)]
				line.width = 1.5; line.default_color = Color(0.8, 0.4, 0.1, 0.6); container.add_child(line)
				var core = load("res://scripts/ui/draw_circle.gd").new()
				core.radius = 1.2; core.color = Color(0.9, 0.8, 0.6); container.add_child(core)
			"slow":
				var out = load("res://scripts/ui/draw_circle.gd").new()
				out.radius = 2.2; out.color = Color(0.5, 0.8, 1.0, 0.5); container.add_child(out)
				var core = load("res://scripts/ui/draw_circle.gd").new()
				core.radius = 1.5; core.color = Color.WHITE; container.add_child(core)
			"enemy_shell", "boss_shell":
				var is_boss: bool = p.type == "boss_shell"
				var trail = Line2D.new()
				trail.points = [Vector2(-8, 0), Vector2(0, 0)]
				trail.width = 1.5; trail.default_color = Color(1.0, 0.5, 0.1, 0.5); container.add_child(trail)
				var shell = load("res://scripts/ui/draw_circle.gd").new()
				shell.radius = 4.5 if is_boss else 3.0; shell.color = Color(0.1, 0.1, 0.1); container.add_child(shell)
				var shell_core = load("res://scripts/ui/draw_circle.gd").new()
				shell_core.radius = 2.4 if is_boss else 1.6; shell_core.color = Color(1.0, 0.5, 0.1); container.add_child(shell_core)
			"rapid":
				var outline = Line2D.new()
				outline.points = [Vector2(-6, 0), Vector2(2, 0)]
				outline.width = 2.5; outline.default_color = Color(0.1, 0.1, 0.0, 0.8); container.add_child(outline)
				var core = Line2D.new()
				core.points = [Vector2(-5, 0), Vector2(1, 0)]
				core.width = 1.2; core.default_color = Color.YELLOW; container.add_child(core)
			_:
				var col = Color(0.7, 0.6, 0.3)
				var trail = Line2D.new()
				trail.points = [Vector2(-4, 0), Vector2(0, 0)]
				trail.width = 1.2; trail.default_color = Color(col.r, col.g, col.b, 0.4); container.add_child(trail)
				var out = load("res://scripts/ui/draw_circle.gd").new()
				out.radius = 1.8; out.color = Color(0.1, 0.1, 0.1, 0.7); container.add_child(out)
				var core = load("res://scripts/ui/draw_circle.gd").new()
				core.radius = 1.2; core.color = col; container.add_child(core)

	add_child(node)
	projectile_nodes[p.id] = node
	return node
