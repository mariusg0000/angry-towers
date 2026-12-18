extends ColorRect

# MapBackground.gd - Gestionează randarea fundalului procedural și a tranzițiilor.

class_name MapBackground

func setup(map_data: Dictionary):
	var width = map_data.grid[0].size()
	var height = map_data.grid.size()
	
	# 1. Creare textură pentru Distance Field
	var img = Image.create(width, height, false, Image.FORMAT_R8)
	for y in range(height):
		for x in range(width):
			var d = map_data.dist_field[y][x]
			# Normalizăm distanța pentru R8 (0-255). 
			# În shader vom înmulți cu 255 pentru a reveni la unități logice.
			var val = clamp(d / 255.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(val, 0, 0, 1.0))
			
	var tex = ImageTexture.create_from_image(img)
	
	# 2. Configurare Material Shader
	if not material:
		material = ShaderMaterial.new()
		material.shader = load("res://scenes/ui/shaders/background.gdshader")
		
	var biome = BiomeManager.get_biome_data(map_data.biome)
	
	material.set_shader_parameter("u_seed", float(map_data.seed))
	material.set_shader_parameter("u_dist_field", tex)
	material.set_shader_parameter("u_color_low", biome.terrain_low)
	material.set_shader_parameter("u_color_high", biome.terrain_high)
	material.set_shader_parameter("u_color_dirt", biome.dirt)
	material.set_shader_parameter("u_vignette_alpha", biome.vignette_alpha)
	
	# 3. Ajustare dimensiune vizuală
	custom_minimum_size = Vector2(width * Constants.CELL_SIZE, height * Constants.CELL_SIZE)
	size = custom_minimum_size
