extends Node2D

const UI_PANEL = Color("#151d26")
const UI_CARD = Color("#202c38")
const UI_TEXT = Color("#e6edf3")
const UI_GOLD = Color("#e4bc68")
const UI_CYAN = Color("#63d4df")
const UI_DANGER = Color("#ed8b85")

# main.gd - UI, GameServer și Plasare Turnuri cu Preview Vizual (Range & Footprint)

var main_menu_node: CenterContainer
var login_menu_node: CenterContainer
var status_label: Label
var user_input: LineEdit
var pass_input: LineEdit
var local_play_button: Button
var multiplayer_button: Button
var selected_difficulty: String = "normal"
var difficulty_buttons: Dictionary = {} # difficulty -> Button
var login_button: Button
var back_button: Button

var root_ui: Control
var hud_label: Label
var money_label: Label
var wave_label: Label
var stage_label: Label
var phase_label: Label
var score_label: Label
var shop_container: PanelContainer
var shop_buttons: Dictionary = {} # id -> Button
var server: Node # GameServer
var enemy_renderer: Node2D
var tower_renderer: Node2D
var projectile_renderer: Node2D
var map_engine: Node # MapEngine
var session_root: Node2D
var result_overlay: Panel
var result_title: Label
var result_score: Label
var result_progress: Label
var retry_button: Button
var menu_button: Button

# Logică Plasare
var placement_mode: bool = false
var selected_item_id: String = ""
var selected_item_type: String = ""
var preview_node: Node2D
var range_circle: Node2D
var footprint_circle: Node2D
var preview_sprite: Sprite2D
var placement_symbol: Label
var placement_status: Label
var placement_hint: Label
var tower_info: VBoxContainer
var tower_info_icon: TextureRect
var tower_info_title: Label
var tower_info_role: Label
var tower_info_stats: Label
var tower_info_funds: Label
var last_towers: Array = []
var selected_placed_tower_id: String = ""
var placed_panel: PanelContainer
var placed_icon: TextureRect
var placed_title: Label
var placed_level_pips: Array = []
var placed_stat_values: Dictionary = {} # stat key -> Label
var placed_stat_deltas: Dictionary = {} # stat key -> Label
var upgrade_button: Button
var sell_button: Button
# Tactical strike mode (alongside placement, mutually exclusive)
var strike_mode: bool = false
var strike_kind: String = ""
var strike_path: Array = []
var strike_dragging: bool = false
var strike_preview: Line2D
var strike_preview_glow: Line2D
var last_strike_cooldowns: Dictionary = {"airstrike": 0.0, "icestrike": 0.0}

func _ready():
	var map_width = 1280.0
	var bg = Sprite2D.new()
	bg.texture = load("res://assets/sprites/background.jpg")
	bg.position = Vector2(1280.0 / 2.0, 720 / 2.0) 
	var screen_size = Vector2(1280.0, 720)
	var tex_size = bg.texture.get_size()
	if tex_size.x > 0: 
		var s_x = screen_size.x / tex_size.x
		var s_y = screen_size.y / tex_size.y
		bg.scale = Vector2(max(s_x, s_y), max(s_x, s_y))
	add_child(bg)
	
	var ui_layer = CanvasLayer.new()
	add_child(ui_layer)
	
	root_ui = Control.new()
	root_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(root_ui)
	
	_build_main_menu(root_ui)
	_build_login_menu(root_ui)
	NetworkManager.login_success.connect(_on_login_success)
	NetworkManager.login_failed.connect(_on_login_failed)
	_build_shop(root_ui)
	_build_result_overlay(root_ui)
	
	main_menu_node.visible = true
	login_menu_node.visible = false
	shop_container.visible = false
	
	_init_preview_system()
	local_play_button.grab_focus()

func _init_preview_system():
	preview_node = Node2D.new()
	preview_node.z_index = 100 # Mereu deasupra hărții
	preview_node.z_as_relative = false
	preview_node.visible = false
	add_child(preview_node)
	
	# 1. Raza de atac (Fire Range)
	range_circle = Node2D.new()
	range_circle.script = load("res://scripts/ui/draw_circle.gd")
	preview_node.add_child(range_circle)
	
	# 2. Amprenta la sol (Footprint)
	footprint_circle = Node2D.new()
	footprint_circle.script = load("res://scripts/ui/draw_circle.gd")
	preview_node.add_child(footprint_circle)
	
	# 3. Sprite-ul turnului
	preview_sprite = Sprite2D.new()
	preview_sprite.modulate = Color(1, 1, 1, 0.6)
	preview_node.add_child(preview_sprite)
	placement_symbol = Label.new()
	placement_symbol.position = Vector2(-12, -52)
	placement_symbol.add_theme_font_size_override("font_size", 28)
	placement_symbol.add_theme_color_override("font_outline_color", Color.BLACK)
	placement_symbol.add_theme_constant_override("outline_size", 6)
	placement_symbol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_node.add_child(placement_symbol)
	strike_preview_glow = Line2D.new()
	strike_preview_glow.name = "StrikePreviewGlow"
	strike_preview_glow.z_index = 100
	strike_preview_glow.z_as_relative = false
	strike_preview_glow.width = 12.0
	strike_preview_glow.antialiased = true
	strike_preview_glow.joint_mode = Line2D.LINE_JOINT_ROUND
	strike_preview_glow.begin_cap_mode = Line2D.LINE_CAP_ROUND
	strike_preview_glow.end_cap_mode = Line2D.LINE_CAP_ROUND
	strike_preview_glow.visible = false
	add_child(strike_preview_glow)
	strike_preview = Line2D.new()
	strike_preview.name = "StrikePreview"
	strike_preview.z_index = 100
	strike_preview.z_as_relative = false
	strike_preview.width = 5.0
	strike_preview.antialiased = true
	strike_preview.joint_mode = Line2D.LINE_JOINT_ROUND
	strike_preview.begin_cap_mode = Line2D.LINE_CAP_ROUND
	strike_preview.end_cap_mode = Line2D.LINE_CAP_ROUND
	strike_preview.visible = false
	add_child(strike_preview)

func _process(_dt):
	_update_placement_preview(get_global_mouse_position())

# WHAT: Present the existing simulation verdict without purchasing a tower.
# HOW: Hide world feedback over the shop and add funds validation only after the geometry verdict, matching purchase precedence.
func _update_placement_preview(m_pos: Vector2):
	if strike_mode:
		preview_node.visible = false
		return
	if not placement_mode:
		var placed = _find_snapshot_tower(selected_placed_tower_id)
		if placed.is_empty():
			preview_node.visible = false
			return
		preview_node.position = Vector2(float(placed.x), float(placed.y)) * Constants.CELL_SIZE
		preview_node.visible = true
		range_circle.visible = true
		footprint_circle.visible = false
		preview_sprite.visible = false
		placement_symbol.visible = false
		range_circle.call("setup", float(placed.range) * Constants.CELL_SIZE)
		range_circle.call("set_color", Color(1, 1, 1, 0.15))
		return
	if selected_item_type != "tower":
		preview_node.visible = false
		return
	if shop_container.get_global_rect().has_point(m_pos):
		preview_node.visible = false
		placement_status.text = "Choose a map location"
		placement_status.add_theme_color_override("font_color", UI_TEXT)
		return
	preview_node.position = m_pos
	preview_node.visible = true
	range_circle.visible = true
	footprint_circle.visible = true
	preview_sprite.visible = true
	placement_symbol.visible = true
	var gx = (m_pos.x / Constants.CELL_SIZE) - (Constants.TOWER_SIZE / 2.0)
	var gy = (m_pos.y / Constants.CELL_SIZE) - (Constants.TOWER_SIZE / 2.0)
	var result = server.can_place_tower("0", selected_item_id, gx, gy)
	if result.success and server.players["0"].gold < GameConfig.TOWERS[selected_item_id].cost:
		result = {"success": false, "reason": "No Gold"}
	_show_placement_feedback(result)
	range_circle.call("set_color", Color(1, 1, 1, 0.15))
	var color = UI_CYAN if result.success else UI_DANGER
	color.a = 0.6
	footprint_circle.call("set_color", color)

