# WHAT: Verify menu hierarchy, login labels, keyboard navigation, and visible authentication feedback.
# HOW: Substitute a signal-compatible network double; capture both landscape sizes without contacting a backend.
extends SceneTree

var failures: Array[String] = []

func _initialize():
	call_deferred("_run")

func _check(condition: bool, message: String):
	if not condition:
		failures.append(message)
		push_error(message)

func _layout(main, menu):
	var card: Control = menu.get_child(0)
	_check(main.root_ui.get_global_rect().grow(1).encloses(card.get_global_rect()), "Menu card fits viewport")
	var content = card.get_child(0)
	var controls = content.get_children()
	for i in range(controls.size()):
		var control: Control = controls[i]
		_check(card.get_global_rect().grow(1).encloses(control.get_global_rect()), "Control fits card")
		for j in range(i + 1, controls.size()):
			_check(not control.get_global_rect().intersects(controls[j].get_global_rect()), "Menu controls do not overlap")
		if control is Label and control.autowrap_mode == TextServer.AUTOWRAP_OFF:
			for line in control.text.split("\n"):
				var width = control.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, control.get_theme_font_size("font_size")).x
				_check(control.size.x + 1 >= width, "Menu label text fits")
	_check(card.get_theme_stylebox("panel").bg_color == main.UI_PANEL, "Menu uses graphite panel")

func _capture(label: String):
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path = "/tmp/opencode/angry-towers/menu-" + label + ".png"
	_check(root.get_texture().get_image().save_png(path) == OK, "Save menu capture")
	print("CAPTURE: " + path)

func _run():
	var network = root.get_node("NetworkManager")
	network.set_script(load("res://tests/ui/menu_network_double.gd"))
	root.size = Vector2i(1280, 720)
	var main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	await process_frame
	_check(main.local_play_button.has_focus(), "Local play receives initial focus")
	_check(main.local_play_button.get_theme_stylebox("normal").border_color == main.UI_CYAN, "Local play is primary")
	_check(main.multiplayer_button.get_theme_stylebox("normal").border_color != main.UI_CYAN, "Multiplayer is secondary")
	_check(main.local_play_button.find_next_valid_focus() == main.multiplayer_button, "Main menu keyboard order")
	for size in [Vector2i(1280, 720), Vector2i(1600, 900)]:
		root.size = size
		await process_frame
		await process_frame
		_layout(main, main.main_menu_node)
		await _capture("main-" + str(size.x))
		main.multiplayer_button.pressed.emit()
		_check(main.login_menu_node.visible and not main.main_menu_node.visible and main.server == null, "Login navigation creates no local game")
		_check(main.user_input.has_focus(), "Login entry focuses username")
		_check(main.login_menu_node.find_child("UsernameLabel", true, false).text == "Username", "Username has visible label")
		_check(main.login_menu_node.find_child("PasswordLabel", true, false).text == "Password", "Password has visible label")
		_check(main.pass_input.secret, "Password stays masked")
		var order = [main.user_input, main.pass_input, main.login_button, main.back_button]
		for i in range(order.size() - 1):
			_check(order[i].find_next_valid_focus() == order[i + 1], "Login keyboard order")
		for control in order:
			control.grab_focus()
			_check(control.has_focus() and control.get_theme_stylebox("focus").border_color == main.UI_GOLD, "Keyboard focus is visible")
		_check(main.pass_input.find_prev_valid_focus() == main.user_input, "Reverse field navigation")
		_check(main.user_input.custom_minimum_size.x >= 360 and main.pass_input.custom_minimum_size.x >= 360, "Fields have adequate width")
		main.user_input.text = "ui-player"
		main.pass_input.text = "test-only-password"
		main.login_button.pressed.emit()
		_check(network.submitted.back() == ["ui-player", "test-only-password"], "Credentials submitted through current boundary")
		_check(main.status_label.text == "Signing in…" and main.status_label.is_visible_in_tree(), "Request progress visible")
		await process_frame
		await process_frame
		_layout(main, main.login_menu_node)
		await _capture("progress-" + str(size.x))
		network.login_failed.emit("Invalid credentials. Please try again.")
		_check(main.status_label.text == "Invalid credentials. Please try again." and main.status_label.get_theme_color("font_color") == main.UI_DANGER, "Received failure visible")
		await process_frame
		await process_frame
		_layout(main, main.login_menu_node)
		await _capture("error-" + str(size.x))
		main.login_button.pressed.emit()
		_check(main.status_label.text == "Signing in…", "Retry restores request progress")
		network.login_success.emit("ui-player", "test-token")
		_check(main.status_label.text == "Signed in as ui-player. Online gameplay is in development." and main.status_label.get_theme_color("font_color") == main.UI_CYAN, "Success visible without claiming online gameplay")
		_check(network.relay_users.back() == "ui-player" and main.server == null, "Existing relay boundary retained without gameplay")
		await process_frame
		await process_frame
		_layout(main, main.login_menu_node)
		await _capture("success-" + str(size.x))
		main.back_button.pressed.emit()
		_check(main.main_menu_node.visible and not main.login_menu_node.visible and main.server == null, "Back restores menu without game")
		_check(main.pass_input.text.is_empty() and main.local_play_button.has_focus(), "Back clears password and restores focus")
		var relay_count = network.relay_users.size()
		network.login_success.emit("late-user", "late-token")
		network.login_failed.emit("Late failure")
		_check(network.relay_users.size() == relay_count and main.main_menu_node.visible, "Late outcomes do not act after leaving login")
	main.local_play_button.pressed.emit()
	main.server.set_process(false)
	_check(main.server != null and main.shop_container.visible and not main.main_menu_node.visible and not main.login_menu_node.visible, "Primary action starts local game")
	main._return_to_main_menu()
	_check(main.local_play_button.has_focus(), "Session exit restores menu focus")
	main.queue_free()
	await process_frame
	await process_frame
	print("PASS: menu hierarchy, labeled login, focus, Back, and signal-driven feedback" if failures.is_empty() else "FAIL: " + str(failures.size()) + " menu assertions")
	quit(0 if failures.is_empty() else 1)
