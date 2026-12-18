extends Node

"""
Filename: scripts/autoload/constants.gd
Purpose: Centralized technical and structural constants for the Godot client.
Context: Global Autoload (Constants)
Changelog:
- 2026-04-05: Added detailed documentation for each parameter.
- 2026-04-05: Adjusted for Portrait resolution (720x1280).
"""

# --- Simulation & Networking ---
# TICK_RATE: Frecvența logicii de server (secunde între update-uri).
# - Mărire: Logica devine mai lentă (sacadează).
# - Micșorare: Logica devine mai fluidă, dar consumă mai mult procesor.
const TICK_RATE = 20.0 

# INTERPOLATION_DELAY: Buffer-ul de timp pentru mișcare fluidă pe client.
const INTERPOLATION_DELAY = 0.1

# --- Grid & Geometry ---
# GRID_WIDTH / GRID_HEIGHT: Numărul de celule logice pe orizontală/verticală.
# 1280 / 4 = 320 cells (Full Width)
const GRID_WIDTH = 320 
const GRID_HEIGHT = 180

# CELL_SIZE: Câți pixeli are o celulă logică (4.0).
const CELL_SIZE = 4.0 

# --- Entity Dimensions (Logical Units) ---
# ROAD_WIDTH: Lățimea drumului.
const ROAD_WIDTH = 10.0 

# ROAD_RADIUS: Raza curbelor la colțurile drumului.
const ROAD_RADIUS = 12.0

# TOWER_SIZE: Spațiul ocupat la sol de un turn (diametru) și referința de bază pentru randare.
const TOWER_SIZE = 16.0 

# --- UI Layout ---
const SIDEBAR_WIDTH = 240.0
const TOP_BAR_HEIGHT = 40.0 # Standard for top-bar in reference

# --- Visual Defaults ---
const DEFAULT_WINDOW_SIZE = Vector2(1280, 720)