func _show_placement_feedback(result: Dictionary):
	var messages = {
		"OK": "Ready to place",
		"Placed": "Tower placed",
		"On Path": "Cannot build on the path",
		"Occupied": "Space already occupied",
		"Out of Bounds": "Outside map bounds",
		"No Gold": "Not enough gold",
		"Limit Reached": "Tower limit reached",
		"Game Over": "Game over"
	}
	var symbol = "✓" if result.success else "×"
	var color = UI_CYAN if result.success else UI_DANGER
	placement_symbol.text = symbol
	placement_symbol.add_theme_color_override("font_color", color)
	placement_status.text = symbol + " " + messages[result.reason]
	placement_status.add_theme_color_override("font_color", color)

func _input(event):
	if strike_mode:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_cancel_strike()
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if not shop_container.get_global_rect().has_point(event.global_position):
					strike_dragging = true
					_add_strike_point(event.global_position)
			elif strike_dragging:
				strike_dragging = false
				if not strike_path.is_empty():
					_launch_strike()
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel_strike()
		elif event is InputEventMouseMotion and strike_dragging:
			_add_strike_point(event.global_position)
		return
	if placement_mode:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_cancel_placement()
		elif event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_LEFT:
				if not shop_container.get_global_rect().has_point(event.global_position):
					_attempt_placement(get_global_mouse_position())
			elif event.button_index == MOUSE_BUTTON_RIGHT:
				_cancel_placement()
		return
	if not shop_container.visible or result_overlay.visible:
		return
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_clear_placed_selection()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if not shop_container.get_global_rect().has_point(event.global_position):
				_select_placed_at(event.global_position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_clear_placed_selection()

# WHAT: Submit placement through the authoritative purchase path and show its verdict.
# HOW: Keep repeat placement active; never spend or create objects from preview validation.
func _attempt_placement(m_pos: Vector2):
	if not placement_mode or server == null or result_overlay.visible:
		return
	if shop_container.get_global_rect().has_point(m_pos):
		return
	var gx = (m_pos.x / Constants.CELL_SIZE) - (Constants.TOWER_SIZE / 2.0)
	var gy = (m_pos.y / Constants.CELL_SIZE) - (Constants.TOWER_SIZE / 2.0)
	if selected_item_type == "tower":
		var result = server.request_place_tower("0", selected_item_id, gx, gy)
		_show_placement_feedback(result)
		_update_shop_buttons(server.players["0"].gold)

func _exit_strike_mode():
	strike_mode = false
	strike_kind = ""
	strike_path = []
	strike_dragging = false
	_update_strike_preview()

func _cancel_strike():
	var was_active = strike_mode or strike_dragging or not strike_path.is_empty()
	_exit_strike_mode()
	if was_active and placement_status != null:
		placement_status.text = ""
		placement_hint.visible = false
	_update_shop_buttons(server.players["0"].gold if server != null and server.players.has("0") else 0)

# WHAT: Collect one snapped logical cell center for the strike target path.
# HOW: Dedupe consecutive points and cap at the strike's configured max_cells.
func _add_strike_point(global_pos: Vector2):
	if not strike_mode or strike_kind.is_empty() or shop_container.get_global_rect().has_point(global_pos):
		return
	var logical = global_pos / Constants.CELL_SIZE
	var snapped = Vector2(floor(logical.x) + 0.5, floor(logical.y) + 0.5)
	if not strike_path.is_empty() and strike_path.back() == snapped:
		return
	var max_cells = int(GameConfig.GLOBAL.get(strike_kind, {}).get("max_cells", 0))
	if max_cells > 0 and strike_path.size() >= max_cells:
		return
	strike_path.append(snapped)
	_update_strike_preview()

func _update_strike_preview():
	if strike_preview == null:
		return
	var points = PackedVector2Array()
	for point in strike_path:
		var p: Vector2 = point
		points.append(p * Constants.CELL_SIZE)
	var kind_color = UI_CYAN if strike_kind == "airstrike" else Color("#bfe9ff")
	var core_color = kind_color
	core_color.a = 0.8
	var glow_color = kind_color
	glow_color.a = 0.25
	var preview_visible = strike_mode and not strike_path.is_empty()
	strike_preview.points = points
	strike_preview.default_color = core_color
	strike_preview.visible = preview_visible
	if strike_preview_glow != null:
		strike_preview_glow.points = points
		strike_preview_glow.default_color = glow_color
		strike_preview_glow.visible = preview_visible

# WHAT: Enter strike targeting for the selected kind.
# HOW: Clear placement and placed-tower selection, then prompt for a map drag.
func _enter_strike_mode(kind: String):
	if server == null or result_overlay.visible:
		_update_shop_buttons(server.players["0"].gold if server != null and server.players.has("0") else 0)
		return
	if float(server.players["0"].get(kind + "_cooldown", 0.0)) > 0.0:
		_update_shop_buttons(server.players["0"].gold)
		return
	if placement_mode:
		_cancel_placement()
		_exit_strike_mode()
	_clear_placed_selection()
	strike_mode = true
	strike_kind = kind
	strike_path = []
	strike_dragging = false
	preview_node.visible = false
	_update_strike_preview()
	placement_hint.visible = false
	placement_status.text = "Drag on the map to draw the strike path"
	placement_status.add_theme_color_override("font_color", UI_TEXT)
	_update_shop_buttons(server.players["0"].gold)

# WHAT: Launch the drawn strike through the simulation and report its verdict.
# HOW: Refresh from a fresh snapshot; failure keeps mode and path so the drag can be retried.
func _launch_strike():
	if not strike_mode or server == null or result_overlay.visible:
		return
	var kind = strike_kind
	var path = strike_path.duplicate()
	var result = server.request_airstrike("0", path) if kind == "airstrike" else server.request_icestrike("0", path)
	_on_server_state_updated(server._get_full_state())
	if result.success:
		_exit_strike_mode()
		_update_shop_buttons(server.players["0"].gold)
		_show_action_feedback("✓ Airstrike launched" if kind == "airstrike" else "✓ Icestrike launched", true)
	else:
		strike_dragging = false
		_update_strike_preview()
		_update_shop_buttons(server.players["0"].gold)
		_show_action_feedback(_action_failure_text(str(result.reason)), false)

func _cancel_placement():
	_exit_strike_mode()
	placement_mode = false
	preview_node.visible = false
	selected_item_id = ""
	selected_item_type = ""
	placement_status.text = ""
	placement_hint.visible = false
	_update_shop_buttons(server.players["0"].gold if server != null else 0)

func _on_shop_item_selected(id: String, type: String):
	if type == "strike":
		if strike_mode and strike_kind == id:
			_cancel_strike()
			return
		_exit_strike_mode()
		_enter_strike_mode(id)
		return
	_clear_placed_selection()
	_exit_strike_mode()
	if type != "tower" or server == null or result_overlay.visible:
		_update_shop_buttons(server.players["0"].gold if server != null else 0)
		return
	# Prevenim plasarea imediată la selecție
	if placement_mode and selected_item_id == id:
		_cancel_placement()
		return
		
	selected_item_id = id
	selected_item_type = type
	placement_mode = true
	
	if type == "tower":
		var t_cfg = GameConfig.TOWERS[id]
		
		# Configurare cercuri
		var r_px = t_cfg.range * Constants.CELL_SIZE
		var f_px = (Constants.TOWER_SIZE / 2.0) * Constants.CELL_SIZE
		
		if range_circle.has_method("setup"): range_circle.call("setup", r_px)
		if footprint_circle.has_method("setup"): footprint_circle.call("setup", f_px)
		
		var tex_path = "res://assets/sprites/tower_" + id + ".png"
		if FileAccess.file_exists(tex_path):
			preview_sprite.texture = load(tex_path)
			var visual_size = Constants.TOWER_SIZE * Constants.CELL_SIZE * GameConfig.GLOBAL.visual_scale_tower
			preview_sprite.scale = Vector2(visual_size / preview_sprite.texture.get_size().x, visual_size / preview_sprite.texture.get_size().x)
	else:
		var s_cfg = GameConfig.GLOBAL.get(id, {})
		# Pentru strike-uri nu afișăm preview de range momentan sau e diferit
		preview_node.visible = false # Ascundem preview-ul dacă nu e turn
	_update_shop_buttons(server.players["0"].gold)
	placement_hint.visible = type == "tower"
	placement_status.text = ""
	_update_placement_preview(get_global_mouse_position())


# --- Restul metodelor UI (build_shop, etc) rămân la fel sau sunt simplificate ---
func _build_shop(parent: Control):
	shop_container = PanelContainer.new()
	shop_container.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	shop_container.custom_minimum_size.x = Constants.SIDEBAR_WIDTH
	shop_container.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	
	var style = StyleBoxFlat.new()
	style.bg_color = UI_PANEL
	style.border_width_left = 2
	style.border_color = UI_CARD.lightened(0.15)
	style.content_margin_top = 0
	style.content_margin_left = 0
	style.content_margin_right = 0
	shop_container.add_theme_stylebox_override("panel", style)
	
	var vbox_main = VBoxContainer.new()
	vbox_main.add_theme_constant_override("separation", 0)
	shop_container.add_child(vbox_main)
	
	var stats_bg = PanelContainer.new()
	var stats_style = StyleBoxFlat.new()
	stats_style.bg_color = UI_PANEL.darkened(0.12)
	stats_style.content_margin_top = 10
	stats_style.content_margin_bottom = 10
	stats_style.content_margin_left = 12
	stats_style.content_margin_right = 12
	stats_bg.add_theme_stylebox_override("panel", stats_style)
	vbox_main.add_child(stats_bg)
	var stats_vbox = VBoxContainer.new()
	stats_vbox.add_theme_constant_override("separation", 4)
	stats_bg.add_child(stats_vbox)
	var survival_economy = HBoxContainer.new()
	stats_vbox.add_child(survival_economy)
	var lives_box = VBoxContainer.new()
	lives_box.add_theme_constant_override("separation", 0)
	lives_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	survival_economy.add_child(lives_box)
	var lives_title = Label.new()
	lives_title.text = "LIVES"
	lives_title.add_theme_font_size_override("font_size", 12)
	lives_title.add_theme_color_override("font_color", UI_TEXT)
	lives_box.add_child(lives_title)
	hud_label = Label.new()
	hud_label.add_theme_font_size_override("font_size", 26)
	hud_label.add_theme_color_override("font_color", UI_DANGER)
	lives_box.add_child(hud_label)
	var gold_box = VBoxContainer.new()
	gold_box.add_theme_constant_override("separation", 0)
	survival_economy.add_child(gold_box)
	var gold_title = Label.new()
	gold_title.text = "GOLD"
	gold_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gold_title.add_theme_font_size_override("font_size", 12)
	gold_title.add_theme_color_override("font_color", UI_TEXT)
	gold_box.add_child(gold_title)
	money_label = Label.new()
	money_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	money_label.add_theme_font_size_override("font_size", 26)
	money_label.add_theme_color_override("font_color", UI_GOLD)
	gold_box.add_child(money_label)
	var progression = HBoxContainer.new()
	stats_vbox.add_child(progression)
	stage_label = Label.new()
	stage_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_label.add_theme_font_size_override("font_size", 16)
	stage_label.add_theme_color_override("font_color", UI_TEXT)
	progression.add_child(stage_label)
	wave_label = Label.new()
	wave_label.add_theme_font_size_override("font_size", 20)
	wave_label.add_theme_color_override("font_color", UI_CYAN)
	progression.add_child(wave_label)
	phase_label = Label.new()
	phase_label.add_theme_font_size_override("font_size", 14)
	phase_label.add_theme_color_override("font_color", UI_TEXT)
	stats_vbox.add_child(phase_label)
	var score_row = HBoxContainer.new()
	stats_vbox.add_child(score_row)
	var score_title = Label.new()
	score_title.text = "SCORE"
	score_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	score_title.add_theme_font_size_override("font_size", 12)
	score_title.add_theme_color_override("font_color", UI_TEXT)
	score_row.add_child(score_title)
	score_label = Label.new()
	score_label.add_theme_font_size_override("font_size", 12)
	score_label.add_theme_color_override("font_color", UI_TEXT)
	score_row.add_child(score_label)
	
	var divider = ColorRect.new()
	divider.custom_minimum_size.y = 1
	divider.color = Color(0.16, 0.24, 0.33)
	vbox_main.add_child(divider)
	
	# 3. Shop Grid (Fixed, No Scroll)
	var shop_padding = MarginContainer.new()
	shop_padding.add_theme_constant_override("margin_top", 10)
	shop_padding.add_theme_constant_override("margin_left", 8)
	shop_padding.add_theme_constant_override("margin_right", 8)
	vbox_main.add_child(shop_padding)
	
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	shop_padding.add_child(grid)
	
	for t_type in GameConfig.TOWERS.keys():
		grid.add_child(_create_shop_button(t_type, GameConfig.TOWERS[t_type].name, GameConfig.TOWERS[t_type].cost, "tower"))
	
	grid.add_child(_create_shop_button("airstrike", "AIR", GameConfig.GLOBAL.airstrike.cost, "strike"))
	grid.add_child(_create_shop_button("icestrike", "ICE", GameConfig.GLOBAL.icestrike.cost, "strike"))
	var feedback_padding = MarginContainer.new()
	feedback_padding.add_theme_constant_override("margin_left", 8)
	feedback_padding.add_theme_constant_override("margin_right", 8)
	feedback_padding.add_theme_constant_override("margin_top", 4)
	vbox_main.add_child(feedback_padding)
	var feedback = VBoxContainer.new()
	feedback.add_theme_constant_override("separation", 4)
	feedback_padding.add_child(feedback)
	placement_status = Label.new()
	placement_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	placement_status.add_theme_font_size_override("font_size", 14)
	feedback.add_child(placement_status)
	placement_hint = Label.new()
	placement_hint.text = "Click map to place.\nEsc / right-click / reselect: cancel."
	placement_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	placement_hint.add_theme_font_size_override("font_size", 12)
	placement_hint.add_theme_color_override("font_color", UI_TEXT)
	placement_hint.visible = false
	feedback.add_child(placement_hint)
	tower_info = VBoxContainer.new()
	tower_info.add_theme_constant_override("separation", 2)
	tower_info.visible = false
	feedback.add_child(tower_info)
	var identity = HBoxContainer.new()
	identity.add_theme_constant_override("separation", 6)
	tower_info.add_child(identity)
	tower_info_icon = TextureRect.new()
	tower_info_icon.custom_minimum_size = Vector2(24, 24)
	tower_info_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tower_info_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	identity.add_child(tower_info_icon)
	tower_info_title = Label.new()
	tower_info_title.add_theme_font_size_override("font_size", 14)
	tower_info_title.add_theme_color_override("font_color", UI_GOLD)
	identity.add_child(tower_info_title)
	tower_info_role = Label.new()
	tower_info_stats = Label.new()
	tower_info_funds = Label.new()
	for label in [tower_info_role, tower_info_stats, tower_info_funds]:
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", UI_TEXT)
		tower_info.add_child(label)
	tower_info_funds.add_theme_color_override("font_color", UI_DANGER)
	placed_panel = PanelContainer.new()
	var placed_style = StyleBoxFlat.new()
	placed_style.bg_color = UI_CARD
	placed_style.border_color = UI_TEXT.darkened(0.65)
	placed_style.set_border_width_all(1)
	placed_style.set_corner_radius_all(4)
	placed_style.content_margin_left = 8
	placed_style.content_margin_right = 8
	placed_style.content_margin_top = 4
	placed_style.content_margin_bottom = 4
	placed_panel.add_theme_stylebox_override("panel", placed_style)
	placed_panel.visible = false
	feedback.add_child(placed_panel)
	var placed_content = VBoxContainer.new()
	placed_content.add_theme_constant_override("separation", 2)
	placed_panel.add_child(placed_content)
	var placed_header = HBoxContainer.new()
	placed_header.add_theme_constant_override("separation", 6)
	placed_content.add_child(placed_header)
	placed_icon = TextureRect.new()
	placed_icon.custom_minimum_size = Vector2(20, 20)
	placed_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	placed_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	placed_header.add_child(placed_icon)
	placed_title = Label.new()
	placed_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	placed_title.add_theme_font_size_override("font_size", 14)
	placed_title.add_theme_color_override("font_color", UI_GOLD)
	placed_header.add_child(placed_title)
	var placed_pips = HBoxContainer.new()
	placed_pips.add_theme_constant_override("separation", 3)
	placed_header.add_child(placed_pips)
	placed_level_pips = []
	for i in range(3):
		var pip = ColorRect.new()
		pip.name = "Pip%d" % (i + 1)
		pip.custom_minimum_size = Vector2(10, 10)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pip.color = UI_PANEL
		placed_pips.add_child(pip)
		placed_level_pips.append(pip)
	for row_data in [["damage", "Damage"], ["range", "Range"], ["rate", "Rate"]]:
		var stat_row = HBoxContainer.new()
		stat_row.add_theme_constant_override("separation", 4)
		placed_content.add_child(stat_row)
		var stat_name = Label.new()
		stat_name.text = row_data[1]
		stat_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		stat_name.add_theme_font_size_override("font_size", 12)
		stat_name.add_theme_color_override("font_color", UI_TEXT)
		stat_row.add_child(stat_name)
		var stat_value = Label.new()
		stat_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		stat_value.add_theme_font_size_override("font_size", 12)
		stat_value.add_theme_color_override("font_color", UI_TEXT)
		stat_row.add_child(stat_value)
		var stat_delta = Label.new()
		stat_delta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		stat_delta.add_theme_font_size_override("font_size", 12)
		stat_delta.add_theme_color_override("font_color", UI_CYAN)
		stat_row.add_child(stat_delta)
		placed_stat_values[row_data[0]] = stat_value
		placed_stat_deltas[row_data[0]] = stat_delta
	upgrade_button = Button.new()
	upgrade_button.custom_minimum_size.y = 24
	upgrade_button.focus_mode = Control.FOCUS_ALL
	upgrade_button.add_theme_font_size_override("font_size", 12)
	upgrade_button.add_theme_color_override("font_color", UI_PANEL)
	upgrade_button.add_theme_color_override("font_hover_color", UI_PANEL)
	upgrade_button.add_theme_color_override("font_pressed_color", UI_PANEL)
	upgrade_button.add_theme_color_override("font_disabled_color", Color(0.55, 0.58, 0.62))
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var upgrade_style = StyleBoxFlat.new()
		upgrade_style.bg_color = UI_GOLD
		upgrade_style.border_color = UI_TEXT.darkened(0.4)
		upgrade_style.set_border_width_all(1)
		upgrade_style.set_corner_radius_all(4)
		if state == "hover":
			upgrade_style.bg_color = UI_GOLD.lightened(0.12)
		elif state == "pressed":
			upgrade_style.bg_color = UI_GOLD.darkened(0.15)
		elif state == "focus":
			upgrade_style.border_color = UI_TEXT
			upgrade_style.set_border_width_all(2)
		elif state == "disabled":
			upgrade_style.bg_color = UI_CARD.darkened(0.25)
			upgrade_style.border_color = UI_TEXT.darkened(0.65)
		upgrade_button.add_theme_stylebox_override(state, upgrade_style)
	placed_content.add_child(upgrade_button)
	upgrade_button.pressed.connect(_on_upgrade_pressed)
	sell_button = Button.new()
	sell_button.custom_minimum_size.y = 24
	sell_button.focus_mode = Control.FOCUS_ALL
	sell_button.add_theme_font_size_override("font_size", 12)
	sell_button.add_theme_color_override("font_color", UI_DANGER)
	sell_button.add_theme_color_override("font_hover_color", UI_DANGER)
	sell_button.add_theme_color_override("font_pressed_color", UI_DANGER)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sell_style = StyleBoxFlat.new()
		sell_style.bg_color = UI_CARD if state == "normal" else UI_CARD.lightened(0.1)
		sell_style.border_color = UI_DANGER
		sell_style.set_border_width_all(1)
		sell_style.set_corner_radius_all(4)
		if state == "focus":
			sell_style.bg_color = Color.TRANSPARENT
			sell_style.border_color = UI_GOLD
			sell_style.set_border_width_all(2)
		sell_button.add_theme_stylebox_override(state, sell_style)
	placed_content.add_child(sell_button)
	sell_button.pressed.connect(_on_sell_pressed)
	
	parent.add_child(shop_container)
	shop_container.anchor_left = 1.0
	shop_container.anchor_right = 1.0
	shop_container.offset_left = -Constants.SIDEBAR_WIDTH
	shop_container.offset_right = 0
	shop_container.offset_top = 0
	shop_container.offset_bottom = 0

func _create_shop_button(id: String, label: String, cost: int, type: String) -> Button:
	var btn = Button.new()
	btn.custom_minimum_size = Vector2(108, 72)
	btn.toggle_mode = true
	btn.focus_mode = Control.FOCUS_ALL
	var backgrounds = {
		"normal": UI_CARD,
		"hover": UI_CARD.lightened(0.10),
		"pressed": UI_CARD.lerp(UI_CYAN, 0.14),
		"hover_pressed": UI_CARD.lerp(UI_CYAN, 0.20),
		"disabled": UI_CARD.darkened(0.25)
	}
	for state in backgrounds:
		var tile_style = StyleBoxFlat.new()
		tile_style.bg_color = backgrounds[state]
		tile_style.set_corner_radius_all(4)
		tile_style.set_border_width_all(1)
		tile_style.border_color = UI_TEXT.darkened(0.65)
		if state == "pressed" or state == "hover_pressed":
			tile_style.border_color = UI_CYAN
			tile_style.border_width_left = 3
		elif state == "hover":
			tile_style.border_color = UI_TEXT.darkened(0.35)
		elif state == "disabled":
			tile_style.border_color = UI_TEXT.darkened(0.80)
		btn.add_theme_stylebox_override(state, tile_style)
	var focus_style = StyleBoxFlat.new()
	focus_style.bg_color = Color.TRANSPARENT
	focus_style.border_color = UI_GOLD
	focus_style.set_border_width_all(2)
	focus_style.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("focus", focus_style)

	var padding = MarginContainer.new()
	padding.name = "Padding"
	padding.set_anchors_preset(Control.PRESET_FULL_RECT)
	padding.mouse_filter = Control.MOUSE_FILTER_IGNORE
	padding.add_theme_constant_override("margin_left", 8)
	padding.add_theme_constant_override("margin_right", 8)
	padding.add_theme_constant_override("margin_top", 6)
	padding.add_theme_constant_override("margin_bottom", 6)
	btn.add_child(padding)
	var content = VBoxContainer.new()
	content.name = "Content"
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_theme_constant_override("separation", 4)
	padding.add_child(content)
	var name_label = Label.new()
	name_label.name = "Name"
	name_label.text = label.to_upper()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.add_theme_font_size_override("font_size", 14)
	name_label.add_theme_color_override("font_color", UI_TEXT)
	content.add_child(name_label)
	var details = HBoxContainer.new()
	details.name = "Details"
	details.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.add_theme_constant_override("separation", 6)
	content.add_child(details)
	var icon = TextureRect.new()
	icon.name = "Icon"
	var tex_path = "res://assets/sprites/" + ("tower_" if type == "tower" else "") + id + ".png"
	if id == "airstrike": tex_path = "res://assets/sprites/icon_airstrike.png"
	if id == "icestrike": tex_path = "res://assets/sprites/icon_icestrike.png"
	if not FileAccess.file_exists(tex_path): tex_path = "res://icon.svg"
	icon.texture = load(tex_path)
	icon.custom_minimum_size = Vector2(28, 28)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	details.add_child(icon)
	var cost_label = Label.new()
	cost_label.name = "Cost"
	cost_label.text = str(cost) + " G"
	cost_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cost_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cost_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cost_label.add_theme_font_size_override("font_size", 16)
	cost_label.add_theme_color_override("font_color", UI_GOLD)
	details.add_child(cost_label)
	btn.pressed.connect(_on_shop_item_selected.bind(id, type))
	shop_buttons[id] = btn
	return btn

# WHAT: Refresh independent selection and affordability feedback for each shop entry.
# HOW: Project tower/strike selection onto toggles; strikes show ceil cooldown and disable while cooling, otherwise mark only prices when gold is insufficient.
func _update_shop_buttons(gold: int):
	for id in shop_buttons:
		var btn: Button = shop_buttons[id]
		var cost = 0
		var display_name = id.to_upper()
		var cooldown = 0.0
		if GameConfig.TOWERS.has(id):
			cost = GameConfig.TOWERS[id].cost
			display_name = GameConfig.TOWERS[id].name.to_upper()
		elif id == "airstrike" or id == "icestrike":
			cost = int(GameConfig.GLOBAL[id].cost)
			display_name = "AIR" if id == "airstrike" else "ICE"
			if server != null and server.players.has("0"):
				cooldown = float(server.players["0"].get(id + "_cooldown", 0.0))
				last_strike_cooldowns[id] = cooldown
			else:
				cooldown = float(last_strike_cooldowns.get(id, 0.0))
		var selected = (placement_mode and selected_item_id == id) or (strike_mode and strike_kind == id)
		btn.set_pressed_no_signal(selected)
		var name_label: Label = btn.get_node("Padding/Content/Name")
		name_label.text = ("✓ " if selected else "") + display_name
		var cost_label: Label = btn.get_node("Padding/Content/Details/Cost")
		if cooldown > 0.0:
			btn.disabled = true
			cost_label.text = "%d s" % int(ceil(cooldown))
			cost_label.add_theme_color_override("font_color", UI_TEXT)
		else:
			btn.disabled = false
			var affordable = gold >= cost
			cost_label.text = ("" if affordable else "! ") + str(cost) + " G"
			cost_label.add_theme_color_override("font_color", UI_GOLD if affordable else UI_DANGER)
	_update_tower_info(gold)
	_update_placed_panel(gold)

# WHAT: Find the selected own tower in the latest simulation snapshot.
# HOW: Snapshot dictionaries carry id/player; foreign towers never match.
func _find_snapshot_tower(tower_id: String) -> Dictionary:
	if tower_id.is_empty():
		return {}
	for tower in last_towers:
		if str(tower.get("id", "")) == tower_id and str(tower.get("player", "")) == "0":
			return tower
	return {}

func _clear_placed_selection():
	selected_placed_tower_id = ""
	if placed_panel != null:
		placed_panel.visible = false
	if not placement_mode and preview_node != null:
		preview_node.visible = false

func _format_firing(tower_type: String, rps_value) -> String:
	if tower_type == "laser" or is_zero_approx(float(rps_value)):
		return "Continuous"
	return "%s shots/s" % str(rps_value)

# WHAT: Select the own placed tower under a map click, or clear the selection when none matches.
# HOW: Compare logical click coordinates against snapshot tower centers within TOWER_SIZE/2 + 0.5.
func _select_placed_at(global_pos: Vector2):
	if server == null or result_overlay.visible:
		return
	var logical = global_pos / Constants.CELL_SIZE
	var threshold = Constants.TOWER_SIZE / 2.0 + 0.5
	selected_placed_tower_id = ""
	for tower in last_towers:
		if str(tower.get("player", "")) != "0":
			continue
		var center = Vector2(float(tower.x), float(tower.y))
		if (logical - center).length() <= threshold:
			selected_placed_tower_id = str(tower.id)
			break
	_update_shop_buttons(server.players["0"].gold)

# WHAT: Refresh the placed-tower panel from the latest snapshot and configured upgrade tiers.
# HOW: Snapshot values own current stats/cost/refund; next-level stats reuse the simulation tier formulas with rps_mult guarded.
func _update_placed_panel(gold: int):
	if placed_panel == null:
		return
	var tower = _find_snapshot_tower(selected_placed_tower_id)
	if tower.is_empty() or placement_mode:
		placed_panel.visible = false
		placed_icon.texture = null
		if tower.is_empty():
			selected_placed_tower_id = ""
		return
	placed_panel.visible = true
	var tower_type = str(tower.type)
	var cfg: Dictionary = GameConfig.TOWERS.get(tower_type, {})
	var level = int(tower.get("level", 1))
	if shop_buttons.has(tower_type):
		placed_icon.texture = shop_buttons[tower_type].get_node("Padding/Content/Details/Icon").texture
	else:
		placed_icon.texture = null
	placed_title.text = "%s · Lv %d" % [str(cfg.get("name", tower_type)).to_upper(), level]
	for i in range(placed_level_pips.size()):
		placed_level_pips[i].color = UI_GOLD if i < level else UI_PANEL
	placed_stat_values["damage"].text = str(int(tower.get("damage", 0)))
	placed_stat_values["range"].text = str(tower.get("range", 0))
	placed_stat_values["rate"].text = _format_firing(tower_type, tower.get("rps", 0))
	var upgrades: Array = cfg.get("upgrades", [])
	if level >= 3 or level - 1 >= upgrades.size():
		for key in placed_stat_deltas:
			placed_stat_deltas[key].visible = false
			placed_stat_deltas[key].text = ""
	else:
		var tier: Dictionary = upgrades[level - 1]
		var next_rps = float(cfg.get("rps", 0)) * float(tier.get("rps_mult", 1.0))
		var next_values = {"damage": str(int(float(cfg.damage) * float(tier.damage_mult))), "range": str(float(cfg.range) * float(tier.range_mult)), "rate": _format_firing(tower_type, next_rps)}
		for key in placed_stat_deltas:
			if next_values[key] == placed_stat_values[key].text:
				placed_stat_deltas[key].visible = false
				placed_stat_deltas[key].text = ""
			else:
				placed_stat_deltas[key].text = "→ %s" % next_values[key]
				placed_stat_deltas[key].visible = true
	var upgrade_cost = int(tower.get("upgrade_cost", -1))
	if upgrade_cost < 0:
		upgrade_button.text = "Max Level"
		upgrade_button.disabled = true
		upgrade_button.add_theme_color_override("font_color", Color(0.55, 0.58, 0.62))
	else:
		upgrade_button.text = "Upgrade · %d G" % upgrade_cost
		upgrade_button.disabled = false
		upgrade_button.add_theme_color_override("font_color", UI_PANEL if gold >= upgrade_cost else UI_DANGER)
	sell_button.text = "Sell · +%d G" % int(tower.get("sell_value", 0))

func _action_failure_text(reason: String) -> String:
	match reason:
		"No Gold":
			return "× Not enough gold"
		"On Cooldown":
			return "× On cooldown"
		"No Target Path":
			return "× Draw a path first"
		"Max Level":
			return "× Max level"
		"Tower Not Found":
			return "× Tower not found"
		"Game Over":
			return "× Game over"
		_:
			return "× " + reason

func _show_action_feedback(text: String, success: bool):
	placement_status.text = text
	placement_status.add_theme_color_override("font_color", UI_CYAN if success else UI_DANGER)

# WHAT: Upgrade the selected placed tower through the simulation and report its verdict.
# HOW: Refresh from a fresh snapshot before reporting, so panel and feedback show post-request state.
func _on_upgrade_pressed():
	if server == null or selected_placed_tower_id.is_empty():
		return
	var tower_id = selected_placed_tower_id
	var result = server.request_upgrade_tower("0", tower_id)
	_on_server_state_updated(server._get_full_state())
	if result.success:
		var tower = _find_snapshot_tower(tower_id)
		_show_action_feedback("✓ Upgraded to Lv %d" % int(tower.get("level", 0)), true)
	else:
		_show_action_feedback(_action_failure_text(str(result.reason)), false)

# WHAT: Sell the selected placed tower through the simulation and report its verdict.
# HOW: Credit comes from the simulation refund; a successful sale clears the selection.
func _on_sell_pressed():
	if server == null or selected_placed_tower_id.is_empty():
		return
	var result = server.request_sell_tower("0", selected_placed_tower_id)
	_on_server_state_updated(server._get_full_state())
	if result.success:
		_clear_placed_selection()
		_show_action_feedback("✓ Sold · +%d G" % int(result.get("refund", 0)), true)
	else:
		_show_action_feedback(_action_failure_text(str(result.reason)), false)

# WHAT: Describe the selected tower without treating selection as a purchase.
# HOW: Read cost, range, and firing rate from configuration; role copy follows actual simulation behavior, not tower names.
func _update_tower_info(gold: int):
	tower_info.visible = placement_mode and selected_item_type == "tower"
	if not tower_info.visible:
		tower_info_icon.texture = null
		for label in [tower_info_title, tower_info_role, tower_info_stats, tower_info_funds]:
			label.text = ""
		return
	var cfg = GameConfig.TOWERS[selected_item_id]
	var roles = {
		"basic": "Single-target projectiles",
		"sniper": "Long-range single-target shots",
		"piercer": "Piercing damage budget",
		"slow": "Hits that slow enemies",
		"rapid": "Rapid single-target shots",
		"laser": "Beam; pauses to cool",
		"tesla": "Instant single-target bolts",
		"mortar": "Area damage on impact"
	}
	tower_info_icon.texture = shop_buttons[selected_item_id].get_node("Padding/Content/Details/Icon").texture
	tower_info_title.text = "%s · %d G" % [cfg.name.to_upper(), cfg.cost]
	tower_info_role.text = roles[selected_item_id]
	var firing = "Continuous" if selected_item_id == "laser" else "%s shots/s" % str(cfg.rps)
	tower_info_stats.text = "Range %s units · %s" % [str(cfg.range), firing]
	var missing = maxi(0, cfg.cost - gold)
	tower_info_funds.text = "Need %d G more" % missing if missing > 0 else ""
	tower_info_funds.visible = missing > 0

# WHAT: Keep final results separate from the live HUD and expose local session transitions.
# HOW: Build one reusable modal overlay; result labels are populated only at the game-over boundary.
func _build_result_overlay(parent: Control):
	result_overlay = Panel.new()
	result_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	var shade = StyleBoxFlat.new()
	shade.bg_color = Color(0.02, 0.04, 0.06, 0.85)
	result_overlay.add_theme_stylebox_override("panel", shade)
	parent.add_child(result_overlay)
	var center = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	result_overlay.add_child(center)
	var card = PanelContainer.new()
	card.custom_minimum_size.x = 420
	var style = StyleBoxFlat.new()
	style.bg_color = UI_PANEL
	style.border_color = UI_CYAN
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	card.add_theme_stylebox_override("panel", style)
	center.add_child(card)
	var content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 16)
	card.add_child(content)
	result_title = Label.new()
	result_title.add_theme_font_size_override("font_size", 38)
	result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(result_title)
	result_score = Label.new()
	result_score.add_theme_font_size_override("font_size", 20)
	result_score.add_theme_color_override("font_color", UI_GOLD)
	result_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(result_score)
	result_progress = Label.new()
	result_progress.add_theme_font_size_override("font_size", 16)
	result_progress.add_theme_color_override("font_color", UI_TEXT)
	result_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	content.add_child(result_progress)
	for caption in ["Retry", "Main Menu"]:
		var button = Button.new()
		button.text = caption
		button.custom_minimum_size = Vector2(320, 48)
		button.add_theme_font_size_override("font_size", 18)
		button.add_theme_color_override("font_color", UI_TEXT)
		for state in ["normal", "hover", "pressed", "focus"]:
			var button_style = StyleBoxFlat.new()
			button_style.bg_color = UI_CARD if state == "normal" else UI_CARD.lightened(0.1)
			button_style.border_color = UI_CYAN
			button_style.set_border_width_all(1)
			button_style.set_corner_radius_all(4)
			if state == "focus":
				button_style.bg_color = Color.TRANSPARENT
				button_style.border_color = UI_GOLD
				button_style.set_border_width_all(2)
			button.add_theme_stylebox_override(state, button_style)
		content.add_child(button)
		if caption == "Retry":
			retry_button = button
			button.pressed.connect(_start_local_game)
		else:
			menu_button = button
			button.pressed.connect(_return_to_main_menu)
	result_overlay.visible = false

