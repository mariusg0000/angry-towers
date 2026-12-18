# WHAT: Verify placed-tower selection, upgrade/sell panel, range display, and feedback in the real UI.
# HOW: Use a frozen local simulation with an empty-grid fixture; drive clicks through _input and buttons through signals at both landscape sizes.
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

func _refresh(main):
	main._on_server_state_updated(main.server._get_full_state())

func _gold(main, value: int):
	main.server.players["0"].gold = value
	_refresh(main)

func _click(main, point: Vector2, button: int = MOUSE_BUTTON_LEFT):
	var event = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = true
	event.global_position = point
	main._input(event)

func _key(main, keycode: int):
	var event = InputEventKey.new()
	event.pressed = true
	event.keycode = keycode
	main._input(event)

func _place(main, tower_type: String, point: Vector2) -> Dictionary:
	main.shop_buttons[tower_type].pressed.emit()
	main._attempt_placement(point)
	main._cancel_placement()
	_refresh(main)
	return main.server._get_full_state().towers.back()

func _snapshot_tower(main, tower_id: String) -> Dictionary:
	for tower in main.server._get_full_state().towers:
		if str(tower.id) == tower_id:
			return tower
	return {}

func _expected_stats(tower_type: String, level: int) -> Dictionary:
	var cfg = GameConfig.TOWERS[tower_type]
	var damage = int(cfg.damage)
	var range_value = float(cfg.range)
	var rps_value = float(cfg.rps)
	if level > 1:
		var tier: Dictionary = cfg.upgrades[level - 2]
		damage = int(float(cfg.damage) * float(tier.damage_mult))
		range_value = float(cfg.range) * float(tier.range_mult)
		rps_value = float(cfg.rps) * float(tier.get("rps_mult", 1.0))
	var firing = "Continuous" if tower_type == "laser" or is_zero_approx(rps_value) else "%s shots/s" % str(rps_value)
	return {"damage": str(damage), "range": str(range_value), "rate": firing}

func _expected_next(tower_type: String, level: int) -> Dictionary:
	var cfg = GameConfig.TOWERS[tower_type]
	var tier: Dictionary = cfg.upgrades[level - 1]
	var next_rps = float(cfg.rps) * float(tier.get("rps_mult", 1.0))
	var firing = "Continuous" if tower_type == "laser" or is_zero_approx(next_rps) else "%s shots/s" % str(next_rps)
	return {"damage": "→ %s" % str(int(float(cfg.damage) * float(tier.damage_mult))), "range": "→ %s" % str(float(cfg.range) * float(tier.range_mult)), "rate": "→ %s" % firing}

func _check_stat_rows(main, tower_type: String, level: int):
	var current = _expected_stats(tower_type, level)
	for key in current:
		_check(main.placed_stat_values[key].text == current[key], "Panel %s row shows Lv%d value" % [key, level])
	if level >= 3:
		for key in main.placed_stat_deltas:
			_check(not main.placed_stat_deltas[key].visible and main.placed_stat_deltas[key].text.is_empty(), "Panel %s delta hidden at max level" % key)
	else:
		var next = _expected_next(tower_type, level)
		for key in next:
			if next[key].trim_prefix("→ ") == current[key]:
				_check(not main.placed_stat_deltas[key].visible and main.placed_stat_deltas[key].text.is_empty(), "Panel %s delta hidden when next equals current" % key)
			else:
				_check(main.placed_stat_deltas[key].visible and main.placed_stat_deltas[key].text == next[key], "Panel %s row shows next-level delta" % key)

func _check_panel_pips(main, level: int):
	var gold_count = 0
	for pip in main.placed_level_pips:
		_check(pip.size_flags_vertical == Control.SIZE_SHRINK_CENTER, "Panel pip shrink-centers vertically (stays square)")
		_check(pip.custom_minimum_size == Vector2(10, 10), "Panel pip minimum is 10x10 square")
		if pip.color == main.UI_GOLD:
			gold_count += 1
		else:
			_check(pip.color == main.UI_PANEL, "Panel unfilled pip is dark")
	_check(main.placed_level_pips.size() == 3 and gold_count == level, "Panel pips gold-filled up to Lv%d" % level)

