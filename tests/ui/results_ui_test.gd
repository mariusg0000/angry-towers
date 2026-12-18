# WHAT: Check immutable results and fresh local sessions through real UI actions.
# HOW: Trigger simulation victory/defeat boundaries deterministically, then inspect ownership, callbacks, purchases, and rendered layout.
extends SceneTree

var failures: Array[String] = []

func _initialize():
	call_deferred("_run")

func _check(condition: bool, message: String):
	if not condition:
		failures.append(message)
		push_error(message)

func _session_counts(main, expected: int):
	var counts = {"GameServer": 0, "MapEngine": 0, "EnemyRenderer": 0, "TowerRenderer": 0, "ProjectileRenderer": 0}
	var nodes: Array = [main]
	while not nodes.is_empty():
		var node = nodes.pop_back()
		for key in counts:
			if node.get_script() != null and node.get_script().get_global_name() == key:
				counts[key] += 1
		for child in node.get_children():
			nodes.append(child)
	for key in counts:
		_check(counts[key] == expected, "Exactly %d live %s nodes" % [expected, key])
	if expected == 1:
		_check(main.server.state_updated.get_connections().size() == 1, "Exactly one snapshot callback")
		_check(main.server.game_over.get_connections().size() == 1, "Exactly one result callback")

func _fresh(main):
	main.server.set_process(false)
	_check(main.server.players["0"].gold == GameConfig.GLOBAL.starting_gold, "Retry resets gold")
	_check(main.server.players["0"].lives == GameConfig.GLOBAL.starting_lives, "Retry resets lives")
	_check(main.server.players["0"].score == 0 and main.server.towers.is_empty(), "Retry resets score and towers")
	_check(main.server.current_stage == 0 and main.server.stage_wave == 1 and main.server.phase == "combat", "Retry resets progression")
	_check(main.money_label.text == str(GameConfig.GLOBAL.starting_gold) + " G", "Fresh HUD shows starting gold immediately")
	_check(main.hud_label.text == str(GameConfig.GLOBAL.starting_lives), "Fresh HUD shows starting lives")
	_check(not main.result_overlay.visible and not main.main_menu_node.visible and main.shop_container.visible, "Fresh local screen visibility")
	_check(not main.placement_mode and not main.preview_node.visible, "Retry clears preview")
	_session_counts(main, 1)

func _layout(main):
	var rect: Rect2 = main.result_overlay.get_global_rect()
	_check(main.root_ui.get_global_rect().grow(1).encloses(rect), "Overlay fits viewport")
	var controls = [main.result_title, main.result_score, main.result_progress, main.retry_button, main.menu_button]
	for i in range(controls.size()):
		var control = controls[i]
		_check(rect.grow(1).encloses(control.get_global_rect()), "Result controls fit viewport")
		for j in range(i + 1, controls.size()):
			_check(not control.get_global_rect().intersects(controls[j].get_global_rect()), "Result controls do not overlap")
	for label in [main.result_title, main.result_score, main.result_progress]:
		var needed: Vector2 = label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size"))
		_check(label.size.x + 1 >= needed.x, "Result text fits")
	_check(main.retry_button.has_focus(), "Retry receives keyboard focus")

func _capture(label: String):
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path = "/tmp/opencode/angry-towers/results-" + label + ".png"
	_check(root.get_texture().get_image().save_png(path) == OK, "Save result capture")
	print("CAPTURE: " + path)

