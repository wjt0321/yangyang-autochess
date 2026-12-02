extends Node
## T8 无头测试 Harness（tests/smoke.tscn）：统一无头验收入口。
##
## 跑法：Godot_v4.5.1-stable_win64.exe --headless --path . tests/smoke.tscn
## 契约：docs/tasks/t8-test-harness.md（断言组 G1–G7）；G8 平台为收编 tools/review_smoke.gd 的扩展组。
##
## 断言组：
##   G1 数据   10 角色加载 + synergies/balance schema 关键字段存在
##   G2 数值   护甲公式 35.71、升星 900→1620 / 55→82.5、star3 倍率
##   G3 羁绊   牧土 2/3 与青龙 2/4 阈值、生克 +5% cap2 / +10%、D2 后单一契约形态
##   G4 确定性 同 snapshot+seed ×100 hash 全同、回放 log 重算 hash 一致、整局 ×2 一致、胜负分布
##   G5 经济   10 回合状态迁移、契约信号闭环、金币序列、商店概率 ±3pp（seed 固定 1000 样本）
##   G6 存档   写→读回环、version 迁移
##   G7 资产   resolve 回退 / tint / 缓存
##   G8 平台   选型与存储回退（收编自审核侧冒烟 review_smoke.gd）
##
## 动态化纪律：生产类一律经 ResourceLoader.exists() + load() + Script.call() 取用，
## autoload 一律经 root.get_node_or_null() 取用——本文件不出现任何生产类名/自动加载标识符，
## 因此依赖未就绪的断言组会打印 [SKIP] 而不是解析失败或误报失败，合并后自动启用。

const PATH_SIM := "res://core/combat/combat_simulator.gd"
const PATH_DAMAGE := "res://core/combat/damage_formula.gd"
const PATH_SYNERGY := "res://core/entities/synergy_resolver.gd"
const PATH_UNIT := "res://core/entities/unit_instance.gd"
const PATH_SHOP := "res://core/game_loop/shop_model.gd"
const PATH_ASSET := "res://core/assets/asset_resolver.gd"
const PATH_CONTROLLER := "res://core/game_loop/match_controller.gd"
const PATH_FSM := "res://core/game_loop/match_state_machine.gd"

const SHOP_SAMPLES := 1000
const SHOP_SEED := 20261202
const SHOP_TOLERANCE := 0.03      # ±3 个百分点
const MATCH_SEED := 20261202

var _failures: Array[String] = []
var _skips: Array[String] = []
var _pass_count := 0
var _group := "G0"
var _group_checks: Dictionary = {}      # 断言组 → 本组实际执行的断言条数（防运行时错误静默中断）
var _group_done: Dictionary = {}        # 断言组 → 是否执行到组尾（防运行时错误把整组静默中断）
const ALL_GROUPS := ["G1", "G2", "G3", "G4", "G5", "G6", "G7", "G8"]


# ---------------------------------------------------------------- 断言工具

func _check(desc: String, ok: bool) -> void:
	_group_checks[_group] = int(_group_checks.get(_group, 0)) + 1
	if ok:
		_pass_count += 1
		print("[PASS] %s: %s" % [_group, desc])
	else:
		_failures.append("%s: %s" % [_group, desc])
		print("[FAIL] %s: %s" % [_group, desc])


func _check_eq(desc: String, actual: Variant, expected: Variant) -> void:
	if actual == expected:
		_check(desc, true)
	else:
		_check("%s — 期望 %s / 实际 %s" % [desc, _fmt(expected), _fmt(actual)], false)


func _check_num(desc: String, actual: float, expected: float, eps: float = 0.001) -> void:
	if absf(actual - expected) <= eps:
		_check(desc, true)
	else:
		_check("%s — 期望 %s / 实际 %s" % [desc, _fmt(expected), _fmt(actual)], false)


func _skip(desc: String) -> void:
	_skips.append("%s: %s" % [_group, desc])
	print("[SKIP] %s: %s" % [_group, desc])


func _fmt(v: Variant) -> String:
	if v is float:
		return "%.4f" % (v as float)
	return str(v)


## 生产脚本按路径动态取用（缺失返回 null → 调用方打印 SKIP）。
func _script(path: String) -> GDScript:
	if not ResourceLoader.exists(path):
		return null
	return load(path) as GDScript


## autoload 按节点名动态取用（缺失返回 null）。
func _autoload(node_name: String) -> Object:
	var loop := Engine.get_main_loop()
	if not (loop is SceneTree):
		return null
	var root := (loop as SceneTree).root
	if root == null:
		return null
	return root.get_node_or_null(node_name)


## 断言组依赖检测：任一依赖缺失 → 整组 SKIP（不报失败）。
func _require(paths: Array, autoloads: Array) -> bool:
	for p in paths:
		if not ResourceLoader.exists(str(p)):
			_skip("依赖未就绪（脚本缺失：%s），合并后自动启用" % str(p))
			return false
	for a in autoloads:
		if _autoload(str(a)) == null:
			_skip("依赖未就绪（autoload 缺失：%s），合并后自动启用" % str(a))
			return false
	return true


