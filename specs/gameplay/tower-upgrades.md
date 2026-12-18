# Tower Upgrades and Selling
WHAT: Placed local towers upgrade to level 3 and sell for HP-aware refund; simulation owns all mutation verdicts, costs, derived stats, refunds.
HOW: `Tower` entity holds level/HP formulae; `GameServer.request_upgrade_tower/request_sell_tower` are only mutation paths; interface shows snapshot values and submits requests.

## Scope

Responsibility: tower types/base costs, upgrade levels/formulae, sell refund, simulation verdicts, placed-tower panel display. Exclusions: placement rules (combat simulation spec authoritative verdict), relay/multiplayer upgrades, balance changes.

## Requirements

### [X] Tower types and count: 8 types

Types (base cost/range/rps/damage): basic 50/18.0/1.0/18, sniper 150/48.0/0.4/110, piercer 150/18.0/0.7/250, slow (Ice) 110/20.0/0.9/6 (+slow_factor 0.4, slow_duration 2.5), rapid 100/30.0/5.0/7 (+barrel_count 3, barrel_offset 1, firing_pattern ping_pong), laser 200/28.0/0.0/70, tesla 180/16.0/3.5/20, mortar 220/56.0/0.3/80.
Sources: `scripts/autoload/game_config.gd` (`TOWERS`), `tests/simulation/tower_upgrade_sell_test.gd` (`_run`)

### [X] Upgrade levels 1–3, costs and stat formulae

`Tower.MAX_LEVEL=3`. Each type has `upgrades[2]`; `cost_mult` 1.2 (to level 2), 1.8 (to level 3) for all types. Upgrade cost = `int(base_cost * upgrades[level-1].cost_mult)` — absolute multiple of base placement cost, `-1` at max level. Stats at level: level>=2 damage `int(base*damage_mult)`, range `base*range_mult`, rps `base*rps_mult` (default 1.0). Laser tiers omit `rps_mult`, base rps 0, stays continuous. `apply_upgrade`: level+=1, stats reassigned, `max_hp+=cost; hp+=cost` (initial `max_hp=hp=cost` at placement).
Sources: `scripts/entities/tower.gd` (`MAX_LEVEL`, `get_upgrade_cost`, `stats_at_level`, `apply_upgrade`), `scripts/autoload/game_config.gd` (`TOWERS`), `tests/simulation/tower_upgrade_sell_test.gd` (`_run`)

### [X] Sell refund formula

Sell value = `int(max_hp * (0.25 + 0.25 * clampf(hp/max_hp,0,1)))`, 0 if `max_hp<=0`. Range 25% (dead) to 50% (full HP) of max_hp; upgrades raise max_hp, hence raise refund. Displayed and credited amount both simulation `sell_value`.
Rationale: Prototype panel displayed `max_hp/2` while server credited HP-aware value; port shows authoritative simulation amount instead (historical rationale only).
Sources: `scripts/entities/tower.gd` (`get_sell_value`, `_init`), `tests/simulation/tower_upgrade_sell_test.gd` (`_run`), `tests/ui/tower_upgrade_sell_ui_test.gd` (`_run`)

### [X] Simulation-owned upgrade verdicts

`request_upgrade_tower` rejects before deducting: `Game Over`, `Tower Not Found` (foreign/unknown via owned-tower lookup), `Max Level`, `No Gold`. Success deducts cost once, applies upgrade once. Snapshot (`to_dict`) carries `level,hp,max_hp,range,damage(int),rps,upgrade_cost,sell_value,target_id` (+laser `heat_pct,is_cooling,is_firing`).
Sources: `scripts/game/game_server.gd` (`request_upgrade_tower`), `scripts/entities/tower.gd` (`to_dict`), `tests/simulation/tower_upgrade_sell_test.gd` (`_run`)

### [X] Simulation-owned sell verdicts

`request_sell_tower` rejects `Game Over`/`Tower Not Found` with refund 0 and no gold change. Success credits `tower.get_sell_value()` once and erases tower.
Sources: `scripts/game/game_server.gd` (`request_sell_tower`), `scripts/entities/tower.gd` (`get_sell_value`), `tests/simulation/tower_upgrade_sell_test.gd` (`_run`)

### [X] Placed-tower panel

Own placed tower selected on map shows level pips, current + next-level stats (recomputed from config tiers), `Upgrade · X G` / `Max Level` disabled at level 3, `Sell · +X G`. Unaffordable upgrade stays enabled with danger-font styling only. Sell always enabled. Verdict text via shared `_action_failure_text`. Selection cleared by shop selection, Escape/right-click, empty-map click, game over, session teardown. Map shows level squares under tower sprite.
Sources: `scripts/game/main.gd` (`_update_placed_panel`, `_on_upgrade_pressed`, `_on_sell_pressed`, `_action_failure_text`), `tests/ui/tower_upgrade_sell_ui_test.gd` (`_run`)

## Constraints

- Config authority is Godot `GameConfig.TOWERS` + `tower.gd` formulae. `server/game_config.py` mirror claim in old specs is stale: file imported by nothing, values drifted (rapid range 20 vs 30, stages 6/29 waves vs 4/18, speed/visual scales, Python-only helicopter).
- UI next-level deltas recomputed in `main.gd` from `cfg.upgrades[level-1]`, duplicating `Tower.stats_at_level`: duplication/divergence risk, simulation snapshot remains mutation authority.
- Prototype restore rationale (historical): strict tower limit presupposes investing in fewer, stronger towers; prototype Python values/AIR strike parity no longer authority.
- Relay upgrade/sell: absent, not placeholder-delivered; local single-player only (see Scope).
