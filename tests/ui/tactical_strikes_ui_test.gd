# WHAT: Verify strike selection, drag-path preview, launch/cancel feedback, and cooldown display in the real UI.
# HOW: Drive synthetic mouse drags through _input with a frozen local simulation; capture rendered preview when a display exists.
extends SceneTree

var failures: Array[String] = []

func _initialize():
	call_deferred("_run")

func _check(condition: bool, message: String):
	if not condition:
		failures.append(message)
		push_error(message)

func _refresh(main):
	main._on_server_state_updated(main.server._get_full_state())

func _gold(main, value: int):
	main.server.players["0"].gold = value
	_refresh(main)

func _reset_cooldowns(main):
	main.server.players["0"]["airstrike_cooldown"] = 0.0
	main.server.players["0"]["icestrike_cooldown"] = 0.0
	_refresh(main)

func _cost_label(main, id: String) -> Label:
	return main.shop_buttons[id].get_node("Padding/Content/Details/Cost")

func _button_event(point: Vector2, button: int, pressed: bool) -> InputEventMouseButton:
	var event = InputEventMouseButton.new()
	event.button_index = button
	event.pressed = pressed
	event.global_position = point
	event.position = point
	return event

func _motion(main, point: Vector2):
	var event = InputEventMouseMotion.new()
	event.global_position = point
	event.position = point
	main._input(event)

func _drag_start(main, point: Vector2):
	main._input(_button_event(point, MOUSE_BUTTON_LEFT, true))

func _drag_release(main, point: Vector2):
	main._input(_button_event(point, MOUSE_BUTTON_LEFT, false))

func _drag(main, points: Array):
	_drag_start(main, points[0])
	for i in range(1, points.size()):
		_motion(main, points[i])
	_drag_release(main, points[points.size() - 1])

func _key(main, keycode: int):
	var event = InputEventKey.new()
	event.pressed = true
	event.keycode = keycode
	main._input(event)

func _find_bombers(main) -> Array:
	var result: Array = []
	if main.projectile_renderer == null:
		return result
	for c in main.projectile_renderer.get_children():
		if String(c.name).begins_with("BomberFlyby"):
			result.append(c)
	return result

func _sprite_of(node):
	for ch in node.get_children():
		if ch is Sprite2D:
			return ch
	return node.get_node_or_null("Sprite")

func _find_explosion(main, tex_contains: String):
	if main.projectile_renderer == null:
		return null
	for c in main.projectile_renderer.get_children():
		var s = c.get_script()
		if s != null and s.resource_path == "res://scripts/ui/explosion_effect.gd":
			var sp = _sprite_of(c)
			if sp != null and sp.texture != null and String(sp.texture.resource_path).contains(tex_contains):
				return c
	return null

func _has_effect_script(main, script_path: String) -> bool:
	if main.projectile_renderer == null:
		return false
	for c in main.projectile_renderer.get_children():
		var s = c.get_script()
		if s != null and s.resource_path == script_path:
			return true
	return false

func _layout(main):
	var rect: Rect2 = main.shop_container.get_global_rect()
	_check(is_equal_approx(rect.size.x, 240.0), "Strike layout preserves sidebar width")
	_check(main.root_ui.get_global_rect().grow(1.0).encloses(rect), "Sidebar fits viewport")
	for id in ["airstrike", "icestrike"]:
		var button: Button = main.shop_buttons[id]
		_check(rect.grow(1.0).encloses(button.get_global_rect()), "Strike tile fits sidebar: " + id)
		_check(not button.get_global_rect().intersects(main.placement_status.get_global_rect()), "Strike tile does not overlap status: " + id)
		_check(not button.get_global_rect().intersects(main.placement_hint.get_global_rect()), "Strike tile does not overlap hint: " + id)

