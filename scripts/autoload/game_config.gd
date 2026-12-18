extends Node

"""
Filename: scripts/autoload/game_config.gd
Purpose: Single Source of Truth for game balance, economy, and scaling.
Context: Global Autoload (Configuration)
Changelog:
- 2026-04-05: Added methodical documentation for balance parameters.
- 2026-04-05: Synchronized with Python prototype logic.
"""

const GLOBAL = {
	# --- Economie de bază ---
	# starting_gold: Aurul inițial per jucător.
	"starting_gold": 200,
	# starting_lives: Viețile comune ale bazei (Shared Core).
	"starting_lives": 20,
	# passive_gold_per_sec: Câți bani primește jucătorul automat în timp.
	"passive_gold_per_sec": 3,
	"max_towers_per_player": 20,

	# --- Scalarea Dificultății (Soft Cap Logic) ---
	# enemy_hp_multiplier: Factor global de viață la Valul 1.
	"enemy_hp_multiplier": 1.0,
	# enemy_speed_multiplier: Factor global de viteză.
	"enemy_speed_multiplier": 2.5,
	
	# enemy_hp_scale_per_wave: Creșterea procentuală a HP-ului la fiecare val nou.
	# - Mărire (ex: 0.15): Inamicii devin imposibil de omorât foarte repede.
	# - Micșorare (ex: 0.02): Jocul devine prea ușor și durează prea mult.
	"enemy_hp_scale_per_wave": 0.06,
	
	# enemy_speed_scale_per_wave: Creșterea vitezei inamicilor la fiecare val.
	"enemy_speed_scale_per_wave": 0.02,
	
	# enemy_speed_variance: Variație mică de viteză per inamic (+/- 2%) pentru a evita suprapunerea perfectă.
	"enemy_speed_variance": 0.2,

	# --- Varianță și RNG ---
	# wave_count_variance: Abaterea numărului de inamici dintr-un val (+/- 25%).
	"wave_count_variance": 0.25,
	# wave_interval_variance: Varianța timpului dintre spawn-uri individuale.
	"wave_interval_variance": 0.20,

	# --- Timpi de așteptare ---
	"intra_wave_delay": 5.0,      # Secunde între valuri în aceeași etapă.
	"stage_transition_time": 5.0, # Secunde între etape (schimbare de hartă).

	# --- Scalare Vizuală (Nu afectează coliziunea) ---
	# visual_scale_enemy: Multiplicator mărime sprite inamic.
	"visual_scale_enemy": 0.9,
	# visual_scale_tower: Multiplicator mărime sprite turn.
	"visual_scale_tower": 1,
	
	# --- Map Difficulty ---
	# map_difficulty: Guaranteed main-lane length interval and minimum corner count per difficulty.
	"map_difficulty": {
		"easy": {"min_length": 460.0, "max_length": 560.0, "min_corners": 7},
		"normal": {"min_length": 340.0, "max_length": 440.0, "min_corners": 5},
		"hard": {"min_length": 260.0, "max_length": 340.0, "min_corners": 2}
	},

	# --- Tactical Strikes ---
	"airstrike": {
		"cost": 250,
		"cooldown": 60.0,
		"damage": 100,
		"range": 6.0, # Raza de explozie în unități logice
		"max_cells": 60,
		"flyby_duration": 2.5,
		"explosion_duration": 2.0
	},
	"icestrike": {
		"cost": 150,
		"cooldown": 45.0,
		"damage": 30,
		"slow_duration": 5.0,
		"slow_factor": 0.35,
		"range": 6.0,
		"max_cells": 60,
		"flyby_duration": 2.5,
		"explosion_duration": 2.0
	}
}

