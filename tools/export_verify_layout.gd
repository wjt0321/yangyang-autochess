extends Node
## 临时探针（不入库）：导出主菜单与游戏界面关键控件的矩形，供浏览器冒烟脚本点击定位。
## 跑法：Godot_v4.5.1-stable_win64.exe --headless --path . tools/export_verify_layout.tscn

func _ready() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var out := {"menu": {}, "game": {}}

	# --- 主菜单 ---
	var menu: Node = load("res://ui/main_menu.tscn").instantiate()
	add_child(menu)
	await get_tree().process_frame
	await get_tree().process_frame
	for path in ["Center/VBox/StartButton", "Center/VBox/ContinueButton", "Center/VBox/CodexButton", "Center/VBox/SettingsButton"]:
		out["menu"][path] = _rect_of(menu, path)

	menu.queue_free()
	await get_tree().process_frame

	# --- 游戏界面（初始态：5 张商店卡 / 6 个板凳位 / 10 个棋盘格） ---
	var game: Node = load("res://ui/game.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	out["game"]["Controls/BattleButton"] = _rect_of(game, "Margin/VBox/Controls/BattleButton")
	out["game"]["ShopRow"] = _rect_of(game, "Margin/VBox/ShopRow")
	out["game"]["BoardGrid"] = _rect_of(game, "Margin/VBox/BoardGrid")
	out["game"]["BenchRow"] = _rect_of(game, "Margin/VBox/BenchRow")
	out["game"]["FooterLabel"] = _rect_of(game, "Margin/VBox/FooterLabel")
	out["game"]["SynergyLabel"] = _rect_of(game, "Margin/VBox/SynergyLabel")
	out["game"]["shop_cards"] = _child_rects(game, "Margin/VBox/ShopRow")
	out["game"]["bench_units"] = _child_rects(game, "Margin/VBox/BenchRow")
	out["game"]["board_cells"] = _child_rects(game, "Margin/VBox/BoardGrid")
	out["game"]["viewport"] = [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y]

	# 模拟一次购买，确认买后布局（商店少一张卡、板凳首位出现单位）
	var controller = game.get("controller")
	if controller != null:
		controller.buy_offer(0)
	await get_tree().process_frame
	await get_tree().process_frame
	out["game"]["shop_cards_after_buy"] = _child_rects(game, "Margin/VBox/ShopRow")
	out["game"]["bench_units_after_buy"] = _child_rects(game, "Margin/VBox/BenchRow")

	game.queue_free()
	await get_tree().process_frame

	# --- 结算界面（用代表性载荷还原真实布局） ---
	var settle: Node = load("res://ui/settlement.tscn").instantiate()
	add_child(settle)
	await get_tree().process_frame
	await get_tree().process_frame
	if settle.has_method("setup"):
		settle.call("setup", {
			"mode": "round", "round": 1,
			"result": {"winner": 0, "hp_remaining": [1200.0, 0.0], "replay_hash": "0123456789abcdef", "round": 1},
			"breakdown": {"total": 1200, "win": true, "hp": 800, "efficiency": 150, "synergy": 80, "star": 40},
			"total": 1200, "total_rounds": 10, "final_win": false, "seed": 20261202,
			"comp": {},
		})
	await get_tree().process_frame
	await get_tree().process_frame
	out["settlement"] = {
		"TitleLabel": _rect_of(settle, "Center/Panel/Margin/VBox/TitleLabel"),
		"ResultLabel": _rect_of(settle, "Center/Panel/Margin/VBox/ResultLabel"),
		"AgainButton": _rect_of(settle, "Center/Panel/Margin/VBox/Buttons/AgainButton"),
		"ShareButton": _rect_of(settle, "Center/Panel/Margin/VBox/Buttons/ShareButton"),
		"MenuButton": _rect_of(settle, "Center/Panel/Margin/VBox/Buttons/MenuButton"),
	}

	print("LAYOUT_JSON_BEGIN")
	print(JSON.stringify(out))
	print("LAYOUT_JSON_END")
	get_tree().quit(0)


func _rect_of(node: Node, path: String) -> Array:
	var n := node.get_node_or_null(path)
	if n == null:
		return []
	var r := (n as Control).get_global_rect()
	return [r.position.x, r.position.y, r.size.x, r.size.y]


func _child_rects(node: Node, path: String) -> Array:
	var n := node.get_node_or_null(path)
	var out := []
	if n == null:
		return out
	for child in n.get_children():
		if child is Control:
			var r := (child as Control).get_global_rect()
			out.append([r.position.x, r.position.y, r.size.x, r.size.y])
	return out