func _has_path(d: Dictionary, path: Array) -> bool:
	var cur: Variant = d
	for key in path:
		if not (cur is Dictionary):
			return false
		if not (cur as Dictionary).has(key):
			return false
		cur = (cur as Dictionary)[key]
	return true


func _sha256_hex(text: String) -> String:
	var ctx := HashingContext.new()
	if ctx.start(HashingContext.HASH_SHA256) != OK:
		return ""
	if ctx.update(text.to_utf8_buffer()) != OK:
		return ""
	return ctx.finish().hex_encode()


## 状态机枚举（从脚本常量表取，避免硬编码序号；取不到时回退到文档顺序）。
func _fsm_states() -> Dictionary:
	var fallback := {"SHOP": 0, "PREP": 1, "BATTLE": 2, "SETTLE": 3, "FINISHED": 4}
	var fsm_script := _script(PATH_FSM)
	if fsm_script == null:
		return fallback
	var map: Dictionary = fsm_script.get_script_constant_map()
	var states: Variant = map.get("State")
	if states is Dictionary and not (states as Dictionary).is_empty():
		return states
	return fallback


# ---------------------------------------------------------------- 入口

## 自检：每个启用的断言组都执行到了组尾且至少跑了一条断言。
## 若组内发生运行时错误（GDScript 报错会中断当前函数），这里会显式报失败，避免"静默少跑"。
func _self_check() -> void:
	_group = "G0"
	var skipped := {}
	for s in _skips:
		skipped[str(s).split(":")[0]] = true
	for g in ALL_GROUPS:
		if skipped.has(g):
			print("[INFO] %s 依赖未就绪 → 整组 SKIP" % g)
			continue
		if not _group_done.has(g):
			_failures.append("%s: 断言组未执行到组尾（疑似运行时错误中断）" % g)
			print("[FAIL] %s: 断言组未执行到组尾（疑似运行时错误中断）" % g)
			continue
		var n := int(_group_checks.get(g, 0))
		if n <= 0:
			_failures.append("%s: 断言组未执行任何断言（疑似运行时错误中断）" % g)
			print("[FAIL] %s: 断言组未执行任何断言（疑似运行时错误中断）" % g)
		else:
			print("[INFO] %s 执行 %d 条断言" % [g, n])


func _ready() -> void:
	print("=== T8 SMOKE START ===")
	_g1_data()
	_group_done["G1"] = true
	_g2_numeric()
	_group_done["G2"] = true
	_g3_synergy()
	_group_done["G3"] = true
	_g4_determinism()
	_group_done["G4"] = true
	_g5_economy()
	_group_done["G5"] = true
	_g6_save()
	_group_done["G6"] = true
	_g7_assets()
	_group_done["G7"] = true
	_g8_platform()
	_group_done["G8"] = true
	_self_check()
	print("--- 汇总 ---")
	print("通过 %d / 失败 %d / 跳过 %d" % [_pass_count, _failures.size(), _skips.size()])
	for s in _skips:
		print("  SKIPPED -> " + s)
	if _failures.is_empty():
		print("=== T8 SMOKE ALL GREEN ===")
		get_tree().quit(0)
	else:
		print("=== T8 SMOKE FAILED (%d) ===" % _failures.size())
		var groups := {}
		for f in _failures:
			var g := str(f).split(":")[0]
			groups[g] = int(groups.get(g, 0)) + 1
		for g in groups.keys():
			print("  FAILED GROUP %s → %d 条断言失败" % [str(g), int(groups[g])])
		for f in _failures:
			print("  FAILED -> " + f)
		get_tree().quit(1)


# ---------------------------------------------------------------- G1 数据

