# Project: Angry Towers
Project Status: development

## Mandatory Rules
- Preferred communication language: Romanian (`README.md`).
- Godot headless test runs MUST use an external timeout and a log file outside the repository, never a bare command or a direct pipe to `tail`/`head` (a pipe hides the hang until EOF):
  `timeout 90 godot --headless --path . --script res://tests/<path>_test.gd > /tmp/<name>.log 2>&1; echo exit:$?; tail -30 /tmp/<name>.log`
  SceneTree tests call `quit()` only at the end of `_run()`; any compile/runtime error before it leaves the engine looping forever with no further output. Exit 124 means hung: read the log, fix the error, and rerun; never rerun an unchanged failing command.

## Overview
Angry Towers is a Godot tower defense project. The documented goal is a PC/mobile game with a shared map, cooperative survival, and individual competition. The current implementation has not been verified end to end during this documentation effort.

## Operating Model
- The Godot client creates the interface, map, local simulation, and renderers. The simulation maintains enemies, towers, projectiles, waves, and player state, and emits state snapshots at 20 Hz.
- Map generation provides 1 central ground lane, 3 air paths, and buildability data for one map per run; menu difficulty is attempted by candidate search up to 200 seeds with best-effort fallback (interval not guaranteed), and towers persist across stages on the persistent map (see `specs/gameplay/map-generation.md`). Renderers display simulation state; tower placement requests go through the simulation.
- The interface projects local placement selection onto shop controls, displays affordability and selected-tower configuration/mechanics, and explains simulation placement verdicts. Selection and preview alone never purchase a tower. Placed towers can be selected for simulation-owned upgrade and sell requests from the same sidebar.
- A disposable local-session owner contains map, simulation, and renderers. Results capture final values separately from the HUD and freeze the world; Retry replaces that owner and Main Menu releases it while reusing interface controls.
- Menu/login controls share the sidebar palette and visible keyboard focus. Local play is primary; login has labeled masked credentials, Back navigation, and signal-driven request/outcome feedback without asserting working online gameplay.
- A Python FastAPI service exposes registration, login, session listing, and a JSON WebSocket relay. SQLite stores users and match records. The client has HTTP authentication and a relay connection manager.
- Tactical strikes (AIR/ICE) work in local play: drag-drawn path corridors with per-strike cooldowns, delayed detonations, and a bomber flyby (see `specs/gameplay/tactical-strikes.md`). Multiplayer is labeled in development before login: relay session broadcast and client message routing are placeholders. Authentication source contains inconsistent password-field names. Do not assume the complete login or multiplayer flow works.
- The current Godot configuration uses a 1280×720 landscape viewport.

## Source Authority
- Current source establishes what is present, subject to runtime verification. Specifications may lag source; undocumented behavior is not necessarily absent.
- `specs/ui/ui.md` records merged UI requirements and delivered contracts with per-requirement `[X]`/`[~]`/`[ ]`/`[P]` marks. Historical Git messages describe other project intent and past work, not proof of current behavior or acceptance. Older history may be superseded by later changes.
- `specs/gameplay/`, `specs/network/`, and `specs/ui/` record contracts by requirement mark; only `[X]` requirements are delivered-and-tested claims. Do not infer end-to-end acceptance or historical decision rationale from unverified source or commit messages; preserve discrepancies.

## Project Map
- `project.godot`, `scenes/main/main.tscn`: Godot configuration and entry scene.
- `scripts/game/`: main interface, local simulation, map generation, wave management, and renderers.
- `scripts/entities/`, `scripts/ui/`: combat entities and visual effects.
- `scripts/autoload/`: client configuration, constants, biome and network managers.
- `server/`: FastAPI relay, authentication, database models, and shared configuration.
- `tests/ui/`: Godot UI behavior and viewport-layout regression checks.
- `assets/`: project assets and resources.
- `README.md`: project documentation.
- `specs/gameplay/`: gameplay specifications (map generation, tactical strikes, tower upgrades, combat simulation).
- `specs/network/`: network specifications (auth relay).
- `specs/ui/`: UI specification.
- `specs/specs.md`: on-demand index of specifications.
