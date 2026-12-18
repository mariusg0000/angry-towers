# Angry Towers

A Godot tower defense game with a complete local single-player loop.
Online play is in development and is not available in this build.

**Version:** 0.1.0 — see [version.properties](version.properties)

## Screenshots

<p align="center"><img src="docs/screenshots/main-menu.jpg" alt="Angry Towers main menu with local play and sign-in options" width="300"></p>

<p align="center"><em>Main menu — local play is the primary option.</em></p>

<p align="center"><img src="docs/screenshots/gameplay-shop.jpg" alt="Gameplay with the tower shop and build selection visible" width="300"></p>

<p align="center"><em>Gameplay — tower shop, placement, and HUD.</em></p>

<p align="center"><img src="docs/screenshots/tactical-strike.jpg" alt="AIR tactical strike corridor being drawn during gameplay" width="300"></p>

<p align="center"><em>Tactical strike — drag a corridor, then confirm the launch.</em></p>

## Features

Local single-player gameplay delivered in this build:

- **Complete local loop** — main menu, difficulty choice, generated map,
  shop and placement, wave combat, results screen, retry, and return to menu.
- **4 stages, 18 waves** — stage wave counts are 4 / 4 / 5 / 5.
  Enemy HP and speed scale with total wave progress.
- **9 enemy types** — basic, plane, tank, healer, armored, boss, swarm,
  shielded, and missile.
- **8 tower types** — Basic, Sniper, Piercer, Slow (Ice), Rapid, Laser,
  Tesla, and Mortar, each with distinct range, damage, and firing behavior.
- **Tower upgrades to level 3** — upgrade costs and derived stats come from
  per-tower level data; the placed-tower panel shows current and next stats.
- **Tower selling** — HP-aware sell refund, from 25% of max HP when destroyed
  to 50% at full HP; upgrades increase max HP and therefore the refund.
- **AIR and ICE tactical strikes** — drag-drawn corridors with delayed
  detonations and independent cooldowns:
  AIR costs 250 G with a 60 s cooldown;
  ICE costs 150 G with a 45 s cooldown, damage, and slow.
- **Procedural map generation** — one map per run with 1 central ground lane
  and 3 air paths. The map and placed towers persist across all 4 stages.
- **Three difficulties** — Easy, Normal (default), and Hard.
  Generation searches up to 200 candidate seeds for a lane length and corner
  count matching the selected difficulty, with a best-effort fallback.
- **Local simulation** — in-process 20 Hz simulation with a snapshot every
  tick, gold/lives/score economy, placement verdicts, and upgrade/sell verdicts.
  A run starts with 200 gold and 20 lives.
- **Shop, HUD, and results** — tower info panel, placement preview with reason
  text, lives/gold/stage/wave HUD, and a frozen results summary at game over.

## Multiplayer status: in development

Online gameplay is not available yet — do not expect working online play
from this build.

What exists today is a server-side skeleton in `server/`:

- FastAPI app code for register, login, and session-listing routes.
- Password hashing and JWT issuance code.
- WebSocket relay forwarding code between connected usernames.

The end-to-end sign-in and relay flow is not working yet, and there is no
implemented online session or match gameplay. The playable game loop is
the local single-player mode described above.
The in-game menu states this directly: multiplayer is in development and
online gameplay is not available yet.

## Tech stack

- **Engine:** Godot 4.6 — `config/features` in [project.godot](project.godot)
- **Language:** GDScript for the game client
- **Viewport:** 1280 × 720 landscape
- **Main scene:** `scenes/main/main.tscn`
- **Server (in development):** Python 3.12+ per CI, FastAPI and WebSocket relay
  code, SQLAlchemy/SQLite user storage, bcrypt password hashing, JWT issuance
- **Server dependencies:** unpinned — no dependency manifest is committed
  in this repository, so no FastAPI or Python package versions are pinned

## Getting started

Clone the repository:

```bash
git clone https://github.com/<username>/angry-towers.git
cd angry-towers
```

Then:

1. Open the project in the Godot 4.6 editor (import `project.godot`).
2. Run the main scene, `scenes/main/main.tscn`, from the editor.
3. Choose **Local Play**, pick a difficulty, and start building towers.

No server is needed for local single-player play.

### Server (in development / experimental)

Server code lives in `server/`, with the FastAPI entry point in
`server/relay_server.py`. There is no pinned dependency file in the repo;
the server imports FastAPI, Uvicorn, SQLAlchemy, Passlib, and python-jose,
which must be installed separately. Treat the server as an experimental
skeleton, not a working online backend.

## Project structure

```text
.
├── docs/screenshots/   # README screenshots
├── scenes/main/        # main.tscn entry scene
├── scripts/            # game, simulation, UI, and autoload code
├── server/             # FastAPI auth/relay skeleton (in development)
├── specs/              # gameplay, UI, and network specifications
└── tests/              # headless Godot tests (simulation/ and ui/)
```

Design and behavior details are documented in [specs/specs.md](specs/specs.md).

## Run tests

Tests are GDScript checks under `tests/`, named `*_test.gd`
(for example, `tests/simulation/tower_upgrade_sell_test.gd`).
Run one headlessly from the project root:

```bash
godot --headless --path . --script res://tests/simulation/tower_upgrade_sell_test.gd
```

Substitute any other `tests/**/*_test.gd` file to run that check.
CI runs the full `tests/**/*_test.gd` set the same way.

## License

MIT — see [LICENSE](LICENSE).