func _g1_data() -> void:
	_group = "G1"
	if not _require([], ["DataRegistry"]):
		return
	var reg := _autoload("DataRegistry")
	var characters: Array = reg.get("characters")
	var balance: Dictionary = reg.get("balance")
	var synergies: Dictionary = reg.get("synergies")
	_check_eq("10 角色加载", characters.size(), 10)
	_check("balance 表非空", not balance.is_empty())
	_check("synergies 表非空", not synergies.is_empty())

	var balance_paths := [
		["economy", "start_gold"], ["economy", "base_income_per_round"], ["economy", "win_bonus"],
		["economy", "refresh_cost"], ["economy", "interest_enabled"],
		["shop", "slots"], ["shop", "odds_by_progress"],
		["board", "rows"], ["board", "cols"], ["board", "max_units_start"], ["board", "max_units_cap"],
		["match_structure", "total_rounds"], ["match_structure", "boss_round"], ["match_structure", "unit_cap_by_round"],
		["star_growth_default", "star2"], ["star_growth_default", "star3"],
		["element_matrix", "generating"], ["element_matrix", "overcoming"],
		["element_matrix", "generating_bonus"], ["element_matrix", "generating_max_stacks"],
		["element_matrix", "overcoming_bonus"],
		["score_formula", "win_bonus"], ["card_pool", "mode"],
	]
	var missing_balance: Array[String] = []
	for p in balance_paths:
		if not _has_path(balance, p):
			missing_balance.append(".".join(p))
	_check("balance schema 关键字段齐全（%d 项）" % balance_paths.size(), missing_balance.is_empty())
	if not missing_balance.is_empty():
		print("    缺失字段: " + ", ".join(missing_balance))

	var synergy_paths := [
		["camp_synergies"], ["profession_synergies"], ["element_synergy", "enabled"], ["element_synergy", "camp_elements"],
	]
	var missing_synergy: Array[String] = []
	for p in synergy_paths:
		if not _has_path(synergies, p):
			missing_synergy.append(".".join(p))
	_check("synergies schema 关键字段齐全（%d 项）" % synergy_paths.size(), missing_synergy.is_empty())
	if not missing_synergy.is_empty():
		print("    缺失字段: " + ", ".join(missing_synergy))

	var camp_elements: Dictionary = synergies.get("element_synergy", {}).get("camp_elements", {})
	_check_eq("camp_elements 覆盖五阵营", camp_elements.size(), 5)

	var seen_ids := {}
	var dup_ids: Array[String] = []
	var bad_chars: Array[String] = []
	for c in characters:
		var cd: Dictionary = c
		var cid := str(cd.get("id", ""))
		if seen_ids.has(cid):
			dup_ids.append(cid)
		seen_ids[cid] = true
		var stats: Dictionary = cd.get("stats", {})
		var tags: Array = cd.get("tags", [])
		if cid.is_empty() or int(cd.get("cost", 0)) < 1 or float(stats.get("hp", 0.0)) <= 0.0 \
				or float(stats.get("atk", 0.0)) <= 0.0 or tags.is_empty() or str(cd.get("element", "")).is_empty():
			bad_chars.append(cid)
	_check("角色 id 唯一", dup_ids.is_empty())
	_check("角色字段合法（cost/stats/tags/element 非空）", bad_chars.is_empty())
	if not dup_ids.is_empty():
		print("    重复 id: " + ", ".join(dup_ids))
	if not bad_chars.is_empty():
		print("    字段缺失: " + ", ".join(bad_chars))

	var probe: Dictionary = reg.call("get_character", "YZ-QL-CHG-001")
	_check("青角羊 ID 可查", not probe.is_empty())
	_check("角色 stats 含 hp/atk/armor/magic_resist/atk_interval/range",
		_has_path(probe, ["stats", "hp"]) and _has_path(probe, ["stats", "atk"]) and _has_path(probe, ["stats", "armor"])
		and _has_path(probe, ["stats", "magic_resist"]) and _has_path(probe, ["stats", "atk_interval"]) and _has_path(probe, ["stats", "range"]))


# ---------------------------------------------------------------- G2 数值

func _g2_numeric() -> void:
	_group = "G2"
	if not _require([PATH_DAMAGE, PATH_UNIT], ["DataRegistry"]):
		return
	var damage := _script(PATH_DAMAGE)
	var unit_script := _script(PATH_UNIT)
	var reg := _autoload("DataRegistry")

	# 护甲 / 魔抗公式
	_check_num("护甲公式 50 dmg vs 40 armor → 35.71", float(damage.call("physical", 50.0, 40.0)), 35.714286, 0.001)
	_check_num("魔抗公式 50 dmg vs 30 magic_resist → 38.46", float(damage.call("magical", 50.0, 30.0)), 38.461538, 0.001)
	_check_num("护甲减免随护甲单调递减（50 dmg vs 80 armor → 27.78）", float(damage.call("physical", 50.0, 80.0)), 27.777778, 0.001)

	# 升星：900→1620 / 55→82.5（玄武·水·护卫）
	var data: Dictionary = reg.call("get_character", "YZ-XW-GRD-001")
	if data.is_empty():
		_skip("角色 YZ-XW-GRD-001 未找到，升星断言跳过")
		return
	var u1 = unit_script.call("from_data", data, 1)
	var u2 = unit_script.call("from_data", data, 2)
	var u3 = unit_script.call("from_data", data, 3)
	_check_num("1★ hp = 900", float(u1.call("get_stat", "hp")), 900.0, 0.001)
	_check_num("1★ atk = 55", float(u1.call("get_stat", "atk")), 55.0, 0.001)
	_check_num("2★ hp 900→1620", float(u2.call("get_stat", "hp")), 1620.0, 0.001)
	_check_num("2★ atk 55→82.5", float(u2.call("get_stat", "atk")), 82.5, 0.001)
	_check_num("3★ hp 倍率 3.24 → 2916", float(u3.call("get_stat", "hp")), 2916.0, 0.001)
	_check_num("3★ atk 倍率 2.25 → 123.75", float(u3.call("get_stat", "atk")), 123.75, 0.001)
	_check_num("护甲不随星级变化（3★ 仍 45）", float(u3.call("get_stat", "armor")), 45.0, 0.001)
	_check_num("2★ skill_mult = 1.5", float(u2.call("get_skill_mult")), 1.5, 0.0001)
	_check_num("3★ skill_mult = 2.25", float(u3.call("get_skill_mult")), 2.25, 0.0001)

	# 倍率真相源在 balance.star_growth_default
	var balance: Dictionary = reg.get("balance")
	var s2: Dictionary = balance.get("star_growth_default", {}).get("star2", {})
	var s3: Dictionary = balance.get("star_growth_default", {}).get("star3", {})
	_check_num("balance star2 hp_mult = 1.8", float(s2.get("hp_mult", 0.0)), 1.8, 0.0001)
	_check_num("balance star2 atk_mult = 1.5", float(s2.get("atk_mult", 0.0)), 1.5, 0.0001)
	_check_num("balance star3 hp_mult = 3.24", float(s3.get("hp_mult", 0.0)), 3.24, 0.0001)
	_check_num("balance star3 atk_mult = 2.25", float(s3.get("atk_mult", 0.0)), 2.25, 0.0001)


