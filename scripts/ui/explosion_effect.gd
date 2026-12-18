extends Node2D

"""
Filename: scripts/ui/explosion_effect.gd
Purpose: Animated explosion using a 4x2 spritesheet.
Context: UI / FX
Changelog:
- 2026-04-08: Rewritten to use explosion.png spritesheet (4 columns, 2 rows).
- 2026-04-10: Randomized explosion variants (01-04) and rotation.
"""

var sprite: Sprite2D
var timer: float = 0.0
var duration: float = 0.5 # Total animation time
var frames_count: int = 8
var columns: int = 4
var rows: int = 2

func init_explosion(p_pos: Vector2, p_scale: float = 1.0, p_texture_path: String = ""):
	position = p_pos * Constants.CELL_SIZE
	rotation = randf() * TAU # Random rotation for variety
	
	sprite = Sprite2D.new()
	var tex_path: String
	if p_texture_path != "":
		# WHAT: Single-image explosion (e.g. ice). No spritesheet slicing.
		tex_path = p_texture_path
		sprite.hframes = 1
		sprite.vframes = 1
		frames_count = 1
	else:
		var variant = str(randi_range(1, 4)).pad_zeros(2)
		tex_path = "res://assets/sprites/explosion_" + variant + ".png"
		sprite.hframes = columns
		sprite.vframes = rows
	var tex = load(tex_path)
	
	sprite.texture = tex
	
	# Scale relative to TOWER_SIZE * CELL_SIZE (which is our 1.0 reference)
	var base_size = Constants.TOWER_SIZE * Constants.CELL_SIZE
	var target_size = base_size * p_scale * 1.5
	var tex_size = tex.get_size() / Vector2(sprite.hframes, sprite.vframes)
	if tex_size.x > 0:
		var s = target_size / tex_size.x
		sprite.scale = Vector2(s, s)
	
	add_child(sprite)

func _process(delta: float):
	timer += delta
	if timer >= duration:
		queue_free()
		return
	
	# Calculate current frame
	var frame_idx = int((timer / duration) * frames_count)
	if frame_idx < frames_count:
		sprite.frame = frame_idx
	
	# Subtile fade out at the end
	if timer > duration * 0.7:
		sprite.modulate.a = 1.0 - ((timer - duration * 0.7) / (duration * 0.3))
