# WHAT: Verify tower upgrade levels, upgrade/sell requests, and snapshot fields.
# HOW: Frozen GameServer with an empty-grid fixture; no simulation ticks run.
extends SceneTree

var failures: Array[String] = []
var _servers: Array = []

func _initialize():
	call_deferred("_run")

func _check(condition: bool, message: String):
	if not condition:
		failures.append(message)
		push_error(message)

func _check_close(actual: float, expected: float, message: String):
	_check(is_equal_approx(actual, expected), "%s (got %s, expected %s)" % [message, actual, expected])

func _empty_grid() -> Array:
	var grid: Array = []
	for y in range(Constants.GRID_HEIGHT):
		var row: Array = []
		row.resize(Constants.GRID_WIDTH)
		row.fill(0)
		grid.append(row)
	return grid

func _make_server(gold_0: int = 200, gold_1: int = 200) -> GameServer:
	var server = GameServer.new()
	server.map_data = {"grid": _empty_grid()}
	server.players["0"].gold = gold_0
	server.players["1"].gold = gold_1
	_servers.append(server)
	return server

func _run():
	seed(42)

	# Every tower type has two upgrade tiers; laser tiers have no rps_mult.
	for type_key in GameConfig.TOWERS:
		var cfg = GameConfig.TOWERS[type_key]
		_check(cfg.has("upgrades") and cfg.upgrades.size() == 2, "%s has 2 upgrade tiers" % type_key)
		for tier in cfg.upgrades:
			_check(tier.has("damage_mult") and tier.has("range_mult") and tier.has("cost_mult"), "%s tier multipliers" % type_key)
			if type_key == "laser":
				_check(not tier.has("rps_mult"), "Laser tier has no rps_mult")

	# Basic Lv1 -> Lv2.
	var basic = Tower.new("basic1", "basic", "0", 10.0, 10.0)
	_check(basic.level == 1, "Basic starts at Lv1")
	_check(basic.get_upgrade_cost() == 60, "Basic Lv1 upgrade cost 60")
	var lv1 = basic.stats_at_level(1)
	_check(int(lv1.damage) == 18, "Basic Lv1 damage 18")
	_check_close(float(lv1.range), 18.0, "Basic Lv1 range 18")
	_check_close(float(lv1.rps), 1.0, "Basic Lv1 rps 1")
	basic.hp = 20.0
	_check(basic.apply_upgrade(), "Basic upgrade to Lv2 succeeds")
	_check(basic.level == 2, "Basic Lv2 level")
	_check_close(basic.damage, 27.0, "Basic Lv2 damage int(27.9)=27")
	_check_close(basic.range, 20.7, "Basic Lv2 range 20.7")
	_check_close(basic.rps, 1.25, "Basic Lv2 rps 1.25")
	_check_close(basic.hp, 80.0, "Damaged Basic hp 20 -> 80 after upgrade")
	_check_close(basic.max_hp, 110.0, "Basic max_hp 50 -> 110 after upgrade")

	# Lv3 and max-level behavior.
	_check(basic.get_upgrade_cost() == 90, "Basic Lv2 upgrade cost 90")
	_check(basic.apply_upgrade(), "Basic upgrade to Lv3 succeeds")
	_check(basic.level == 3, "Basic Lv3 level")
	_check_close(basic.damage, 45.0, "Basic Lv3 damage 45")
	_check_close(basic.range, 23.4, "Basic Lv3 range 23.4")
	_check_close(basic.rps, 1.5, "Basic Lv3 rps 1.5")
	_check(basic.get_upgrade_cost() == -1, "Basic Lv3 upgrade cost -1")
	var hp_before = basic.hp
	var max_hp_before = basic.max_hp
	_check(not basic.apply_upgrade(), "apply_upgrade false at max level")
	_check(basic.level == 3, "Max-level apply keeps level")
	_check_close(basic.damage, 45.0, "Max-level apply keeps damage")
	_check_close(basic.range, 23.4, "Max-level apply keeps range")
	_check_close(basic.rps, 1.5, "Max-level apply keeps rps")
	_check_close(basic.hp, hp_before, "Max-level apply keeps hp")
	_check_close(basic.max_hp, max_hp_before, "Max-level apply keeps max_hp")

	# Laser tiers: rps stays 0.
	var laser = Tower.new("laser1", "laser", "0", 20.0, 10.0)
	var laser2 = laser.stats_at_level(2)
	_check(int(laser2.damage) == 119, "Laser Lv2 damage 119")
	_check_close(float(laser2.range), 31.36, "Laser Lv2 range 31.36")
	_check_close(float(laser2.rps), 0.0, "Laser Lv2 rps 0")
	var laser3 = laser.stats_at_level(3)
	_check(int(laser3.damage) == 199, "Laser Lv3 damage 199")
	_check_close(float(laser3.range), 34.72, "Laser Lv3 range 34.72")
	_check_close(float(laser3.rps), 0.0, "Laser Lv3 rps 0")
	_check(laser.apply_upgrade() and is_equal_approx(laser.rps, 0.0), "Laser applied Lv2 rps stays 0")
	_check_close(laser.damage, 119.0, "Laser applied Lv2 damage 119")
	_check(laser.apply_upgrade() and is_equal_approx(laser.rps, 0.0), "Laser applied Lv3 rps stays 0")
	_check_close(laser.damage, 199.0, "Laser applied Lv3 damage 199")
	_check_close(laser.range, 34.72, "Laser applied Lv3 range 34.72")

	# Successful upgrade request deducts exactly the cost.
	var s_ok = _make_server(200, 200)
	var t_ok = Tower.new("t_ok", "basic", "0", 10.0, 10.0)
	s_ok.towers.append(t_ok)
	var ok_res = s_ok.request_upgrade_tower("0", "t_ok")
	_check(ok_res.success and ok_res.reason == "Upgraded", "Upgrade request succeeds")
	_check(s_ok.players["0"].gold == 140, "Upgrade request deducts 60 gold")
	_check(t_ok.level == 2, "Upgrade request raises level")

	# Rejected upgrade requests change nothing.
	var s_wrong = _make_server(200, 200)
	var t_wrong = Tower.new("t_wrong", "basic", "0", 10.0, 10.0)
	s_wrong.towers.append(t_wrong)
	var wrong_res = s_wrong.request_upgrade_tower("1", "t_wrong")
	_check(not wrong_res.success and wrong_res.reason == "Tower Not Found", "Wrong-player upgrade rejected")
	_check(s_wrong.players["1"].gold == 200 and s_wrong.players["0"].gold == 200, "Wrong-player upgrade keeps gold")
	_check(t_wrong.level == 1 and is_equal_approx(t_wrong.damage, 18.0), "Wrong-player upgrade keeps stats")

	var s_unknown = _make_server(200, 200)
	var unknown_res = s_unknown.request_upgrade_tower("0", "nope")
	_check(not unknown_res.success and unknown_res.reason == "Tower Not Found", "Unknown-id upgrade rejected")
	_check(s_unknown.players["0"].gold == 200, "Unknown-id upgrade keeps gold")

	var s_poor = _make_server(59, 200)
	var t_poor = Tower.new("t_poor", "basic", "0", 10.0, 10.0)
	s_poor.towers.append(t_poor)
	var poor_res = s_poor.request_upgrade_tower("0", "t_poor")
	_check(not poor_res.success and poor_res.reason == "No Gold", "Insufficient-gold upgrade rejected")
	_check(s_poor.players["0"].gold == 59, "Insufficient-gold upgrade keeps gold")
	_check(t_poor.level == 1 and is_equal_approx(t_poor.damage, 18.0), "Insufficient-gold upgrade keeps stats")

	var s_max = _make_server(500, 200)
	var t_max = Tower.new("t_max", "basic", "0", 10.0, 10.0)
	t_max.apply_upgrade()
	t_max.apply_upgrade()
	s_max.towers.append(t_max)
	var max_res = s_max.request_upgrade_tower("0", "t_max")
	_check(not max_res.success and max_res.reason == "Max Level", "Max-level upgrade request rejected")
	_check(s_max.players["0"].gold == 500, "Max-level upgrade request keeps gold")
	_check(t_max.level == 3 and is_equal_approx(t_max.damage, 45.0), "Max-level upgrade request keeps stats")

	# Game over rejects both requests.
	var s_over = _make_server(200, 200)
	var t_over = Tower.new("t_over", "basic", "0", 10.0, 10.0)
	s_over.towers.append(t_over)
	s_over.phase = "game_over"
	var over_up = s_over.request_upgrade_tower("0", "t_over")
	_check(not over_up.success and over_up.reason == "Game Over", "Game-over upgrade rejected")
	var over_sell = s_over.request_sell_tower("0", "t_over")
	_check(not over_sell.success and over_sell.reason == "Game Over", "Game-over sell rejected")
	_check(s_over.players["0"].gold == 200, "Game-over requests keep gold")
	_check(s_over.towers.size() == 1 and t_over.level == 1, "Game-over requests keep tower")

	# Selling: full HP Lv1.
	var s_sell1 = _make_server(100, 200)
	var t_sell1 = Tower.new("t_sell1", "basic", "0", 10.0, 10.0)
	s_sell1.towers.append(t_sell1)
	var sell1 = s_sell1.request_sell_tower("0", "t_sell1")
	_check(sell1.success and sell1.reason == "Sold", "Full-HP sell succeeds")
	_check(int(sell1.refund) == 25, "Full-HP Basic Lv1 refunds 25")
	_check(s_sell1.players["0"].gold == 125, "Full-HP sell credits refund")
	_check(s_sell1.towers.is_empty(), "Full-HP sell removes tower")

	# Selling: Lv2 at hp 55/110.
	var s_sell2 = _make_server(100, 200)
	var t_sell2 = Tower.new("t_sell2", "basic", "0", 10.0, 10.0)
	t_sell2.apply_upgrade()
	t_sell2.hp = 55.0
	_check(t_sell2.get_sell_value() == 41, "Lv2 hp 55/110 sell value 41")
	s_sell2.towers.append(t_sell2)
	var sell2 = s_sell2.request_sell_tower("0", "t_sell2")
	_check(sell2.success and int(sell2.refund) == 41, "Lv2 sell refunds 41")
	_check(s_sell2.players["0"].gold == 141, "Lv2 sell credits 41")
	_check(s_sell2.towers.is_empty(), "Lv2 sell removes tower")

	# Selling: hp 0 refunds 25% of max_hp (int).
	var s_sell3 = _make_server(100, 200)
	var t_sell3 = Tower.new("t_sell3", "basic", "0", 10.0, 10.0)
	t_sell3.hp = 0.0
	_check(t_sell3.get_sell_value() == int(50.0 * 0.25), "hp 0 sell value is 25% of max_hp")
	s_sell3.towers.append(t_sell3)
	var sell3 = s_sell3.request_sell_tower("0", "t_sell3")
	_check(sell3.success and int(sell3.refund) == 12, "hp 0 sell refunds int(12.5)=12")
	_check(s_sell3.towers.is_empty(), "hp 0 sell removes tower")

	# Rejected sells change no gold and keep the tower.
	var s_sell_bad = _make_server(100, 200)
	var t_sell_bad = Tower.new("t_sell_bad", "basic", "0", 10.0, 10.0)
	s_sell_bad.towers.append(t_sell_bad)
	var bad1 = s_sell_bad.request_sell_tower("1", "t_sell_bad")
	_check(not bad1.success and bad1.reason == "Tower Not Found", "Wrong-player sell rejected")
	var bad2 = s_sell_bad.request_sell_tower("0", "nope")
	_check(not bad2.success and bad2.reason == "Tower Not Found", "Unknown-id sell rejected")
	_check(s_sell_bad.players["0"].gold == 100 and s_sell_bad.players["1"].gold == 200, "Rejected sells keep gold")
	_check(s_sell_bad.towers.size() == 1, "Rejected sells keep tower")

	# Snapshot fields consistent with the mechanics above.
	var s_snap = _make_server(200, 200)
	var t_snap = Tower.new("t_snap", "basic", "0", 10.0, 10.0)
	t_snap.apply_upgrade()
	t_snap.hp = 55.0
	s_snap.towers.append(t_snap)
	var state = s_snap._get_full_state()
	_check(state.towers.size() == 1, "Snapshot has one tower")
	var snap = state.towers[0]
	_check(int(snap.level) == 2, "Snapshot level 2")
	_check(int(snap.damage) == 27, "Snapshot damage 27")
	_check_close(float(snap.rps), 1.25, "Snapshot rps 1.25")
	_check_close(float(snap.range), 20.7, "Snapshot range 20.7")
	_check(int(snap.upgrade_cost) == 90, "Snapshot upgrade_cost 90")
	_check(int(snap.sell_value) == 41, "Snapshot sell_value 41")
	_check(snap.has("hp") and snap.has("max_hp") and snap.has("target_id"), "Snapshot keeps existing fields")

	for s in _servers:
		s.free()
	_servers.clear()
	print("PASS: tower upgrade/sell simulation" if failures.is_empty() else "FAIL: " + str(failures.size()) + " tower upgrade/sell assertions")
	quit(0 if failures.is_empty() else 1)