# ---------------------------------------------------------------- G3 羁绊

func _syn_unit(tags: Array, element: String, side: int = 0) -> Dictionary:
	return {"tags": tags, "element": element, "owner_side": side}


func _active_by_tag(active: Array, tag: String) -> Dictionary:
	for a in active:
		var ad: Dictionary = a
		if str(ad.get("tag", "")) == tag:
			return ad
	return {}


func _effect_exists(effects: Array, stat: String, value: float) -> bool:
	for e in effects:
		var ed: Dictionary = e
		if str(ed.get("stat", "")) == stat and absf(float(ed.get("value", 0.0)) - value) < 0.0001:
			return true
	return false


func _gen_entry(mods: Dictionary, element: String) -> Dictionary:
	return mods.get("0", {}).get("generating", {}).get(element, {})


func _gen_bonus(mods: Dictionary, element: String) -> float:
	return float(_gen_entry(mods, element).get("bonus", 0.0))


func _g3_synergy() -> void:
	_group = "G3"
	if not _require([PATH_SYNERGY], ["DataRegistry"]):
		return
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var balance: Dictionary = reg.get("balance")

	# D2 收紧后的单一契约形态
	var contract: Dictionary = resolver.call("resolve", [], syn_table)
	_check("resolve(units) → {active, element_mods}", contract.has("active") and contract.has("element_mods"))
	var snapshot: Dictionary = resolver.call("resolve_snapshot", [], syn_table, balance)
	_check("resolve_snapshot 同形态", snapshot.has("active") and snapshot.has("element_mods"))

	# deprecated 信号已移除
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script != null:
		var mc = ctrl_script.new()
		_check("deprecated 信号已移除（D2：round_advanced/gold_changed/score_settled）",
			not mc.has_signal("round_advanced") and not mc.has_signal("gold_changed") and not mc.has_signal("score_settled"))
		_check("契约信号齐备（round_started/shop_refreshed/battle_started/battle_finished/match_finished）",
			mc.has_signal("round_started") and mc.has_signal("shop_refreshed") and mc.has_signal("battle_started")
			and mc.has_signal("battle_finished") and mc.has_signal("match_finished"))

	# 阈值：牧土 2 件 → tier2（hp 0.08）；3 件 → tier3（heal_received 0.15）
	var mt1 := [_syn_unit(["牧土", "土"], "earth")]
	var mt2 := [_syn_unit(["牧土", "土"], "earth"), _syn_unit(["牧土", "土"], "earth")]
	var mt3 := mt2 + [_syn_unit(["牧土", "土"], "earth")]
	var a1: Array = resolver.call("resolve_active", mt1, syn_table)
	var a2: Array = resolver.call("resolve_active", mt2, syn_table)
	var a3: Array = resolver.call("resolve_active", mt3, syn_table)
	_check("1 件牧土未激活羁绊", _active_by_tag(a1, "牧土").is_empty())
	var mt2_entry := _active_by_tag(a2, "牧土")
	_check_eq("2 件牧土 → tier 2", int(mt2_entry.get("tier", 0)), 2)
	_check("2 件牧土 → hp 光环 8%", _effect_exists(mt2_entry.get("active_effects", []), "hp", 0.08))
	var mt3_entry := _active_by_tag(a3, "牧土")
	_check_eq("3 件牧土 → tier 3", int(mt3_entry.get("tier", 0)), 3)
	_check("3 件牧土 → heal_received 光环 15%", _effect_exists(mt3_entry.get("active_effects", []), "heal_received", 0.15))

	# 阈值：青龙 2 件 → tier2（atk_speed 0.10）；4 件 → tier4（atk_speed 0.25）
	var ql2 := [_syn_unit(["青龙", "木"], "wood"), _syn_unit(["青龙", "木"], "wood")]
	var ql4 := ql2 + [_syn_unit(["青龙", "木"], "wood"), _syn_unit(["青龙", "木"], "wood")]
	var q2: Array = resolver.call("resolve_active", ql2, syn_table)
	var q4: Array = resolver.call("resolve_active", ql4, syn_table)
	var ql2_entry := _active_by_tag(q2, "青龙")
	_check_eq("2 件青龙 → tier 2", int(ql2_entry.get("tier", 0)), 2)
	_check("2 件青龙 → atk_speed 光环 10%", _effect_exists(ql2_entry.get("active_effects", []), "atk_speed", 0.10))
	var ql4_entry := _active_by_tag(q4, "青龙")
	_check_eq("4 件青龙 → tier 4", int(ql4_entry.get("tier", 0)), 4)
	_check("4 件青龙 → atk_speed 光环 25%", _effect_exists(ql4_entry.get("active_effects", []), "atk_speed", 0.25))

	# 五行：相生 +5%，最多 2 层；相克 +10%
	var em: Dictionary = balance.get("element_matrix", {})
	var gen_bonus := float(em.get("generating_bonus", 0.0))
	var gen_max := int(em.get("generating_max_stacks", 0))
	var ov_bonus := float(em.get("overcoming_bonus", 0.0))
	_check_num("element_matrix 相生单层 = 0.05", gen_bonus, 0.05, 0.0001)
	_check_eq("element_matrix 相生层数上限 = 2", gen_max, 2)
	_check_num("element_matrix 相克 = 0.10", ov_bonus, 0.10, 0.0001)

	# 相生判定：被生者（木）须在场，生者（水）提供层数；层数取生者数量，上限 2。
	var wood_unit := _syn_unit(["青龙", "木"], "wood")
	var w1 := [wood_unit, _syn_unit(["玄武", "水"], "water")]
	var w2 := w1 + [_syn_unit(["玄武", "水"], "water")]
	var w3 := w2 + [_syn_unit(["玄武", "水"], "water")]
	var m1: Dictionary = resolver.call("resolve_element_mods", w1, syn_table, balance)
	var m2: Dictionary = resolver.call("resolve_element_mods", w2, syn_table, balance)
	var m3: Dictionary = resolver.call("resolve_element_mods", w3, syn_table, balance)
	_check_num("1 个水 + 木在场 → 木相生 +5%", float(_gen_bonus(m1, "wood")), gen_bonus, 0.0001)
	_check_num("2 个水 + 木在场 → 木相生 +10%（2 层）", float(_gen_bonus(m2, "wood")), gen_bonus * 2.0, 0.0001)
	_check_num("3 个水 + 木在场 → 木相生仍 +10%（cap 2 层）", float(_gen_bonus(m3, "wood")), gen_bonus * 2.0, 0.0001)
	_check_eq("相生层数封顶 = 2", int(_gen_entry(m3, "wood").get("stacks", 0)), gen_max)

	# 相克：wood 攻击 earth 目标 +10%（不叠层）
	var wood_side := [_syn_unit(["青龙", "木"], "wood")]
	var mods: Dictionary = resolver.call("resolve_element_mods", wood_side, syn_table, balance)
	var ov: Dictionary = mods.get("0", {}).get("overcoming", {}).get("wood", {})
	_check_num("wood 相克 earth +10%", float(ov.get("earth", 0.0)), ov_bonus, 0.0001)


