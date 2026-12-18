# Tactical Strikes
WHAT: Local AIR airstrike and ICE icestrike: player drags corridor path, simulation schedules delayed explosion spots, bomber flyby rendered. Consolidated behaviour delivered in local play; no disabled/development state.
HOW: Interface collects dragged cell-centre path; `GameServer._request_strike` validates gold/cooldown/path, deducts once, schedules per-spot timers, emits launch/explosion effects; renderer draws Bezier bomber flyby (visual only).

## Scope

Responsibility: local strike requests, per-strike cooldowns, corridor spots, delayed detonations, bomber/explosion effects, drag input. Exclusions: multiplayer/relay strikes, tower balance, Ice tower (separate placed tower).

## Requirements

### [X] AIR airstrike values and per-strike cooldown

AIR (`airstrike` config): cost 250 G, cooldown 60.0 s, damage 100 per spot, range 6.0, max path 60 cells, flyby 2.5 s, explosion window 2.0 s. Successful launch deducts `int(cost)` once and sets only AIR cooldown (`airstrike_cooldown`). ICE cooldown independent.
Sources: `scripts/autoload/game_config.gd` (`GLOBAL`), `scripts/game/game_server.gd` (`request_airstrike`, `_request_strike`), `tests/simulation/tactical_strikes_test.gd` (`_run`), `tests/ui/tactical_strikes_ui_test.gd` (`_run`)

### [X] ICE icestrike values and slow

ICE (`icestrike` config): cost 150 G, cooldown 45.0 s, damage 30 per spot, slow factor 0.35 for 5.0 s, range 6.0, max path 60 cells, flyby 2.5 s, explosion window 2.0 s. ICE detonations apply damage first; `apply_slow` only to enemies surviving damage at that spot.
Sources: `scripts/autoload/game_config.gd` (`GLOBAL`), `scripts/game/game_server.gd` (`request_icestrike`, `_update_pending_strikes`), `scripts/entities/enemy.gd` (`apply_slow`), `tests/simulation/tactical_strikes_test.gd` (`_run`)

### [X] Validation order and rejection without deduction

Rejection order before any deduction: `Game Over` -> `Invalid Player` -> `No Gold` -> `On Cooldown` -> `No Target Path` -> `Path Too Long` (path points > max_cells 60). Rejections change neither gold nor cooldown. No strike-count limit beyond gold+cooldown; pending strikes unbounded.
Sources: `scripts/game/game_server.gd` (`_request_strike`), `tests/simulation/tactical_strikes_test.gd` (`_run`)

### [X] Drag corridor, lattice spots, delayed detonation

Client path: snapped cell centres, consecutive-duplicate removal, cap 60 points; release launches, failure keeps strike mode+path, success exits mode; Escape/right-click cancels. Cooldown entry block is silent (no feedback text at entry). Spots: 8-unit lattice centres `Vector2(lx*8+4, ly*8+4)` within hardcoded 8.0 of any path point, deduped. Per-spot timer = flyby*0.5 + randf()*explosion_duration = 1.25 + [0,2.0) s. At timer <= 0: nearby-enemy query (cfg range + hitbox), AIR damage / ICE damage-then-slow-if-survived, effect `explosion`/`ice_explosion`. Cooldowns tick down for all player entries in tick loop.
Sources: `scripts/game/game_server.gd` (`_request_strike`, `_update_pending_strikes`, `_get_nearby_enemies`), `scripts/game/main.gd` (`_enter_strike_mode`, `_add_strike_point`, `_launch_strike`, `_cancel_strike`, `_input`), `tests/ui/tactical_strikes_ui_test.gd` (`_run`)

### [X] Bomber flyby visual

Launch effect `{type: kind+"_launch", duration: flyby_duration, bezier:[p0,p1,p2], spots}`: p0/p2 random opposite edges (±10 out), control `p1 = 2*target - 0.5*(p0+p2)`, target = path mean. Renderer draws quadratic Bezier bomber (plane texture, visual-only, ignores effect spots); explosions independent per-spot events.
Sources: `scripts/game/game_server.gd` (`_request_strike`), `scripts/game/projectile_renderer.gd` (`_spawn_bomber`, `_update_bombers`, `_bezier_point`, `_bezier_tangent`), `scripts/ui/explosion_effect.gd` (`init_explosion`)

### [X] Shop cooldown tiles

AIR/ICE shop tiles selectable into strike mode (mutually exclusive with placement and placed-tower selection). Cooling tile shows remaining seconds (ceil, `%d s`) and disabled state.
Sources: `scripts/game/main.gd` (`_build_shop`, `_create_shop_button`, `_update_shop_buttons`), `tests/ui/tactical_strikes_ui_test.gd` (`_run`)

### [P] Multiplayer/relay strikes

Postponed: no strike handling in relay server; typed protocol unused (see network auth-relay spec).

## Constraints

- Radius triad: path cap 60 points ≠ generated spots; spot search radius 8.0 hardcoded ≠ cfg blast range 6.0 ≠ effective query range 6.0+enemy hitbox. Spot spacing 8.0 > range 6.0, mitigated by hitbox in query.
- Timing: single flyby curve/duration vs independent per-spot random detonation timers; detonations not synchronized to plane position, can precede/follow plane over target.
- Config authority is Godot `GameConfig.GLOBAL.airstrike/icestrike`; `server/game_config.py` strike values are unused copy, not authority.
- Kill credit: strike damage uses simulation death handling, gold/score/kills credited to firing player (local player `"0"` in practice).