# WHAT: Release every world node and callback belonging to the previous local session.
# HOW: Disconnect the simulation, detach the common owner immediately, then defer its destruction; reusable UI stays in the main scene.
func _clear_local_session():
	_cancel_placement()
	_clear_placed_selection()
	last_towers = []
	if server != null:
		server.state_updated.disconnect(_on_server_state_updated)
		server.game_over.disconnect(_on_game_over)
	if session_root != null:
		session_root.process_mode = Node.PROCESS_MODE_DISABLED
		remove_child(session_root)
		session_root.queue_free()
	session_root = null
	server = null
	map_engine = null
	enemy_renderer = null
	tower_renderer = null
	projectile_renderer = null
	result_overlay.visible = false
	result_title.text = ""
	result_score.text = ""
	result_progress.text = ""
	shop_container.visible = false

func _start_local_game():
	_clear_local_session()
	main_menu_node.visible = false
	login_menu_node.visible = false
	shop_container.visible = true
	session_root = Node2D.new()
	session_root.name = "LocalSession"
	add_child(session_root)
	map_engine = load("res://scripts/game/map_engine.gd").new()
	session_root.add_child(map_engine)
	map_engine.generate_and_display(-1, selected_difficulty)
	server = load("res://scripts/game/game_server.gd").new()
	session_root.add_child(server)
	server.initialize(map_engine.map_data)
	server.state_updated.connect(_on_server_state_updated)
	server.game_over.connect(_on_game_over)
	enemy_renderer = load("res://scripts/game/enemy_renderer.gd").new()
	session_root.add_child(enemy_renderer)
	tower_renderer = load("res://scripts/game/tower_renderer.gd").new()
	session_root.add_child(tower_renderer)
	projectile_renderer = load("res://scripts/game/projectile_renderer.gd").new()
	session_root.add_child(projectile_renderer)
	_on_server_state_updated(server._get_full_state())