# ---------------------------------------------------------------- G4 确定性

func _probe_snapshot() -> Dictionary:
	return {
		"version": 1,
		"round": 1,
		"is_boss_round": false,
		"board": {"rows": 2, "cols": 5},
		"units_a": [
			_probe_unit("p_a1", 0, "wood", 600.0, 48.0, 30.0, 1.5, [0, 0]),
			_probe_unit("p_a2", 0, "fire", 550.0, 50.0, 15.0, 1.4, [1, 0]),
		],
		"units_b": [
			_probe_unit("p_b1", 1, "earth", 700.0, 45.0, 20.0, 1.3, [0, 0]),
		],
		"synergies": [],
		"element_mods": {},
		"camp_elements": {"青龙": "wood", "朱雀": "fire", "白虎": "metal", "玄武": "water", "牧土": "earth"},
	}


func _probe_unit(id: String, side: int, element: String, hp: float, atk: float, armor: float, interval: float, cell: Array) -> Dictionary:
	return {
		"id": id, "name": id, "side": side, "star": 1, "cell": cell,
		"hp": hp, "max_hp": hp, "atk": atk, "armor": armor, "magic_resist": 0.0,
		"atk_interval": interval, "range": 1.0, "skill_mult": 1.0,
		"skill_active": {}, "skill_passive": {},
		"tags": [], "camp": "", "element": element,
	}