func _check_map_pips(main, tower_id: String, level: int):
	var container = main.tower_renderer.tower_nodes.get(tower_id)
	_check(container != null, "Renderer has tower node for map pips")
	if container == null:
		return
	_check(container.has_node("LevelPips"), "Tower node has LevelPips under sprite")
	if not container.has_node("LevelPips"):
		return
	var pips = container.get_node("LevelPips")
	_check(not pips.has_node("Backing"), "Map pip row has no backing rect")
	var pip_nodes: Array = []
	for child in pips.get_children():
		if child.name.begins_with("Pip"):
			pip_nodes.append(child)
	_check(pip_nodes.size() == 3, "Map pips has 3 pip nodes")
	_check(pips.visible, "Map pip row always visible")
	var fill_count = 0
	for idx in range(pip_nodes.size()):
		var pip = pip_nodes[idx]
		_check(pip.visible, "Map pip square always visible")
		_check(pip.size == Vector2(5, 5), "Map pip spans 5x5 px")
		_check(pip.color.a == 0.0, "Map pip middle is genuinely transparent")
		for edge_name in ["Top", "Bottom", "Left", "Right"]:
			_check(pip.has_node(edge_name), "Map pip has " + edge_name + " edge strip")
			if pip.has_node(edge_name):
				var strip = pip.get_node(edge_name)
				_check(strip.color == Color.BLACK and strip.visible, "Map pip " + edge_name + " strip is 1 px black")
				_check(mini(int(strip.size.x), int(strip.size.y)) == 1, "Map pip " + edge_name + " strip is 1 px thick")
		for child in pip.get_children():
			if child.name == "Fill" or not child.visible:
				continue
			var center_covered = child.position.x <= 2.0 and child.position.y <= 2.0 and child.position.x + child.size.x > 2.0 and child.position.y + child.size.y > 2.0
			_check(not center_covered, "No solid rect covers the center of a map pip")
		_check(pip.has_node("Fill"), "Map pip has Fill child")
		if pip.has_node("Fill"):
			var map_fill = pip.get_node("Fill")
			if idx < level:
				fill_count += 1
				_check(map_fill.visible, "Filled map pip Fill visible below level")
				_check(map_fill.size == Vector2(3, 3) and map_fill.position == Vector2(1, 1), "Map pip Fill is 3x3 inset 1 px")
				_check(map_fill.color == Color("#6fd3e7"), "Map pip Fill is blue")
			else:
				_check(not map_fill.visible, "Unfilled map pip has no visible fill")
	_check(fill_count == level, "Exactly level fills visible at Lv%d" % level)
	for i in range(1, pip_nodes.size()):
		_check(is_equal_approx(pip_nodes[i].position.x - pip_nodes[i - 1].position.x, 4.0), "Consecutive pips step 4 px (shared outline)")
	if pip_nodes.size() == 3:
		var row_width = pip_nodes[2].position.x + pip_nodes[2].size.x - pip_nodes[0].position.x
		_check(is_equal_approx(row_width, 13.0), "Map pip row width is 13 px")
		var row_center_x = pip_nodes[0].get_global_position().x + row_width / 2.0
		_check(absf(row_center_x - container.get_global_position().x) <= 1.0, "Map pip row centered on tower center")
	_check(pips.get_global_position().y >= container.get_global_position().y, "Map pips sit under the sprite")
	_check(absf((pips.get_global_position().y - container.get_global_position().y) - 30.0) <= 1.0, "Upgrade row top edge 30 px below tower center")

