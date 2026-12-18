# WHAT: Verify selected-tower information reflects configuration and real firing contracts.
# HOW: Drive selection and gold snapshots, inspect sidebar geometry at both landscape sizes, and preserve existing gameplay ownership.
extends SceneTree

var failures: Array[String] = []

func _initialize():
	call_deferred("_run")

func _check(condition: bool, message: String):
	if not condition:
		failures.append(message)
		push_error(message)

func _gold(main, value: int):
	main.server.players["0"].gold = value
	main._on_server_state_updated(main.server._get_full_state())

func _clear(main):
	_check(not main.tower_info.visible and main.tower_info_icon.texture == null, "Cancellation clears panel and icon")
	for label in [main.tower_info_title, main.tower_info_role, main.tower_info_stats, main.tower_info_funds]:
		_check(label.text.is_empty(), "Cancellation clears contextual text")

func _layout(main):
	var sidebar: Rect2 = main.shop_container.get_global_rect()
	_check(main.root_ui.get_global_rect().grow(1).encloses(sidebar), "Sidebar fits viewport")
	_check(is_equal_approx(sidebar.size.x, 240), "Sidebar width unchanged")
	_check(sidebar.grow(1).encloses(main.tower_info.get_global_rect()), "Information fits sidebar")
	for control in [main.placement_status, main.placement_hint]:
		_check(not main.tower_info.get_global_rect().intersects(control.get_global_rect()), "Information does not cover placement feedback")
	for button in main.shop_buttons.values():
		_check(not main.tower_info.get_global_rect().intersects(button.get_global_rect()), "Information does not cover shop")
	var labels = [main.tower_info_title, main.tower_info_role, main.tower_info_stats, main.tower_info_funds]
	for i in range(labels.size()):
		var label: Label = labels[i]
		if not label.visible:
			continue
		var needed: Vector2 = label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size"))
		_check(label.size.x + 1 >= needed.x and label.size.y + 1 >= needed.y, "Contextual text fits: " + label.text)
		_check(sidebar.grow(1).encloses(label.get_global_rect()), "Contextual label fits sidebar")
		for j in range(i + 1, labels.size()):
			if labels[j].visible:
				_check(not label.get_global_rect().intersects(labels[j].get_global_rect()), "Contextual labels do not overlap")
	_check(not main.tower_info_icon.get_global_rect().intersects(main.tower_info_title.get_global_rect()), "Identity icon and title do not overlap")

func _capture(label: String):
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path = "/tmp/opencode/angry-towers/tower-info-" + label + ".png"
	_check(root.get_texture().get_image().save_png(path) == OK, "Save contextual capture")
	print("CAPTURE: " + path)

func _run():
	seed(42)
	root.size = Vector2i(1280, 720)
	var main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main._on_main_button_pressed("Single Player")
	main.server.set_process(false)
	main.set_process(false)
	_clear(main)
	_gold(main, 0)
	var roles = ["Single-target projectiles", "Long-range single-target shots", "Piercing damage budget", "Hits that slow enemies", "Rapid single-target shots", "Beam; pauses to cool", "Instant single-target bolts", "Area damage on impact"]
	for size in [Vector2i(1280, 720), Vector2i(1600, 900)]:
		root.size = size
		var index = 0
		for id in GameConfig.TOWERS:
			main.shop_buttons[id].pressed.emit()
			main._update_placement_preview(Vector2(400, 300))
			var cfg = GameConfig.TOWERS[id]
			_check(main.tower_info.visible, "Selected tower shows information")
			_check(main.tower_info_title.text == "%s · %d G" % [cfg.name.to_upper(), cfg.cost], "Configured identity and cost")
			_check(main.tower_info_role.text == roles[index], "Verified mechanical role: " + id)
			_check(main.tower_info_icon.texture == main.shop_buttons[id].get_node("Padding/Content/Details/Icon").texture, "Existing tower icon reused")
			var rate = "Continuous" if id == "laser" else "%s shots/s" % str(cfg.rps)
			_check(main.tower_info_stats.text == "Range %s units · %s" % [str(cfg.range), rate], "Configured range and correct firing mode")
			_check(main.tower_info_funds.text == "Need %d G more" % cfg.cost and main.tower_info_funds.visible, "Missing funds derived from balance")
			await process_frame
			await process_frame
			_layout(main)
			if id in ["sniper", "laser", "slow"]:
				await _capture(id + "-" + str(size.x))
			main._cancel_placement()
			_clear(main)
			index += 1
	main.shop_buttons["sniper"].pressed.emit()
	_gold(main, 149)
	_check(main.tower_info_funds.text == "Need 1 G more", "Snapshots refresh missing amount")
	_gold(main, 150)
	_check(not main.tower_info_funds.visible and main.tower_info_funds.text.is_empty(), "Exact affordability clears missing amount")
	_gold(main, 10000)
	_check(main.selected_item_id == "sniper" and main.tower_info.visible and not main.tower_info_funds.visible, "High balance preserves selection")
	main.shop_buttons["airstrike"].pressed.emit()
	_check(main.strike_mode and main.strike_kind == "airstrike" and not main.placement_mode and main.selected_item_id.is_empty(), "Strike selection enters strike mode")
	_check(not main.tower_info.visible and main.tower_info_title.text.is_empty(), "Strike selection clears tower details")
	_check(main.selected_placed_tower_id.is_empty(), "Strike selection clears placed selection")
	_check(main.server.towers.is_empty() and main.server.players["0"].gold == 10000, "Inspection never purchases")
	var escape = InputEventKey.new()
	escape.pressed = true
	escape.keycode = KEY_ESCAPE
	main._input(escape)
	_clear(main)
	main.shop_buttons["basic"].pressed.emit()
	main.shop_buttons["basic"].pressed.emit()
	_clear(main)
	main.shop_buttons["laser"].pressed.emit()
	main.server._apply_life_loss(main.server.players["0"].lives)
	_clear(main)
	main.menu_button.pressed.emit()
	_clear(main)
	main.queue_free()
	await process_frame
	await process_frame
	print("PASS: contextual tower configuration, mechanics, funds, cancellation, and layout" if failures.is_empty() else "FAIL: " + str(failures.size()) + " tower-information assertions")
	quit(0 if failures.is_empty() else 1)