func _capture(label: String):
	if DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute("/tmp/opencode/angry-towers")
	await RenderingServer.frame_post_draw
	var path = "/tmp/opencode/angry-towers/strike-" + label + ".png"
	_check(root.get_texture().get_image().save_png(path) == OK, "Save capture")
	print("CAPTURE: " + path)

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
	_reset_cooldowns(main)
	_gold(main, 1000)
	_check(not main.shop_buttons["airstrike"].disabled and not main.shop_buttons["icestrike"].disabled, "Strike tiles enabled")
	_check(_cost_label(main, "airstrike").text.contains("250"), "AIR tile shows cost")
	_check(_cost_label(main, "icestrike").text.contains("150"), "ICE tile shows cost")
	_check(not _cost_label(main, "airstrike").text.contains("development") and not _cost_label(main, "icestrike").text.contains("development"), "Strike tiles no longer in development")

	# AIR: select, drag with preview, release launches.
	main.shop_buttons["airstrike"].pressed.emit()
	_check(main.strike_mode and main.strike_kind == "airstrike", "AIR enters strike mode")
	_check(not main.placement_mode and main.selected_placed_tower_id.is_empty(), "AIR clears placement/selection")
	_check(main.shop_buttons["airstrike"].button_pressed, "AIR tile shows selected state")
	_check(main.placement_status.text.contains("Drag"), "AIR status prompts to drag")
	_layout(main)
	_drag_start(main, Vector2(400, 300))
	_motion(main, Vector2(400, 300))
	_motion(main, Vector2(440, 300))
	_motion(main, Vector2(480, 300))
	_check(main.strike_path.size() == 3, "Drag dedupes consecutive snapped points")
	_check(main.strike_preview.visible and main.strike_preview.points.size() == 3, "AIR path preview visible mid-drag")
	_check(main.strike_preview.default_color.r == main.UI_CYAN.r and main.strike_preview.default_color.g == main.UI_CYAN.g and main.strike_preview.default_color.b == main.UI_CYAN.b, "AIR preview is cyan")
	var glow_preview = main.get_node_or_null("StrikePreviewGlow")
	_check(glow_preview != null and glow_preview is Line2D, "Strike preview glow layer exists")
	_check(main.get_node_or_null("StrikePreview") == main.strike_preview, "Strike preview core layer exists")
	if glow_preview != null:
		_check(glow_preview.visible and glow_preview.points == main.strike_preview.points, "Glow shares points and visibility during drag")
		_check(glow_preview.default_color.a < main.strike_preview.default_color.a and main.strike_preview.default_color.a < 1.0, "Glow alpha < core alpha < 1.0")
		_check(is_equal_approx(glow_preview.default_color.a, 0.25) and is_equal_approx(main.strike_preview.default_color.a, 0.8), "Preview alphas are glow 0.25 and core 0.8")
	await process_frame
	await process_frame
	await _capture("air-drag-1280")
	await _capture("preview-glow-1280")
	_drag_release(main, Vector2(480, 300))
	_check(main.server.players["0"].gold == 750, "AIR launch deducts 250 gold")
	_check(float(main.server.players["0"].airstrike_cooldown) > 0.0, "AIR cooldown set")
	_check(not main.strike_mode and main.strike_kind.is_empty(), "AIR launch exits strike mode")
	_check(not main.strike_preview.visible and main.strike_path.is_empty(), "AIR preview removed on launch")
	_check(main.strike_preview_glow != null and not main.strike_preview_glow.visible, "AIR glow preview removed on launch")
	_check(main.placement_status.text.contains("Airstrike launched"), "AIR success feedback")
	_check(main.shop_buttons["airstrike"].disabled, "AIR tile disabled on cooldown")
	_check(_cost_label(main, "airstrike").text.contains("60"), "AIR tile shows cooldown seconds")
	_check(not main.shop_buttons["icestrike"].disabled, "ICE tile not blocked by AIR cooldown")

	# ICE: separate cooldown, AIR not blocked by ICE once its own cooldown clears.
	main.shop_buttons["icestrike"].pressed.emit()
	_check(main.strike_mode and main.strike_kind == "icestrike", "ICE enters strike mode")
	_drag(main, [Vector2(400, 400), Vector2(440, 400), Vector2(480, 400)])
	_check(main.server.players["0"].gold == 600, "ICE launch deducts 150 gold")
	_check(float(main.server.players["0"].icestrike_cooldown) > 0.0, "ICE cooldown set")
	_check(main.placement_status.text.contains("Icestrike launched"), "ICE success feedback")
	_check(main.shop_buttons["icestrike"].disabled and _cost_label(main, "icestrike").text.contains("45"), "ICE tile shows cooldown and disabled")
	main.server.players["0"]["airstrike_cooldown"] = 0.0
	_refresh(main)
	_check(not main.shop_buttons["airstrike"].disabled, "AIR tile not blocked by ICE cooldown")
	_check(main.shop_buttons["icestrike"].disabled, "ICE tile still blocked by own cooldown")
	_reset_cooldowns(main)
	_check(not main.shop_buttons["airstrike"].disabled and not main.shop_buttons["icestrike"].disabled, "Cooldown expiry re-enables strike tiles")

	# Cancel via Escape mid-drag.
	_gold(main, 1000)
	main.shop_buttons["airstrike"].pressed.emit()
	_drag_start(main, Vector2(400, 300))
	_motion(main, Vector2(440, 300))
	_check(main.strike_preview.visible, "Preview visible before Escape cancel")
	_key(main, KEY_ESCAPE)
	_check(not main.strike_mode and main.strike_path.is_empty() and not main.strike_preview.visible, "Escape cancels strike mode, path, and preview")
	_check(main.server.players["0"].gold == 1000, "Escape cancel deducts no gold")

	# Cancel via right-click mid-drag.
	main.shop_buttons["icestrike"].pressed.emit()
	_drag_start(main, Vector2(400, 400))
	_motion(main, Vector2(440, 400))
	main._input(_button_event(Vector2(440, 400), MOUSE_BUTTON_RIGHT, true))
	_check(not main.strike_mode and main.strike_path.is_empty() and not main.strike_preview.visible, "Right-click cancels strike mode, path, and preview")
	_check(main.server.players["0"].gold == 1000, "Right-click cancel deducts no gold")

	# Selecting a tower tile exits strike mode silently.
	main.shop_buttons["airstrike"].pressed.emit()
	_drag_start(main, Vector2(400, 300))
	_motion(main, Vector2(440, 300))
	main.shop_buttons["basic"].pressed.emit()
	_check(not main.strike_mode and main.strike_path.is_empty() and not main.strike_preview.visible, "Tower tile exits strike mode")
	_check(main.placement_mode and main.selected_item_id == "basic", "Tower tile starts placement")
	main._cancel_placement()

	# Insufficient gold keeps gold, mode, and path with mapped feedback.
	_reset_cooldowns(main)
	_gold(main, 100)
	main.shop_buttons["airstrike"].pressed.emit()
	_check(main.strike_mode, "AIR selectable despite insufficient gold")
	_drag(main, [Vector2(400, 300), Vector2(440, 300), Vector2(480, 300)])
	_check(main.server.players["0"].gold == 100, "Insufficient-gold launch keeps gold")
	_check(main.strike_mode and main.strike_kind == "airstrike", "Insufficient-gold launch keeps strike mode")
	_check(main.strike_path.size() == 3 and main.strike_preview.visible, "Insufficient-gold launch keeps path and preview")
	_check(main.placement_status.text.contains("Not enough gold"), "Insufficient-gold feedback")
	_key(main, KEY_ESCAPE)
	_check(not main.strike_mode, "Escape exits after failed launch")

	# Layout at 1600x900 with ICE preview mid-drag.
	_reset_cooldowns(main)
	_gold(main, 1000)
	root.size = Vector2i(1600, 900)
	main.shop_buttons["icestrike"].pressed.emit()
	_drag_start(main, Vector2(400, 400))
	_motion(main, Vector2(440, 400))
	_motion(main, Vector2(480, 400))
	_check(main.strike_preview.visible, "ICE preview visible at 1600x900")
	_check(main.strike_preview.default_color.r == Color("#bfe9ff").r and main.strike_preview.default_color.g == Color("#bfe9ff").g and main.strike_preview.default_color.b == Color("#bfe9ff").b, "ICE preview is pale ice-blue")
	await process_frame
	await process_frame
	_layout(main)
	await _capture("ice-drag-1600")
	_key(main, KEY_ESCAPE)
	_layout(main)

	# Bomber flyby + ice explosion through the server effects path.
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	# Earlier real launches spawned flyby bombers; let them expire for a clean baseline.
	var baseline_deadline := Time.get_ticks_msec() + 6000
	while not _find_bombers(main).is_empty() and Time.get_ticks_msec() < baseline_deadline:
		await process_frame
	_check(_find_bombers(main).is_empty(), "No stale bombers before flyby effects")
	var bezier_pts: Array = [Vector2(0, 60), Vector2(160, 120), Vector2(320, 60)]
	main.server.effects.append({"type": "airstrike_launch", "duration": 1.2, "bezier": bezier_pts, "spots": [Vector2(160, 90)]})
	main.server.effects.append({"type": "icestrike_launch", "duration": 1.2, "bezier": bezier_pts, "spots": [Vector2(160, 90)]})
	main.server.effects.append({"type": "explosion", "x": 80.0, "y": 90.0})
	main.server.effects.append({"type": "ice_explosion", "x": 120.0, "y": 90.0})
	main.server.effects.append({"type": "sparks", "x": 90.0, "y": 90.0, "vx": 0.0, "vy": 0.0})
	_refresh(main)
	var bombers: Array = _find_bombers(main)
	_check(bombers.size() == 2, "AIR and ICE launch effects spawn bomber nodes")
	var start_pos := Vector2.ZERO
	if not bombers.is_empty():
		var first = bombers[0]
		start_pos = first.position
		_check(start_pos.distance_to(Vector2(0, 240)) < 2.0, "Bomber starts at Bezier p0")
		var bsprite = first.get_node_or_null("Sprite")
		_check(bsprite != null and bsprite.texture != null and bsprite.texture.resource_path == "res://assets/sprites/enemy_plane.png", "Bomber uses enemy plane texture")
		if bsprite != null:
			_check(bsprite.scale.x > 0.55 and bsprite.scale.x < 0.85, "Bomber at ~3x enemy plane size")
	var ice_node = _find_explosion(main, "ice_explosion.png")
	_check(ice_node != null, "ice_explosion node with ice texture created")
	if ice_node != null:
		var isprite = _sprite_of(ice_node)
		_check(isprite != null and isprite.texture != null and isprite.texture.resource_path == "res://assets/sprites/ice_explosion.png", "Ice explosion uses ice texture")
		_check(ice_node.position.distance_to(Vector2(120, 90) * Constants.CELL_SIZE) < 1.0, "Ice explosion at logical spot")
	var reg_node = _find_explosion(main, "explosion_0")
	_check(reg_node != null, "Existing explosion effect unchanged")
	if reg_node != null:
		var rsprite = _sprite_of(reg_node)
		_check(rsprite != null and rsprite.hframes == 4 and rsprite.vframes == 2, "Existing explosion keeps spritesheet framing")
	_check(_has_effect_script(main, "res://scripts/ui/spark_effect.gd"), "Existing spark effect unchanged")
	var mid_checked := false
	var capture_attempted := false
	var fly_deadline := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < fly_deadline:
		await process_frame
		bombers = _find_bombers(main)
		if bombers.is_empty():
			break
		var b0 = bombers[0]
		if not b0.has_meta("flyby_t"):
			continue
		var t := float(b0.get_meta("flyby_t"))
		if t > 0.2 and not mid_checked:
			var pp0: Vector2 = bezier_pts[0] * Constants.CELL_SIZE
			var pp1: Vector2 = bezier_pts[1] * Constants.CELL_SIZE
			var pp2: Vector2 = bezier_pts[2] * Constants.CELL_SIZE
			var u := 1.0 - t
			var expected: Vector2 = u * u * pp0 + 2.0 * u * t * pp1 + t * t * pp2
			_check(b0.position.distance_to(expected) < 3.0, "Bomber follows Bezier mid-flight")
			_check(b0.position.distance_to(start_pos) > 10.0, "Bomber moves along curve")
			var tangent: Vector2 = 2.0 * u * (pp1 - pp0) + 2.0 * t * (pp2 - pp1)
			_check(absf(angle_difference(b0.rotation, tangent.angle())) < 0.05, "Bomber oriented to tangent")
			mid_checked = true
		if t >= 0.35 and t <= 0.65 and not capture_attempted:
			capture_attempted = true
			await _capture("bomber-flyby-1280")
	await process_frame
	await process_frame
	_check(mid_checked, "Bomber observed mid-flight")
	_check(capture_attempted, "Mid-flyby capture attempted")
	_check(_find_bombers(main).is_empty(), "Bomber freed after duration")
	main.queue_free()
	await process_frame
	await process_frame
	print("PASS: tactical strike selection, drag preview, launch/cancel, cooldown, and layout" if failures.is_empty() else "FAIL: " + str(failures.size()) + " tactical strike assertions")
	quit(0 if failures.is_empty() else 1)
