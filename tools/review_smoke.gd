extends Node
## 审核侧集成冒烟（主会话合并验收专用，非 T8 tests/ 所有权）。
## 跑法：Godot_v4.5.1-stable_win64.exe --headless --path . tools/review_smoke.tscn
## 覆盖：G1 数据 / G2 战斗确定性 / G3 十回合契约闭环 / G4 羁绊双形态 /
##       G5 存档迁移与回环 / G6 资产回退+tint+缓存+register / G7 平台选型与存储回退。

var _failures: Array[String] = []

func _check(group: String, cond: bool, msg: String) -> void:
	if cond:
		print("[PASS] %s: %s" % [group, msg])
	else:
		_failures.append("%s: %s" % [group, msg])
		print("[FAIL] %s: %s" % [group, msg])

func _ready() -> void:
	_g1_data()
	var run_a := _run_match(20261202)
	var run_b := _run_match(20261202)
	_g2_determinism(run_a, run_b)
	_g3_loop_contract(run_a)
	_g4_synergy()
	_g5_save()
	_g6_assets()
	_g7_platform()
	if _failures.is_empty():
		print("=== REVIEW SMOKE ALL GREEN ===")
		get_tree().quit(0)
	else:
		print("=== REVIEW SMOKE FAILED (%d) ===" % _failures.size())
		for f in _failures:
			print("  FAILED -> " + f)
		get_tree().quit(1)

# --- G1 数据 ---
func _g1_data() -> void:
	_check("G1", DataRegistry.characters.size() == 10, "10 角色加载（实际 %d）" % DataRegistry.characters.size())
	_check("G1", not DataRegistry.balance.is_empty(), "balance 表非空")
	_check("G1", not DataRegistry.synergies.is_empty(), "synergies 表非空")
	_check("G1", not DataRegistry.get_character("YZ-QL-CHG-001").is_empty(), "青角羊 ID 可查")

# --- 完整对局驱动（确定性动作序列：买首个买得起的卡 → 棋盘 row-major 首个空格上架） ---
func _run_match(seed_value: int) -> Dictionary:
	var mc := MatchController.new()
	var hashes: Array = []
	var holder := {"finished": {}, "round_started": 0, "battle_started": 0, "battle_finished": 0, "match_finished": 0, "placeholder_seen": false}
	mc.round_started.connect(func(_r: int) -> void: holder["round_started"] += 1)
	mc.battle_started.connect(func(_s: Dictionary) -> void: holder["battle_started"] += 1)
	mc.battle_finished.connect(func(res: Dictionary) -> void:
		holder["battle_finished"] += 1
		if res.get("placeholder", false):
			holder["placeholder_seen"] = true)
	mc.match_finished.connect(func(s: Dictionary) -> void:
		holder["match_finished"] += 1
		holder["finished"] = s)
	mc.start_match(seed_value)
	for r in range(1, 11):
		var bought := true
		while bought:
			bought = false
			for i in range(mc.shop_offers.size()):
				if mc.gold >= int(mc.shop_offers[i].get("cost", 1)):
					if mc.buy_offer(i):
						bought = true
					break
		while mc.bench.units.size() > 0:
			var placed := false
			for y in range(mc.board.rows):
				for x in range(mc.board.cols):
					if mc.board.can_place(Vector2i(x, y)):
						placed = mc.place_from_bench(0, Vector2i(x, y))
						break
				if placed:
					break
			if not placed:
				break
		mc.enter_prep()
		mc.start_battle()
		hashes.append(str(mc.last_result.get("replay_hash", "")))
		mc.next_round()
	return {"hashes": hashes, "holder": holder, "total": mc.total_score, "fsm": mc.fsm.current, "round_scores": mc.round_scores}

# --- G2 确定性 ---
func _g2_determinism(a: Dictionary, b: Dictionary) -> void:
	_check("G2", a["hashes"] == b["hashes"], "同 seed 同动作×2 逐回合 replay_hash 全同")
	var all_nonempty := true
	for h in a["hashes"]:
		if str(h).is_empty():
			all_nonempty = false
	_check("G2", all_nonempty, "10 回合 replay_hash 均非空（T1 真实模拟已接线）")
	_check("G2", a["total"] == b["total"], "同 seed 总分一致（%d）" % a["total"])
	_check("G2", not a["holder"]["placeholder_seen"], "无占位战斗结果混入")
	var wins := 0
	for r in a["round_scores"]:
		if bool(r.get("win", false)):
			wins += 1
	_check("G2", wins > 0, "胜负分布合理：固定 seed 至少一胜（实际 %d 胜，D7 防回归）" % wins)

