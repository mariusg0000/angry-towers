# Player Interface
WHAT: Code-built interface in `main.gd`: shop, placement preview, HUD, results/session lifecycle, menu/login. Selection/preview never purchase; simulation owns verdicts and mutations.
HOW: Reusable main-scene controls project simulation snapshots + local selection state; disposable session owner holds map/simulation/renderers; results freeze session and capture final values at terminal signal.

## Scope

Responsibility: shop/HUD/results/menu/login presentation, selection/preview state, verdict display, session navigation. Exclusions: combat/map/strike rules (gameplay specs), working authentication/multiplayer end-to-end (network auth-relay spec), portrait/mobile.

## Requirements

### [X] Code-built UI, shop selection and affordability never purchase

All UI built in code (`main.gd`), no UI scenes; `scripts/ui/` holds effect helpers only. Shop tiles: 8 towers + AIR + ICE (name upper, icon, `cost G`). Selecting item only sets placement/strike selection + pressed style + `✓` prefix; hover/focus do not define selection. Unaffordable = `!` prefix + danger price colour only, tile remains selectable for inspection; tile/icon colours not globally recolored. Selection persists through snapshots, clears on cancel. Focus outline separate from selection/affordability indicators.
Rationale: Purchase decisions happen while combat continues; selection must not be confused with available funds.
Sources: `scripts/game/main.gd` (`_build_shop`, `_create_shop_button`, `_on_shop_item_selected`, `_update_shop_buttons`), `scripts/autoload/game_config.gd` (`TOWERS`, `GLOBAL`), `tests/ui/shop_ui_test.gd` (`_run`)

### [X] Placement preview and verdicts never purchase

Preview shows footprint/sprite + symbol; verdict text from simulation `can_place_tower("0",...)` plus funds check only after geometry passes (same precedence as purchase): Ready/On Path/Occupied/Out of Bounds/No Gold/Limit Reached/Game Over. Preview hidden over shop; shop-rect clicks never submit world purchase. Purchase only on map left-click via `request_place_tower("0",...)`; success creates 1 tower, deducts cost once; repeat placement stays active. Cancel: Escape/right-click/same-item reclick clears placement, preview, feedback. Preview per-frame validation creates nothing, spends nothing.
Sources: `scripts/game/main.gd` (`_update_placement_preview`, `_show_placement_feedback`, `_attempt_placement`, `_cancel_placement`, `_input`), `scripts/game/game_server.gd` (`can_place_tower`, `request_place_tower`), `tests/ui/placement_ui_test.gd` (`_run`)

### [X] Contextual tower information panel

Selected shop tower shows icon/name/cost/range/firing mode/role below shop; `Need X G more` when unaffordable, cleared when affordable without clearing selection. Values from `GameConfig.TOWERS`. Laser shown continuous (no ordinary shot rate); Ice role = hits that slow, Tesla = single-target bolts. No universal DPS inferred. Panel updates/clears with selection/cancel; inspection spends nothing.
Sources: `scripts/game/main.gd` (`_update_tower_info`, `_update_shop_buttons`), `scripts/autoload/game_config.gd` (`TOWERS`), `tests/ui/tower_info_ui_test.gd` (`_run`)

### [X] HUD progression and phases

HUD emphasises lives/gold big, stage, `Wave %d/%d` (stage-local, total from `SESSION_STAGES[state.stage-1].waves`), phase Combat/Between waves/Stage transition/Waiting/Game over, score small. Snapshots refresh values; result overlay visible suppresses HUD updates (early return). No invented countdown; between-wave/transition retains completed wave/stage until simulation starts next.
Sources: `scripts/game/main.gd` (`_build_shop`, `_on_server_state_updated`), `scripts/autoload/game_config.gd` (`SESSION_STAGES`), `tests/ui/hud_ui_test.gd` (`_run`)

### [X] Local session lifecycle and results (absorbed decision 2026-11-06)

Disposable session owner contains map, simulation, 3 renderers; menus/shop/results overlay/preview stay reusable main-scene UI. Results modal captures final score + stage/wave at `game_over` signal, separate from live HUD; later snapshots/duplicate notifications do not replace frozen values. Game over clears placement/selection, disables `session_root.process_mode` (world frozen), focuses Retry. Retry (`_clear_local_session` + fresh start) disconnects signals, disables/detaches owner, `queue_free`, nulls refs, rebuilds fresh session with fresh HUD. Main Menu releases owner same way, hides game UI/preview, reuses interface controls. Repeated transitions accumulate no duplicate simulations/renderers/callbacks.
Rationale: Single lifetime boundary prevents old renderers/simulations remaining active behind restarted games; interface controls outside boundary avoids rebuilding menus and duplicating UI callbacks; capture at terminal signal preserves values despite later snapshots (simulation emits result before later snapshots can arrive). Combat/simulation rules intact.
Sources: `scripts/game/main.gd` (`_build_result_overlay`, `_on_game_over`, `_clear_local_session`, `_start_local_game`, `_return_to_main_menu`), `tests/ui/results_ui_test.gd` (`_run`)

### [X] Menu and login presentation (login present, auth end-to-end excluded)

Menu: local play primary; Multiplayer notice exact text `Multiplayer · In development\nOnline gameplay is not available yet.` shown before login. Login form: labelled Username + masked Password (`secret=true`), Login/Back buttons only, sidebar palette, visible keyboard focus. Submit -> status `Signing in…` -> `NetworkManager.login_user`; failure shows message; success (only while login visible) shows `Signed in as %s. Online gameplay is in development.` and calls `connect_to_relay(username)`, token discarded (`_token`). Back clears password only, restores menu, starts no session. No empty-field validation. UI signal contract only: no claim working authentication/online gameplay (network spec owns blockers). Tactical AIR/ICE tiles are delivered strikes (gameplay spec), not development-disabled entries.
Sources: `scripts/game/main.gd` (`_build_main_menu`, `_build_login_menu`, `_submit_login`, `_on_login_success`, `_on_login_failed`, `_back_from_login`), `tests/ui/menu_ui_test.gd` (`_run`), `tests/ui/incomplete_features_ui_test.gd` (`_run`)

### [ ] Register UI and flow

Description: No register button/fields in login menu; `NetworkManager.register_user` + register signals exist, `main.gd` register handlers defined but never connected and never called from UI (dead code). Planned: add register entry to login menu wired to register request/signal feedback, mirroring login presentation.
Acceptance: Register fields/button visible from login screen; submit forwards credentials once via network boundary; success/failure signals update visible status; outcomes outside register screen do not update it. End-to-end acceptance additionally requires network spec blockers resolved.

## Constraints

- Stale-wording conflict resolved for code: old UI docs claimed AIR/ICE disabled/cannot enter placement; current code + tactical-strikes spec deliver local strikes. Multiplayer development labels retained above.
- Landscape 1280x720 preserved; portrait/mobile vision in project guide unresolved, no portrait claim.
- Login runtime blockers (undefined endpoint constants client-side, password-field mismatch server-side) mean login submit path cannot complete end-to-end today; UI presentation/signal contract ≠ working auth (see network auth-relay spec).
- Session owner boundary: preview nodes are main-scene children, not session children; only map+simulation+renderers inside owner.
