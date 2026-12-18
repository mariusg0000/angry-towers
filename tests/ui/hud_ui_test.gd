# WHAT: Verify HUD resources, stage-local progression, phase transitions, and readable sidebar hierarchy.
# HOW: Drive real simulation wave/stage boundaries deterministically and inspect both supported landscape sizes.
extends SceneTree

var failures: Array[String] = []

func _initialize():
	call_deferred("_run")

func _check(condition: bool, message: String):
	if not condition:
		failures.append(message)
		push_error(message)

func _snapshot(main):
	main._on_server_state_updated(main.server._get_full_state())

func _layout(main):
	var sidebar: Rect2 = main.shop_container.get_global_rect()
	_check(main.root_ui.get_global_rect().grow(1).encloses(sidebar), "Sidebar fits viewport")
	_check(is_equal_approx(sidebar.size.x, 240), "Sidebar width stays 240")
	var labels = [main.hud_label, main.money_label, main.stage_label, main.wave_label, main.phase_label, main.score_label]
	for i in range(labels.size()):
		var label: Label = labels[i]
		var needed: Vector2 = label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size"))
		_check(label.size.x + 1 >= needed.x and label.size.y + 1 >= needed.y, "HUD text fits: " + label.text)
		_check(sidebar.grow(1).encloses(label.get_global_rect()), "HUD label fits sidebar")
		for j in range(i + 1, labels.size()):
			_check(not label.get_global_rect().intersects(labels[j].get_global_rect()), "HUD labels do not overlap")
		for button in main.shop_buttons.values():
			_check(not label.get_global_rect().intersects(button.get_global_rect()), "HUD does not cover shop")
	_check(sidebar.grow(1).encloses(main.tower_info.get_global_rect()), "Selected information fits below shop")
	_check(main.hud_label.get_theme_font_size("font_size") > main.score_label.get_theme_font_size("font_size"), "Lives emphasized over score")
	_check(main.money_label.get_theme_font_size("font_size") > main.score_label.get_theme_font_size("font_size"), "Gold emphasized over score")
	_check(main.wave_label.get_theme_font_size("font_size") > main.score_label.get_theme_font_size("font_size"), "Progression emphasized over score")

func _capture(label: String):
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path = "/tmp/opencode/angry-towers/hud-" + label + ".png"
	_check(root.get_texture().get_image().save_png(path) == OK, "Save HUD capture")
	print("CAPTURE: " + path)

func _run():
	seed(42)
	root.size = Vector2i(1280, 720)
	var main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main._on_main_button_pressed("Single Player")
	main.server.set_process(false)
	main.set_process(false)
	_check(main.hud_label.text == str(GameConfig.GLOBAL.starting_lives), "Initial lives are fresh")
	_check(main.money_label.text == str(GameConfig.GLOBAL.starting_gold) + " G", "Initial gold is fresh")
	_check(main.score_label.text == "0" and main.stage_label.text == "Stage 1" and main.wave_label.text == "Wave 1/4" and main.phase_label.text == "Combat", "Initial progression and phase")
	main.server.players["0"].gold = 0
	main.server.players["0"].lives = 3
	main.server.players["0"].score = 123456
	_snapshot(main)
	main.shop_buttons["sniper"].pressed.emit()
	main._update_placement_preview(Vector2(400, 300))
	for size in [Vector2i(1280, 720), Vector2i(1600, 900)]:
		root.size = size
		main.server.current_stage = 0
		main.server.stage_wave = 1
		main.server.phase = "combat"
		_snapshot(main)
		_check(main.hud_label.text == "3" and main.money_label.text == "0 G" and main.score_label.text == "123456", "Snapshot resources stay accurate")
		await process_frame
		await process_frame
		_layout(main)
		await _capture("combat-" + str(size.x))
		main.server._on_wave_completed()
		_snapshot(main)
		_check(main.phase_label.text == "Between waves" and main.wave_label.text == "Wave 1/4", "Wave delay retains completed wave")
		await process_frame
		await process_frame
		_layout(main)
		await _capture("delay-" + str(size.x))
		main.server.stage_wave = GameConfig.SESSION_STAGES[0].waves
		main.server._on_wave_completed()
		_snapshot(main)
		_check(main.phase_label.text == "Stage transition" and main.stage_label.text == "Stage 1" and main.wave_label.text == "Wave 4/4", "Transition retains completed stage")
		await process_frame
		await process_frame
		_layout(main)
		await _capture("transition-" + str(size.x))
		main.server._start_next_stage()
		_snapshot(main)
		_check(main.phase_label.text == "Combat" and main.stage_label.text == "Stage 2" and main.wave_label.text == "Wave 1/4", "New stage resets local wave")
		main.server.current_stage = 2
		main.server.stage_wave = 1
		_snapshot(main)
		_check(main.stage_label.text == "Stage 3" and main.wave_label.text == "Wave 1/5", "Later stage uses five-wave total")
		main.server.current_stage = 3
		main.server.stage_wave = 5
		main.server.players["0"].gold = 99999
		main.server.players["0"].lives = 20
		main.server.players["0"].score = 999999
		_snapshot(main)
		_check(main.stage_label.text == "Stage 4" and main.wave_label.text == "Wave 5/5", "Final stage uses configured total")
		_check(main.hud_label.text == "20" and main.money_label.text == "99999 G" and main.score_label.text == "999999", "Large resource values stay accurate")
		await process_frame
		await process_frame
		_layout(main)
		await _capture("final-" + str(size.x))
		main.server.players["0"].gold = 0
		main.server.players["0"].lives = 3
		main.server.players["0"].score = 123456
	main.server._on_wave_completed()
	_check(main.result_overlay.visible and main.result_title.text == "VICTORY", "Final stage completion retains results")
	main.queue_free()
	await process_frame
	await process_frame
	print("PASS: HUD resources, stage-local totals, phase boundaries, hierarchy, and layout" if failures.is_empty() else "FAIL: " + str(failures.size()) + " HUD assertions")
	quit(0 if failures.is_empty() else 1)