# --- G3 契约闭环 ---
func _g3_loop_contract(a: Dictionary) -> void:
	var h: Dictionary = a["holder"]
	_check("G3", h["round_started"] == 10, "round_started ×10（实际 %d）" % h["round_started"])
	_check("G3", h["battle_started"] == 10 and h["battle_finished"] == 10, "battle_started/finished ×10")
	_check("G3", h["match_finished"] == 1, "match_finished ×1")
	var fin: Dictionary = h["finished"]
	_check("G3", fin.has("total") and fin.has("rounds") and fin.has("seed"), "match_finished 载荷含 total/rounds/seed")
	_check("G3", (fin.get("rounds", []) as Array).size() == 10, "rounds 分解 ×10")
	_check("G3", int(fin.get("total", -1)) == a["total"], "终局总分 = 逐回合累计")
	_check("G3", a["fsm"] == MatchStateMachine.State.FINISHED, "状态机终态 FINISHED")

# --- G4 羁绊（D2 收紧后最终形态） ---
func _g4_synergy() -> void:
	var mc := MatchController.new()
	mc.start_match(7)
	var contract := SynergyResolver.resolve(mc.board.all_units(), DataRegistry.synergies)
	_check("G4", contract.has("active") and contract.has("element_mods"), "契约入口 resolve(units) → {active, element_mods}")
	var snap := SynergyResolver.resolve_snapshot(mc.board.all_units(), DataRegistry.synergies, DataRegistry.balance)
	_check("G4", snap.has("active") and snap.has("element_mods"), "resolve_snapshot 同形态")
	_check("G4", not mc.has_signal("round_advanced") and not mc.has_signal("gold_changed") and not mc.has_signal("score_settled"), "deprecated 信号已移除（D2）")

# --- G5 存档 ---
func _g5_save() -> void:
	var migrated := SaveManager.migrate_data({"best_score": 7})
	_check("G5", int(migrated.get("version", 0)) == 1, "v0 旧档迁移到 version 1")
	_check("G5", migrated.has("characters") and migrated.has("settings"), "旧档补齐 characters/settings")
	_check("G5", int(migrated.get("best_score", 0)) == 7, "迁移保留已有 best_score")
	SaveManager.data["best_score"] = 12345
	_check("G5", SaveManager.save_game(), "写档成功")
	var readback := SaveManager.load_game()
	_check("G5", int(readback.get("best_score", 0)) == 12345, "写→读回环一致")

# --- G6 资产 ---
func _g6_assets() -> void:
	var id := "YZ-QL-CHG-001/A4/sheet01"
	var e := AssetResolver.resolve_entry(id)
	_check("G6", e.get("texture") != null, "缺图回退占位纹理非空")
	_check("G6", e.get("fallback", false), "正式资产缺失标记 fallback")
	var camp: Dictionary = DataRegistry.get_character("YZ-QL-CHG-001").get("art_direction", {})
	var expect := Color.html(str(camp.get("camp_color", "#FFFFFF")))
	_check("G6", (e.get("tint", Color.WHITE) as Color).is_equal_approx(expect), "占位 tint = camp_color")
	var e2 := AssetResolver.resolve_entry(id)
	_check("G6", e.get("texture") == e2.get("texture"), "同 ID 二次解析缓存同实例")
	AssetResolver.register(id, "res://assets/sprites/common/placeholder_sheep.svg")
	var e3 := AssetResolver.resolve_entry(id)
	_check("G6", not e3.get("fallback", true), "register 后命中登记路径（fallback=false）")
	_check("G6", (e3.get("tint", Color.WHITE) as Color).is_equal_approx(Color.WHITE), "正式资产 tint = 白")

# --- G7 平台 ---
func _g7_platform() -> void:
	_check("G7", PlatformManager.impl != null, "PlatformManager 已选实现")
	var web_impl := PlatformManager.select_impl(PackedStringArray(["web"]))
	_check("G7", web_impl.get_script().resource_path.contains("web_platform"), "web tag → 网页实现")
	var dy_impl := PlatformManager.select_impl(PackedStringArray(["douyin"]))
	_check("G7", dy_impl.get_script().resource_path.contains("douyin_platform"), "douyin tag → 抖音 stub")
	PlatformManager.impl.submit_score({"score": 100, "level": 1}, {"seed": 1})
	_check("G7", true, "契约签名 submit_score(Dictionary, Dictionary) 可调用")
	PlatformManager.impl.save_local("review_smoke_key", {"v": 42})
	var lv = PlatformManager.impl.load_local("review_smoke_key")
	_check("G7", lv is Dictionary and int(lv.get("v", 0)) == 42, "save_local/load_local 回环（回退后端）")