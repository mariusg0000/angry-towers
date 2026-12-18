# Angry Towers - Centralized Game Configuration
# This file is the Single Source of Truth for all game balance and settings.

GAME_CONFIG = {
    "version": "1.1.0",
    "global": {
        "starting_gold": 200,
        "starting_lives": 20,
        "passive_gold_per_sec": 3,
        "sound_debounce_time": 0.05,
        "map_complexity": 12,
        "max_towers_per_player": 20,
        "tower_size": 12,
        "cell_size": 4,
        "grid_width": 264,
        "grid_height": 256,
        "top_bar_height": 50,
        "sidebar_width": 240,
        "session_stages": [
            {"complexity": 12, "waves": 4, "pools": [1]},
            {"complexity": 10, "waves": 4, "pools": [1, 1, 2]},
            {"complexity": 8,  "waves": 5, "pools": [1, 2, 2]},
            {"complexity": 6,  "waves": 5, "pools": [2, 2, 3]},
            {"complexity": 4,  "waves": 5, "pools": [2, 3, 3]},
            {"complexity": 3,  "waves": 6, "pools": [3, 3, 3, 4]},
        ],
        "stage_transition_time": 5.0,
        "intra_wave_delay": 5.0,
        "wave_skip_bonus": 20,
        "sell_min_ratio": 0.25,
        "sell_max_ratio": 0.50,
        "enemy_hp_multiplier": 1.0,
        "enemy_speed_multiplier": 4.0,
        "enemy_hp_scale_per_wave": 0.06,
        "enemy_speed_scale_per_wave": 0.02,
        "wave_count_variance": 0.25,
        "wave_interval_variance": 0.20,
        "center_gap_width": 8,
        "visual_scale_enemy": 1.4,
        "visual_scale_tower": 1.4,
        "map_v2_settings": {
            # --- NUMĂR PUNCTE DE CONTROL (Waypoints) ---
            # base_waypoints: Numărul minim de puncte prin care trece drumul.
            # - Mărire: Drumul devine mai fragmentat, cu mai multe viraje.
            # - Micșorare: Drumul tinde să fie o linie mai simplă/dreaptă.
            "base_waypoints": 2,
            
            # complexity_multiplier: Cât de mult influențează dificultatea etapei numărul de puncte.
            # - Exemplu: La complexitate 12, cu 0.8, se adaugă ~9 puncte (12 * 0.8).
            # - Mărire: Hărțile de final de joc vor fi extrem de șerpuite.
            # - Micșorare: Hărțile rămân aerisite chiar și la nivele mari.
            "complexity_multiplier": 0.8,
            
            # --- REZOLUȚIE VIZUALĂ (Spline Smoothing) ---
            # samples_per_segment: Câte puncte intermediare se calculează între două waypoints.
            # - Mărire (ex: 48): Drumul arată perfect rotund, dar crește traficul de rețea.
            # - Micșorare (ex: 8): Drumul începe să arate colțuros ("low-poly").
            # ! Sfat: 24 este echilibrul optim între aspect și performanță.
            "samples_per_segment": 35,
            
            # --- SPAȚIERE ȘI MARGINI ---
            # horizontal_margin: Cât de aproape de marginea ecranului poate ajunge drumul (în celule).
            # - Mărire: Drumul este forțat spre centru, lăsând mult loc de construit pe margini.
            # - Micșorare: Drumul poate "mușca" din marginile hărții, limitând spațiul de construcție.
            "horizontal_margin": 15.0,
            
            # vertical_buffer: Lungimea segmentelor drepte de la intrare (sus) și ieșire (jos).
            # - Mărire: Inamicii merg drept mai mult timp înainte de prima curbă.
            # - Micșorare: Drumul poate începe să facă viraje imediat ce inamicii apar.
            "vertical_buffer": 5.0,

            # --- CONTROLUL CURBELOR (Anti-Hairpin) ---
            # max_swing_ratio: Limitează deviația orizontală (stânga-dreapta) per segment.
            # - Valoare: 0.1 (foarte drept) -> 1.0 (maxim de haotic).
            # - Mărire (ex: 0.8): Permite viraje bruște, drumul poate traversa toată harta rapid.
            # - Micșorare (ex: 0.3): Drumul devine "leneș", curbele sunt foarte largi și line.
            # ! Interdependență: Dacă base_waypoints e mare, un max_swing_ratio mic este vital 
            #   pentru a preveni drumurile care se auto-intersectează.
            "max_swing_ratio": 0.3
        },
        "helicopter_spawn": {
            "start_stage": 1,
            "max_interval": 60.0,
            "min_interval": 20.0
        },
        "airstrike": {
            "cost": 250,
            "cooldown": 60.0,
            "max_cells": 60,
            "damage": 100,
            "bomber_scale": 3.0,
            "flyby_duration": 2.5,
            "explosion_duration": 2.0,
            "max_random_scale": 3.5
        },
        "icestrike": {
            "cost": 150,
            "cooldown": 45.0,
            "max_cells": 60,
            "damage": 30,
            "slow_duration": 5.0,
            "slow_factor": 0.35,
            "bomber_scale": 3.0,
            "flyby_duration": 2.5,
            "explosion_duration": 2.0,
            "max_random_scale": 2.5
        }

        },
    "towers": {
        "basic": {
            "name": "Basic",
            "cost": 50,
            "desc": "Standard turret",
            "base_damage": 18,
            "base_range": 18.0,
            "base_rps": 1.0,
            "proj_type": "bullet",
            "upgrades": [
                {"damage_mult": 1.55, "range_mult": 1.15, "rps_mult": 1.25, "cost_mult": 1.2},
                {"damage_mult": 2.5,  "range_mult": 1.30, "rps_mult": 1.50, "cost_mult": 1.8}
            ]
        },
        "sniper": {
            "name": "Sniper",
            "cost": 150,
            "desc": "Long range sniper",
            "base_damage": 110,
            "base_range": 48.0,
            "base_rps": 0.4,
            "proj_type": "sniper",
            "upgrades": [
                {"damage_mult": 1.8, "range_mult": 1.1, "rps_mult": 1.25, "cost_mult": 1.2},
                {"damage_mult": 3.45,"range_mult": 1.2, "rps_mult": 1.50, "cost_mult": 1.8}
            ]
        },
        "piercer": {
            "name": "Piercer",
            "cost": 150,
            "desc": "Penetrating bowling ball",
            "base_damage": 250,
            "base_range": 18.0,
            "base_rps": 0.7,
            "proj_type": "piercer",
            "upgrades": [
                {"damage_mult": 1.83, "range_mult": 1.15, "rps_mult": 1.28, "cost_mult": 1.2},
                {"damage_mult": 3.33, "range_mult": 1.30, "rps_mult": 1.56, "cost_mult": 1.8}
            ]
        },
        "slow": {
            "name": "Ice",
            "cost": 110,
            "desc": "Slows & silences",
            "base_damage": 6,
            "base_range": 20.0,
            "base_rps": 0.9,
            "proj_type": "ice",
            "upgrades": [
                {"damage_mult": 1.5, "range_mult": 1.5, "rps_mult": 1.3, "cost_mult": 1.2},
                {"damage_mult": 2.0, "range_mult": 2.1, "rps_mult": 1.6, "cost_mult": 1.8}
            ]
        },
        "rapid": {
            "name": "Rapid",
            "cost": 100,
            "desc": "High fire rate",
            "base_damage": 7,
            "base_range": 20.0,
            "base_rps": 5.0,
            "proj_type": "rapid",
            "upgrades": [
                {"damage_mult": 1.5, "range_mult": 1.1, "rps_mult": 1.4, "cost_mult": 1.2},
                {"damage_mult": 2.33,"range_mult": 1.2, "rps_mult": 1.8, "cost_mult": 1.8}
            ]
        },
        "laser": {
            "name": "Laser",
            "cost": 200,
            "desc": "Continuous beam",
            "base_damage": 70,
            "base_range": 28.0,
            "base_rps": 0,
            "proj_type": None,
            "max_heat": 4.0,
            "reload_time": 2.0,
            "upgrades": [
                {"damage_mult": 1.71, "range_mult": 1.12, "cost_mult": 1.2},
                {"damage_mult": 2.85, "range_mult": 1.24, "cost_mult": 1.8}
            ]
        },
        "tesla": {
            "name": "Tesla",
            "cost": 180,
            "desc": "Electric pulse",
            "base_damage": 20,
            "base_range": 16.0,
            "base_rps": 3.5,
            "proj_type": "bolt",
            "upgrades": [
                {"damage_mult": 1.75, "range_mult": 1.15, "rps_mult": 1.28, "cost_mult": 1.2},
                {"damage_mult": 3.0,  "range_mult": 1.30, "rps_mult": 1.56, "cost_mult": 1.8}
            ]
        },
        "mortar": {
            "name": "Mortar",
            "cost": 220,
            "desc": "Heavy AoE",
            "base_damage": 80,
            "base_range": 56.0,
            "base_rps": 0.3,
            "proj_type": "shell",
            "upgrades": [
                {"damage_mult": 1.87, "range_mult": 1.1, "rps_mult": 1.33, "cost_mult": 1.2},
                {"damage_mult": 3.75, "range_mult": 1.2, "rps_mult": 1.66, "cost_mult": 1.8}
            ]
        }
    },
    "enemies": {
        "basic":     {"hp": 90,   "speed": 1.5,  "reward": 10,  "lives": 1, "rank": 2, "hitbox_radius": 0.8},
        "plane": {
            "hp": 50, "speed": 3.2, "reward": 15, "lives": 1, "rank": 4, "hitbox_radius": 0.8,
            "attack_range": 5.0, "attack_dmg": 2, "burst": 1.0, "rest": 1.0, "pulse": 0.1
        },
        "tank": {
            "hp": 600, "speed": 0.75, "reward": 50, "lives": 3, "rank": 8, "hitbox_radius": 1.2,
            "attack_range": 4.0, "attack_dmg": 15, "cooldown": 2.0
        },
        "healer":    {"hp": 130,  "speed": 1.2,  "reward": 30,  "lives": 1, "heal_rate": 8.0, "heal_range": 6.0, "rank": 5, "hitbox_radius": 1.0},
        "armored": {
            "hp": 350, "speed": 1.0, "reward": 40, "lives": 2, "resist": 0.7, "rank": 7, "hitbox_radius": 1.2
        },
        "boss": {
            "hp": 2500, "speed": 0.35, "reward": 200, "lives": 10, "rank": 10, "hitbox_radius": 2.5,
            "attack_range": 8.0, "attack_dmg": 50, "cooldown": 4.0, "splash_radius": 2.5
        },
        "swarm":     {"hp": 28,   "speed": 2.0,  "reward": 5,   "lives": 1, "rank": 1, "hitbox_radius": 0.6},
        "shielded":  {"hp": 200,  "speed": 1.1,  "reward": 35,  "lives": 2, "energy_resist": 0.8, "rank": 6, "hitbox_radius": 1.0},
        "missile": {"hp": 70,   "speed": 4.5,  "reward": 22,  "lives": 1, "rank": 3, "hitbox_radius": 0.8},
        "helicopter": {
            "hp": 250, "speed": 2.0, "reward": 60, "lives": 0, "rank": 9, "hitbox_radius": 1.2,
            "attack_range": 5.0, "attack_dmg": 1,
            "burst": 1.0, "rest": 1.0, "pulse": 0.1,
            "vulnerable_to": ["sniper", "rapid"],
            "min_stay": 2.0, "max_stay": 10.0
        }
    }
}