func _g4_determinism() -> void:
	_group = "G4"
	if not _require([PATH_SIM], []):
		return
	var sim := _script(PATH_SIM)
	var snap := _probe_snapshot()

	# 同 snapshot+seed ×100 → hash 全同
	var first := str((sim.call("simulate", snap, 31337) as Dictionary).get("replay_hash", ""))
	var stable := not first.is_empty()
	for i in range(100):
		var h := str((sim.call("simulate", snap, 31337) as Dictionary).get("replay_hash", ""))
		if h != first:
			stable = false
			break
	_check("同 snapshot+seed ×100 → replay_hash 全同（%s…）" % first.substr(0, 12), stable)

	# 回放重放校验：log 重算 hash == replay_hash
	var res: Dictionary = sim.call("simulate", snap, 31337)
	var canonical := str(sim.call("canonical_json", res.get("log", [])))
	var recomputed := _sha256_hex(canonical)
	_check_eq("回放 log 重算 hash == replay_hash", recomputed, str(res.get("replay_hash", "")))
	_check("战斗确有事件（log 非空）", (res.get("log", []) as Array).size() > 2)

	# 回放重放校验：同 seed 两次模拟 log 逐条一致
	var res2: Dictionary = sim.call("simulate", snap, 31337)
	_check("同 seed 两次模拟 log 逐条一致", JSON.stringify(res.get("log", [])) == JSON.stringify(res2.get("log", [])))

	# 整局 ×2 确定性（含胜负分布，防「开局判平局」回归）
	var a := _run_match(MATCH_SEED)
	var b := _run_match(MATCH_SEED)
	if a.is_empty() or b.is_empty():
		_skip("整局驱动不可用（MatchController 未就绪）")
		return
	_check("同 seed 整局 ×2 逐回合 replay_hash 全同", a["hashes"] == b["hashes"])
	_check_eq("同 seed 整局总分一致", a["total"], b["total"])
	_check("无占位战斗结果混入", not (a["holder"] as Dictionary).get("placeholder_seen", false))
	var all_nonempty := true
	for h in a["hashes"]:
		if str(h).is_empty():
			all_nonempty = false
	_check("10 回合 replay_hash 均非空（真实模拟已接线）", all_nonempty)
	var wins := 0
	for r in a["round_scores"]:
		if bool((r as Dictionary).get("win", false)):
			wins += 1
	_check("胜负分布合理：固定 seed 至少一胜（实际 %d 胜）" % wins, wins > 0)
	_check("胜负分布合理：固定 seed 非全胜（实际 %d/10 胜，防假分）" % wins, wins < 10)
	var hash_heads := PackedStringArray()
	for h in a["hashes"]:
		hash_heads.append(str(h).substr(0, 8))
	print("[INFO] G4 逐回合 replay_hash（seed %d）: %s" % [MATCH_SEED, " ".join(hash_heads)])


## 确定性动作序列整局驱动：买首个买得起的卡 → 棋盘 row-major 首个空格上架 → 开战 → 下一回合。
func _run_match(seed_value: int) -> Dictionary:
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script == null:
		return {}
	var mc = ctrl_script.new()
	var holder := {
		"hashes": [], "transitions": [], "rounds": [], "wins": 0,
		"round_started": 0, "shop_refreshed": 0, "battle_started": 0, "battle_finished": 0, "match_finished": 0,
		"placeholder_seen": false, "finished": {}, "gold_initial": 0,
	}
	mc.round_started.connect(func(_r: int) -> void: holder["round_started"] = int(holder["round_started"]) + 1)
	mc.shop_refreshed.connect(func(_cards: Array) -> void: holder["shop_refreshed"] = int(holder["shop_refreshed"]) + 1)
	mc.battle_started.connect(func(_s: Dictionary) -> void: holder["battle_started"] = int(holder["battle_started"]) + 1)
	mc.battle_finished.connect(func(res: Dictionary) -> void:
		holder["battle_finished"] = int(holder["battle_finished"]) + 1
		if res.get("placeholder", false):
			holder["placeholder_seen"] = true)
	mc.match_finished.connect(func(s: Dictionary) -> void:
		holder["match_finished"] = int(holder["match_finished"]) + 1
		holder["finished"] = s)
	mc.fsm.state_changed.connect(func(_from: int, to: int) -> void: (holder["transitions"] as Array).append(int(to)))

	mc.start_match(seed_value)
	holder["gold_initial"] = int(mc.gold)
	var total_rounds := int(mc.total_rounds())
	for r in range(1, total_rounds + 1):
		var bought := true
		while bought:
			bought = false
			for i in mc.shop_offers.size():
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
		(holder["hashes"] as Array).append(str(mc.last_result.get("replay_hash", "")))
		var won := bool(mc.last_score.get("win", false))
		if won:
			holder["wins"] = int(holder["wins"]) + 1
		var gold_pre_next := int(mc.gold)
		mc.next_round()
		var is_final := (r >= total_rounds)
		(holder["rounds"] as Array).append({
			"round": r,
			"final": is_final,
			"gold_pre_next": gold_pre_next,
			"gold_post_next": int(mc.gold),
			"income": (mc.last_income as Dictionary).duplicate(true) if not is_final else {},
			"win": won,
		})
	return {
		"hashes": holder["hashes"], "transitions": holder["transitions"], "rounds": holder["rounds"],
		"wins": holder["wins"], "total": mc.total_score, "fsm": mc.fsm.current,
		"round_scores": mc.round_scores, "holder": holder,
	}