func _check_hp_bar(main, tower_id: String):
	var container = main.tower_renderer.tower_nodes.get(tower_id)
	_check(container != null and container.has_node("HPBar"), "Tower node has HPBar")
	if container == null or not container.has_node("HPBar"):
		return
	var hp_bar = container.get_node("HPBar")
	var center = container.get_global_position()
	_check(not hp_bar.has_node("BG"), "HP bar has no solid background rect")
	_check(absf((hp_bar.get_global_position().x + 8.0) - center.x) <= 1.0, "HP bar horizontally centered on tower center")
	_check(absf((hp_bar.get_global_position().y + 4.0) - (center.y - 30.0)) <= 1.0, "HP bar bottom edge 30 px above tower center")
	_check(absf(hp_bar.get_global_position().y - (center.y - 34.0)) <= 1.0, "HP bar spans y -34..-30 relative to center")
	for edge_data in [["Top", Vector2(0, 0), Vector2(16, 1)], ["Bottom", Vector2(0, 3), Vector2(16, 1)], ["Left", Vector2(0, 1), Vector2(1, 2)], ["Right", Vector2(15, 1), Vector2(1, 2)]]:
		_check(hp_bar.has_node(edge_data[0]), "HP bar has " + edge_data[0] + " outline strip")
		if hp_bar.has_node(edge_data[0]):
			var strip = hp_bar.get_node(edge_data[0])
			_check(strip.color == Color.BLACK and strip.visible, "HP " + edge_data[0] + " strip is black")
			_check(strip.position == edge_data[1] and strip.size == edge_data[2], "HP " + edge_data[0] + " strip is 1 px outline of the 16x4 box")
	for child in hp_bar.get_children():
		if child.name == "Fill" or not child.visible:
			continue
		var center_covered = child.position.x <= 6.0 and child.position.y <= 2.0 and child.position.x + child.size.x > 6.0 and child.position.y + child.size.y > 2.0
		_check(not center_covered, "No solid rect covers the HP bar interior")
	var tower = _snapshot_tower(main, tower_id)
	var pct = clampf(float(tower.get("hp", 1)) / float(tower.get("max_hp", 1)), 0.0, 1.0) if not tower.is_empty() else 1.0
	_check(hp_bar.has_node("Fill"), "HP bar has Fill")
	if hp_bar.has_node("Fill"):
		var hp_fill = hp_bar.get_node("Fill")
		_check(hp_fill.position == Vector2(1, 1), "HP fill anchored at left interior edge")
		_check(is_equal_approx(hp_fill.size.y, 2.0), "HP fill is 2 px tall")
		_check(is_equal_approx(hp_fill.size.x, pct * 14.0), "HP fill width equals pct * 14")
		var expected_color = Color.GREEN if pct > 0.5 else (Color.YELLOW if pct > 0.2 else Color.RED)
		_check(hp_fill.color == expected_color, "HP fill color follows pct thresholds")
	if container.has_node("LevelPips"):
		var hp_bottom_distance = center.y - (hp_bar.get_global_position().y + 4.0)
		var pip_top_distance = container.get_node("LevelPips").get_global_position().y - center.y
		_check(absf(hp_bottom_distance - 30.0) <= 1.0 and absf(pip_top_distance - 30.0) <= 1.0, "HP bar and upgrade row symmetric at 30 px from center")

