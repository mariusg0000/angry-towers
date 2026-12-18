extends Node

# BiomeManager.gd - Date procedurale pentru biomi (culori și proprietăți)

const BIOMES = {
	"temperate": {
		"terrain_low": Color8(12, 38, 12),
		"terrain_high": Color8(50, 95, 40),
		"dirt": Color8(65, 50, 30),
		"road_main": Color8(120, 110, 100),
		"road_border": Color8(40, 38, 36),
		"vignette_alpha": 0.3
	},
	"desert": {
		"terrain_low": Color8(180, 155, 100),
		"terrain_high": Color8(235, 215, 165),
		"dirt": Color8(160, 130, 80),
		"road_main": Color8(170, 145, 100),
		"road_border": Color8(100, 80, 50),
		"vignette_alpha": 0.4
	},
	"arctic": {
		"terrain_low": Color8(200, 220, 240),
		"terrain_high": Color8(255, 255, 255),
		"dirt": Color8(180, 200, 220),
		"road_main": Color8(180, 195, 210),
		"road_border": Color8(100, 120, 150),
		"vignette_alpha": 0.4
	},
	"tropical": {
		"terrain_low": Color8(5, 30, 5),
		"terrain_high": Color8(50, 130, 40),
		"dirt": Color8(80, 45, 20),
		"road_main": Color8(100, 70, 40),
		"road_border": Color8(30, 20, 10),
		"vignette_alpha": 0.45
	},
	"savanna": {
		"terrain_low": Color8(120, 110, 50),
		"terrain_high": Color8(230, 215, 135),
		"dirt": Color8(120, 70, 40),
		"road_main": Color8(140, 110, 70),
		"road_border": Color8(80, 50, 30),
		"vignette_alpha": 0.25
	},
	"volcanic": {
		"terrain_low": Color8(20, 20, 20),
		"terrain_high": Color8(100, 100, 100),
		"dirt": Color8(60, 20, 10),
		"road_main": Color8(50, 50, 55),
		"road_border": Color8(10, 10, 10),
		"vignette_alpha": 0.5
	},
	"swamp": {
		"terrain_low": Color8(15, 35, 30),
		"terrain_high": Color8(85, 125, 115),
		"dirt": Color8(50, 40, 20),
		"road_main": Color8(70, 80, 60),
		"road_border": Color8(20, 25, 20),
		"vignette_alpha": 0.4
	},
	"alpine": {
		"terrain_low": Color8(40, 60, 40),
		"terrain_high": Color8(180, 190, 200),
		"dirt": Color8(70, 60, 50),
		"road_main": Color8(110, 100, 95),
		"road_border": Color8(45, 45, 45),
		"vignette_alpha": 0.35
	}
}

static func get_biome_data(name: String) -> Dictionary:
	if BIOMES.has(name):
		return BIOMES[name]
	return BIOMES["temperate"]