func _return_to_main_menu():
	_clear_local_session()
	login_menu_node.visible = false
	main_menu_node.visible = true
	local_play_button.grab_focus()

# WHAT: Give menu actions the sidebar palette and distinct keyboard focus.
# HOW: Primary local play uses a cyan edge; focused controls add a separate gold outline.
func _style_menu_button(button: Button, primary: bool = false):
	button.custom_minimum_size.y = 48
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_color_override("font_color", UI_TEXT)
	button.add_theme_color_override("font_hover_color", UI_TEXT)
	button.add_theme_color_override("font_pressed_color", UI_TEXT)
	for state in ["normal", "hover", "pressed", "focus"]:
		var style = StyleBoxFlat.new()
		style.bg_color = UI_CARD if state == "normal" else UI_CARD.lightened(0.1)
		style.border_color = UI_CYAN if primary else UI_CARD.lightened(0.25)
		style.set_border_width_all(1)
		style.set_corner_radius_all(4)
		if state == "focus":
			style.bg_color = Color.TRANSPARENT
			style.border_color = UI_GOLD
			style.set_border_width_all(2)
		button.add_theme_stylebox_override(state, style)

# WHAT: Store the menu difficulty chosen for the next local run, including Retry.
# HOW: Only the toggled-on button updates the value; the exclusive group keeps exactly one choice.
func _on_difficulty_toggled(pressed: bool, difficulty: String):
	if pressed:
		selected_difficulty = difficulty