func _layout(main):
	var sidebar: Rect2 = main.shop_container.get_global_rect()
	_check(is_equal_approx(sidebar.size.x, 240.0), "Panel must preserve sidebar width")
	_check(main.root_ui.get_global_rect().grow(1.0).encloses(sidebar), "Sidebar fits viewport")
	_check(main.placed_panel.visible, "Placed panel visible for layout")
	_check(sidebar.grow(1.0).encloses(main.placed_panel.get_global_rect()), "Placed panel fits sidebar")
	for control in [main.placed_panel, main.placed_title, main.placed_icon, main.upgrade_button, main.sell_button]:
		_check(sidebar.grow(1.0).encloses(control.get_global_rect()), "Placed control fits sidebar: " + control.name)
	for pip in main.placed_level_pips:
		_check(sidebar.grow(1.0).encloses(pip.get_global_rect()), "Panel pip fits sidebar")
		_check(is_equal_approx(pip.size.x, 10.0) and is_equal_approx(pip.size.y, 10.0), "Panel pip stays square 10x10 in layout")
	for key in main.placed_stat_values:
		_check(sidebar.grow(1.0).encloses(main.placed_stat_values[key].get_global_rect()), "Panel stat value fits sidebar: " + key)
		if main.placed_stat_deltas[key].visible:
			_check(sidebar.grow(1.0).encloses(main.placed_stat_deltas[key].get_global_rect()), "Panel stat delta fits sidebar: " + key)
	_check(main.upgrade_button.get_global_rect().position.y < main.sell_button.get_global_rect().position.y, "Upgrade stacked above Sell")
	_check(is_equal_approx(main.upgrade_button.size.x, main.sell_button.size.x), "Action buttons full-width equally")
	_check(main.placed_icon.texture != null, "Panel header shows tower icon")
	for button in main.shop_buttons.values():
		_check(not main.placed_panel.get_global_rect().intersects(button.get_global_rect()), "Placed panel does not cover shop")
	_check(not main.placed_panel.get_global_rect().intersects(main.placement_status.get_global_rect()), "Placed panel does not cover placement feedback")
	if main.tower_info.visible:
		_check(not main.placed_panel.get_global_rect().intersects(main.tower_info.get_global_rect()), "Placed panel does not cover tower info")
	var labels: Array = [main.placed_title]
	for key in main.placed_stat_values:
		labels.append(main.placed_stat_values[key])
		labels.append(main.placed_stat_deltas[key])
	for label in labels:
		if not label.visible or label.text.is_empty():
			continue
		var wrap_width = label.size.x if label.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
		var needed: Vector2 = label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, wrap_width, label.get_theme_font_size("font_size"))
		_check(label.size.x + 1 >= needed.x and label.size.y + 1 >= needed.y, "Placed text fits: " + label.text)

func _capture(label: String):
	if DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute("/tmp/opencode/angry-towers")
	await RenderingServer.frame_post_draw
	var path = "/tmp/opencode/angry-towers/tower-upgrade-sell-" + label + ".png"
	_check(root.get_texture().get_image().save_png(path) == OK, "Save capture")
	print("CAPTURE: " + path)

func _cleared(main, message: String):
	_check(main.selected_placed_tower_id.is_empty(), message + ": selection cleared")
	_check(not main.placed_panel.visible, message + ": panel hidden")
	main._update_placement_preview(Vector2.ZERO)
	_check(not main.preview_node.visible, message + ": range preview hidden")