# ---------------------------------------------------------------- G5 经济

func _g5_economy() -> void:
	_group = "G5"
	if not _require([PATH_CONTROLLER, PATH_SHOP, PATH_FSM], ["DataRegistry"]):
		return
	var reg := _autoload("DataRegistry")
	var balance: Dictionary = reg.get("balance")
	var eco: Dictionary = balance.get("economy", {})
	var states := _fsm_states()

	var run := _run_match(MATCH_SEED)
	if run.is_empty():
		_skip("整局驱动不可用（MatchController 未就绪）")
		return
	var holder: Dictionary = run["holder"]

	# 契约信号闭环
	_check_eq("round_started ×10", int(holder["round_started"]), 10)
	_check_eq("battle_started ×10", int(holder["battle_started"]), 10)
	_check_eq("battle_finished ×10", int(holder["battle_finished"]), 10)
	_check_eq("match_finished ×1", int(holder["match_finished"]), 1)
	_check("shop_refreshed ≥10（开局 1 + 每回合刷新）", int(holder["shop_refreshed"]) >= 10)
	var fin: Dictionary = holder["finished"]
	_check("match_finished 载荷含 total/rounds/seed",
		fin.has("total") and fin.has("rounds") and fin.has("seed"))
	_check_eq("rounds 分解 ×10", (fin.get("rounds", []) as Array).size(), 10)
	_check_eq("终局总分 = 逐回合累计", int(fin.get("total", -1)), int(run["total"]))

	# 状态迁移序列：每回合 PREP→BATTLE→SETTLE，回合间 SETTLE→SHOP，末回合 SETTLE→FINISHED
	var transitions: Array = run["transitions"]
	var expected_seq: Array = []
	for r in range(10):
		expected_seq.append(int(states.get("PREP", 1)))
		expected_seq.append(int(states.get("BATTLE", 2)))
		expected_seq.append(int(states.get("SETTLE", 3)))
		if r < 9:
			expected_seq.append(int(states.get("SHOP", 0)))
	expected_seq.append(int(states.get("FINISHED", 4)))
	_check_eq("10 回合状态迁移序列 = PREP/BATTLE/SETTLE ×10 + SHOP ×9 → FINISHED（%d 次迁移）" % expected_seq.size(),
		transitions, expected_seq)
	_check_eq("状态机终态 FINISHED", int(run["fsm"]), int(states.get("FINISHED", 4)))

	# 金币序列：每回合收入 = base + 胜场 bonus + 利息（末回合直接终局，无收入结算）
	var base_income := int(eco.get("base_income_per_round", 0))
	var win_bonus_cfg := int(eco.get("win_bonus", 0))
	var interest_on := bool(eco.get("interest_enabled", false))
	_check_eq("起始金币 = start_gold", int(holder["gold_initial"]), int(eco.get("start_gold", 0)))
	var rounds: Array = run["rounds"]
	var income_ok := true
	var bonus_ok := true
	var ledger_ok := true
	var income_rounds := 0
	for rec in rounds:
		var rd: Dictionary = rec
		if bool(rd.get("final", false)):
			continue
		income_rounds += 1
		var inc: Dictionary = rd.get("income", {})
		if int(inc.get("base", -1)) != base_income:
			income_ok = false
		if int(inc.get("interest", -1)) != (0 if not interest_on else int(inc.get("interest", 0))):
			income_ok = false
		var expect_bonus := win_bonus_cfg if bool(rd.get("win", false)) else 0
		if int(inc.get("win_bonus", -1)) != expect_bonus:
			bonus_ok = false
		var expect_gold := int(rd.get("gold_pre_next", 0)) + base_income + expect_bonus + int(inc.get("interest", 0))
		if int(rd.get("gold_post_next", -1)) != expect_gold:
			ledger_ok = false
	_check_eq("非末回合收入结算次数 = 9", income_rounds, 9)
	_check("每回合收入 base = %d" % base_income, income_ok)
	_check("胜场额外收入 = %d（败场 0）" % win_bonus_cfg, bonus_ok)
	_check("金币账本自洽：进回合后金币 = 战前金币 + 收入", ledger_ok)

	# 商店概率：固定 seed 抽 1000 次，费用档分布与配置偏差 ≤ ±3pp
	var shop_script := _script(PATH_SHOP)
	var odds_table: Array = balance.get("shop", {}).get("odds_by_progress", [])
	_check("shop.odds_by_progress 非空", not odds_table.is_empty())
	for stage in odds_table:
		var sd: Dictionary = stage
		var odds: Array = sd.get("odds", [])
		var rounds_span: Array = sd.get("rounds", [])
		var rng := RandomNumberGenerator.new()
		rng.seed = SHOP_SEED
		var counts := {}
		for i in range(SHOP_SAMPLES):
			var cost := int(shop_script.call("pick_cost", odds, rng))
			counts[cost] = int(counts.get(cost, 0)) + 1
		for i in odds.size():
			var expect_pct := float(odds[i]) / 100.0
			var actual_pct := float(int(counts.get(i + 1, 0))) / float(SHOP_SAMPLES)
			_check("商店费用档 %d 概率（阶段 %s 回合 %s）偏差 ≤ ±3pp" % [i + 1, str(sd.get("stage", "?")), str(rounds_span)],
				absf(actual_pct - expect_pct) <= SHOP_TOLERANCE)
			if absf(actual_pct - expect_pct) > SHOP_TOLERANCE:
				print("    期望 %.4f / 实际 %.4f" % [expect_pct, actual_pct])

	# 对局结构
	var caps: Array = balance.get("match_structure", {}).get("unit_cap_by_round", [])
	_check("unit_cap_by_round 覆盖 10 回合", caps.size() >= 10)
	_check_eq("总回合数 = 10", int(balance.get("match_structure", {}).get("total_rounds", 0)), 10)
	_check_eq("Boss 回合 = 10", int(balance.get("match_structure", {}).get("boss_round", 0)), 10)


