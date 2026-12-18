# Combat Simulation
WHAT: Local in-process `GameServer` simulation at 20 Hz: phases, waves/stages, enemies, towers, projectiles, gold/lives/score, snapshot emission every tick.
HOW: `_process` accumulator ticks `_tick(1/20)`; tick updates waves, enemies, towers, projectiles, strikes, economy, then emits full state snapshot; effects duplicate-then-clear per snapshot.

## Scope

Responsibility: tick/snapshot contract, phases/waves/stages, enemy spawn/scaling/movement, tower/projectile combat, gold/lives/score economy. Exclusions: map generation detail (map-generation spec), tower upgrade/sell formulae (tower-upgrades spec), tactical strikes detail (tactical-strikes spec), netcode/relay (network auth-relay spec), rendering interpolation detail.

## Requirements

### [X] 20 Hz tick and snapshot every tick

`GameServer.tick_rate = 1.0/20.0`; `_process` accumulator calls `_tick(tick_rate)` while accumulated >= tick_rate (no clamp). Every tick emits `state_updated(_get_full_state())`. Snapshot: `{phase, stage(current+1), wave(stage_wave), total_wave, players, enemies, towers, projectiles, effects.duplicate()}`, then `effects.clear()`. Enemy/tower/projectile entries via `to_dict()` with snapped coordinates. `Constants.TICK_RATE=20.0` exists separately, unused by GameServer.
Sources: `scripts/game/game_server.gd` (`_process`, `_tick`, `_get_full_state`), `scripts/autoload/constants.gd` (`TICK_RATE`), `tests/simulation/enemy_abilities_test.gd` (`_run`)

### [X] Phases, stages and waves counts

Phases: `waiting -> combat -> wave_delay|stage_transition -> game_over`. Delays: intra-wave 5.0 s, stage transition 5.0 s. Godot session: 4 stages, 18 waves (`SESSION_STAGES` = waves 4/4/5/5, pools [1], [1,2], [2,3], [3,4]). Wave start picks tier `pools[randi%size]`, `WaveManager.create_wave(tier)`: tiers 1–4 have 2/3/3/1 templates, all 9 Godot enemy types used. Per-entry count x randf(1±0.25) (min 1), interval x randf(1±0.20) (min 0.1). Victory: last stage last wave completed, no enemies. Defeat: lives <= 0.
Sources: `scripts/autoload/game_config.gd` (`SESSION_STAGES`), `scripts/game/game_server.gd` (`_tick`, `_start_next_wave`, `_on_wave_completed`, `_start_next_stage`), `scripts/game/wave_manager.gd` (`POOLS`, `create_wave`, `Wave.tick`), `tests/simulation/map_length_test.gd` (`_run`)

### [X] Enemy spawn, scaling, lanes, healer and tower blocking

Godot enemies (9): basic, plane, tank, healer, armored, boss, swarm, shielded, missile (`ENEMIES` config). Scaling per total wave: `hp_mult=1.0*(1+0.06*(wave-1))`, `speed_mult=2.5*(1+0.02*(wave-1))` times per-enemy variance (see partial requirement). Airborne = plane/missile only, use `air_paths[randi%3]`; ground always `lane_paths[0]` + wander offset ≤2.5. Ground attackers block while a tower is within `attack_range+TOWER_SIZE/2`; healer heals other living enemies in `heal_range` at `heal_rate*dt`, capped max_hp. Path completion drains lives (see economy). Slow: `apply_slow` takes min factor / max timer, expiry resets factor 1.0.
Sources: `scripts/game/game_server.gd` (`spawn_enemy`, `_update_enemies`, `_nearest_tower_in_range`), `scripts/entities/enemy.gd` (`tick`, `apply_damage`, `apply_slow`, `to_dict`), `scripts/autoload/game_config.gd` (`ENEMIES`, `GLOBAL`), `tests/simulation/enemy_abilities_test.gd` (`_run`), `tests/simulation/wander_drift_test.gd` (`_run`)

