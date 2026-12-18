# WHAT: Verify incomplete online actions remain distinct from unaffordable purchases; delivered strikes enter targeting without spending on selection.
# HOW: Exercise real menu/shop controls and snapshots at both landscape sizes without network requests.
extends SceneTree

var failures: Array[String] = []

func _initialize():
	call_deferred("_run")

func _check(condition: bool, message: String):
	if not condition:
		failures.append(message)
		push_error(message)

func _capture(label: String):
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path = "/tmp/opencode/angry-towers/incomplete-" + label + ".png"
	_check(root.get_texture().get_image().save_png(path) == OK, "Save capture")
	print("CAPTURE: " + path)

func _notice_layout(main, notice):
	_check(main.main_menu_node.visible and notice.is_visible_in_tree() and not main.login_menu_node.visible, "Development status visible before login")
	_check(notice.text.contains("Multiplayer") and notice.text.contains("In development") and notice.text.contains("not available yet"), "Notice identifies incomplete online gameplay")
	_check(notice.get_theme_color("font_outline_color") == Color.BLACK and notice.get_theme_constant("outline_size") == 6, "Notice remains legible over bright artwork")
	_check(main.root_ui.get_global_rect().grow(1).encloses(notice.get_global_rect()), "Menu notice fits viewport")
	for sibling in notice.get_parent().get_children():
		if sibling != notice:
			_check(not notice.get_global_rect().intersects(sibling.get_global_rect()), "Menu notice does not overlap actions")
	for line in notice.text.split("\n"):
		var width = notice.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, notice.get_theme_font_size("font_size")).x
		_check(notice.size.x + 1 >= width, "Menu notice text fits")

func _strike_layout(main):
	for id in ["airstrike", "icestrike"]:
		var button: Button = main.shop_buttons[id]
		var name_label: Label = button.get_node("Padding/Content/Name")
		var cost: Label = button.get_node("Padding/Content/Details/Cost")
		_check(main.shop_container.get_global_rect().grow(1).encloses(button.get_global_rect()), "Strike tile fits sidebar")
		for label in [name_label, cost]:
			var width = label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x
			_check(label.size.x + 1 >= width, "Strike label text fits: " + label.text)
			_check(button.get_global_rect().grow(1).encloses(label.get_global_rect()), "Strike label fits tile")
		_check(not name_label.get_global_rect().intersects(cost.get_global_rect()), "Strike labels do not overlap")

func _run():
	seed(42)
	root.size = Vector2i(1280, 720)
	var main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	var notice: Label = main.main_menu_node.find_child("MultiplayerNotice", true, false)
	await process_frame
	await process_frame
	_notice_layout(main, notice)
	await _capture("menu-1280")
	root.size = Vector2i(1600, 900)
	await process_frame
	await process_frame
	_notice_layout(main, notice)
	await _capture("menu-1600")
	main._on_main_button_pressed("Multiplayer")
	_check(main.login_menu_node.visible and not main.main_menu_node.visible and main.server == null, "Multiplayer retains login navigation without starting gameplay")
	main._on_main_button_pressed("Single Player")
	main.server.set_process(false)
	for gold in [0, GameConfig.GLOBAL.airstrike.cost, GameConfig.GLOBAL.icestrike.cost, 10000]:
		main.server.players["0"].gold = gold
		main._on_server_state_updated(main.server._get_full_state())
		main._cancel_placement()
		for id in ["airstrike", "icestrike"]:
			var button: Button = main.shop_buttons[id]
			var cost: Label = button.get_node("Padding/Content/Details/Cost")
			var strike_cost = int(GameConfig.GLOBAL[id].cost)
			var affordable = gold >= strike_cost
			_check(not button.disabled and not button.button_pressed, "Strike remains enabled at every balance")
			_check(cost.text == ("%d G" % strike_cost if affordable else "! %d G" % strike_cost) and cost.get_theme_color("font_color") == (main.UI_GOLD if affordable else main.UI_DANGER), "Strike cost follows affordability")
			_check(not button.tooltip_text.contains("not available yet"), "Strike no longer explains unavailable action")
			button.pressed.emit()
			_check(main.strike_mode and main.strike_kind == id and button.button_pressed, "Strike selection enters strike mode")
			_check(not main.placement_mode and main.selected_item_id.is_empty() and not main.preview_node.visible, "Strike cannot enter placement")
			_check(main.placement_status.text.contains("Drag"), "Strike selection prompts to drag")
			main._attempt_placement(Vector2(400, 300))
			_check(main.server.players["0"].gold == gold and main.server.towers.is_empty(), "Strike selection cannot spend or create towers")
			main._cancel_strike()
			_check(not main.strike_mode and main.strike_kind.is_empty(), "Strike cancel exits strike mode")
		main.shop_buttons["basic"].pressed.emit()
		_check(main.placement_mode and main.selected_item_id == "basic", "Tower selection remains usable")
		for id in ["airstrike", "icestrike"]:
			main.shop_buttons[id].pressed.emit()
			_check(main.strike_mode and main.strike_kind == id and not main.placement_mode and main.selected_item_id.is_empty() and not main.shop_buttons["basic"].button_pressed, "Strike selection clears tower selection")
			_check(main.selected_placed_tower_id.is_empty() and not main.placed_panel.visible, "Strike selection clears placed selection")
			main._cancel_strike()
			main.shop_buttons["basic"].pressed.emit()
			_check(main.placement_mode and main.selected_item_id == "basic" and main.shop_buttons["basic"].button_pressed, "Tower selection restored after strike cancel")
		main._cancel_placement()
	main.server.players["0"].gold = 0
	main._on_server_state_updated(main.server._get_full_state())
	_check(main.shop_buttons["basic"].get_node("Padding/Content/Details/Cost").text == "! 50 G" and not main.shop_buttons["basic"].disabled, "Funds feedback remains distinct and towers inspectable")
	for size in [Vector2i(1280, 720), Vector2i(1600, 900)]:
		root.size = size
		await process_frame
		await process_frame
		_strike_layout(main)
		await _capture("shop-" + str(size.x))
	main._return_to_main_menu()
	await process_frame
	_notice_layout(main, notice)
	main.queue_free()
	await process_frame
	await process_frame
	print("PASS: incomplete-feature boundaries and layout" if failures.is_empty() else "FAIL: " + str(failures.size()) + " incomplete-feature assertions")
	quit(0 if failures.is_empty() else 1)
