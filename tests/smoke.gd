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
##   G9 机制   灼烧 DoT 数值/传播、击杀增益触发与到期、skill_mult 星级成长、机制开关零效果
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
const PATH_STATUS := "res://core/combat/combat_status.gd"
const PATH_MECHANICS := "res://core/combat/combat_mechanics.gd"

const SHOP_SAMPLES := 1000
const SHOP_SEED := 20261202
const SHOP_TOLERANCE := 0.03      # ±3 个百分点
const MATCH_SEED := 20261202
const MECH_SEED := 20261202

var _failures: Array[String] = []
var _skips: Array[String] = []
var _pass_count := 0
var _group := "G0"
var _group_checks: Dictionary = {}      # 断言组 → 本组实际执行的断言条数（防运行时错误静默中断）
var _group_done: Dictionary = {}        # 断言组 → 是否执行到组尾（防运行时错误把整组静默中断）
const ALL_GROUPS := ["G1", "G2", "G3", "G4", "G5", "G6", "G7", "G8", "G9"]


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
	_g9_mechanics()
	_group_done["G9"] = true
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
	print("[INFO] G4 整局基线（seed %d）: 总分 %d / %d 胜" % [MATCH_SEED, int(a.get("total", 0)), wins])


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


# ---------------------------------------------------------------- G9 战斗机制

## 取 log 中指定类型的事件（保持出现顺序）。
func _g9_events(log: Array, event_type: String) -> Array:
	var out: Array = []
	for e in log:
		var ed: Dictionary = e
		if str(ed.get("type", "")) == event_type:
			out.append(ed)
	return out


## G9 专用单位（扁平形态，与 D7 snapshot 契约一致）。
func _g9_unit(id: String, side: int, element: String, tags: Array, hp: float, atk: float, armor: float,
		interval: float, cell: Array, extra: Dictionary = {}) -> Dictionary:
	var u := {
		"id": id, "name": id, "side": side, "star": 1, "cell": cell,
		"hp": hp, "max_hp": hp, "atk": atk, "armor": armor, "magic_resist": 0.0,
		"atk_interval": interval, "range": 1.0, "skill_mult": 1.0,
		"skill_active": {}, "skill_passive": {},
		"tags": tags, "camp": "", "element": element,
	}
	for k: String in extra:
		u[k] = extra[k]
	return u


## G9 专用 snapshot（element_mods 留空 → 相生相克乘区为 1，机制数值可精确断言）。
func _g9_snapshot(units_a: Array, units_b: Array, synergies: Array, camp_elements: Dictionary) -> Dictionary:
	return {
		"version": 1, "round": 1, "is_boss_round": false,
		"board": {"rows": 2, "cols": 5},
		"units_a": units_a, "units_b": units_b,
		"synergies": synergies,
		"element_mods": {},
		"camp_elements": camp_elements,
	}


## 从 synergies.json 读某个 mechanic/event 效果的 value（数值真相源在数据表，不在断言里写死）。
func _g9_effect_value(syn_table: Dictionary, group: String, tag: String, effect_name: String) -> float:
	for s in syn_table.get(group, []):
		var sd: Dictionary = s
		if str(sd.get("tag", "")) != tag:
			continue
		for ef in sd.get("effects", []):
			var ed: Dictionary = ef
			if str(ed.get("effect", "")) == effect_name:
				return float(ed.get("value", 0.0))
	return 0.0