const TOWERS = {
	"basic":  {"name": "Basic",  "cost": 50,  "range": 18.0, "rps": 1.0, "damage": 18,  "rotation_speed": 10.0, "hit_effect": "sparks_gold", "upgrades": [{"damage_mult": 1.55, "range_mult": 1.15, "rps_mult": 1.25, "cost_mult": 1.2}, {"damage_mult": 2.5, "range_mult": 1.30, "rps_mult": 1.50, "cost_mult": 1.8}]},
	"sniper": {"name": "Sniper", "cost": 150, "range": 48.0, "rps": 0.4, "damage": 110, "rotation_speed": 4.0,  "hit_effect": "sparks_orange", "upgrades": [{"damage_mult": 1.8, "range_mult": 1.1, "rps_mult": 1.25, "cost_mult": 1.2}, {"damage_mult": 3.45, "range_mult": 1.2, "rps_mult": 1.50, "cost_mult": 1.8}]},
	"piercer":{"name": "Piercer", "cost": 150, "range": 18.0, "rps": 0.7, "damage": 250, "rotation_speed": 6.0,  "hit_effect": "sparks_ember", "upgrades": [{"damage_mult": 1.83, "range_mult": 1.15, "rps_mult": 1.28, "cost_mult": 1.2}, {"damage_mult": 3.33, "range_mult": 1.30, "rps_mult": 1.56, "cost_mult": 1.8}]},
	"slow":   {"name": "Ice",    "cost": 110, "range": 20.0, "rps": 0.9, "damage": 6,   "rotation_speed": 8.0,  "slow_factor": 0.4, "slow_duration": 2.5,  "hit_effect": "sparks_cyan", "upgrades": [{"damage_mult": 1.5, "range_mult": 1.5, "rps_mult": 1.3, "cost_mult": 1.2}, {"damage_mult": 2.0, "range_mult": 2.1, "rps_mult": 1.6, "cost_mult": 1.8}]},
	"rapid":  {"name": "Rapid",  "cost": 100, "range": 30.0, "rps": 5.0, "damage": 7,   "rotation_speed": 12.0, "hit_effect": "sparks_yellow",
		"barrel_count": 3, "barrel_offset": 1, "firing_pattern": "ping_pong", "upgrades": [{"damage_mult": 1.5, "range_mult": 1.1, "rps_mult": 1.4, "cost_mult": 1.2}, {"damage_mult": 2.33, "range_mult": 1.2, "rps_mult": 1.8, "cost_mult": 1.8}]},
	"laser":  {"name": "Laser",  "cost": 200, "range": 28.0, "rps": 0.0, "damage": 70,  "rotation_speed": 5.0,  "hit_effect": "sparks_red", "upgrades": [{"damage_mult": 1.71, "range_mult": 1.12, "cost_mult": 1.2}, {"damage_mult": 2.85, "range_mult": 1.24, "cost_mult": 1.8}]},
	"tesla":  {"name": "Tesla",  "cost": 180, "range": 16.0, "rps": 3.5, "damage": 20,  "rotation_speed": 15.0, "hit_effect": "sparks_plasma", "upgrades": [{"damage_mult": 1.75, "range_mult": 1.15, "rps_mult": 1.28, "cost_mult": 1.2}, {"damage_mult": 3.0, "range_mult": 1.30, "rps_mult": 1.56, "cost_mult": 1.8}]},
	"mortar": {"name": "Mortar", "cost": 220, "range": 56.0, "rps": 0.3, "damage": 80,  "rotation_speed": 3.0,  "hit_effect": "heavy_impact", "upgrades": [{"damage_mult": 1.87, "range_mult": 1.1, "rps_mult": 1.33, "cost_mult": 1.2}, {"damage_mult": 3.75, "range_mult": 1.2, "rps_mult": 1.66, "cost_mult": 1.8}]}
}

# ENEMIES: Atribute individuale per tip de inamic.
# hp: Rezistența brută.
# speed: Viteza pe drum (unități logice / sec).
# reward: Aurul oferit la moarte.
# lives: Câte vieți scade dacă ajunge la final.
# hitbox_radius: Raza pentru coliziunea matematică cu proiectile. (diametru vizual basic = 16.0)
# sprite_scale: Factorul de umplere (Fill) vizual raportat la TOWER_SIZE. (basic = 1.0)
# spawn_interval: Timpul minim între spawns individuale din același grup.
const ENEMIES = {
	"basic":     {"hp": 90,   "speed": 1.5,  "reward": 10,  "lives": 1, "hitbox_radius": 5.5, "sprite_scale": 1.00, "spawn_interval": 1.8},
	"plane":     {"hp": 50,   "speed": 3.2,  "reward": 15,  "lives": 1, "hitbox_radius": 5.0, "sprite_scale": 1.00, "spawn_interval": 1.2, "attack_range": 10.0, "attack_dmg": 3.0, "attack_cooldown": 1.0},
	"tank":      {"hp": 600,  "speed": 0.75, "reward": 50,  "lives": 3, "hitbox_radius": 7.5, "sprite_scale": 1.00, "spawn_interval": 4.5, "attack_range": 12.0, "attack_dmg": 15.0, "attack_cooldown": 2.0},
	"healer":    {"hp": 130,  "speed": 1.2,  "reward": 30,  "lives": 1, "hitbox_radius": 5.5, "sprite_scale": 1.00, "spawn_interval": 2.0, "heal_rate": 8.0, "heal_range": 14.0},
	"armored":   {"hp": 350,  "speed": 1.0,  "reward": 40,  "lives": 2, "hitbox_radius": 6.5, "sprite_scale": 1.00, "spawn_interval": 2.5},
	"boss":      {"hp": 2500, "speed": 0.35, "reward": 200, "lives": 10, "hitbox_radius": 10.0, "sprite_scale": 1.00, "spawn_interval": 5.0, "attack_range": 16.0, "attack_dmg": 50.0, "attack_cooldown": 4.0, "splash_radius": 10.0},
	"swarm":     {"hp": 28,   "speed": 2.0,  "reward": 5,   "lives": 1, "hitbox_radius": 3.5, "sprite_scale": 1.00, "spawn_interval": 0.8},
	"shielded":  {"hp": 200,  "speed": 1.1,  "reward": 35,  "lives": 2, "hitbox_radius": 6.0, "sprite_scale": 1.00, "spawn_interval": 2.2},
	"missile":   {"hp": 70,   "speed": 4.5,  "reward": 22,  "lives": 1, "hitbox_radius": 4.5, "sprite_scale": 1.00, "spawn_interval": 1.0}
}

# SESSION_STAGES: Progresia etapelor de joc.
# waves: Numărul de valuri din etapa respectivă.
# pools: Ce Tier-uri de inamici pot fi trași la sorți.
const SESSION_STAGES = [
	{"waves": 4, "pools": [1]},
	{"waves": 4, "pools": [1, 2]},
	{"waves": 5, "pools": [2, 3]},
	{"waves": 5, "pools": [3, 4]}
]