func _terminal(main, result: String, score: int, stage: int, wave: int):
	_check(main.result_overlay.visible and main.result_title.text == result, "Correct visible " + result)
	_check(main.result_score.text == "Final score: %d" % score, "Final score captured at result boundary")
	_check(main.result_progress.text == "Stage %d · Wave %d" % [stage, wave], "Final stage and wave captured")
	_check(main.session_root.process_mode == Node.PROCESS_MODE_DISABLED, "Completed world stops processing")
	_check(not main.placement_mode and not main.preview_node.visible and not main.placement_hint.visible, "Results cancel placement")
	var count: int = main.server.towers.size()
	var gold: int = main.server.players["0"].gold
	main.shop_buttons["basic"].pressed.emit()
	main._attempt_placement(Vector2(400, 300))
	_check(not main.placement_mode and main.server.towers.size() == count and main.server.players["0"].gold == gold, "Results block placement and shop reselection")
	var later: Dictionary = main.server._get_full_state().duplicate(true)
	later.players["0"].score = 99999
	later.stage = 1
	later.wave = 1
	main.server.state_updated.emit(later)
	main._on_game_over("OTHER")
	_check(main.result_title.text == result and main.result_score.text == "Final score: %d" % score and main.result_progress.text == "Stage %d · Wave %d" % [stage, wave], "Later snapshots and duplicate result cannot erase final values")

func _run():
	seed(42)
	root.size = Vector2i(1280, 720)
	var main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	main._on_main_button_pressed("Single Player")
	_fresh(main)
	main.shop_buttons["basic"].pressed.emit()
	main.server.players["0"].score = 1234
	main.server.current_stage = GameConfig.SESSION_STAGES.size() - 1
	main.server.stage_wave = GameConfig.SESSION_STAGES[-1].waves
	main.server._on_wave_completed()
	_terminal(main, "VICTORY", 1234, GameConfig.SESSION_STAGES.size(), GameConfig.SESSION_STAGES[-1].waves)
	await process_frame
	await process_frame
	_layout(main)
	await _capture("victory-1280")
	var old_server = main.server
	var old_root = main.session_root
	main.retry_button.pressed.emit()
	_check(main.server != old_server and main.session_root != old_root, "Retry replaces session ownership")
	_check(old_root.get_parent() == null and old_root.is_queued_for_deletion(), "Old owner detached and queued")
	_check(old_server.state_updated.get_connections().is_empty() and old_server.game_over.get_connections().is_empty(), "Old callbacks disconnected")
	_fresh(main)
	await process_frame
	_check(not is_instance_valid(old_server) and not is_instance_valid(old_root), "Old session destroyed after frame")
	main.shop_buttons["sniper"].pressed.emit()
	main.server.players["0"].score = 77
	main.server.stage_wave = 3
	main.server._apply_life_loss(main.server.players["0"].lives)
	_terminal(main, "DEFEAT", 77, 1, 3)
	await process_frame
	await process_frame
	_layout(main)
	await _capture("defeat-1280")
	root.size = Vector2i(1600, 900)
	await process_frame
	await process_frame
	_layout(main)
	await _capture("defeat-1600")
	main.menu_button.pressed.emit()
	_check(main.main_menu_node.visible and not main.login_menu_node.visible and not main.shop_container.visible and not main.result_overlay.visible, "Main Menu hides game UI")
	_check(main.server == null and main.session_root == null and main.map_engine == null and main.enemy_renderer == null and main.tower_renderer == null and main.projectile_renderer == null, "Menu releases world references")
	_check(not main.preview_node.visible and not main.placement_mode, "Menu has no preview")
	_session_counts(main, 0)
	await process_frame
	await process_frame
	await _capture("menu-1600")
	for i in range(3):
		main._on_main_button_pressed("Single Player")
		_fresh(main)
		main.server._apply_life_loss(main.server.players["0"].lives)
		main.retry_button.pressed.emit()
		_fresh(main)
		main.server._apply_life_loss(main.server.players["0"].lives)
		main.menu_button.pressed.emit()
		_session_counts(main, 0)
		await process_frame
	_check(main.root_ui.get_child_count() == 4, "Transitions reuse one menu/login/shop/result UI")
	main.queue_free()
	await process_frame
	await process_frame
	print("PASS: results, final values, retry, menu, ownership, callbacks, and layout" if failures.is_empty() else "FAIL: " + str(failures.size()) + " result assertions")
	quit(0 if failures.is_empty() else 1)