# ---------------------------------------------------------------- G6 存档

func _g6_save() -> void:
	_group = "G6"
	if not _require([], ["SaveManager"]):
		return
	var save := _autoload("SaveManager")

	var migrated: Dictionary = save.call("migrate_data", {"best_score": 7})
	_check_eq("v0 旧档迁移到 version 1", int(migrated.get("version", 0)), 1)
	_check("旧档补齐 characters/settings", migrated.has("characters") and migrated.has("settings"))
	_check_eq("迁移保留已有 best_score", int(migrated.get("best_score", 0)), 7)

	var data: Dictionary = save.get("data")
	data["best_score"] = 12345
	_check("写档成功", bool(save.call("save_game")))
	var readback: Dictionary = save.call("load_game")
	_check_eq("写→读回环一致", int(readback.get("best_score", 0)), 12345)
	_check("写档后 has_save() 为真", bool(save.call("has_save")))
	_check_eq("存档 version 字段为 1", int(readback.get("version", 0)), 1)


# ---------------------------------------------------------------- G7 资产

func _g7_assets() -> void:
	_group = "G7"
	if not _require([PATH_ASSET], ["DataRegistry"]):
		return
	var resolver := _script(PATH_ASSET)
	var reg := _autoload("DataRegistry")

	var id := "YZ-QL-CHG-001/A4/sheet01"
	var entry: Dictionary = resolver.call("resolve_entry", id)
	_check("缺图回退占位纹理非空", entry.get("texture") != null)
	_check("正式资产缺失标记 fallback", bool(entry.get("fallback", false)))
	var char_data: Dictionary = reg.call("get_character", "YZ-QL-CHG-001")
	var camp: Dictionary = char_data.get("art_direction", {})
	var expect_tint := Color.html(str(camp.get("camp_color", "#FFFFFF")))
	_check("占位 tint = camp_color", (entry.get("tint", Color.WHITE) as Color).is_equal_approx(expect_tint))
	var entry2: Dictionary = resolver.call("resolve_entry", id)
	_check("同 ID 二次解析缓存同实例", entry.get("texture") == entry2.get("texture"))
	_check("resolve() 返回非空纹理", resolver.call("resolve", id) != null)

	resolver.call("register", id, "res://assets/sprites/common/placeholder_sheep.svg")
	var entry3: Dictionary = resolver.call("resolve_entry", id)
	_check("register 后命中登记路径（fallback=false）", not bool(entry3.get("fallback", true)))
	_check("正式资产 tint = 白", (entry3.get("tint", Color.WHITE) as Color).is_equal_approx(Color.WHITE))
	_check("has_formal_asset 登记后为真", bool(resolver.call("has_formal_asset", id)))


# ---------------------------------------------------------------- G8 平台

func _g8_platform() -> void:
	_group = "G8"
	if not _require([], ["PlatformManager"]):
		return
	var platform := _autoload("PlatformManager")
	var impl: Object = platform.get("impl")
	_check("PlatformManager 已选实现", impl != null)
	var web_impl: Object = platform.call("select_impl", PackedStringArray(["web"]))
	_check("web tag → 网页实现", web_impl != null and str(web_impl.get_script().resource_path).contains("web_platform"))
	var dy_impl: Object = platform.call("select_impl", PackedStringArray(["douyin"]))
	_check("douyin tag → 抖音 stub", dy_impl != null and str(dy_impl.get_script().resource_path).contains("douyin_platform"))
	impl.call("submit_score", {"score": 100, "level": 1}, {"seed": 1})
	_check("契约签名 submit_score(Dictionary, Dictionary) 可调用", true)
	impl.call("save_local", "t8_smoke_key", {"v": 42})
	var lv: Variant = impl.call("load_local", "t8_smoke_key")
	_check("save_local/load_local 回环（回退后端）", lv is Dictionary and int((lv as Dictionary).get("v", 0)) == 42)