func _g9_mechanics() -> void:
	_group = "G9"
	if not _require([PATH_SIM, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var balance: Dictionary = reg.get("balance")
	var mech: Dictionary = balance.get("combat_mechanics", {})
	var burn_cfg: Dictionary = mech.get("burn", {})
	var spread_cfg: Dictionary = mech.get("burn_spread", {})
	var buff_cfg: Dictionary = mech.get("atk_buff_short", {})
	_check("balance.combat_mechanics 段存在（灼烧/扩散/击杀增益数值归 balance.json）",
		not burn_cfg.is_empty() and not spread_cfg.is_empty() and not buff_cfg.is_empty())
	if burn_cfg.is_empty() or spread_cfg.is_empty() or buff_cfg.is_empty():
		return
	var burn_ratio := float(burn_cfg.get("dps_ratio_per_stack", 0.0))
	var spread_ratio := float(spread_cfg.get("dps_ratio", 0.0))
	var buff_duration := float(buff_cfg.get("duration", 0.0))
	var camp_elements := {"青龙": "wood", "朱雀": "fire", "白虎": "metal", "玄武": "water", "牧土": "earth"}
	var zh_tag := ["朱雀", "火", "谋士"]
	var bh_tag := ["白虎", "金", "突击"]

	# --- G9.1 灼烧 DoT 数值（朱雀 2 档：普攻附灼烧） ---
	var z_atk := 50.0
	var z_attacker := _g9_unit("g9_z1", 0, "fire", zh_tag, 800.0, z_atk, 0.0, 1.0, [0, 0])
	var z_filler := _g9_unit("g9_z2", 0, "fire", zh_tag, 800.0, 0.0, 0.0, 1.0, [4, 1], {"range": 0.0})
	var z_victim := _g9_unit("g9_ze1", 1, "earth", [], 5000.0, 1.0, 0.0, 1.0, [0, 1])
	var z_units := [z_attacker, z_filler]
	var z_active: Array = resolver.call("resolve_active", z_units, syn_table)
	var z_snap := _g9_snapshot(z_units, [z_victim], z_active, camp_elements)
	var z_res: Dictionary = sim.call("simulate", z_snap, MECH_SEED)
	var z_log: Array = z_res.get("log", [])
	var applied := _g9_events(z_log, "burn_applied")
	_check("朱雀 2 档：普攻命中附加灼烧（burn_applied 事件存在）", not applied.is_empty())
	if not applied.is_empty():
		var first: Dictionary = applied[0]
		_check_eq("灼烧施加者为朱雀攻击者", str(first.get("actor", "")), "g9_z1")
		_check_num("灼烧初始层数 = 1", float(first.get("stacks", 0)), 1.0, 0.001)
		_check_num("灼烧 dps = 攻击力 × balance 比例（%.1f × %.4f）" % [z_atk, burn_ratio],
			float(first.get("dps", 0.0)), z_atk * burn_ratio, 0.001)
	var burn_ticks := _g9_events(z_log, "burn_tick")
	_check("灼烧 DoT 按 tick 结算（burn_tick 事件存在）", not burn_ticks.is_empty())
	if not burn_ticks.is_empty():
		var t0: Dictionary = burn_ticks[0]
		_check_num("灼烧每 tick 伤害 = dps × 0.1s", float(t0.get("amount", 0.0)), z_atk * burn_ratio * 0.1, 0.001)
	_check("朱雀 2 档不触发灼烧扩散（burn_spread 无事件）", _g9_events(z_log, "burn_spread").is_empty())

	# --- G9.2 灼烧扩散（朱雀 4 档） ---
	var z4_units := [
		_g9_unit("g9_z1", 0, "fire", zh_tag, 800.0, z_atk, 0.0, 1.0, [0, 0]),
		_g9_unit("g9_z2", 0, "fire", zh_tag, 800.0, 0.0, 0.0, 1.0, [4, 1], {"range": 0.0}),
		_g9_unit("g9_z3", 0, "fire", zh_tag, 800.0, 0.0, 0.0, 1.0, [4, 0], {"range": 0.0}),
		_g9_unit("g9_z4", 0, "fire", zh_tag, 800.0, 0.0, 0.0, 1.0, [3, 1], {"range": 0.0}),
	]
	var z4_v1 := _g9_unit("g9_ze1", 1, "earth", [], 5000.0, 1.0, 0.0, 1.0, [0, 1])
	var z4_v2 := _g9_unit("g9_ze2", 1, "earth", [], 5000.0, 1.0, 0.0, 1.0, [1, 1])
	var z4_active: Array = resolver.call("resolve_active", z4_units, syn_table)
	var z4_snap := _g9_snapshot(z4_units, [z4_v1, z4_v2], z4_active, camp_elements)
	var z4_res: Dictionary = sim.call("simulate", z4_snap, MECH_SEED)
	var z4_log: Array = z4_res.get("log", [])
	var spreads := _g9_events(z4_log, "burn_spread")
	_check("朱雀 4 档：灼烧扩散到同侧邻近目标（burn_spread 事件存在）", not spreads.is_empty())
	if not spreads.is_empty():
		var sp: Dictionary = spreads[0]
		_check_eq("扩散目标为未被灼烧的邻近敌人", str(sp.get("target", "")), "g9_ze2")
		_check_num("扩散灼烧 dps = 原 dps × balance 扩散比例（%.4f）" % spread_ratio,
			float(sp.get("dps", 0.0)), z_atk * burn_ratio * spread_ratio, 0.001)
	_check_eq("灼烧扩散不重复触发（同一来源对同目标只传播一次）", spreads.size(), 1)

	# --- G9.3 击杀增益（白虎 4 档 on_kill） ---
	var bh_value := _g9_effect_value(syn_table, "camp_synergies", "白虎", "atk_buff_short")
	var killer := _g9_unit("g9_k1", 0, "metal", bh_tag, 2000.0, 100.0, 0.0, 1.0, [0, 0], {"range": 3.0})
	var bh_units := [
		killer,
		_g9_unit("g9_k2", 0, "metal", bh_tag, 2000.0, 0.0, 0.0, 1.0, [4, 1], {"range": 0.0}),
		_g9_unit("g9_k3", 0, "metal", bh_tag, 2000.0, 0.0, 0.0, 1.0, [4, 0], {"range": 0.0}),
		_g9_unit("g9_k4", 0, "metal", bh_tag, 2000.0, 0.0, 0.0, 1.0, [3, 1], {"range": 0.0}),
	]
	var e_prey := _g9_unit("g9_ek", 1, "earth", [], 100.0, 0.0, 0.0, 1.0, [0, 1])
	var e_tank := _g9_unit("g9_et", 1, "earth", [], 100000.0, 0.0, 0.0, 1.0, [0, 3])
	var bh_active: Array = resolver.call("resolve_active", bh_units, syn_table)
	var bh_snap := _g9_snapshot(bh_units, [e_prey, e_tank], bh_active, camp_elements)
	var bh_res: Dictionary = sim.call("simulate", bh_snap, MECH_SEED)
	var bh_log: Array = bh_res.get("log", [])
	var buffs := _g9_events(bh_log, "atk_buff_applied")
	_check("白虎 4 档：击杀触发短时攻击增益（atk_buff_applied 事件存在）", not buffs.is_empty())
	if not buffs.is_empty():
		var bf: Dictionary = buffs[0]
		_check_eq("增益施加者为击杀者", str(bf.get("actor", "")), "g9_k1")
		_check_num("增益比例 = synergies.json 事件 value", float(bf.get("value", 0.0)), bh_value, 0.0001)
		_check_num("增益持续时间 = balance 数值", float(bf.get("duration", 0.0)), buff_duration, 0.0001)
	var killer_hits: Array = []
	for e in bh_log:
		var ed: Dictionary = e
		if str(ed.get("type", "")) == "attack" and str(ed.get("actor", "")) == "g9_k1":
			killer_hits.append(ed)
	_check("击杀者有攻击记录", killer_hits.size() >= 2)
	if killer_hits.size() >= 2:
		var h0: Dictionary = killer_hits[0]
		var h1: Dictionary = killer_hits[1]
		_check_num("增益前普攻伤害 = 攻击力", float(h0.get("amount", 0.0)), 100.0, 0.01)
		_check_num("增益生效后普攻伤害 = 攻击力 × (1 + 增益)", float(h1.get("amount", 0.0)), 100.0 * (1.0 + bh_value), 0.01)
	var expired := _g9_events(bh_log, "status_expired")
	var expired_buff := false
	var expired_tick := -1
	for e in expired:
		var ed: Dictionary = e
		if str(ed.get("actor", "")) == "g9_k1" and str(ed.get("status", "")) == "atk_buff":
			expired_buff = true
			expired_tick = int(ed.get("tick", -1))
	_check("击杀增益按持续时间到期（status_expired: atk_buff）", expired_buff)
	var after_expiry := false
	for e in killer_hits:
		var ed: Dictionary = e
		if int(ed.get("tick", -1)) > expired_tick and absf(float(ed.get("amount", 0.0)) - 100.0) <= 0.01:
			after_expiry = true
	_check("增益到期后攻击力回落", after_expiry)

	# --- G9.4 skill_mult 星级成长（1★ / 2★ / 3★ 技能伤害比例） ---
	var skill_def := {
		"id": "g9_skill", "name": "g9", "trigger": "cooldown", "cooldown": 1.0,
		"target_rule": "nearest_enemy", "effect_type": "piercing_shot", "params": {"damage_mult": 1.0},
	}
	var skill_amounts: Array = []
	for mult in [1.0, 1.5, 2.25]:
		var su := _g9_unit("g9_sk", 0, "wood", ["青龙", "木", "射手"], 2000.0, 100.0, 0.0, 1.0, [0, 0],
			{"skill_mult": mult, "skill_active": skill_def})
		var se := _g9_unit("g9_ske", 1, "earth", [], 100000.0, 0.0, 0.0, 1.0, [0, 1])
		var ssnap := _g9_snapshot([su], [se], [], camp_elements)
		var sres: Dictionary = sim.call("simulate", ssnap, MECH_SEED)
		var sk_events := _g9_events(sres.get("log", []), "skill")
		skill_amounts.append(float((sk_events[0] as Dictionary).get("amount", 0.0)) if not sk_events.is_empty() else 0.0)
	_check("三种星级都放出了技能", skill_amounts.size() == 3 and float(skill_amounts[0]) > 0.0)
	if skill_amounts.size() == 3 and float(skill_amounts[0]) > 0.0:
		var a1 := float(skill_amounts[0])
		_check_num("2★ 技能伤害 = 1★ × 1.5", float(skill_amounts[1]) / a1, 1.5, 0.01)
		_check_num("3★ 技能伤害 = 1★ × 2.25", float(skill_amounts[2]) / a1, 2.25, 0.01)

	# --- G9.6 职业 mechanic / event（冲锋突进、斥候跳后排、牧者开战治疗） ---
	# 冲锋 tier2：开战瞬间向最近敌人冲刺 value 格（纯位移）。
	var chg_units := [
		_g9_unit("g9_chg", 0, "wood", ["青龙", "木", "冲锋"], 1000.0, 0.0, 0.0, 1.0, [0, 0], {"range": 0.0}),
		_g9_unit("g9_chg2", 0, "wood", ["青龙", "木", "冲锋"], 1000.0, 0.0, 0.0, 1.0, [4, 1], {"range": 0.0}),
	]
	var chg_enemy := _g9_unit("g9_chge", 1, "earth", [], 100000.0, 0.0, 0.0, 1.0, [3, 0])
	var chg_active: Array = resolver.call("resolve_active", chg_units, syn_table)
	var chg_res: Dictionary = sim.call("simulate", _g9_snapshot(chg_units, [chg_enemy], chg_active, camp_elements), MECH_SEED)
	var charges := _g9_events(chg_res.get("log", []), "charge")
	_check("冲锋 tier2：开战瞬间突进（charge 事件存在）", not charges.is_empty())
	if not charges.is_empty():
		var ch: Dictionary = charges[0]
		_check_eq("突进者为冲锋单位", str(ch.get("actor", "")), "g9_chg")
		_check_eq("突进格数 = synergies.json mechanic value（朝敌人 1 格）", ch.get("cell", []), [1, 0])
	# 斥候 tier2：开战瞬间跳到后排行（纯位移）。
	var sct_units := [
		_g9_unit("g9_sct", 0, "water", ["玄武", "水", "斥候"], 1000.0, 0.0, 0.0, 1.0, [2, 0], {"range": 0.0}),
		_g9_unit("g9_sct2", 0, "water", ["玄武", "水", "斥候"], 1000.0, 0.0, 0.0, 1.0, [3, 0], {"range": 0.0}),
	]
	var sct_active: Array = resolver.call("resolve_active", sct_units, syn_table)
	var sct_res: Dictionary = sim.call("simulate", _g9_snapshot(sct_units, [chg_enemy], sct_active, camp_elements), MECH_SEED)
	var jumps := _g9_events(sct_res.get("log", []), "jump_to_backline")
	_check("斥候 tier2：开战瞬间跳后排（jump_to_backline 事件存在）", not jumps.is_empty())
	if not jumps.is_empty():
		var jp: Dictionary = jumps[0]
		_check_eq("跳跃者为斥候单位", str(jp.get("actor", "")), "g9_sct")
		_check_eq("落点行 = synergies.json mechanic value（后排行 1）", jp.get("cell", []), [2, 1])
	# 牧者 tier2（event / round_start → 开战瞬间）：全队挂持续治疗。
	# 标签只取「牧者」（不带牧土），避免牧土 tier2 血量光环（+8%）干扰 max_hp 的精确断言。
	var hrd_units := [
		_g9_unit("g9_hrd", 0, "earth", ["牧者"], 1000.0, 0.0, 0.0, 1.0, [0, 0],
			{"range": 0.0, "current_hp": 500.0}),
		_g9_unit("g9_hrd2", 0, "earth", ["牧者"], 1000.0, 0.0, 0.0, 1.0, [1, 0], {"range": 0.0}),
	]
	var hrd_active: Array = resolver.call("resolve_active", hrd_units, syn_table)
	var hrd_res: Dictionary = sim.call("simulate", _g9_snapshot(hrd_units, [chg_enemy], hrd_active, camp_elements), MECH_SEED)
	var hrd_log: Array = hrd_res.get("log", [])
	var hot_applied := _g9_events(hrd_log, "heal_over_time")
	_check("牧者 tier2：开战瞬间挂持续治疗（heal_over_time 事件存在）", not hot_applied.is_empty())
	if not hot_applied.is_empty():
		var ha: Dictionary = hot_applied[0]
		_check_num("治疗比例 = synergies.json event value", float(ha.get("ratio", 0.0)),
			_g9_effect_value(syn_table, "profession_synergies", "牧者", "heal_over_time"), 0.0001)
		_check_num("治疗持续时间 = balance 数值", float(ha.get("duration", 0.0)),
			float(mech.get("heal_over_time", {}).get("duration", 0.0)), 0.0001)
	var hot_ticks := _g9_events(hrd_log, "hot_tick")
	_check("持续治疗按 tick 回复（hot_tick 事件存在）", not hot_ticks.is_empty())
	if not hot_ticks.is_empty():
		var ht: Dictionary = hot_ticks[0]
		_check_num("每 tick 回复 = max_hp × 比例 × 0.1s", float(ht.get("amount", 0.0)),
			1000.0 * _g9_effect_value(syn_table, "profession_synergies", "牧者", "heal_over_time") * 0.1, 0.01)

	# --- G9.5 机制开关：羁绊未激活时零效果 ---
	var off_active: Array = resolver.call("resolve_active", [z_attacker], syn_table)
	var off_snap := _g9_snapshot([z_attacker], [z_victim], off_active, camp_elements)
	var off_res: Dictionary = sim.call("simulate", off_snap, MECH_SEED)
	var off_log: Array = off_res.get("log", [])
	_check("羁绊未达档位（1 只朱雀）→ 无灼烧事件",
		_g9_events(off_log, "burn_applied").is_empty() and _g9_events(off_log, "burn_tick").is_empty())
	var off2_snap := _g9_snapshot(z_units, [z_victim], [], camp_elements)
	var off2_res: Dictionary = sim.call("simulate", off2_snap, MECH_SEED)
	_check("机制关闭（synergies 置空）→ 灼烧零效果", _g9_events(off2_res.get("log", []), "burn_applied").is_empty())
	_check("机制开关对比结果不同（replay_hash 差异）",
		str(z_res.get("replay_hash", "")) != str(off2_res.get("replay_hash", "")))
	_check("同 snapshot+seed ×100 机制态 hash 一致", _g9_stable(sim, z_snap, MECH_SEED, 100))
	print("[INFO] G9 机制态 replay_hash（seed %d）: %s" % [MECH_SEED, str(z_res.get("replay_hash", "")).substr(0, 12)])


## 同 snapshot+seed 重复模拟 → replay_hash 是否稳定。
func _g9_stable(sim: GDScript, snap: Dictionary, seed_value: int, times: int) -> bool:
	var first := str((sim.call("simulate", snap, seed_value) as Dictionary).get("replay_hash", ""))
	if first.is_empty():
		return false
	for i in range(times):
		if str((sim.call("simulate", snap, seed_value) as Dictionary).get("replay_hash", "")) != first:
			return false
	return true
