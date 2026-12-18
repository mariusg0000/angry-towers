# WHAT: Verify the main-menu difficulty selector drives the generated local map.
# HOW: Select difficulties through the real toggle buttons, start and retry local games, and inspect map_data; capture the menu at 1280x720.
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
	var selector = menu.find_child("DifficultySelector", true, false)
	_check(selector != null, "Difficulty selector exists")
	if selector != null:
		var buttons = selector.get_children()
		for i in range(buttons.size()):
			_check(buttons[i].get_global_rect().size.x > 0, "Difficulty button has size")
			for j in range(i + 1, buttons.size()):
				_check(not buttons[i].get_global_rect().intersects(buttons[j].get_global_rect()), "Difficulty buttons do not overlap")

func _capture():
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path = "/tmp/opencode/angry-towers/map-difficulty-menu-1280.png"
	_check(root.get_texture().get_image().save_png(path) == OK, "Save difficulty menu capture")
	print("CAPTURE: " + path)

func _check_map(main, difficulty: String, min_length: float, max_length: float):
	main.server.set_process(false)
	_check(main.map_engine != null, "Local game has a map engine")
	if main.map_engine == null:
		return
	var map_data: Dictionary = main.map_engine.map_data
	_check(str(map_data.get("difficulty", "")) == difficulty, "Map difficulty is " + difficulty)
	var length := float(map_data.get("path_length", -1.0))
	_check(length >= min_length and length <= max_length, "Map path_length in %s interval" % difficulty)

func _run():
	seed(42)
	if not DirAccess.dir_exists_absolute("/tmp/opencode/angry-towers"):
		DirAccess.make_dir_recursive_absolute("/tmp/opencode/angry-towers")
	root.size = Vector2i(1280, 720)
	var main = load("res://scenes/main/main.tscn").instantiate()
	root.add_child(main)
	main.set_process(false)
	await process_frame
	await process_frame
	var selector = main.main_menu_node.find_child("DifficultySelector", true, false)
	_check(selector != null, "Difficulty selector exists in main menu")
	_check(main.main_menu_node.find_child("DifficultyLabel", true, false) != null and main.main_menu_node.find_child("DifficultyLabel", true, false).text == "Difficulty", "Difficulty label exists")
	_check(main.selected_difficulty == "normal", "Normal is the default difficulty")
	_check(main.difficulty_buttons.size() == 3, "Selector has three difficulty buttons")
	if main.difficulty_buttons.size() == 3:
		_check(main.difficulty_buttons["normal"].button_pressed and not main.difficulty_buttons["easy"].button_pressed and not main.difficulty_buttons["hard"].button_pressed, "Normal selected by default")
		var group: ButtonGroup = main.difficulty_buttons["normal"].button_group
		_check(group != null and group.allow_unpress == false, "Difficulty buttons use an exclusive group")
		_check(group != null and main.difficulty_buttons["easy"].button_group == group and main.difficulty_buttons["hard"].button_group == group, "All difficulty buttons share one group")
		_check(main.difficulty_buttons["normal"].get_theme_stylebox("pressed").bg_color != main.difficulty_buttons["normal"].get_theme_stylebox("normal").bg_color, "Selected difficulty state is visible")
	_layout(main, main.main_menu_node)
	await _capture()
	main.difficulty_buttons["hard"].button_pressed = true
	_check(main.selected_difficulty == "hard", "Selecting Hard updates selected_difficulty")
	_check(main.difficulty_buttons["hard"].button_pressed and not main.difficulty_buttons["normal"].button_pressed, "Hard replaces Normal in the group")
	main.local_play_button.pressed.emit()
	_check_map(main, "hard", 260.0, 340.0)
	main.retry_button.pressed.emit()
	_check(main.selected_difficulty == "hard", "Retry path keeps selected difficulty")
	_check_map(main, "hard", 260.0, 340.0)
	main._return_to_main_menu()
	_check(main.selected_difficulty == "hard" and main.difficulty_buttons["hard"].button_pressed, "Difficulty persists when returning to the menu")
	await process_frame
	await process_frame
	_layout(main, main.main_menu_node)
	main.difficulty_buttons["easy"].button_pressed = true
	_check(main.selected_difficulty == "easy", "Selecting Easy updates selected_difficulty")
	main.local_play_button.pressed.emit()
	_check_map(main, "easy", 460.0, 560.0)
	main._return_to_main_menu()
	main.queue_free()
	await process_frame
	await process_frame
	print("PASS: difficulty selector, map lengths, retry persistence, and layout" if failures.is_empty() else "FAIL: " + str(failures.size()) + " map difficulty assertions")
	quit(0 if failures.is_empty() else 1)
