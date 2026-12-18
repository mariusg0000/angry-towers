# Specifications

Progress: `[X]` delivered and covered by existing tests/implemented-spec verification; `[~]` partial (delivered part plus explicitly planned remaining part); `[ ]` planned; `[P]` postponed. Summary mark per entry: uniform mark if all requirements share it, otherwise `[~]`.

## gameplay

- [~] [gameplay/combat-simulation.md](gameplay/combat-simulation.md) — Local 20 Hz GameServer simulation: snapshots, phases, waves/stages, enemies, projectiles, and gold/lives economy, with phantom player and speed-variance mismatches recorded.
  Keywords: simulation, tick, snapshot, waves, stages, enemies, projectiles, gold, lives, phantom

- [~] [gameplay/map-generation.md](gameplay/map-generation.md) — One persistent map per run with 1 central ground lane, 3 air paths, up-to-200-seed difficulty search with best-effort fallback, and buildability grid.
  Keywords: map, generation, difficulty, seed, lane, corners, biome, buildability, stages, persistence

- [~] [gameplay/tactical-strikes.md](gameplay/tactical-strikes.md) — Local AIR/ICE tactical strikes with drag-drawn corridors, per-strike cooldowns, delayed lattice detonations, and bomber flyby visuals.
  Keywords: airstrike, icestrike, tactical, corridor, cooldown, bomber, detonation, explosion, slow, drag

- [X] [gameplay/tower-upgrades.md](gameplay/tower-upgrades.md) — Eight tower types with level 1–3 upgrades, HP-aware sell refund formula, and simulation-owned upgrade/sell verdicts.
  Keywords: towers, upgrade, levels, selling, refund, damage, range, gold, simulation, panel

## network

- [~] [network/auth-relay.md](network/auth-relay.md) — FastAPI auth/relay code facts and broken end-to-end flows: undefined client constants, password-field mismatch, unverified JWT, session/protocol gaps, and security constraints.
  Keywords: authentication, relay, websocket, jwt, register, login, sessions, protocol, security, password

## ui

- [~] [ui/ui.md](ui/ui.md) — Code-built interface covering shop, placement preview, HUD, results/session lifecycle with absorbed session decision, menu/login presentation, and absent register UI.
  Keywords: interface, shop, selection, placement, preview, hud, results, menu, login, session
