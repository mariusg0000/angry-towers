# Map Generation
WHAT: One map per local run: 1 central ground lane, 3 air paths, menu-chosen difficulty attempted by candidate-seed search, buildability grid. Map persists across stages; no regeneration between stages.
HOW: `MapGenerator.generate_map` builds skeleton-only candidates for up to 200 seeds, accepts first candidate inside difficulty interval, else best-effort closest fallback; accepted seed then builds filleted lane, air paths, grid, distance field once.

## Scope

Responsibility: map candidate selection, lanes, grid/buildability data, biome index, one-map-per-run persistence. Exclusions: wave/enemy scaling (combat simulation), placement verdicts beyond grid data (combat simulation owns `can_place_tower`), portrait/multi-lane vision.

## Requirements

### [X] Difficulty candidate search up to 200 seeds

Difficulty intervals (`GameConfig.GLOBAL.map_difficulty`): Easy length 460–560, min corners 7; Normal 340–440, min 5; Hard 260–340, min 2. Unknown difficulty falls back to Normal. Menu selector Easy/Normal/Hard, Normal default, choice persists including Retry. Search: `for candidate_index in range(200)`, candidate seed = base seed + index; per candidate skeleton only (complexity hard-coded 8), filleted lane, resample 1.0, measured length + corners (`skeleton.size()-2`). Accept iff length inside interval and corners >= min. Returned fields: accepted `seed`, measured `path_length`, `corners`, `difficulty`, `biome` (`accepted_seed % 8`, 8 biomes, cosmetic only).
Rationale: Measured unguided lane length varies widely by seed (median ~369 regardless of old `complexity` cap), so unguided length is unfair variance rather than tuning; enemy scaling is deterministic per wave.
Sources: `scripts/game/map_generator.gd` (`generate_map`), `scripts/autoload/game_config.gd` (`GLOBAL`), `scripts/game/main.gd` (`_build_main_menu`, `_on_difficulty_toggled`, `_start_local_game`), `tests/simulation/map_length_test.gd` (`_run`), `tests/ui/map_difficulty_ui_test.gd` (`_run`)

### [X] Best-effort fallback after 200 candidates — interval not guaranteed

If no candidate qualifies after 200 tries, closest candidate is used: minimum length-distance to interval, corners tie-break (`best_distance`/`best_corners`). Fallback map may be outside interval and/or below min corners. No guarantee statement holds for fallback maps; interval is selection target, not contract.
Sources: `scripts/game/map_generator.gd` (`generate_map`), `scripts/autoload/game_config.gd` (`GLOBAL`)

### [X] One central ground lane and 3 air paths

Exactly 1 ground lane: `lane_paths=[resampled filleted lane, offset 0.0]`. Exactly 3 air paths: start/end = lane endpoints, 2 random mid points (x in 10..width-10, y = height*0.33 / 0.66), Catmull-Rom smoothed + resampled. Air paths not grid-marked, not buildability obstacles. Skeleton: macro grid 5x6, directions right/left/down, collinear points removed; visible width excludes sidebar strip.
Sources: `scripts/game/map_generator.gd` (`generate_map`, `_generate_orthogonal_skeleton`, `_generate_filleted_lane`), `tests/simulation/map_length_test.gd` (`_run`)

### [X] Grid and buildability data

Grid 320x180 cells (`Constants.GRID_WIDTH`/`GRID_HEIGHT`, cell size 4.0). `CellType`: BUILDABLE=0, ROAD=1. Road stamped radius `ROAD_WIDTH/2` (5.0). BFS distance field init 99.0, stops at distance >= 10.0. `is_buildable` single-cell checks exist on generator/engine, but authoritative placement verdict is simulation-owned (see combat simulation spec).
Sources: `scripts/game/map_generator.gd` (`_mark_path`, `_calculate_distance_field`, `is_buildable`), `scripts/autoload/constants.gd` (`GRID_WIDTH`, `GRID_HEIGHT`, `CELL_SIZE`, `ROAD_WIDTH`), `scripts/game/map_engine.gd` (`is_buildable`, `generate_and_display`)

### [X] Map persists across stages, no regeneration between stages

Local run generates map once at start. Stage advance increments stage/wave counters only; map, towers, upgrades persist; no auto-sell at stage boundaries. Stage difficulty comes from enemy HP/speed scaling, wave counts (4 stages, 18 waves), tier pools — not from new maps.
Rationale: Per-stage regeneration with auto-sell (Python prototype behaviour) rejected: tower investment must persist while enemy scaling provides stage ramp.
Sources: `scripts/game/main.gd` (`_start_local_game`), `scripts/game/game_server.gd` (`_start_next_stage`), `scripts/autoload/game_config.gd` (`SESSION_STAGES`)

### [P] Portrait/mobile layout and multi-lane ground vision

Postponed: landscape 1280x720 single-central-lane layout is current; portrait and concentric multi-lane ground vision from project guide have no decision or implementation.

## Constraints

- Guarantee vs fallback conflict: config comment and old specs worded intervals as guaranteed; code fallback can miss interval and min corners. Code behaviour prevails.
- Corner count is pre-fillet waypoint count (`skeleton.size()-2`), equals max(0, ...), not post-fillet geometric corners.
- Determinism scope: same seed+difficulty reproduces skeleton/lane by construction (accepted seed re-seeded and replayed before air paths/grid); `seed()` perturbs shared global RNG used by waves, lanes, strikes.
- Seed `-1` (local flow always `-1`) maps to random base seed.