### [X] Towers, projectiles and special firing

Discrete towers fire `Projectile` (speeds: sniper/rapid/tesla/laser 100, basic/slow/mortar 80, default 12) with lead aiming, fire only within 0.0175 rad rotation gate. Piercer: `piercing_power=damage, max_range=range*5`. Mortar: `aoe_radius=4.0, max_range=range*5`. Slow tower applies cfg slow on hit survivors. Rapid: ping-pong 3 barrels. Tesla: instant bolt action. Laser: continuous `damage*dt`, heat 4.0 s / reload 2.0 s. Enemy shells `enemy_shell` speed 50 / `boss_shell` 60, source enemy, damage towers. Projectile life 5.0 s, default max_range 40 (sniper override 100). Collision via spatial hash cell 4.0, 3x3 neighbourhood; AoE via nearby-enemy query.
Sources: `scripts/entities/tower.gd` (`tick`, `_init`), `scripts/entities/projectile.gd` (`tick`), `scripts/game/game_server.gd` (`_update_towers`, `_update_projectiles`, `_fire_enemy_shell`, `_get_nearby_enemies`), `tests/simulation/mortar_projectile_test.gd` (`_run`), `tests/simulation/enemy_abilities_test.gd` (`_run`)

### [X] Gold, lives and score economy

Start: gold 200, lives 20 (`GLOBAL.starting_gold/starting_lives`). Passive gold: +3/s integer accumulator to every entry in `players`. Kill credit: `gold+=reward, score+=reward, kills+=1` (score == summed reward, no separate score value). Life loss: `lives=max(0, lives-drain)` on path completion; defeat at lives 0.
Sources: `scripts/game/game_server.gd` (`_tick`, `_on_enemy_died`, `_apply_life_loss`, `_update_enemies`, `initialize`), `scripts/autoload/game_config.gd` (`GLOBAL`)

### [~] Player "0"/"1" state and enemy speed variance correctness

Delivered: `players={"0":{...},"1":{...}}` both gold 200/lives 20/score 0; `initialize()` resets only `"0"`; passive gold and cooldown loops iterate both entries; per-enemy speed variance applied in `spawn_enemy` via `randf_range(1-variance,1+variance)`. Remaining planned: resolve phantom player `"1"` — it accrues passive gold, can be charged via API, never loses lives (`_apply_life_loss` hardcodes pid `"0"`), never reaches UI (all UI passes `"0"`), present in every snapshot. Fix variance mismatch: config value 0.2 = ±20% applied, comment claims ±2%; align value or comment. Ownership-checked kill credit: `_on_enemy_died` does unchecked `players[killer_id]` (tower/strike owners are `"0"` today).

## Constraints

- `Constants.TICK_RATE` (20.0, comment "seconds between updates") defined unused vs GameServer own `1.0/20.0`.
- `enemy_speed_variance=0.2` with ±2% comment vs ±20% code application: mismatch verified by code, recorded in partial requirement.
- Armored/shielded: names/config stats + wave entries present in Godot config/waves; no armour/shield/energy-resist handling found in `scripts/` (Python-only `energy_resist` in unused server config). Do not assume mechanic.
- Godot/Python balance divergence (Python copy unused): enemy_speed_multiplier 2.5 vs 4.0, visual scales 0.9/1 vs 1.4/1.4, grid 320x180 vs 264x256, TOWER_SIZE 16 vs 12, rapid range 30 vs 20, stages 4/18 waves vs 6/29 waves, Python-only helicopter enemy.
- `GameServer` is in-process local Node fed by `_process`, not headless/socket authoritative server; no snapshot buffer/interpolation contract in simulation (renderers lerp locally).
- Placement authority: `can_place_tower` limit `max_towers_per_player=20`, bounds, footprint `!=0 -> On Path`, centre distance `< TOWER_SIZE(16) -> Occupied`; reasons `Game Over, Limit Reached, Out of Bounds, On Path, Occupied, OK`.