func _build_main_menu(parent: Control):
	main_menu_node = CenterContainer.new()
	main_menu_node.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(main_menu_node)
	var card = PanelContainer.new()
	card.custom_minimum_size.x = 420
	var style = StyleBoxFlat.new()
	style.bg_color = UI_PANEL
	style.set_corner_radius_all(6)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	card.add_theme_stylebox_override("panel", style)
	main_menu_node.add_child(card)
	var content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	card.add_child(content)
	var title = Label.new()
	title.text = "ANGRY TOWERS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", UI_TEXT)
	content.add_child(title)
	var difficulty_label = Label.new()
	difficulty_label.name = "DifficultyLabel"
	difficulty_label.text = "Difficulty"
	difficulty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	difficulty_label.add_theme_font_size_override("font_size", 16)
	difficulty_label.add_theme_color_override("font_color", UI_TEXT)
	content.add_child(difficulty_label)
	var difficulty_row = HBoxContainer.new()
	difficulty_row.name = "DifficultySelector"
	difficulty_row.add_theme_constant_override("separation", 8)
	content.add_child(difficulty_row)
	var difficulty_group = ButtonGroup.new()
	for difficulty in ["easy", "normal", "hard"]:
		var difficulty_button = Button.new()
		difficulty_button.name = difficulty.capitalize() + "Button"
		difficulty_button.text = difficulty.capitalize()
		difficulty_button.toggle_mode = true
		difficulty_button.button_group = difficulty_group
		difficulty_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_menu_button(difficulty_button)
		difficulty_button.add_theme_color_override("font_pressed_color", UI_PANEL)
		for state in ["pressed", "hover_pressed"]:
			var pressed_style = StyleBoxFlat.new()
			pressed_style.bg_color = UI_GOLD if state == "pressed" else UI_GOLD.lightened(0.12)
			pressed_style.border_color = UI_GOLD
			pressed_style.set_border_width_all(1)
			pressed_style.set_corner_radius_all(4)
			difficulty_button.add_theme_stylebox_override(state, pressed_style)
		difficulty_button.toggled.connect(_on_difficulty_toggled.bind(difficulty))
		difficulty_row.add_child(difficulty_button)
		difficulty_buttons[difficulty] = difficulty_button
	difficulty_buttons["normal"].set_pressed_no_signal(true)
	local_play_button = Button.new()
	local_play_button.text = "Single Player"
	_style_menu_button(local_play_button, true)
	local_play_button.pressed.connect(_on_main_button_pressed.bind("Single Player"))
	content.add_child(local_play_button)
	multiplayer_button = Button.new()
	multiplayer_button.text = "Multiplayer"
	_style_menu_button(multiplayer_button)
	multiplayer_button.pressed.connect(_on_main_button_pressed.bind("Multiplayer"))
	content.add_child(multiplayer_button)
	var notice = Label.new()
	notice.name = "MultiplayerNotice"
	notice.text = "Multiplayer · In development\nOnline gameplay is not available yet."
	notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notice.add_theme_font_size_override("font_size", 16)
	notice.add_theme_color_override("font_color", UI_TEXT)
	notice.add_theme_color_override("font_outline_color", Color.BLACK)
	notice.add_theme_constant_override("outline_size", 6)
	content.add_child(notice)

