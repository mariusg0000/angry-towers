# WHAT: Verify visible placement verdicts, purchase effects, and cancellation in the real UI.
# HOW: Use deterministic buildability fixtures and frozen local simulation; capture the rendered feedback when a display exists.
extends SceneTree

var failures: Array[String] = []

func _initialize():
	call_deferred("_run")

func _check(condition: bool, message: String):
	if not condition:
		failures.append(message)
		push_error(message)

func _empty_grid() -> Array:
	var grid: Array = []
	for y in range(Constants.GRID_HEIGHT):
		var row: Array = []
		row.resize(Constants.GRID_WIDTH)
		row.fill(0)
		grid.append(row)
	return grid

func _layout(main):
	var rect: Rect2 = main.shop_container.get_global_rect()
	_check(is_equal_approx(rect.size.x, 240.0), "Feedback must preserve sidebar width")
	_check(main.root_ui.get_global_rect().grow(1.0).encloses(rect), "Sidebar must fit viewport")
	for label in [main.placement_status, main.placement_hint]:
		_check(rect.grow(1.0).encloses(label.get_global_rect()), "Placement copy fits sidebar")
	_check(not main.placement_status.get_global_rect().intersects(main.placement_hint.get_global_rect()), "Status and hint do not overlap")
	for button in main.shop_buttons.values():
		_check(not button.get_global_rect().intersects(main.placement_status.get_global_rect()), "Status does not cover shop")
		_check(not button.get_global_rect().intersects(main.placement_hint.get_global_rect()), "Hint does not cover shop")

func _capture(label: String):
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path = "/tmp/opencode/angry-towers/placement-" + label + ".png"
	_check(root.get_texture().get_image().save_png(path) == OK, "Save capture")
	print("CAPTURE: " + path)

func _rejected(main, point: Vector2, text: String):
	var count: int = main.server.towers.size()
	var gold: int = main.server.players["0"].gold
	main._update_placement_preview(point)
	_check(main.preview_node.visible and main.placement_symbol.text == "×", "Invalid location uses visible cross")
	_check(main.placement_status.text == "× " + text, "Preview explains " + text)
	main._attempt_placement(point)
	_check(main.placement_status.text == "× " + text, "Request explains " + text)
	_check(main.server.towers.size() == count and main.server.players["0"].gold == gold, "Rejected placement has no purchase effects")

func _cancelled(main):
	_check(not main.placement_mode and main.selected_item_id.is_empty() and main.selected_item_type.is_empty(), "Cancel clears placement selection")
	_check(not main.preview_node.visible and not main.placement_hint.visible and main.placement_status.text.is_empty(), "Cancel clears feedback")
	for button in main.shop_buttons.values():
		_check(not button.button_pressed, "Cancel clears selected tiles")

func _run():
	seed(42)
	root.size = Vector2i(1280, 720)
	var main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main._on_main_button_pressed("Single Player")
	main.server.set_process(false)
	main.set_process(false)
	await process_frame
	await process_frame
	main.shop_buttons["basic"].pressed.emit()
	var point = Vector2(400, 300)
	# Capture real terrain before replacing buildability with controlled fixtures.
	main._update_placement_preview(point)
	await process_frame
	await process_frame
	await _capture("terrain-1280")
	main.server.map_data = main.server.map_data.duplicate(true)
	main.server.map_data.grid = _empty_grid()
	main.server.players["0"].gold = 200
	main._update_placement_preview(point)
	_check(main.preview_node.visible and main.placement_symbol.text == "✓", "Valid preview has a checkmark")
	_check(main.placement_status.text == "✓ Ready to place", "Valid preview explains action")
	_check(main.placement_hint.visible and main.placement_hint.text.contains("Esc") and main.placement_hint.text.contains("right-click"), "Selected tower exposes interaction hint")
	_check(main.server.towers.is_empty() and main.server.players["0"].gold == 200, "Preview never purchases")
	await process_frame
	await process_frame
	_layout(main)
	await _capture("valid-1280")
	# Darken the rendered terrain only to check indicator contrast without changing validation.
	main.map_engine.modulate = Color(0.2, 0.2, 0.2, 1.0)
	main._update_placement_preview(Vector2(650, 300))
	await process_frame
	await process_frame
	await _capture("valid-dark-1280")
	main.map_engine.modulate = Color.WHITE
	main._update_placement_preview(point)
	main._attempt_placement(point)
	_check(main.server.towers.size() == 1, "Valid request creates exactly one tower")
	_check(main.server.players["0"].gold == 200 - GameConfig.TOWERS.basic.cost, "Valid request spends configured cost")
	_check(main.placement_status.text == "✓ Tower placed", "Successful request has visible confirmation")
	_rejected(main, point, "Space already occupied")
	_rejected(main, Vector2(-1, 300), "Outside map bounds")
	main.server.map_data.grid = _empty_grid()
	main.server.map_data.grid[75][150] = 1
	_rejected(main, Vector2(600, 300), "Cannot build on the path")
	main.server.map_data.grid = _empty_grid()
	main.server.players["0"].gold = 0
	_rejected(main, Vector2(600, 300), "Not enough gold")
	await process_frame
	await process_frame
	_layout(main)
	await _capture("funds-1280")
	main.map_engine.modulate = Color(0.2, 0.2, 0.2, 1.0)
	await process_frame
	await process_frame
	await _capture("invalid-dark-1280")
	main.map_engine.modulate = Color.WHITE
	main.server.players["0"].gold = 10000
	var tower = main.server.towers[0]
	while main.server.towers.size() < GameConfig.GLOBAL.max_towers_per_player:
		main.server.towers.append(tower)
	_rejected(main, Vector2(600, 300), "Tower limit reached")
	main.server.towers.resize(1)
	var shop_point: Vector2 = main.shop_buttons["sniper"].get_global_rect().get_center()
	main._update_placement_preview(shop_point)
	_check(not main.preview_node.visible, "World preview hides over shop")
	var count: int = main.server.towers.size()
	var gold: int = main.server.players["0"].gold
	var click = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.global_position = shop_point
	main._input(click)
	main._attempt_placement(shop_point)
	main.shop_buttons["sniper"].pressed.emit()
	_check(main.selected_item_id == "sniper", "Shop control still changes selection")
	_check(main.server.towers.size() == count and main.server.players["0"].gold == gold, "Shop interactions never purchase")
	var escape = InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	main._input(escape)
	_cancelled(main)
	main.shop_buttons["basic"].pressed.emit()
	var right = InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	main._input(right)
	_cancelled(main)
	main.shop_buttons["basic"].pressed.emit()
	main.shop_buttons["basic"].pressed.emit()
	_cancelled(main)
	root.size = Vector2i(1600, 900)
	main.shop_buttons["basic"].pressed.emit()
	main._update_placement_preview(Vector2(600, 300))
	await process_frame
	await process_frame
	_layout(main)
	await _capture("valid-1600")
	main.queue_free()
	await process_frame
	await process_frame
	print("PASS: placement feedback, purchases, cancellation, and layout" if failures.is_empty() else "FAIL: " + str(failures.size()) + " placement assertions")
	quit(0 if failures.is_empty() else 1)
