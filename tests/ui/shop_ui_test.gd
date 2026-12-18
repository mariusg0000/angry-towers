# WHAT: Check shop selection, affordability, and layout against the real game scene.
# HOW: Drive local state snapshots without a backend; capture viewports only when a display is available.
extends SceneTree

var failures: Array[String] = []

func _initialize():
	call_deferred("_run")

func _check(condition: bool, message: String):
	if not condition:
		failures.append(message)
		push_error(message)

func _set_gold(main, gold: int):
	main.server.players["0"].gold = gold
	main._on_server_state_updated(main.server._get_full_state())

func _check_layout(main):
	var shop_rect: Rect2 = main.shop_container.get_global_rect()
	_check(is_equal_approx(shop_rect.size.x, 240.0), "Sidebar must remain 240 logical pixels wide")
	_check(main.root_ui.get_global_rect().grow(1.0).encloses(shop_rect), "Sidebar must fit the UI viewport")
	var buttons: Array = main.shop_buttons.values()
	for i in range(buttons.size()):
		var button: Button = buttons[i]
		_check(shop_rect.grow(1.0).encloses(button.get_global_rect()), "Shop entry must fit sidebar: " + str(i))
		_check(button.size.x >= 108.0 and button.size.y >= 72.0, "Shop entry minimum size")
		for j in range(i + 1, buttons.size()):
			_check(not button.get_global_rect().intersects(buttons[j].get_global_rect()), "Shop entries must not overlap")
	for id in GameConfig.TOWERS.keys():
		var button: Button = main.shop_buttons[id]
		var title: Label = button.get_node("Padding/Content/Name")
		var details: HBoxContainer = button.get_node("Padding/Content/Details")
		var cost: Label = details.get_node("Cost")
		var icon: TextureRect = details.get_node("Icon")
		_check(title.get_theme_font_size("font_size") >= 14, "Readable tower name: " + id)
		_check(title.text.ends_with(GameConfig.TOWERS[id].name.to_upper()), "Complete tower name: " + id)
		for label in [title, cost]:
			var needed: Vector2 = label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size"))
			_check(label.size.x + 1.0 >= needed.x and label.size.y + 1.0 >= needed.y, "Text must fit: " + label.text)
			_check(button.get_global_rect().grow(1.0).encloses(label.get_global_rect()), "Label must fit its tile: " + label.text)
		_check(not title.get_global_rect().intersects(details.get_global_rect()), "Name and purchase row must not overlap: " + id)
		_check(not icon.get_global_rect().intersects(cost.get_global_rect()), "Icon and price must not overlap: " + id)
		_check(button.modulate == Color.WHITE and icon.modulate == Color.WHITE, "Affordability must not tint the tile or icon: " + id)

func _capture(label: String):
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var path = "/tmp/opencode/angry-towers/" + label + ".png"
	_check(image.save_png(path) == OK, "Save capture: " + path)
	print("CAPTURE: " + path)

func _finish(main, baseline: bool = false):
	main.queue_free()
	await process_frame
	await process_frame
	if failures.is_empty():
		print("BASELINE: captured; no UI acceptance assertions run" if baseline else "PASS: shop UI behavior and layout assertions")
	else:
		print("FAIL: " + str(failures.size()) + " shop UI assertions")
	quit(0 if failures.is_empty() else 1)

func _run():
	seed(42)
	root.size = Vector2i(1280, 720)
	var main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main._on_main_button_pressed("Single Player")
	main.server.set_process(false)
	main.set_process(false)
	_set_gold(main, 200)
	await process_frame
	await process_frame
	if "--capture-only" in OS.get_cmdline_user_args():
		await _capture("shop-baseline-1280")
		root.size = Vector2i(1600, 900)
		await process_frame
		await process_frame
		await _capture("shop-baseline-1600")
		await _finish(main, true)
		return

	_check(main.shop_buttons.size() == 10, "Keep all eight towers and two existing strike entries")
	_check_layout(main)
	var basic: Button = main.shop_buttons["basic"]
	var sniper: Button = main.shop_buttons["sniper"]
	var basic_cost: Label = basic.get_node("Padding/Content/Details/Cost")
	var sniper_cost: Label = sniper.get_node("Padding/Content/Details/Cost")
	_set_gold(main, 49)
	_check(basic_cost.text == "! 50 G", "Insufficient funds need an explicit price indicator")
	_check(basic_cost.get_theme_color("font_color") == Color("#ed8b85"), "Mark only unaffordable price as danger")
	_check(not basic.disabled, "Unaffordable towers remain inspectable")
	_set_gold(main, 50)
	_check(basic_cost.text == "50 G", "Affordability threshold clears insufficient-funds marker")
	_check(basic_cost.get_theme_color("font_color") == Color("#e4bc68"), "Affordable price uses gold")
	_set_gold(main, 150)
	basic.pressed.emit()
	_check(basic.button_pressed and basic.get_node("Padding/Content/Name").text == "✓ BASIC", "Selected item has persistent native and text states")
	main._on_server_state_updated(main.server._get_full_state())
	_check(basic.button_pressed, "State snapshots preserve selection")
	sniper.pressed.emit()
	_check(sniper.button_pressed and not basic.button_pressed, "Changing selection clears the previous button")
	_check(basic.get_node("Padding/Content/Name").text == "BASIC", "Changing selection removes the old checkmark")
	_set_gold(main, 149)
	_check(sniper.button_pressed and sniper_cost.text == "! 150 G", "Selected and unaffordable states remain independent")
	sniper.grab_focus()
	await process_frame
	await process_frame
	_check(sniper.has_focus(), "Shop button supports keyboard focus")
	var focus_style: StyleBoxFlat = sniper.get_theme_stylebox("focus")
	_check(focus_style.border_width_left >= 2, "Keyboard focus has an explicit outline")
	_check_layout(main)
	await _capture("shop-selected-1280")
	main._cancel_placement()
	_check(not main.placement_mode and main.selected_item_id.is_empty() and not main.preview_node.visible, "Cancellation clears placement state")
	for button in main.shop_buttons.values():
		_check(not button.button_pressed, "Cancellation clears every button selection")

	_set_gold(main, 0)
	for id in GameConfig.TOWERS.keys():
		var button: Button = main.shop_buttons[id]
		button.pressed.emit()
		await process_frame
		await process_frame
		_check(button.button_pressed and not button.disabled, "Unaffordable tower can still be selected: " + id)
		_check_layout(main)
	_check(main.server.towers.is_empty() and main.server.players["0"].gold == 0, "Inspection must not place towers or spend gold")
	main._cancel_placement()
	_set_gold(main, 200)
	sniper.release_focus()
	await process_frame
	await process_frame
	await _capture("shop-normal-1280")
	basic.disabled = true
	var disabled_style: StyleBoxFlat = basic.get_theme_stylebox("disabled")
	var normal_style: StyleBoxFlat = basic.get_theme_stylebox("normal")
	_check(disabled_style.bg_color != normal_style.bg_color, "Disabled controls have a distinct style")
	await _capture("shop-disabled-style-1280")
	basic.disabled = false
	root.size = Vector2i(1600, 900)
	main.shop_buttons["piercer"].pressed.emit()
	await process_frame
	await process_frame
	_check_layout(main)
	await _capture("shop-selected-1600")
	main._cancel_placement()
	await _finish(main)