func _build_login_menu(parent: Control):
	login_menu_node = CenterContainer.new()
	login_menu_node.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(login_menu_node)
	var card = PanelContainer.new()
	card.custom_minimum_size.x = 420
	var style = StyleBoxFlat.new()
	style.bg_color = UI_PANEL
	style.set_corner_radius_all(6)
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 24
	style.content_margin_bottom = 24
	card.add_theme_stylebox_override("panel", style)
	login_menu_node.add_child(card)
	var content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	card.add_child(content)
	var title = Label.new()
	title.text = "MULTIPLAYER LOGIN"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", UI_TEXT)
	content.add_child(title)
	var notice = Label.new()
	notice.text = "In development · Online gameplay unavailable."
	notice.add_theme_font_size_override("font_size", 14)
	notice.add_theme_color_override("font_color", UI_TEXT)
	content.add_child(notice)
	var username_label = Label.new()
	username_label.name = "UsernameLabel"
	username_label.text = "Username"
	username_label.add_theme_font_size_override("font_size", 16)
	username_label.add_theme_color_override("font_color", UI_TEXT)
	content.add_child(username_label)
	user_input = LineEdit.new()
	user_input.name = "UsernameInput"
	content.add_child(user_input)
	var password_label = Label.new()
	password_label.name = "PasswordLabel"
	password_label.text = "Password"
	password_label.add_theme_font_size_override("font_size", 16)
	password_label.add_theme_color_override("font_color", UI_TEXT)
	content.add_child(password_label)
	pass_input = LineEdit.new()
	pass_input.name = "PasswordInput"
	pass_input.secret = true
	content.add_child(pass_input)
	for field in [user_input, pass_input]:
		field.custom_minimum_size = Vector2(360, 44)
		field.add_theme_font_size_override("font_size", 18)
		field.add_theme_color_override("font_color", UI_TEXT)
		field.add_theme_color_override("caret_color", UI_CYAN)
		for state in ["normal", "focus"]:
			var field_style = StyleBoxFlat.new()
			field_style.bg_color = UI_CARD
			field_style.border_color = UI_GOLD if state == "focus" else UI_CARD.lightened(0.25)
			field_style.set_border_width_all(2 if state == "focus" else 1)
			field_style.set_corner_radius_all(4)
			field_style.content_margin_left = 10
			field_style.content_margin_right = 10
			field.add_theme_stylebox_override(state, field_style)
	status_label = Label.new()
	status_label.custom_minimum_size.y = 48
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 14)
	status_label.add_theme_color_override("font_color", UI_TEXT)
	status_label.text = "Sign in to your account."
	content.add_child(status_label)
	login_button = Button.new()
	login_button.name = "LoginButton"
	login_button.text = "Login"
	_style_menu_button(login_button, true)
	login_button.pressed.connect(_submit_login)
	content.add_child(login_button)
	back_button = Button.new()
	back_button.name = "BackButton"
	back_button.text = "Back"
	_style_menu_button(back_button)
	back_button.pressed.connect(_back_from_login)
	content.add_child(back_button)