func _run():
	seed(42)
	root.size = Vector2i(1280, 720)
	var main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main._on_main_button_pressed("Single Player")
	main.server.set_process(false)
	main.set_process(false)
	main.server.map_data = main.server.map_data.duplicate(true)
	main.server.map_data.grid = _empty_grid()
	await process_frame
	await process_frame

	# Place a Basic tower through the shop path and refresh the snapshot.
	_gold(main, 10000)
	var basic_point = Vector2(400, 300)
	var basic_before = _place(main, "basic", basic_point)
	var basic_id = str(basic_before.id)
	_check(main.server.players["0"].gold == 10000 - GameConfig.TOWERS.basic.cost, "Placement spends configured cost")
	_check(not main.placed_panel.visible, "Panel hidden before selection")

	# A foreign tower under the cursor is never selectable.
	var foreign = Tower.new("foreign1", "basic", "1", 200.0, 125.0)
	main.server.towers.append(foreign)
	_refresh(main)
	_click(main, Vector2(800, 500))
	_cleared(main, "Foreign tower click")

	# Clicking the placed Basic tower selects it and shows stats plus range.
	_click(main, basic_point)
	_check(main.selected_placed_tower_id == basic_id, "Own tower selected under cursor")
	_check(main.placed_panel.visible, "Panel shown for selected tower")
	_check(main.placed_title.text == "BASIC · Lv 1", "Panel title shows name and level")
	_check_stat_rows(main, "basic", 1)
	_check_panel_pips(main, 1)
	_check_map_pips(main, basic_id, 1)
	_check_hp_bar(main, basic_id)
	_check(main.placed_icon.texture != null, "Panel header shows tower icon")
	_check(main.upgrade_button.text == "Upgrade · 60 G" and not main.upgrade_button.disabled, "Upgrade button shows snapshot cost")
	_check(main.upgrade_button.get_theme_color("font_color") == main.UI_PANEL, "Affordable upgrade uses dark text on gold")
	_check(main.upgrade_button.get_theme_stylebox("normal").bg_color == main.UI_GOLD, "Upgrade uses gold background")
	_check(main.sell_button.get_theme_color("font_color") == main.UI_DANGER, "Sell uses danger text")
	_check(main.upgrade_button.get_theme_stylebox("focus").border_width_bottom == 2, "Upgrade keeps visible focus border")
	_check(main.sell_button.get_theme_stylebox("focus").border_width_bottom == 2, "Sell keeps visible focus border")
	var sell_value_lv1 = int(_snapshot_tower(main, basic_id).sell_value)
	_check(main.sell_button.text == "Sell · +%d G" % sell_value_lv1, "Sell button shows snapshot sell value")
	main._update_placement_preview(Vector2.ZERO)
	_check(main.preview_node.visible, "Range preview visible for selected tower")
	_check(main.preview_node.position == basic_point, "Range preview centered on tower")
	_check(is_equal_approx(main.range_circle.radius, float(GameConfig.TOWERS.basic.range) * Constants.CELL_SIZE), "Range circle radius equals snapshot range times CELL_SIZE")
	_check(not main.footprint_circle.visible and not main.preview_sprite.visible and not main.placement_symbol.visible, "Only range circle shown for placed tower")
	await process_frame
	await process_frame
	_layout(main)
	await _capture("basic-lv1-1280")

	# Upgrade to Lv2, then Lv3 (max level).
	_gold(main, 1000)
	_click(main, basic_point)
	main.upgrade_button.pressed.emit()
	_check(main.server.players["0"].gold == 940, "Upgrade deducts 60 G once")
	_check(main.placed_title.text == "BASIC · Lv 2", "Panel shows Lv2 after upgrade")
	_check(main.placement_status.text == "✓ Upgraded to Lv 2", "Upgrade success feedback")
	_check_stat_rows(main, "basic", 2)
	_check_panel_pips(main, 2)
	_check_map_pips(main, basic_id, 2)
	_check_hp_bar(main, basic_id)
	_check(main.upgrade_button.text == "Upgrade · 90 G", "Panel shows Lv3 upgrade cost")
	main._update_placement_preview(Vector2.ZERO)
	_check(is_equal_approx(main.range_circle.radius, float(_snapshot_tower(main, basic_id).range) * Constants.CELL_SIZE), "Range circle follows Lv2 range")
	main.upgrade_button.pressed.emit()
	_check(main.server.players["0"].gold == 850, "Second upgrade deducts 90 G once")
	_check(main.placed_title.text == "BASIC · Lv 3", "Panel shows Lv3 after second upgrade")
	_check(main.placement_status.text == "✓ Upgraded to Lv 3", "Second upgrade success feedback")
	_check_stat_rows(main, "basic", 3)
	_check_panel_pips(main, 3)
	_check_map_pips(main, basic_id, 3)
	_check_hp_bar(main, basic_id)
	_check(main.upgrade_button.disabled and main.upgrade_button.text == "Max Level", "Max-level upgrade button disabled")
	_check(main.upgrade_button.get_theme_color("font_disabled_color") == Color(0.55, 0.58, 0.62), "Max-level upgrade uses grey disabled text")
	await process_frame
	await process_frame
	_layout(main)
	await _capture("basic-lv3-1280")

	# Selling credits the snapshot sell value, removes the tower, and clears the panel.
	var sell_value_lv3 = int(_snapshot_tower(main, basic_id).sell_value)
	_check(main.sell_button.text == "Sell · +%d G" % sell_value_lv3, "Sell button shows Lv3 sell value")
	main.sell_button.pressed.emit()
	_check(main.server.players["0"].gold == 850 + sell_value_lv3, "Sell credits snapshot sell value")
	_check(_snapshot_tower(main, basic_id).is_empty(), "Sold tower removed")
	_check(main.placement_status.text == "✓ Sold · +%d G" % sell_value_lv3, "Sell success feedback")
	_cleared(main, "After sell")

	# Insufficient gold rejects the upgrade without changing gold or level.
	_gold(main, 1000)
	var poor_point = Vector2(600, 300)
	var poor = _place(main, "basic", poor_point)
	var poor_id = str(poor.id)
	_gold(main, 50)
	_click(main, poor_point)
	_check(main.placed_panel.visible and main.upgrade_button.text == "Upgrade · 60 G", "Poor panel shows upgrade cost")
	_check(main.upgrade_button.get_theme_color("font_color") == main.UI_DANGER, "Unaffordable upgrade uses danger font")
	_check(not main.upgrade_button.disabled, "Unaffordable upgrade remains clickable")
	main.upgrade_button.pressed.emit()
	_check(main.placement_status.text == "× Not enough gold", "Insufficient gold feedback")
	_check(main.server.players["0"].gold == 50, "Failed upgrade keeps gold")
	_check(int(_snapshot_tower(main, poor_id).level) == 1, "Failed upgrade keeps level")

	# Empty-map click, Escape, and right-click each clear the selection.
	_click(main, Vector2(200, 600))
	_cleared(main, "Empty map click")
	_click(main, poor_point)
	_check(main.selected_placed_tower_id == poor_id, "Tower reselected for Escape test")
	_key(main, KEY_ESCAPE)
	_cleared(main, "Escape")
	_click(main, poor_point)
	_click(main, poor_point, MOUSE_BUTTON_RIGHT)
	_cleared(main, "Right-click")

	# Selecting a shop item hides the panel and restores placement preview behavior.
	_click(main, poor_point)
	main.shop_buttons["sniper"].pressed.emit()
	_check(main.selected_placed_tower_id.is_empty() and not main.placed_panel.visible, "Shop selection clears placed selection")
	_check(main.placement_mode and main.selected_item_id == "sniper", "Shop selection starts placement")
	main._update_placement_preview(poor_point)
	_check(main.preview_node.visible and main.preview_node.position == poor_point, "Placement preview follows cursor again")
	_check(main.range_circle.visible and main.footprint_circle.visible and main.preview_sprite.visible and main.placement_symbol.visible, "Placement preview children restored")
	main._cancel_placement()
	_refresh(main)

	# Laser shows Continuous firing and upgrades without error.
	_gold(main, 1000)
	var laser_point = Vector2(400, 500)
	var laser = _place(main, "laser", laser_point)
	_gold(main, 1000)
	_click(main, laser_point)
	_check(main.selected_placed_tower_id == str(laser.id), "Laser tower selected")
	_check(main.placed_stat_values["rate"].text == "Continuous", "Laser Rate row shows Continuous")
	_check(not main.placed_stat_deltas["rate"].visible and main.placed_stat_deltas["rate"].text.is_empty(), "Laser Rate delta hidden when next equals current")
	_check(main.placed_stat_deltas["damage"].visible and main.placed_stat_deltas["range"].visible, "Laser Damage/Range deltas still shown")
	main.upgrade_button.pressed.emit()
	_check(main.placement_status.text == "✓ Upgraded to Lv 2", "Laser upgrade succeeds")
	_check(main.server.players["0"].gold == 760, "Laser upgrade deducts 240 G")
	_check(main.placed_title.text == "LASER · Lv 2", "Laser panel shows Lv2")

	# Layout holds at 1600x900 with the panel visible.
	root.size = Vector2i(1600, 900)
	await process_frame
	await process_frame
	_layout(main)
	await _capture("laser-1600")

	# Session teardown clears selection, panel, and snapshot.
	main._clear_local_session()
	_check(main.selected_placed_tower_id.is_empty() and main.last_towers.is_empty(), "Session clear drops selection and snapshot")
	_check(not main.placed_panel.visible, "Session clear hides panel")
	main.queue_free()
	await process_frame
	await process_frame
	print("PASS: placed-tower selection, upgrade/sell panel, range, feedback, and layout" if failures.is_empty() else "FAIL: " + str(failures.size()) + " placed-tower UI assertions")
	quit(0 if failures.is_empty() else 1)