# WHAT: Show request progress and pass credentials through the existing authentication boundary.
# HOW: The UI consumes NetworkManager signals; HTTP formats, backend behavior, and relay protocol remain unchanged.
func _submit_login():
	status_label.text = "Signing in…"
	status_label.add_theme_color_override("font_color", UI_TEXT)
	NetworkManager.login_user(user_input.text, pass_input.text)

func _back_from_login():
	pass_input.clear()
	login_menu_node.visible = false
	main_menu_node.visible = true
	local_play_button.grab_focus()


func _on_main_button_pressed(action_name: String):
	if action_name == "Single Player":
		_start_local_game()
	elif action_name == "Multiplayer":
		main_menu_node.visible = false
		login_menu_node.visible = true
		status_label.text = "Sign in to your account."
		status_label.add_theme_color_override("font_color", UI_TEXT)
		user_input.grab_focus()

# WHAT: Project local player resources, stage-local progression, and simulation phase into the live HUD.
# HOW: Snapshot stages are one-based; wave totals come from configuration and phase copy adds no unsent countdown.
func _on_server_state_updated(state: Dictionary):
	if server == null or result_overlay.visible:
		return
	var p = state.players["0"]
	last_towers = state.towers
	hud_label.text = str(p.lives)
	money_label.text = str(p.gold) + " G"
	
	var total_waves = GameConfig.SESSION_STAGES[state.stage - 1].waves
	stage_label.text = "Stage %d" % state.stage
	wave_label.text = "Wave %d/%d" % [state.wave, total_waves]
	var phases = {
		"combat": "Combat",
		"wave_delay": "Between waves",
		"stage_transition": "Stage transition",
		"waiting": "Waiting",
		"game_over": "Game over"
	}
	phase_label.text = phases[state.phase]
	score_label.text = str(p.get("score", 0))
	
	_update_shop_buttons(p.gold)
			
	if enemy_renderer: enemy_renderer.update_view(state.enemies)
	if tower_renderer: tower_renderer.update_view(state.towers)
	if projectile_renderer: projectile_renderer.update_view(state.projectiles, state.towers, state.enemies, state.effects)

# WHAT: Preserve the terminal result and stop placement and session processing.
# HOW: Read simulation values at its result signal, before any later HUD snapshot can overwrite them.
func _on_game_over(result: String):
	if server == null or result_overlay.visible:
		return
	_cancel_placement()
	_clear_placed_selection()
	last_towers = []
	result_title.text = result
	result_title.add_theme_color_override("font_color", UI_CYAN if result == "VICTORY" else UI_DANGER)
	result_score.text = "Final score: %d" % server.players["0"].score
	result_progress.text = "Stage %d · Wave %d" % [server.current_stage + 1, server.stage_wave]
	session_root.process_mode = Node.PROCESS_MODE_DISABLED
	result_overlay.visible = true
	retry_button.grab_focus()
# WHAT: Surface received authentication outcomes without claiming working online gameplay.
# HOW: Ignore UI callbacks after leaving login; preserve the existing relay connection call only for an active success response.
func _on_login_success(username, _token):
	if not login_menu_node.visible:
		return
	status_label.text = "Signed in as %s. Online gameplay is in development." % username
	status_label.add_theme_color_override("font_color", UI_CYAN)
	NetworkManager.connect_to_relay(username)

func _on_login_failed(error_message):
	if not login_menu_node.visible:
		return
	status_label.text = str(error_message)
	status_label.add_theme_color_override("font_color", UI_DANGER)
func _on_register_success(): status_label.text = "Success!"
func _on_register_failed(e): status_label.text = e
