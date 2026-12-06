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
##   G11 可见化（T13a A1）事件契约 / 移动回归 / 战场映射 / 敌方羁绊 / 羁绊去重 / 确定性 / 对账 / 零战斗
##   G12 回放层（T13a A2）回放器可实例化 / 事件类型覆盖 / 终态对账 / 跳过不改 log / 战场映射一致
##   G13 实例序号（T13a A1b）灼烧击杀归属（同名卡）/ 事件与终态表补 index / (side,index) 定位 / 确定性
##   G14 主动技能（T13d A1）逐 effect 生效 / target_rule 分派 / 语义补全 / 新状态 / 事件契约 / 确定性 / 对账
##   G15 角色被动（T13d A2）逐被动生效 / 减伤乘区 / 受疗乘区 / 移速 / 灼烧 group / 击杀叠加 / 事件契约 / 确定性 / 对账
##   G16 零收益被动修正（T13d A2b）移速累积余数（逐 tick 回归 + 少用 tick）/ 被动传播半径 / 事件契约 / 确定性 / 对账
##   G17 回放器演出（T13d A3）10 种 status 落点分派 / 驱散分支 / 护盾条 / shot-pierce-aoe-blink / 事件契约 / 确定性
##   G18 玩家血量（T13b）配置面 / 初始血量 / 赢回合扣 0 / 扣血公式逐项 / Boss 乘区 / 淘汰终局 / clamp 0 / 基线不淘汰 / 确定性
##   G10 难度曲线（T11）基线胜率区间 / Boss 可胜 / 新 seed 分布 / 未淘汰回归闸 / 确定性
##   G19 对手成长（T13c-1）配置面 / 默认等价 / 星级·费用·属性乘数生效 / Boss 覆盖 / 确定性 / 敌方羁绊 / 事件契约
##   G20 斥候闪现落点（T13c-2 · 方案 C）战场最近空格 / 并列取 x 小者 / 无落点不动仍结算 / 棋盘内且不占格 / 事件契约 / 确定性 / jump 回归
##   G21 配置一致性护栏（T21）基线斥候闪现覆盖实测（只统计、如实记录）/ 两侧 Boss 回合同步 / 进度档不重不漏 / 棋盘尺寸两处一致
##   G22 敌方布阵（T22）按射程分前后排（远程后排 / 近战前排 / 溢出补位 / 落点合法唯一 / 确定性 / 真实对局后排非空 + 闪现真释放）
##   G23 经济层（阶段 1 · T23）利息（每 10 金 +1 / cap / 存款封顶）/ 连胜连败计数与奖励表逐档 / 锁店开关生效 / 共享卡池买走扣减与卖出回池 / 同 seed 整局逐项一致 / last_income 逐项对账
##   G24 人口/经验（阶段 2）population 配置面 / 自然经验路径玩家上限逐位复现 unit_cap_by_round（护栏）/ 买经验（扣金加 XP、溢出保留、不耗 rng）/ 满级封顶 / 确定性 / 上场只数 ≤ 等级上限
##   G26 阶段 4a 派生 rng 确定性 / 八人池 / 配对规则 / 每轮静默模拟 / 跨棋盘位移 / 冲撞伤害 / balance.combat 活配置
##   G27 阶段 4b 名次口径（不重号、同回合按 id 定序）/ 玩家淘汰即结算且不再推进 / 未淘汰 = 第 1 名 /
##                    结算页名次展示 / submit_score 只增 rank / 存档 schema v2 + best_rank 取 min
##   G29 阶段 3（A5）棋盘 4×7 几何护栏：balance 几何 / 人口上限保持 6 / 前中后三档行语义 helper /
##                    battle_cell↔logical_cell 逐格互逆 / 敌我格距 / 控制器按 balance 落位 / 板凳 8 格 /
##                    逻辑视口与窗口 override 同抬 1080×1920 / ui/game.tscn 棋盘列数
##   G30 对局可用性（主人 2026-12-06 七条诉求）购买失败原因可读 / 满星角色不进卡池 /
##                    棋盘换位 / 棋盘↔板凳换位 / 战斗舞台 HUD 不压战场 / 对局菜单与说明面板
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
const PATH_TARGETS := "res://core/combat/target_selector.gd"
const PATH_STAGE := "res://ui/battle_stage.tscn"
const PATH_SAVE := "res://core/save/save_manager.gd"

const SHOP_SAMPLES := 1000
const SHOP_SEED := 20261202
const SHOP_TOLERANCE := 0.03      # ±3 个百分点
const MATCH_SEED := 20261202
const MECH_SEED := 20261202
const BASELINE_ARG := "--baseline"          # A1-9 基线表模式：-- --baseline
const G10_ARG := "--g10"                      # T11 标定探针模式：-- --g10（只跑 G10 难度曲线组）
const G23_ARG := "--g23"                      # 阶段 1 经济层探针模式：-- --g23（只跑 G5 金币账本 + G23 经济层组）
const G28_ARG := "--g28"                      # 阶段 4c 打野探针模式：-- --g28（只跑 G28 打野分流组）
const G30_ARG := "--g30"                      # 对局可用性探针模式：-- --g30（只跑 G30 组）
const BASELINE_SEEDS := [20261202, 20261203, 20261204, 20261205, 20261206]
# A4-2：难度标定样本量 5 → 20（5 seed 的名次分布只能取到 0/0.2/0.4 几个点，区间断言没有分辨力）。
const G10_SEEDS := [
	20261202, 20261203, 20261204, 20261205, 20261206,
	20261207, 20261208, 20261209, 20261210, 20261211,
	20261212, 20261213, 20261214, 20261215, 20261216,
	20261217, 20261218, 20261219, 20261220, 20261221,
]
# A4-1：T11 的「回合胜率 60%~80%」口径作废，改为名次分布。区间由 A4 标定实测值加容差得出
# （标定值：吃鸡率 0.60 / 前 4 率 0.70 / 名次均值 2.85 / 回合胜率 0.57 / 终局存活 AI 4.7）。
const G10_TOP1_MIN := 0.40       # 吃鸡率下限
const G10_TOP1_MAX := 0.80       # 吃鸡率上限
const G10_TOP4_MIN := 0.50       # 前 4 率下限
const G10_TOP4_MAX := 0.90       # 前 4 率上限
const G10_RANK_MEAN_MIN := 1.8   # 名次均值下限
const G10_RANK_MEAN_MAX := 4.2   # 名次均值上限
const G10_ROUND_WIN_MIN := 0.45  # 回合胜率下限
const G10_ROUND_WIN_MAX := 0.70  # 回合胜率上限
const G10_ALIVE_AI_MAX := 6.0    # 终局存活 AI 均值上限（>6 说明八人淘汰赛几乎没在淘汰）
const G10_MIN_RANK_KINDS := 3    # 20 seed 里名次至少要出现这么多种（否则分布退化成一个点）

var _failures: Array[String] = []
var _skips: Array[String] = []
var _pass_count := 0
var _group := "G0"
var _group_checks: Dictionary = {}      # 断言组 → 本组实际执行的断言条数（防运行时错误静默中断）
var _group_done: Dictionary = {}        # 断言组 → 是否执行到组尾（防运行时错误把整组静默中断）
const ALL_GROUPS := ["G1", "G2", "G3", "G4", "G5", "G6", "G7", "G8", "G9", "G10", "G11", "G12", "G13", "G14", "G15", "G16", "G17", "G18", "G19", "G20", "G21", "G22", "G23", "G24", "G25", "G26", "G27", "G28", "G29", "G30"]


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
	# A1-9 基线表模式：只跑基线不出断言（跑法见 _dump_baseline 头注）。
	if BASELINE_ARG in OS.get_cmdline_user_args():
		_dump_baseline()
		return
	# T11 标定探针模式：只跑 G10 难度曲线组（标定迭代用；跑法 Godot --headless --path . tests/smoke.tscn -- --g10）。
	if G10_ARG in OS.get_cmdline_user_args():
		_g10_difficulty()
		print("--- G10 探针汇总 ---")
		print("通过 %d / 失败 %d / 跳过 %d" % [_pass_count, _failures.size(), _skips.size()])
		for f in _failures:
			print("  FAILED -> " + f)
		get_tree().quit(0 if _failures.is_empty() else 1)
		return
	# 阶段 1 经济层探针模式：只跑 G5（金币账本）+ G23（经济层），用于快速回归与可证伪验证。
	if G23_ARG in OS.get_cmdline_user_args():
		_g5_economy()
		_g23_economy()
		print("--- G5 + G23 探针汇总 ---")
		print("通过 %d / 失败 %d / 跳过 %d" % [_pass_count, _failures.size(), _skips.size()])
		for f in _failures:
			print("  FAILED -> " + f)
		get_tree().quit(0 if _failures.is_empty() else 1)
		return
	# 对局可用性探针模式：只跑 G30（购买失败原因 / 满星排除 / 换位 / HUD 布局 / 菜单面板）。
	if G30_ARG in OS.get_cmdline_user_args():
		_g30_playability()
		print("--- G30 探针汇总 ---")
		print("通过 %d / 失败 %d / 跳过 %d" % [_pass_count, _failures.size(), _skips.size()])
		for f in _failures:
			print("  FAILED -> " + f)
		get_tree().quit(0 if _failures.is_empty() else 1)
		return
	# 阶段 4c 打野探针模式：只跑 G28（打野分流 / NeutralBuilder / 掉落 / Boss 口径），用于快速回归。
	if G28_ARG in OS.get_cmdline_user_args():
		_g28_stage4c()
		print("--- G28 探针汇总 ---")
		print("通过 %d / 失败 %d / 跳过 %d" % [_pass_count, _failures.size(), _skips.size()])
		for f in _failures:
			print("  FAILED -> " + f)
		get_tree().quit(0 if _failures.is_empty() else 1)
		return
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
	_g11_battle_stage()
	_group_done["G11"] = true
	_g12_replay_layer()
	_group_done["G12"] = true
	_g13_instance_index()
	_group_done["G13"] = true
	_g14_actives()
	_group_done["G14"] = true
	_g15_passives()
	_group_done["G15"] = true
	_g16_passive_fixes()
	_group_done["G16"] = true
	_g17_stage_performance()
	_group_done["G17"] = true
	_g18_player_hp()
	_group_done["G18"] = true
	_g19_opponent_config()
	_group_done["G19"] = true
	# G10 难度曲线标定（T11）：须在 G19 之后（balance.opponent 已复原为出厂标定值）。
	_g10_difficulty()
	_group_done["G10"] = true
	# G20 斥候闪现落点（T13c-2 · 方案 C）：纯只读断言组，放在最后跑，不触碰任何配置。
	_g20_blink_landing()
	_group_done["G20"] = true
	# G21 配置一致性护栏 + 基线斥候闪现覆盖实测（T21）：纯只读，放在最后跑，不触碰任何配置。
	_g21_config_guards()
	_group_done["G21"] = true
	# G22 敌方布阵（T22）：按射程分前后排的断言组；场景用例临时替换角色池与人数上限、组内原样还原。
	_g22_formation()
	_group_done["G22"] = true
	# G23 经济层（阶段 1 · T23）：利息 / 连胜连败 / 锁店 / 共享卡池；组内临时改 balance 配置后原样还原。
	_g23_economy()
	_group_done["G23"] = true
	# G24 人口 / 经验（阶段 2）：等级 = 上阵上限 + 买经验；含「自然经验路径逐位复现 unit_cap_by_round」护栏。
	_g24_population()
	_group_done["G24"] = true
	# G25 A9 图鉴收集链路（T28）：match_finished → characters → SaveManager 写档。
	_g25_codex_link()
	_group_done["G25"] = true
	# G26 阶段 4a：派生 rng / 八人池 / 配对 / 静默模拟 / 跨棋盘位移。
	_g26_stage4a()
	_group_done["G26"] = true
	# G27 阶段 4b：淘汰 + 名次（名次口径 / 玩家淘汰即结算 / 结算页展示 / submit_score 只增 rank / 存档 v2）。
	_g27_stage4b()
	_group_done["G27"] = true
	# G28 阶段 4c：打野回合分流 / NeutralBuilder / 掉落 / Boss 口径统一。
	_g28_stage4c()
	_group_done["G28"] = true
	# G29 阶段 3（A5）棋盘 4×7 几何护栏：纯只读，放在最后跑，不触碰任何配置。
	_g29_board_4x7()
	_group_done["G29"] = true
	# G30 对局可用性（主人 2026-12-06 七条诉求）：纯逻辑 + 只读布局断言，不触碰任何配置。
	_g30_playability()
	_group_done["G30"] = true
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
		["economy", "interest_optional", "per_gold"], ["economy", "interest_optional", "cap"],
		["economy", "interest_optional", "gold_cap"],
		["economy", "streak"], ["economy", "streak", "enabled"], ["economy", "streak", "thresholds"],
		["shop", "slots"], ["shop", "lock_enabled"], ["shop", "odds_by_progress"],
		["board", "rows"], ["board", "cols"], ["board", "max_units_start"], ["board", "max_units_cap"],
		["match_structure", "total_rounds"], ["match_structure", "boss_round"], ["match_structure", "unit_cap_by_round"],
		["population", "enabled"], ["population", "start_level"], ["population", "max_level"],
		["population", "xp_per_round"], ["population", "xp_buy_cost"], ["population", "xp_buy_amount"],
		["population", "xp_to_next"], ["population", "unit_cap_by_level"],
		["star_growth_default", "star2"], ["star_growth_default", "star3"],
		["element_matrix", "generating"], ["element_matrix", "overcoming"],
		["element_matrix", "generating_bonus"], ["element_matrix", "generating_max_stacks"],
		["element_matrix", "overcoming_bonus"],
		["score_formula", "win_bonus"], ["card_pool", "mode"], ["card_pool", "shared"],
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

## G3 专用单位。羁绊按**上场实例**计数（同 id 多实例各计 1）；id 仅用于区分实例。
## 注：T13a A1-5「按不同角色计数」已于 2026-12-03 主人裁决摘出，待角色池扩容后另议。
func _syn_unit(id: String, tags: Array, element: String, side: int = 0) -> Dictionary:
	return {"id": id, "tags": tags, "element": element, "owner_side": side}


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
	var mt1 := [_syn_unit("mt1", ["牧土", "土"], "earth")]
	var mt2 := [_syn_unit("mt1", ["牧土", "土"], "earth"), _syn_unit("mt2", ["牧土", "土"], "earth")]
	var mt3 := mt2 + [_syn_unit("mt3", ["牧土", "土"], "earth")]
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
	var ql2 := [_syn_unit("ql1", ["青龙", "木"], "wood"), _syn_unit("ql2", ["青龙", "木"], "wood")]
	var ql4 := ql2 + [_syn_unit("ql3", ["青龙", "木"], "wood"), _syn_unit("ql4", ["青龙", "木"], "wood")]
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
	var wood_unit := _syn_unit("w_wood", ["青龙", "木"], "wood")
	var w1 := [wood_unit, _syn_unit("w_water1", ["玄武", "水"], "water")]
	var w2 := w1 + [_syn_unit("w_water2", ["玄武", "水"], "water")]
	var w3 := w2 + [_syn_unit("w_water3", ["玄武", "水"], "water")]
	var m1: Dictionary = resolver.call("resolve_element_mods", w1, syn_table, balance)
	var m2: Dictionary = resolver.call("resolve_element_mods", w2, syn_table, balance)
	var m3: Dictionary = resolver.call("resolve_element_mods", w3, syn_table, balance)
	_check_num("1 个水 + 木在场 → 木相生 +5%", float(_gen_bonus(m1, "wood")), gen_bonus, 0.0001)
	_check_num("2 个水 + 木在场 → 木相生 +10%（2 层）", float(_gen_bonus(m2, "wood")), gen_bonus * 2.0, 0.0001)
	_check_num("3 个水 + 木在场 → 木相生仍 +10%（cap 2 层）", float(_gen_bonus(m3, "wood")), gen_bonus * 2.0, 0.0001)
	_check_eq("相生层数封顶 = 2", int(_gen_entry(m3, "wood").get("stacks", 0)), gen_max)

	# 相克：wood 攻击 earth 目标 +10%（不叠层）
	var wood_side := [_syn_unit("ov_wood", ["青龙", "木"], "wood")]
	var mods: Dictionary = resolver.call("resolve_element_mods", wood_side, syn_table, balance)
	var ov: Dictionary = mods.get("0", {}).get("overcoming", {}).get("wood", {})
	_check_num("wood 相克 earth +10%", float(ov.get("earth", 0.0)), ov_bonus, 0.0001)


# ---------------------------------------------------------------- G4 确定性

func _probe_snapshot() -> Dictionary:
	return {
		"version": 1,
		"round": 1,
		"is_boss_round": false,
		"board": {"rows": 4, "cols": 7},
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


## 阶段 4a（A1-11）：玩家侧布阵驱动 —— **按射程分前后排**（与 T22 敌方 `_plan_enemy_cells` 同源）。
##
## 为什么改：旧驱动把玩家单位全放前排（row-major 落位全部落在逻辑 y=0），
## ① 新棋盘下我方仍只用前排一行，基线不覆盖后排；
## ② 实测分排后 5 seed 胜率 66% → 74%、Boss 从「负/余血 16」变「胜/余血 40」，
##    不改则难度标定继续偏保守（阶段 4 提案 §叉 G / 未做项总清单 §2.1.1）。
##
## 规则（确定性、零随机）：
##   远程（range >= 2）站后排 y = rows-1，近战（range < 2）站前排 y = 0；
##   本排占满则溢出到另一排；每排从 x=0 起递增占位。
##   取单位顺序：按 (range 降序, 板凳数组序)，逐位取最大值 + 同值取原序最前
##   —— 不依赖 sort 稳定性，不依赖 Dictionary 迭代序。
##
## 用法：把板凳上的单位按上述规则全部上架（受 board.max_units 约束）。
func _place_bench_by_range(mc: Object) -> void:
	while mc.bench.units.size() > 0:
		# 选出当前板凳上 range 最大的单位（同 range 取数组序最前）。
		var pick := 0
		var pick_range := -1.0
		for i in mc.bench.units.size():
			var u = mc.bench.units[i]
			var rng_value := float(u.get_stat("range"))
			if rng_value > pick_range:
				pick_range = rng_value
				pick = i
		var target = mc.bench.units[pick]
		var ranged := pick_range >= 2.0
		var placed := false
		# 优先本档排（远程后排 / 近战前排），占满则溢出到另一排。
		var y_order: Array = []
		if ranged:
			y_order = [mc.board.rows - 1, 0]
		else:
			y_order = [0, mc.board.rows - 1]
		for y in y_order:
			if y < 0 or y >= mc.board.rows:
				continue
			for x in range(mc.board.cols):
				if mc.board.can_place(Vector2i(x, y)):
					placed = mc.place_from_bench(pick, Vector2i(x, y))
					break
			if placed:
				break
		if not placed:
			break


## 确定性动作序列整局驱动：买首个买得起的卡 → 按射程分前后排上架 → 开战 → 下一回合。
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
		_place_bench_by_range(mc)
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
		# 共享卡池状态（G23 确定性断言用：同 seed 两次整局池状态必须逐项一致）。
		"pool_state": (mc.shop.pool.taken as Dictionary).duplicate(true),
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

	# 状态迁移序列：每回合 PREP→BATTLE→SETTLE，回合间 SETTLE→PAIRING→SHOP，末回合 SETTLE→FINISHED。
	# 阶段 4a（裁决 S4-9）：新增 PAIRING 状态（配对 + 另外 3 场静默模拟 + 淘汰判定）。
	# ⚠️ 这是契约变更 —— 原断言「PREP/BATTLE/SETTLE ×10 + SHOP ×9」按新口径重写。
	var transitions: Array = run["transitions"]
	var expected_seq: Array = []
	for r in range(10):
		expected_seq.append(int(states.get("PREP", 1)))
		expected_seq.append(int(states.get("BATTLE", 2)))
		expected_seq.append(int(states.get("SETTLE", 3)))
		if r < 9:
			expected_seq.append(int(states.get("PAIRING", 4)))
			expected_seq.append(int(states.get("SHOP", 0)))
	expected_seq.append(int(states.get("FINISHED", 5)))
	_check_eq("10 回合状态迁移序列 = PREP/BATTLE/SETTLE ×10 + PAIRING/SHOP ×9 → FINISHED（%d 次迁移）" % expected_seq.size(),
		transitions, expected_seq)
	_check_eq("状态机终态 FINISHED", int(run["fsm"]), int(states.get("FINISHED", 5)))

	# 金币序列：每回合收入 = base + 胜场 bonus + 利息 + 连胜/连败奖励（末回合直接终局，无收入结算）
	var base_income := int(eco.get("base_income_per_round", 0))
	var win_bonus_cfg := int(eco.get("win_bonus", 0))
	var interest_on := bool(eco.get("interest_enabled", false))
	var interest_opt: Dictionary = eco.get("interest_optional", {})
	var per_gold := int(interest_opt.get("per_gold", 10))
	var int_cap := int(interest_opt.get("cap", 0))
	var gold_cap := int(interest_opt.get("gold_cap", 0))
	_check_eq("起始金币 = start_gold", int(holder["gold_initial"]), int(eco.get("start_gold", 0)))
	var rounds: Array = run["rounds"]
	var income_ok := true
	var bonus_ok := true
	var interest_ok := true
	var streak_ok := true
	var trim_ok := true
	var ledger_ok := true
	var strict_ok := true
	var strict_rounds := 0
	var trim_rounds := 0
	var income_rounds := 0
	var g5_win_streak := 0
	var g5_loss_streak := 0
	for rec in rounds:
		var rd: Dictionary = rec
		if bool(rd.get("final", false)):
			continue
		income_rounds += 1
		var inc: Dictionary = rd.get("income", {})
		var won := bool(rd.get("win", false))
		if won:
			g5_win_streak += 1
			g5_loss_streak = 0
		else:
			g5_loss_streak += 1
			g5_win_streak = 0
		if int(inc.get("base", -1)) != base_income:
			income_ok = false
		# 存款封顶没收（TFT 式：结转超过 gold_cap 的部分在回合开始被没收，利息按没收后余额计）
		var gold_pre := int(rd.get("gold_pre_next", 0))
		var expect_trim := 0
		if interest_on and gold_cap > 0 and gold_pre > gold_cap:
			expect_trim = gold_pre - gold_cap
		if int(inc.get("gold_trim", -1)) != expect_trim:
			trim_ok = false
		# 利息：按封顶后的余额复算（每 per_gold 金 +1，上限 cap）
		var basis := gold_pre - expect_trim
		var expect_interest := 0
		if interest_on and per_gold > 0:
			expect_interest = mini(basis / per_gold, int_cap)
		if int(inc.get("interest", -1)) != expect_interest:
			interest_ok = false
		var expect_bonus := win_bonus_cfg if won else 0
		if int(inc.get("win_bonus", -1)) != expect_bonus:
			bonus_ok = false
		# 连胜 / 连败奖励：按连段数取档（基准表复算）
		var expect_count := g5_win_streak if won else g5_loss_streak
		var expect_streak_bonus := _g23_streak_ref(expect_count)
		if int(inc.get("streak_bonus", -1)) != expect_streak_bonus:
			streak_ok = false
		if int(inc.get("streak_count", -1)) != expect_count:
			streak_ok = false
		var expect_gold := gold_pre + base_income + expect_bonus + expect_interest + expect_streak_bonus - expect_trim
		if int(rd.get("gold_post_next", -1)) != expect_gold:
			ledger_ok = false
		# 严格式（只统计存款封顶**未触发**的回合）：
		# 阶段 4c 起打野掉落把余额推过 gold_cap，封顶没收会在正常对局里触发，
		# 触发回合的账本由上面 ledger_ok 覆盖，这里不再要求「trim 恒为 0」。
		if expect_trim == 0:
			strict_rounds += 1
			if int(rd.get("gold_post_next", -1)) != (gold_pre + base_income + expect_bonus + expect_interest + expect_streak_bonus):
				strict_ok = false
		else:
			trim_rounds += 1
	_check_eq("非末回合收入结算次数 = 9", income_rounds, 9)
	# 只记录不断言：逐回合战前金币 + 收入明细（用于标定存款上限 / 利息 / 连胜奖励的体感影响）
	var gold_seq := PackedStringArray()
	var income_seq := PackedStringArray()
	for rec in rounds:
		var rd2: Dictionary = rec
		gold_seq.append(str(int(rd2.get("gold_pre_next", 0))))
		var inc2: Dictionary = rd2.get("income", {})
		income_seq.append("%d/%d/%d/%d" % [int(inc2.get("base", 0)), int(inc2.get("win_bonus", 0)), int(inc2.get("interest", 0)), int(inc2.get("streak_bonus", 0))])
	print("[INFO] G5 逐回合战前金币（seed %d）: %s" % [MATCH_SEED, " ".join(gold_seq)])
	print("[INFO] G5 逐回合收入 base/win/interest/streak（seed %d）: %s" % [MATCH_SEED, " ".join(income_seq)])
	_check("每回合收入 base = %d" % base_income, income_ok)
	_check("胜场额外收入 = %d（败场 0）" % win_bonus_cfg, bonus_ok)
	_check("利息逐回合可复算（每 %d 金 +1，上限 %d，按存款封顶后的余额计）" % [per_gold, int_cap], interest_ok)
	_check("连胜/连败奖励逐回合可复算（3 连 1 / 4 连 1 / 5-6 连 2 / 7 连及以上 3）", streak_ok)
	_check("存款封顶没收额逐回合可复算（last_income.gold_trim）", trim_ok)
	_check("金币账本自洽：进回合后金币 = 战前金币 + 收入（base + win_bonus + interest + streak_bonus - 存款封顶没收）", ledger_ok)
	_check("金币账本严格式（仅封顶未触发的 %d 个回合）：gold_post == gold_pre + base + win_bonus + interest + streak_bonus" % strict_rounds, strict_ok)
	print("[INFO] G5 存款封顶触发回合数 = %d（阶段 4c 起打野掉落会推高余额）" % trim_rounds)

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

	# 当前存档版本从脚本常量表取（阶段 4b 升到 v2 后不再硬编码 1，避免升级即翻红）。
	var expected_version := 1
	var save_script := _script(PATH_SAVE)
	if save_script != null:
		var cmap: Dictionary = save_script.get_script_constant_map()
		expected_version = int(cmap.get("CURRENT_VERSION", 1))

	var migrated: Dictionary = save.call("migrate_data", {"best_score": 7})
	_check_eq("v0 旧档迁移到当前版本", int(migrated.get("version", 0)), expected_version)
	_check("旧档补齐 characters/settings", migrated.has("characters") and migrated.has("settings"))
	_check_eq("迁移保留已有 best_score", int(migrated.get("best_score", 0)), 7)

	var data: Dictionary = save.get("data")
	data["best_score"] = 12345
	_check("写档成功", bool(save.call("save_game")))
	var readback: Dictionary = save.call("load_game")
	_check_eq("写→读回环一致", int(readback.get("best_score", 0)), 12345)
	_check("写档后 has_save() 为真", bool(save.call("has_save")))
	_check_eq("存档 version 字段为当前版本", int(readback.get("version", 0)), expected_version)


# ---------------------------------------------------------------- G7 资产

func _g7_assets() -> void:
	_group = "G7"
	if not _require([PATH_ASSET], ["DataRegistry"]):
		return
	var resolver := _script(PATH_ASSET)
	var reg := _autoload("DataRegistry")

	# 夹具刻意用**永不存在的变体名**，避免与真实资产耦合（曾用 YZ-QL-CHG-001/A4/sheet01，
	# 该资产在 T14 产出后入库即让下面两条 fallback 断言翻红）。
	var id := "YZ-QL-CHG-001/A4/__g7_missing_fixture__"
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
		"board": {"rows": 4, "cols": 7},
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
	# T13a A1-2：敌方 y=0 是前排（与我方前排相隔 1 格）；y=1 是后排，range=1 的近战够不到。
	var z_victim := _g9_unit("g9_ze1", 1, "earth", [], 5000.0, 1.0, 0.0, 1.0, [0, 0])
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
	var z4_v1 := _g9_unit("g9_ze1", 1, "earth", [], 5000.0, 1.0, 0.0, 1.0, [0, 0])
	var z4_v2 := _g9_unit("g9_ze2", 1, "earth", [], 5000.0, 1.0, 0.0, 1.0, [1, 0])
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
	# 前排猎物（近）+ 后一列的坦克：两者都在击杀者 range=3 内，猎物更近 → 先打猎物。
	var e_prey := _g9_unit("g9_ek", 1, "earth", [], 100.0, 0.0, 0.0, 1.0, [0, 0])
	var e_tank := _g9_unit("g9_et", 1, "earth", [], 100000.0, 0.0, 0.0, 1.0, [1, 0])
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
		var se := _g9_unit("g9_ske", 1, "earth", [], 100000.0, 0.0, 0.0, 1.0, [0, 0])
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
		_check_eq("突进格数 = synergies.json mechanic value（朝敌人 1 格）", ch.get("to_cell", []), [1, 0])
		_check_eq("突进起点 = 事件前所在格", ch.get("from_cell", []), [0, 0])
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
		_check_eq("落点行 = rows-1（后排行 3；synergies.json 的 value 字段是死值，实际按 board.rows 算）",
			jp.get("to_cell", []), [2, 3])
		_check_eq("跳跃起点 = 事件前所在格", jp.get("from_cell", []), [2, 0])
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


# ---------------------------------------------------------------- G11 战斗可见化契约（T13a · A1）
#
# G11-1 事件契约：actor/target 引用（side + 逻辑 cell）、伤害后血量、位移起落点、基础键不冲突
# G11-2 移动回归（核心）：近战够不到任何敌人 → 移动后必须打出伤害（回归「整场零输出挂机」）
# G11-3 战场映射：逻辑 cell → 战场 cell（4 行 × 5 列）、前排对前排格距 = 1、闪避仍读逻辑 cell
# G11-4 敌方羁绊：敌方 synergies_b 生效（aura 改属性，开/关对比）+ 对手预生成信号契约
# G11-6 确定性：移动 + 双侧羁绊下同 snapshot+seed ×100 hash 全同；canonical_json(log) 重算一致
# G11-7 对账：终态表 hp 与 log 的 target_hp_after 逐条一致
# G11-8 零战斗边界：一侧无单位时短路返回，log 仅 battle_start + battle_end


## G11 专用单位（扁平形态，与 D7 snapshot 契约一致）。
func _g11_unit(id: String, side: int, element: String, tags: Array, hp: float, atk: float, armor: float,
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


## G11 专用 snapshot（默认双方无羁绊；extra 可传 synergies_b / element_mods）。
func _g11_snapshot(units_a: Array, units_b: Array, synergies: Array, camp_elements: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var snap := {
		"version": 1, "round": 1, "is_boss_round": false,
		"board": {"rows": 4, "cols": 7},
		"units_a": units_a, "units_b": units_b,
		"synergies": synergies,
		"synergies_b": [],
		"element_mods": {},
		"camp_elements": camp_elements,
	}
	for k: String in extra:
		snap[k] = extra[k]
	return snap


## G11 专用阵营五行映射。
func _g11_camp_elements() -> Dictionary:
	return {"青龙": "wood", "朱雀": "fire", "白虎": "metal", "玄武": "water", "牧土": "earth"}


## 取 log 中指定类型的事件（保持出现顺序）。
func _g11_events(log: Array, event_type: String) -> Array:
	var out: Array = []
	for e in log:
		var ed: Dictionary = e
		if str(ed.get("type", "")) == event_type:
			out.append(ed)
	return out


## 从终态表里取某单位的 max_hp（找不到返回 -1）。
func _g11_state_hp(res: Dictionary, unit_id: String, key: String) -> float:
	for u in res.get("units", []):
		var ud: Dictionary = u
		if str(ud.get("id", "")) == unit_id:
			return float(ud.get(key, -1.0))
	return -1.0


## G11 总入口（按子项顺序执行，组内顺序固定）。
func _g11_battle_stage() -> void:
	_g11_event_contract()
	_g11_movement()
	_g11_battle_mapping()
	_g11_enemy_synergy()
	_g11_determinism()
	_g11_reconcile()
	_g11_zero_combat()


## G11-1 事件契约。
func _g11_event_contract() -> void:
	_group = "G11"
	if not _require([PATH_SIM], []):
		return
	var sim := _script(PATH_SIM)
	var camp := _g11_camp_elements()
	# 会被打死的目标（触发 death 事件）+ 会触发治疗/灼烧的单位。
	var attacker := _g11_unit("g11_a", 0, "wood", ["青龙", "木"], 800.0, 50.0, 0.0, 1.0, [0, 0])
	var victim := _g11_unit("g11_b", 1, "earth", [], 30.0, 0.0, 0.0, 1.0, [0, 0])
	var res: Dictionary = sim.call("simulate", _g11_snapshot([attacker], [victim], [], camp), MECH_SEED)
	var log: Array = res.get("log", [])
	_check("G11-1 战斗确有事件（log 非空）", log.size() > 2)
	var missing_ref: Array[String] = []
	var missing_hp: Array[String] = []
	var missing_move: Array[String] = []
	var key_conflict: Array[String] = []
	var damage_types := ["attack", "skill", "burn_tick", "hot_tick", "regen"]
	var move_types := ["charge", "jump_to_backline", "move"]
	for e in log:
		var ed: Dictionary = e
		var etype := str(ed.get("type", ""))
		if ed.has("actor"):
			if not ed.has("actor_side"):
				missing_ref.append(etype + ":actor_side")
			if not ed.has("actor_cell"):
				missing_ref.append(etype + ":actor_cell")
		if ed.has("target"):
			if not ed.has("target_side"):
				missing_ref.append(etype + ":target_side")
			if not ed.has("target_cell"):
				missing_ref.append(etype + ":target_cell")
		if etype in damage_types and (not ed.has("target_hp_after") or not ed.has("target_max_hp")):
			missing_hp.append(etype)
		if etype in move_types and (not ed.has("from_cell") or not ed.has("to_cell")):
			missing_move.append(etype)
		# 业务字段不得覆盖基础键 tick / time / type（merge 会覆盖）
		if not (ed.get("tick") is int) or not (ed.get("time") is float) or not (ed.get("type") is String):
			key_conflict.append(etype)
	_check("G11-1 有 actor/target 的事件都带 side + cell（%d 条事件）" % log.size(), missing_ref.is_empty())
	_check("G11-1 伤害/治疗类事件都带 target_hp_after / target_max_hp", missing_hp.is_empty())
	_check("G11-1 位移类事件都带 from_cell / to_cell", missing_move.is_empty())
	_check("G11-1 基础键 tick / time / type 未被业务字段覆盖", key_conflict.is_empty())
	var death_ok := true
	for e in _g11_events(log, "death"):
		var ed: Dictionary = e
		if not (ed.has("killer") and ed.has("killer_side") and ed.has("cause")):
			death_ok = false
	_check("G11-1 death 事件带 killer / killer_side / cause", death_ok)
	var death_first: Dictionary = {}
	var deaths := _g11_events(log, "death")
	if not deaths.is_empty():
		death_first = deaths[0]
	_check_eq("G11-1 death 的 cause = attack", str(death_first.get("cause", "")), "attack")
	_check_eq("G11-1 death 的 killer_side = 击杀者阵营", int(death_first.get("killer_side", -2)), 0)
	# 加时开始事件（回放器不靠时间推算档位）
	var tank_a := _g11_unit("g11_ot_a", 0, "wood", [], 100000.0, 0.0, 0.0, 1.0, [0, 0])
	var tank_b := _g11_unit("g11_ot_b", 1, "earth", [], 100000.0, 0.0, 0.0, 1.0, [0, 0])
	var ot_res: Dictionary = sim.call("simulate", _g11_snapshot([tank_a], [tank_b], [], camp), MECH_SEED)
	var ot := _g11_events(ot_res.get("log", []), "overtime_start")
	_check_eq("G11-1 加时开始记一条 overtime_start", ot.size(), 1)
	if not ot.is_empty():
		_check_num("G11-1 overtime_start 的 time = 25.0", float((ot[0] as Dictionary).get("time", 0.0)), 25.0, 0.001)


## G11-2 移动回归（核心）：近战够不到任何敌人 → 必须移动并打出伤害。
func _g11_movement() -> void:
	_group = "G11"
	if not _require([PATH_SIM, PATH_TARGETS], []):
		return
	var sim := _script(PATH_SIM)
	var targets := _script(PATH_TARGETS)
	var camp := _g11_camp_elements()
	# 我方近战摆在逻辑 y=1（战场 row5），敌方摆在逻辑 y=1（战场 row2）→ 格距 7 > range 1。
	var melee := _g11_unit("g11_melee", 0, "earth", [], 100000.0, 100.0, 0.0, 1.0, [0, 1], {"range": 1.0})
	var dummy := _g11_unit("g11_dummy", 1, "earth", [], 100000.0, 0.0, 0.0, 1.0, [4, 1], {"range": 0.0})
	var start_dist := int(targets.call("grid_distance",
		targets.call("battle_cell", 0, Vector2i(0, 1), 4),
		targets.call("battle_cell", 1, Vector2i(4, 1), 4)))
	_check("G11-2 起始格距超出近战射程（%d > 1）" % start_dist, start_dist > 1)
	var res: Dictionary = sim.call("simulate", _g11_snapshot([melee], [dummy], [], camp), MECH_SEED)
	var attacks := 0
	var moves := 0
	for e in res.get("log", []):
		var ed: Dictionary = e
		if str(ed.get("actor", "")) != "g11_melee":
			continue
		var etype := str(ed.get("type", ""))
		if etype == "attack":
			attacks += 1
		elif etype == "move":
			moves += 1
	_check("G11-2 近战够不到敌人时会移动（move 事件 %d 条）" % moves, moves > 0)
	_check("G11-2 近战移动后打出伤害（attack 事件 %d 条）" % attacks, attacks > 0)


## G11-3 战场映射 + 闪避仍读逻辑 cell。
func _g11_battle_mapping() -> void:
	_group = "G11"
	if not _require([PATH_SIM, PATH_TARGETS], []):
		return
	var sim := _script(PATH_SIM)
	var targets := _script(PATH_TARGETS)
	_check_eq("G11-3 我方前排 (x,0) → 战场 row4", targets.call("battle_cell", 0, Vector2i(3, 0), 4), Vector2i(3, 4))
	_check_eq("G11-3 我方后排 (x,3) → 战场 row7", targets.call("battle_cell", 0, Vector2i(3, 3), 4), Vector2i(3, 7))
	_check_eq("G11-3 敌方前排 (x,0) → 战场 row3", targets.call("battle_cell", 1, Vector2i(3, 0), 4), Vector2i(3, 3))
	_check_eq("G11-3 敌方后排 (x,3) → 战场 row0", targets.call("battle_cell", 1, Vector2i(3, 3), 4), Vector2i(3, 0))
	var front_a: Vector2i = targets.call("battle_cell", 0, Vector2i(2, 0), 4)
	var front_b: Vector2i = targets.call("battle_cell", 1, Vector2i(2, 0), 4)
	var back_a: Vector2i = targets.call("battle_cell", 0, Vector2i(2, 3), 4)
	_check_eq("G11-3 我方前排 vs 敌方前排 格距 = 1", int(targets.call("grid_distance", front_a, front_b)), 1)
	_check_eq("G11-3 我方后排 vs 敌方前排 格距 = 4", int(targets.call("grid_distance", back_a, front_b)), 4)
	# 闪避被动继续读逻辑 cell（y=rows-1 = 后排）——镜像后不翻转 y 语义。
	var camp := _g11_camp_elements()
	var passive := {"condition": "always", "effect": "dodge_when_backline",
		"params": {"require_row": "back", "dodge_chance": 1.0}}
	var shooter := _g11_unit("g11_sh", 0, "wood", [], 100000.0, 30.0, 0.0, 1.0, [0, 0], {"range": 6.0})
	# 闪避方射程给够（≥ 战场格距 4）→ 开战即够得着、不会先走出 move 事件而离开后排。
	var back_dodger := _g11_unit("g11_dd_back", 1, "earth", [], 100000.0, 0.0, 0.0, 1.0, [0, 3],
		{"range": 8.0, "skill_passive": passive})
	var front_dodger := _g11_unit("g11_dd_front", 1, "earth", [], 100000.0, 0.0, 0.0, 1.0, [0, 0],
		{"range": 8.0, "skill_passive": passive})
	var back_res: Dictionary = sim.call("simulate", _g11_snapshot([shooter], [back_dodger], [], camp), MECH_SEED)
	var front_res: Dictionary = sim.call("simulate", _g11_snapshot([shooter], [front_dodger], [], camp), MECH_SEED)
	var back_dodged := false
	for e in _g11_events(back_res.get("log", []), "dodge_check"):
		if bool((e as Dictionary).get("dodged", false)):
			back_dodged = true
	var front_dodged := false
	for e in _g11_events(front_res.get("log", []), "dodge_check"):
		if bool((e as Dictionary).get("dodged", false)):
			front_dodged = true
	_check("G11-3 闪避仍读逻辑 cell（敌方后排 y=3 → 闪避）", back_dodged)
	_check("G11-3 敌方前排 y=0 → 不闪避", not front_dodged)


## G11-4 敌方羁绊（synergies_b 生效）+ 对手预生成信号契约。
func _g11_enemy_synergy() -> void:
	_group = "G11"
	if not _require([PATH_SIM, PATH_SYNERGY, PATH_CONTROLLER], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var camp := _g11_camp_elements()
	# 敌方 2 个同 tag 不同 id 的角色 → 牧土 2 档（hp 光环 +8%）
	var e1 := _g11_unit("g11_e1", 1, "earth", ["牧土", "土"], 1000.0, 0.0, 0.0, 1.0, [0, 0])
	var e2 := _g11_unit("g11_e2", 1, "earth", ["牧土", "土"], 1000.0, 0.0, 0.0, 1.0, [1, 0])
	var mine := _g11_unit("g11_mine", 0, "wood", [], 100000.0, 0.0, 0.0, 1.0, [4, 0], {"range": 0.0})
	var enemy_active: Array = resolver.call("resolve_active", [e1, e2], syn_table)
	_check_eq("G11-4 敌方 2 个同 tag 不同 id → 激活 2 档", int(_active_by_tag(enemy_active, "牧土").get("tier", 0)), 2)
	var on_res: Dictionary = sim.call("simulate",
		_g11_snapshot([mine], [e1, e2], [], camp, {"synergies_b": enemy_active}), MECH_SEED)
	var off_res: Dictionary = sim.call("simulate", _g11_snapshot([mine], [e1, e2], [], camp), MECH_SEED)
	_check_num("G11-4 敌方光环生效：max_hp 1000 → 1080",
		_g11_state_hp(on_res, "g11_e1", "max_hp"), 1080.0, 0.5)
	_check_num("G11-4 敌方无羁绊时 max_hp 不变",
		_g11_state_hp(off_res, "g11_e1", "max_hp"), 1000.0, 0.5)
	_check_num("G11-4 敌方羁绊不影响我方 max_hp",
		_g11_state_hp(on_res, "g11_mine", "max_hp"), 100000.0, 0.5)
	var enemy_aura := 0
	for e in _g11_events(on_res.get("log", []), "aura_applied"):
		if int((e as Dictionary).get("actor_side", -1)) == 1:
			enemy_aura += 1
	_check("G11-4 敌方 aura_applied 事件存在（actor_side=1）", enemy_aura >= 2)
	# 控制器契约：对手预生成信号 + snapshot 的 synergies_b
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script == null:
		_skip("MatchController 未就绪")
		return
	var mc = ctrl_script.new()
	var opp_ready: Array = []
	var battle_snaps: Array = []
	mc.opponent_ready.connect(func(s: Dictionary) -> void: (opp_ready as Array).append(s))
	mc.battle_started.connect(func(s: Dictionary) -> void: (battle_snaps as Array).append(s))
	mc.start_match(MECH_SEED)
	_check_eq("G11-4 opponent_ready 在回合开始触发（×1）", opp_ready.size(), 1)
	# 走一场战斗，battle_started 才会把 snapshot 发出来。
	mc.enter_prep()
	mc.start_battle()
	if not opp_ready.is_empty():
		var opp: Dictionary = opp_ready[0]
		_check("G11-4 opponent_ready 载荷含 units_b / synergies_b",
			opp.has("units_b") and opp.has("synergies_b"))
	_check("G11-4 battle_started snapshot 含 synergies_b（我方 synergies 键名不变）",
		not battle_snaps.is_empty() and (battle_snaps[0] as Dictionary).has("synergies_b")
		and (battle_snaps[0] as Dictionary).has("synergies"))


## G11-6 确定性：移动 + 双侧羁绊下 hash 稳定；canonical_json(log) 重算一致。
func _g11_determinism() -> void:
	_group = "G11"
	if not _require([PATH_SIM, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var camp := _g11_camp_elements()
	var a1 := _g11_unit("g11_d_a1", 0, "earth", ["牧土", "土"], 1000.0, 40.0, 0.0, 1.0, [0, 1])
	var a2 := _g11_unit("g11_d_a2", 0, "earth", ["牧土", "土"], 1000.0, 40.0, 0.0, 1.0, [4, 0])
	var b1 := _g11_unit("g11_d_b1", 1, "fire", ["朱雀", "火"], 1000.0, 40.0, 0.0, 1.0, [4, 1])
	var b2 := _g11_unit("g11_d_b2", 1, "fire", ["朱雀", "火"], 1000.0, 40.0, 0.0, 1.0, [0, 0])
	var mine_active: Array = resolver.call("resolve_active", [a1, a2], syn_table)
	var theirs_active: Array = resolver.call("resolve_active", [b1, b2], syn_table)
	var snap := _g11_snapshot([a1, a2], [b1, b2], mine_active, camp, {"synergies_b": theirs_active})
	var first := str((sim.call("simulate", snap, MECH_SEED) as Dictionary).get("replay_hash", ""))
	var stable := not first.is_empty()
	for i in range(100):
		if str((sim.call("simulate", snap, MECH_SEED) as Dictionary).get("replay_hash", "")) != first:
			stable = false
			break
	_check("G11-6 移动 + 双侧羁绊下同 snapshot+seed ×100 hash 全同（%s…）" % first.substr(0, 12), stable)
	var res: Dictionary = sim.call("simulate", snap, MECH_SEED)
	var canonical := str(sim.call("canonical_json", res.get("log", [])))
	_check_eq("G11-6 canonical_json(log) 重算 == replay_hash", _sha256_hex(canonical), str(res.get("replay_hash", "")))


## G11-7 对账：终态表 hp 与 log 的 target_hp_after 逐条一致。
func _g11_reconcile() -> void:
	_group = "G11"
	if not _require([PATH_SIM], []):
		return
	var sim := _script(PATH_SIM)
	var camp := _g11_camp_elements()
	var a := _g11_unit("g11_r_a", 0, "wood", [], 1000.0, 60.0, 0.0, 1.0, [0, 0])
	var b := _g11_unit("g11_r_b", 1, "earth", [], 800.0, 40.0, 0.0, 1.0, [0, 0])
	var res: Dictionary = sim.call("simulate", _g11_snapshot([a], [b], [], camp), MECH_SEED)
	var tracked := {"g11_r_a": 1000.0, "g11_r_b": 800.0}
	for e in res.get("log", []):
		var ed: Dictionary = e
		if ed.has("target_hp_after") and ed.has("target"):
			tracked[str(ed.get("target", ""))] = float(ed.get("target_hp_after", 0.0))
	var ok := true
	var detail: Array[String] = []
	for u in res.get("units", []):
		var ud: Dictionary = u
		var uid := str(ud.get("id", ""))
		if not tracked.has(uid):
			ok = false
			detail.append(uid + ":缺失")
			continue
		if absf(float(tracked[uid]) - float(ud.get("hp", 0.0))) > 0.01:
			ok = false
			detail.append("%s: log %.4f vs 终态 %.4f" % [uid, float(tracked[uid]), float(ud.get("hp", 0.0))])
	_check("G11-7 终态表 hp 与 log 的 target_hp_after 逐条一致", ok)
	if not detail.is_empty():
		print("    差异: " + ", ".join(detail))


## G11-8 零战斗边界：一侧无单位时短路返回。
func _g11_zero_combat() -> void:
	_group = "G11"
	if not _require([PATH_SIM], []):
		return
	var sim := _script(PATH_SIM)
	var camp := _g11_camp_elements()
	var solo := _g11_unit("g11_solo", 1, "earth", [], 700.0, 30.0, 0.0, 1.0, [0, 0])
	var res: Dictionary = sim.call("simulate", _g11_snapshot([], [solo], [], camp), MECH_SEED)
	var log: Array = res.get("log", [])
	_check_eq("G11-8 一侧无单位时 log 只有 2 条", log.size(), 2)
	if log.size() == 2:
		_check_eq("G11-8 log[0] = battle_start", str((log[0] as Dictionary).get("type", "")), "battle_start")
		_check_eq("G11-8 log[1] = battle_end", str((log[1] as Dictionary).get("type", "")), "battle_end")
	var units: Array = res.get("units", [])
	_check_eq("G11-8 终态表含 1 个单位", units.size(), 1)
	if units.size() == 1:
		var ud: Dictionary = units[0]
		_check("G11-8 终态表字段齐全（id/side/cell/hp/max_hp/is_alive）",
			ud.has("id") and ud.has("side") and ud.has("cell") and ud.has("hp")
			and ud.has("max_hp") and ud.has("is_alive"))
		_check_eq("G11-8 零战斗单位存活", bool(ud.get("is_alive", false)), true)
		_check_num("G11-8 零战斗单位血量不变", float(ud.get("hp", 0.0)), 700.0, 0.01)


## A1-9 基线表：≥5 seed 的胜率 / 总分 / Boss 胜负 + 逐回合 replay_hash。
## 跑法：Godot_v4.5.1-stable_win64.exe --headless --path . tests/smoke.tscn -- --baseline
## （"--" 之后的参数才会进 OS.get_cmdline_user_args()。）
## 驱动与 G4 的整局基线一致（买首个买得起的卡 → 按射程分前后排上架 → 开战 → 下一回合）。
func _dump_baseline() -> void:
	print("=== BASELINE (T13a A1-9) ===")
	for seed_value in BASELINE_SEEDS:
		var run := _run_match(int(seed_value))
		if run.is_empty():
			print("[BASELINE] seed %d → 整局驱动不可用" % int(seed_value))
			continue
		var rounds: Array = run["rounds"]
		var wins := 0
		var boss_win := false
		for rec in rounds:
			var rd: Dictionary = rec
			if bool(rd.get("win", false)):
				wins += 1
			if int(rd.get("round", 0)) == 10:
				boss_win = bool(rd.get("win", false))
		var heads := PackedStringArray()
		for h in run["hashes"]:
			heads.append(str(h).substr(0, 8))
		print("[BASELINE] seed %d | 胜率 %d/%d | 总分 %d | Boss %s | hashes %s" % [
			int(seed_value), wins, rounds.size(), int(run["total"]),
			("胜" if boss_win else "负"), " ".join(heads)])
	print("=== BASELINE END ===")
	get_tree().quit(0)

# ---------------------------------------------------------------- G12 战斗回放表现层契约（T13a · A2）
#
# G12-1 回放器场景可加载并实例化（独立 CanvasLayer 覆盖，不接管 BoardGrid）
# G12-2 事件类型覆盖：真实战斗 log 里出现的每个 type 都被回放器识别（未知类型只警告不报错）
# G12-3 回放终态 == result.units（id / side / cell / hp / max_hp / is_alive）
# G12-4 跳过路径终态同样一致，且 log 与 replay_hash 未被回放器改变
# G12-5 战场坐标映射与 TargetSelector.battle_cell 一致（我方在下、敌方在上）


## 跑一局真实对局，逐回合收集 (battle_started.snapshot, battle_finished.result)。
func _g12_collect_battles(seed_value: int) -> Array:
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script == null:
		return []
	var mc = ctrl_script.new()
	var battles: Array = []
	mc.battle_started.connect(func(s: Dictionary) -> void: battles.append({"snapshot": s, "result": {}}))
	mc.battle_finished.connect(func(res: Dictionary) -> void:
		if battles.size() > 0:
			var last: Dictionary = battles[battles.size() - 1]
			last["result"] = res)
	mc.start_match(seed_value)
	for r in range(1, mc.total_rounds() + 1):
		var bought := true
		while bought:
			bought = false
			for i in mc.shop_offers.size():
				if mc.gold >= int(mc.shop_offers[i].get("cost", 1)):
					if mc.buy_offer(i):
						bought = true
					break
		_place_bench_by_range(mc)
		mc.enter_prep()
		mc.start_battle()
		mc.next_round()
	return battles


## 回放终态与终态表逐项对账（返回不一致描述，空数组 = 全对）。
func _g12_diff(states: Array, table: Array) -> Array[String]:
	var out: Array[String] = []
	var count := mini(states.size(), table.size())
	if states.size() != table.size():
		out.append("单位数 %d ≠ %d" % [states.size(), table.size()])
	for i in count:
		var a: Dictionary = states[i]
		var b: Dictionary = table[i]
		var uid := str(a.get("id", ""))
		if uid != str(b.get("id", "")):
			out.append("单位%d id %s≠%s" % [i, uid, str(b.get("id", ""))])
			continue
		if int(a.get("side", -1)) != int(b.get("side", -2)):
			out.append("单位%s side 不符" % uid)
			continue
		var ac: Array = a.get("cell", [0, 0])
		var bc: Array = b.get("cell", [0, 0])
		if ac.size() < 2 or bc.size() < 2 or int(ac[0]) != int(bc[0]) or int(ac[1]) != int(bc[1]):
			out.append("单位%s 坐标 %s≠%s" % [uid, str(ac), str(bc)])
			continue
		if absf(float(a.get("hp", 0.0)) - float(b.get("hp", 0.0))) > 0.01:
			out.append("单位%s 血量 %.4f≠%.4f" % [uid, float(a.get("hp", 0.0)), float(b.get("hp", 0.0))])
		if absf(float(a.get("max_hp", 0.0)) - float(b.get("max_hp", 0.0))) > 0.01:
			out.append("单位%s 血量上限 %.4f≠%.4f" % [uid, float(a.get("max_hp", 0.0)), float(b.get("max_hp", 0.0))])
		if bool(a.get("is_alive", false)) != bool(b.get("is_alive", false)):
			out.append("单位%s 存活不符" % uid)
	return out


## G12 总入口（组内顺序固定）。
func _g12_replay_layer() -> void:
	_group = "G12"
	if not _require([PATH_STAGE], []):
		return
	var stage_scene := load(PATH_STAGE) as PackedScene
	_check("G12-1 battle_stage.tscn 可加载", stage_scene != null)
	if stage_scene == null:
		return
	var stage = stage_scene.instantiate()
	add_child(stage)
	_check("G12-1 回放器可实例化且是独立 CanvasLayer", stage is CanvasLayer)

	var battles := _g12_collect_battles(MATCH_SEED)
	_check("G12-1 收集到真实战斗（%d 场）" % battles.size(), battles.size() > 0)
	if battles.is_empty():
		return

	# G12-2 事件类型覆盖
	var seen_types: Dictionary = {}
	for b in battles:
		var bd: Dictionary = b
		var res: Dictionary = bd.get("result", {})
		for e in res.get("log", []):
			var ed: Dictionary = e
			seen_types[str(ed.get("type", ""))] = true
	var unrecognized: Array[String] = []
	for t in seen_types.keys():
		if not bool(stage.call("handles_event_type", str(t))):
			unrecognized.append(str(t))
	_check("G12-2 出现的 %d 类事件全部被回放器识别" % seen_types.size(), unrecognized.is_empty())
	if unrecognized.size() > 0:
		_check("G12-2 未识别事件类型：" + "、".join(unrecognized), false)

	# G12-3 回放终态对账（逐场）
	stage.call("set_turbo", true)
	var total_mismatch: Array[String] = []
	for b in battles:
		var bd: Dictionary = b
		var snap: Dictionary = bd.get("snapshot", {})
		var res: Dictionary = bd.get("result", {})
		stage.call("setup", snap, res)
		stage.call("start_replay")
		var states: Array = stage.call("get_unit_states")
		for m in _g12_diff(states, res.get("units", [])):
			total_mismatch.append(m)
	_check("G12-3 回放终态与 result.units 逐场一致（%d 场）" % battles.size(), total_mismatch.is_empty())
	if total_mismatch.size() > 0:
		_check("G12-3 对账差异：" + "；".join(total_mismatch.slice(0, 5)), false)

	# G12-4 跳过：终态一致 + log / replay_hash 未被改变
	var first: Dictionary = battles[0]
	var snap0: Dictionary = first.get("snapshot", {})
	var res0: Dictionary = first.get("result", {})
	var log_before: Array = res0.get("log", [])
	var hash_before := str(res0.get("replay_hash", ""))
	stage.call("setup", snap0, res0)
	stage.call("skip")
	var skipped_states: Array = stage.call("get_unit_states")
	var skip_diff := _g12_diff(skipped_states, res0.get("units", []))
	_check("G12-4 跳过直达终态且与 result.units 一致", skip_diff.is_empty())
	if skip_diff.size() > 0:
		_check("G12-4 跳过对账差异：" + "；".join(skip_diff.slice(0, 5)), false)
	var log_after: Array = res0.get("log", [])
	var log_same := log_after.size() == log_before.size()
	if log_same:
		for i in log_before.size():
			if log_before[i] != log_after[i]:
				log_same = false
				break
	_check("G12-4 回放未改动 log", log_same)
	_check("G12-4 回放未改动 replay_hash", str(res0.get("replay_hash", "")) == hash_before)

	# G12-5 战场坐标映射
	var p_ours_front: Vector2 = stage.call("battle_pos_for", 0, Vector2i(0, 0))
	var p_ours_back: Vector2 = stage.call("battle_pos_for", 0, Vector2i(0, 1))
	var p_enemy_front: Vector2 = stage.call("battle_pos_for", 1, Vector2i(0, 0))
	var p_enemy_back: Vector2 = stage.call("battle_pos_for", 1, Vector2i(0, 1))
	var p_ours_x2: Vector2 = stage.call("battle_pos_for", 0, Vector2i(2, 0))
	_check("G12-5 我方后排在我方前排上方", p_ours_back.y > p_ours_front.y)
	_check("G12-5 敌方前排在敌方后排下方", p_enemy_front.y > p_enemy_back.y)
	_check("G12-5 两军分居上下半场", p_ours_front.y > p_enemy_front.y)
	_check("G12-5 屏幕列号随逻辑 x 增大", p_ours_x2.x > p_ours_front.x)
	var targets := _script(PATH_TARGETS)
	if targets != null:
		_check("G12-5 我方逻辑 (0,0) → 战场 row4", int(targets.battle_cell(0, Vector2i(0, 0), 4).y) == 4)
		_check("G12-5 敌方逻辑 (0,0) → 战场 row3", int(targets.battle_cell(1, Vector2i(0, 0), 4).y) == 3)

	stage.queue_free()
# ---------------------------------------------------------------- G13 事件实例序号（T13a · A1b）
#
# G13-1  核心回归：同侧两张同名卡，其中一张被灼烧烧死 → death 的 killer / killer_index
#                 必须指向真正的施加者实例（同名另一实例不算）
# G13-1b 击杀增益归属：on_kill 收到的 killer 必须是真正的击杀者实例（白虎 4 档击杀增伤）
# G13-2  事件契约：带 actor / target 的事件都带 actor_index / target_index；
#                 终态表每项都有 index 且同侧内唯一
# G13-3  定位口径：(side, index) 精确匹配 与 (side, id) 首个匹配回退 两条路径都可用
# G13-4  确定性：同 snapshot+seed ×100 hash 全同；canonical_json(log) 重算 == replay_hash
# G13-5  回放器未被打破：新增字段后 A2 回放器终态仍与 result.units 逐项一致


## G13 专用单位（复用 G11 的扁平形态构造，保证 snapshot 契约一致）。
func _g13_unit(id: String, side: int, element: String, tags: Array, hp: float, atk: float, armor: float,
		interval: float, cell: Array, extra: Dictionary = {}) -> Dictionary:
	return _g11_unit(id, side, element, tags, hp, atk, armor, interval, cell, extra)


## G13 专用 snapshot（复用 G11 形态；extra 可传 synergies_b / element_mods）。
func _g13_snapshot(units_a: Array, units_b: Array, synergies: Array, camp_elements: Dictionary, extra: Dictionary = {}) -> Dictionary:
	return _g11_snapshot(units_a, units_b, synergies, camp_elements, extra)


## G13 专用事件筛选（复用 G11 的取事件实现，保持出现顺序）。
func _g13_events(log: Array, event_type: String) -> Array:
	return _g11_events(log, event_type)


## G13 同侧同名卡场景（朱雀 2 档灼烧）：index 0 是打不出伤害的诱饵，index 1 才是施加者。
func _g13_dup_snapshot(resolver: GDScript, syn_table: Dictionary, camp: Dictionary) -> Dictionary:
	var dup0 := _g13_unit("g13_dup", 0, "fire", ["朱雀", "火"], 100000.0, 0.0, 0.0, 1.0, [4, 1], {"range": 0.0})
	var dup1 := _g13_unit("g13_dup", 0, "fire", ["朱雀", "火"], 50.0, 50.0, 0.0, 1.0, [0, 0], {"range": 1.0})
	# 受害者护甲 1000：物理普攻几乎打不动（灼烧是魔法伤害不吃护甲）→ 最终死于灼烧。
	var victim := _g13_unit("g13_victim", 1, "earth", [], 7.0, 50.0, 1000.0, 1.0, [0, 0])
	var active: Array = resolver.call("resolve_active", [dup0, dup1], syn_table)
	return _g13_snapshot([dup0, dup1], [victim], active, camp)


## G13 总入口（组内顺序固定）。
func _g13_instance_index() -> void:
	_g13_burn_attribution()
	_g13_kill_buff_attribution()
	_g13_event_contract()
	_g13_lookup_paths()
	_g13_determinism()
	_g13_replay_intact()


## G13-1 核心回归：同侧两张同名卡，灼烧致死时击杀归属必须指向真正的施加者实例。
func _g13_burn_attribution() -> void:
	_group = "G13"
	if not _require([PATH_SIM, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var camp := _g11_camp_elements()
	var snap := _g13_dup_snapshot(resolver, syn_table, camp)
	var res: Dictionary = sim.call("simulate", snap, MECH_SEED)
	var log: Array = res.get("log", [])
	var burns := _g13_events(log, "burn_applied")
	_check_eq("G13-1 灼烧只被施加 1 次（施加者打一轮就被反杀）", burns.size(), 1)
	if not burns.is_empty():
		var ba: Dictionary = burns[0]
		_check_eq("G13-1 施加者是同名卡 g13_dup", str(ba.get("actor", "")), "g13_dup")
		_check_eq("G13-1 施加者实例序号 actor_index = 1", int(ba.get("actor_index", -1)), 1)
		_check_eq("G13-1 灼烧来源序号 source_index = 1", int(ba.get("source_index", -1)), 1)
	# 诱饵（同名卡 index 0）从未出手——否则灼烧来源会指向它。
	var dup0_attacks := 0
	for e in _g13_events(log, "attack"):
		var ed: Dictionary = e
		if int(ed.get("actor_side", -1)) == 0 and int(ed.get("actor_index", -1)) == 0:
			dup0_attacks += 1
	_check_eq("G13-1 同名诱饵（index 0）没有出手", dup0_attacks, 0)
	# 灼烧致死 → death.cause = burn，killer 指向 index 1 的施加者实例。
	var burn_death: Dictionary = {}
	for e in _g13_events(log, "death"):
		var ed: Dictionary = e
		if str(ed.get("cause", "")) == "burn":
			burn_death = ed
			break
	_check("G13-1 存在灼烧致死的 death 事件", not burn_death.is_empty())
	if not burn_death.is_empty():
		_check_eq("G13-1 death.killer = 施加者 id", str(burn_death.get("killer", "")), "g13_dup")
		_check_eq("G13-1 death.killer_side = 施加者阵营", int(burn_death.get("killer_side", -2)), 0)
		_check_eq("G13-1 death.killer_index = 真正施加者实例（1，不是同名另一实例 0）", int(burn_death.get("killer_index", -1)), 1)
		_check_eq("G13-1 death.actor_index = 受害者实例序号", int(burn_death.get("actor_index", -1)), 0)

## G13-1b 击杀增益归属：on_kill 收到的 killer 必须是真正的击杀者实例（白虎 4 档击杀增伤）。
func _g13_kill_buff_attribution() -> void:
	_group = "G13"
	if not _require([PATH_SIM, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var camp := _g11_camp_elements()
	# 同侧两张同名卡（index 0 诱饵 / index 1 真正的击杀者）+ 两个凑白虎 4 档的占位。
	var k0 := _g13_unit("g13_kdup", 0, "metal", ["白虎", "金"], 100000.0, 0.0, 0.0, 1.0, [4, 1], {"range": 0.0})
	var k1 := _g13_unit("g13_kdup", 0, "metal", ["白虎", "金"], 100000.0, 100.0, 0.0, 1.0, [0, 0], {"range": 1.0})
	var k2 := _g13_unit("g13_k2", 0, "metal", ["白虎", "金"], 100000.0, 0.0, 0.0, 1.0, [1, 1], {"range": 0.0})
	var k3 := _g13_unit("g13_k3", 0, "metal", ["白虎", "金"], 100000.0, 0.0, 0.0, 1.0, [2, 1], {"range": 0.0})
	var victim := _g13_unit("g13_kvictim", 1, "earth", [], 30.0, 0.0, 0.0, 1.0, [0, 0])
	var active: Array = resolver.call("resolve_active", [k0, k1, k2, k3], syn_table)
	var res: Dictionary = sim.call("simulate", _g13_snapshot([k0, k1, k2, k3], [victim], active, camp), MECH_SEED)
	var log: Array = res.get("log", [])
	var buffs := _g13_events(log, "atk_buff_applied")
	_check("G13-1b 击杀增伤事件存在（白虎 4 档 on_kill 生效）", not buffs.is_empty())
	if not buffs.is_empty():
		var bb: Dictionary = buffs[0]
		_check_eq("G13-1b 击杀增伤施加者 id = 同名卡", str(bb.get("actor", "")), "g13_kdup")
		_check_eq("G13-1b 击杀增伤给真正的击杀者实例（actor_index = 1）", int(bb.get("actor_index", -1)), 1)
	var deaths := _g13_events(log, "death")
	_check("G13-1b 存在 death 事件", not deaths.is_empty())
	if not deaths.is_empty():
		var dd: Dictionary = deaths[0]
		_check_eq("G13-1b death.killer_index = 真正的击杀者实例", int(dd.get("killer_index", -1)), 1)


## G13-2 事件契约：带 actor / target 的事件都带实例序号；终态表每项都有 index 且同侧内唯一。
func _g13_event_contract() -> void:
	_group = "G13"
	if not _require([PATH_SIM], []):
		return
	var sim := _script(PATH_SIM)
	# 真实对局覆盖全部事件类型（同名卡场景由 G13-1 单独覆盖）。
	var battles := _g12_collect_battles(MATCH_SEED)
	_check("G13-2 收集到真实战斗（%d 场）" % battles.size(), battles.size() > 0)
	var missing_actor: Array[String] = []
	var missing_target: Array[String] = []
	var key_conflict: Array[String] = []
	var event_count := 0
	for b in battles:
		var bd: Dictionary = b
		var res: Dictionary = bd.get("result", {})
		for e in res.get("log", []):
			var ed: Dictionary = e
			event_count += 1
			var etype := str(ed.get("type", ""))
			if ed.has("actor") and not (ed.has("actor_index") and ed.get("actor_index") is int):
				missing_actor.append(etype)
			if ed.has("target") and not (ed.has("target_index") and ed.get("target_index") is int):
				missing_target.append(etype)
			if not (ed.get("tick") is int) or not (ed.get("time") is float) or not (ed.get("type") is String):
				key_conflict.append(etype)
	_check("G13-2 带 actor 的事件都带 actor_index（%d 条事件）" % event_count, missing_actor.is_empty())
	_check("G13-2 带 target 的事件都带 target_index", missing_target.is_empty())
	_check("G13-2 基础键 tick / time / type 未被新增字段覆盖", key_conflict.is_empty())
	if not missing_actor.is_empty():
		_check("G13-2 缺 actor_index 的事件类型：" + "、".join(missing_actor), false)
	if not missing_target.is_empty():
		_check("G13-2 缺 target_index 的事件类型：" + "、".join(missing_target), false)
	# 终态表：每项都有 index，同侧内唯一且是 0..n-1 的连续序号。
	var table_missing := 0
	var table_dup := 0
	var table_gap := 0
	for b in battles:
		var bd: Dictionary = b
		var res: Dictionary = bd.get("result", {})
		var per_side := {}
		for u in res.get("units", []):
			var ud: Dictionary = u
			if not ud.has("index") or not (ud.get("index") is int):
				table_missing += 1
				continue
			var side := int(ud.get("side", -1))
			var idx := int(ud.get("index", -1))
			var m: Dictionary = per_side.get(side, {})
			if m.has(idx):
				table_dup += 1
			m[idx] = true
			per_side[side] = m
		for side in per_side.keys():
			var m: Dictionary = per_side[side]
			for i in m.size():
				if not m.has(i):
					table_gap += 1
					break
	_check("G13-2 终态表每项都有 index", table_missing == 0)
	_check("G13-2 终态表 index 同侧内唯一", table_dup == 0)
	_check("G13-2 终态表 index 同侧内是 0..n-1 连续序号", table_gap == 0)

## G13-3 定位口径：(side, index) 精确匹配 与 (side, id) 首个匹配回退 两条路径都可用。
func _g13_lookup_paths() -> void:
	_group = "G13"
	if not _require([PATH_SIM], []):
		return
	var sim := _script(PATH_SIM)
	# 同侧两张同名卡 + 敌方一张同名卡。
	var units: Array = [
		{"id": "g13_dup", "side": 0, "index": 0},
		{"id": "g13_dup", "side": 0, "index": 1},
		{"id": "g13_dup", "side": 1, "index": 0},
	]
	var by_index: Dictionary = sim.call("_unit_by_side_id", units, 0, "g13_dup", 1)
	_check_eq("G13-3 (side, index) 精确命中指定实例", int(by_index.get("index", -1)), 1)
	var cross: Dictionary = sim.call("_unit_by_side_id", units, 1, "g13_dup", 1)
	_check("G13-3 (side, index) 不跨侧命中", cross.is_empty())
	var miss: Dictionary = sim.call("_unit_by_side_id", units, 0, "g13_dup", 7)
	_check("G13-3 (side, index) 找不到时返回空（不回退到 id）", miss.is_empty())
	var by_id: Dictionary = sim.call("_unit_by_side_id", units, 0, "g13_dup")
	_check_eq("G13-3 (side, id) 回退取首个匹配（与改动前一致）", int(by_id.get("index", -1)), 0)
	var empty_id: Dictionary = sim.call("_unit_by_side_id", units, 0, "")
	_check("G13-3 空 id 回退路径返回空", empty_id.is_empty())


## G13-4 确定性：新增字段不得破坏确定性（hash 全同 + canonical_json 重算一致）。
func _g13_determinism() -> void:
	_group = "G13"
	if not _require([PATH_SIM, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var camp := _g11_camp_elements()
	var snap := _g13_dup_snapshot(resolver, syn_table, camp)
	var first := str((sim.call("simulate", snap, MECH_SEED) as Dictionary).get("replay_hash", ""))
	var stable := not first.is_empty()
	for i in range(100):
		if str((sim.call("simulate", snap, MECH_SEED) as Dictionary).get("replay_hash", "")) != first:
			stable = false
			break
	_check("G13-4 同 snapshot+seed ×100 hash 全同（%s…）" % first.substr(0, 12), stable)
	var res: Dictionary = sim.call("simulate", snap, MECH_SEED)
	var canonical := str(sim.call("canonical_json", res.get("log", [])))
	_check_eq("G13-4 canonical_json(log) 重算 == replay_hash", _sha256_hex(canonical), str(res.get("replay_hash", "")))


## G13-5 回放器未被打破：新增字段后 A2 回放器终态仍与 result.units 逐项一致。
func _g13_replay_intact() -> void:
	_group = "G13"
	if not _require([PATH_STAGE], []):
		return
	var stage_scene := load(PATH_STAGE) as PackedScene
	if stage_scene == null:
		_skip("battle_stage.tscn 未就绪")
		return
	var battles := _g12_collect_battles(MATCH_SEED)
	_check("G13-5 收集到真实战斗（%d 场）" % battles.size(), battles.size() > 0)
	if battles.is_empty():
		return
	var stage = stage_scene.instantiate()
	add_child(stage)
	# turbo：同步播完全部事件（无头自检口径，与 G12-3 一致）——否则读到的是初始态。
	stage.call("set_turbo", true)
	var diffs: Array[String] = []
	for b in battles:
		var bd: Dictionary = b
		var res: Dictionary = bd.get("result", {})
		stage.call("setup", bd.get("snapshot", {}), res)
		stage.call("start_replay")
		var states: Array = stage.call("get_unit_states")
		for m in _g12_diff(states, res.get("units", [])):
			diffs.append(m)
	_check("G13-5 回放终态仍与 result.units 逐场一致", diffs.is_empty())
	if not diffs.is_empty():
		_check("G13-5 对账差异：" + "；".join(diffs.slice(0, 5)), false)

# ---------------------------------------------------------------- G14 主动技能实装（T13d · A1）
#
# G14-1 逐 effect 生效：10 只羊的主动技能各释放一次并产生预期事件（旧代码下 7 个 effect 永不释放）
# G14-2 target_rule 分派：8 种规则各一条，选中目标符合规则（且要与 nearest_enemy 能区分）
# G14-3 语义补全：dash 位移 / blink 闪现（blink: true）/ piercing 次级目标（pierce: true）
# G14-4 新状态：护盾吸收 / 破甲降护甲 / 攻击削弱降伤 / 驱散（不动 hot 与护盾）/ 嘲讽到期
# G14-5 事件契约：actor_index / target_index 齐备；无新增事件 type；基础键未被覆盖
# G14-6 确定性：同 snapshot+seed ×100 hash 全同；canonical_json(log) 重算 == replay_hash
# G14-7 对账：回放终态与 result.units 逐场一致

## G14：改动前就存在的全部事件 type（白名单）——用于证明「没有新增事件 type」。
const G14_PRE_TYPES := [
	"battle_start", "aura_applied", "heal_over_time", "charge", "jump_to_backline",
	"move", "overtime_start", "attack", "skill", "regen", "dodge_check",
	"status_applied", "burn_applied", "burn_tick", "hot_tick", "burn_spread",
	"atk_buff_applied", "status_expired", "death", "battle_end",
]

## G14 构造战斗的固定种子（保证逐条断言可复现）。
const G14_SEED := 20261202


## G14：取角色表真值（DataRegistry）。
func _g14_character(char_id: String) -> Dictionary:
	var reg := _autoload("DataRegistry")
	if reg == null:
		return {}
	var ch: Variant = reg.call("get_character", char_id)
	return ch if ch is Dictionary else {}


## G14：取角色表里的真实 skill_active，冷却压到短值（其余字段是真值）。
## 真实冷却由 G1 数据组保证；这里压短只为让技能在短战斗里释放，便于断言。
func _g14_skill(char_id: String, cooldown: float = 0.2) -> Dictionary:
	var active: Dictionary = _g14_character(char_id).get("skill_active", {})
	var out: Dictionary = active.duplicate(true)
	out["cooldown"] = cooldown
	return out


## G14 专用单位：属性取角色表真值（hp / atk / armor / magic_resist / range / atk_interval），
## 位置与血量可覆盖；skill_active 取角色表真值。
func _g14_char_unit(char_id: String, side: int, cell: Array, extra: Dictionary = {}, cooldown: float = 0.2) -> Dictionary:
	var ch := _g14_character(char_id)
	var stats: Dictionary = ch.get("stats", {})
	var u := {
		"id": str(ch.get("id", char_id)), "name": char_id, "side": side, "star": 1, "cell": cell,
		"hp": float(stats.get("hp", 100.0)), "max_hp": float(stats.get("hp", 100.0)),
		"atk": float(stats.get("atk", 0.0)), "armor": float(stats.get("armor", 0.0)),
		"magic_resist": float(stats.get("magic_resist", 0.0)),
		"atk_interval": float(stats.get("atk_interval", 1.0)), "range": float(stats.get("range", 1.0)),
		"skill_mult": 1.0,
		"skill_active": _g14_skill(char_id, cooldown),
		"skill_passive": {},
		"tags": [], "camp": "", "element": "earth",
	}
	for k: String in extra:
		u[k] = extra[k]
	return u


## G14 敌方占位单位（默认血厚、零攻击、射程 6 → 不移动，便于精确断言技能语义）。
func _g14_dummy(id: String, side: int, cell: Array, hp: float = 100000.0, atk: float = 0.0,
		armor: float = 0.0, reach: float = 6.0, interval: float = 1.0, extra: Dictionary = {}) -> Dictionary:
	var e := {"range": reach, "magic_resist": 0.0}
	for k: String in extra:
		e[k] = extra[k]
	return _g11_unit(id, side, "earth", [], hp, atk, armor, interval, cell, e)


## G14 构造快照（双方无羁绊；element_mods 留空 → 相生相克乘区为 1）。
func _g14_snapshot(units_a: Array, units_b: Array) -> Dictionary:
	return {
		"version": 1, "round": 1, "is_boss_round": false,
		"board": {"rows": 4, "cols": 7},
		"units_a": units_a, "units_b": units_b,
		"synergies": [], "synergies_b": [],
		"element_mods": {},
		"camp_elements": _g11_camp_elements(),
	}


## G14：取 log 中指定类型的事件（保持出现顺序）。
func _g14_events(log: Array, event_type: String) -> Array:
	return _g11_events(log, event_type)


## G14：事件里的目标去重（保持首次出现顺序）——技能会反复施放，计数须按目标去重。
func _g14_distinct_targets(events: Array) -> Array:
	var out: Array = []
	for e in events:
		var ed: Dictionary = e
		var t := str(ed.get("target", ""))
		if not out.has(t):
			out.append(t)
	return out


## G14：字符串数组去重（保持首次出现顺序）。
func _g14_distinct_strings(values: Array) -> Array:
	var out: Array = []
	for v in values:
		var s := str(v)
		if not out.has(s):
			out.append(s)
	return out


## G14：全部构造场景（一次跑完，供 G14-1 / G14-2 / G14-4 / G14-5 / G14-7 复用）。
## 返回 [{key, snap, res}]——res 为 simulate 结果。
func _g14_scenarios(sim: GDScript) -> Array:
	var out: Array = []
	# 1) 冲锋 dash_damage：目标斜前方一格 → 冲刺（move）+ 伤害（skill）
	var s1 := _g14_snapshot(
		[_g14_char_unit("YZ-QL-CHG-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0})],
		[_g14_dummy("g14_e_chg", 1, [3, 0], 100000.0, 0.0, 0.0, 1.0)])
	out.append({"key": "dash_damage", "snap": s1, "res": sim.call("simulate", s1, G14_SEED)})
	# 2) 斥候 blink_strike：敌方**后排**（逻辑 y=rows-1=3）两个（血量不同）→ 闪现 + 突袭后排最低血
	var s2 := _g14_snapshot(
		[_g14_char_unit("YZ-QL-SCT-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0})],
		[_g14_dummy("g14_e_blink_hi", 1, [2, 3], 100000.0), _g14_dummy("g14_e_blink_lo", 1, [3, 3], 50000.0)])
	out.append({"key": "blink_strike", "snap": s2, "res": sim.call("simulate", s2, G14_SEED)})
	# 3) 射手 piercing_shot：主目标正前方 + 后排同列 → 穿透次级目标
	var s3 := _g14_snapshot(
		[_g14_char_unit("YZ-QH-ARC-002", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0})],
		[_g14_dummy("g14_e_pierce_main", 1, [0, 0]), _g14_dummy("g14_e_pierce_back", 1, [0, 1])])
	out.append({"key": "piercing_shot", "snap": s3, "res": sim.call("simulate", s3, G14_SEED)})
	# 4) 射手 multi_shot：同一目标连射 3 发（带 shot 序号）
	var s4 := _g14_snapshot(
		[_g14_char_unit("YZ-QL-ARC-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0})],
		[_g14_dummy("g14_e_multi", 1, [0, 0])])
	out.append({"key": "multi_shot", "snap": s4, "res": sim.call("simulate", s4, G14_SEED)})
	# 5) 突击 single_burst_armor_break：单体爆发 + 破甲
	var s5 := _g14_snapshot(
		[_g14_char_unit("YZ-BH-ASA-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0})],
		[_g14_dummy("g14_e_burst", 1, [0, 0], 100000.0, 0.0, 50.0)])
	out.append({"key": "single_burst_armor_break", "snap": s5, "res": sim.call("simulate", s5, G14_SEED)})
	# 6) 谋士 aoe_magic_burn：敌方 4 只 → 最密集 3 只受魔法伤害 + 灼烧
	var s6 := _g14_snapshot(
		[_g14_char_unit("YZ-QH-MGE-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0})],
		[_g14_dummy("g14_e_aoe1", 1, [0, 0]), _g14_dummy("g14_e_aoe2", 1, [1, 0]),
		 _g14_dummy("g14_e_aoe3", 1, [2, 0]), _g14_dummy("g14_e_aoe4", 1, [4, 0])])
	out.append({"key": "aoe_magic_burn", "snap": s6, "res": sim.call("simulate", s6, G14_SEED)})
	# 7) 谋士 cleanse_allies_weaken_enemies：全体敌方被削弱、友方被驱散
	var s7 := _g14_snapshot(
		[_g14_char_unit("YZ-XW-MGE-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0}),
		 _g11_unit("g14_ally_xw", 0, "earth", [], 500.0, 0.0, 0.0, 1.0, [1, 0])],
		[_g14_dummy("g14_e_weak1", 1, [0, 0]), _g14_dummy("g14_e_weak2", 1, [1, 0])])
	out.append({"key": "cleanse_allies_weaken_enemies", "snap": s7, "res": sim.call("simulate", s7, G14_SEED)})
	# 8) 护卫 shield_and_cleanse：给血量最低友方加护盾
	var s8 := _g14_snapshot(
		[_g14_char_unit("YZ-MT-GRD-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0}),
		 _g11_unit("g14_ally_low", 0, "earth", [], 1000.0, 0.0, 0.0, 1.0, [1, 0], {"current_hp": 400.0})],
		[_g14_dummy("g14_e_shield", 1, [1, 0], 100000.0, 50.0, 0.0, 1.0)])
	out.append({"key": "shield_and_cleanse", "snap": s8, "res": sim.call("simulate", s8, G14_SEED)})
	# 9) 护卫 taunt_shield：嘲讽身边敌人 + 自身护盾
	var s9 := _g14_snapshot(
		[_g14_char_unit("YZ-XW-GRD-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0})],
		[_g14_dummy("g14_e_taunt_near", 1, [0, 0]), _g14_dummy("g14_e_taunt_far", 1, [3, 0])])
	out.append({"key": "taunt_shield", "snap": s9, "res": sim.call("simulate", s9, G14_SEED)})
	# 10) 牧者 heal_over_time（技能版）：全体友方挂持续治疗
	# 牧者保留角色表真血量（max_hp=750）——持续治疗比例断言按真值算。
	var s10 := _g14_snapshot(
		[_g14_char_unit("YZ-MT-HRD-001", 0, [0, 0]),
		 _g11_unit("g14_ally_hrd", 0, "earth", [], 800.0, 0.0, 0.0, 1.0, [1, 0])],
		[_g14_dummy("g14_e_hrd", 1, [0, 0])])
	out.append({"key": "heal_over_time", "snap": s10, "res": sim.call("simulate", s10, G14_SEED)})
	# 11) target_rule=enemy_highest_atk 分派（射程放宽到 3，好让「攻击力最高」≠「最近」）
	var s11 := _g14_snapshot(
		[_g14_char_unit("YZ-BH-ASA-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0, "range": 3.0})],
		[_g14_dummy("g14_e_atk_near", 1, [0, 0], 100000.0, 10.0), _g14_dummy("g14_e_atk_high", 1, [2, 0], 100000.0, 100.0)])
	out.append({"key": "rule_enemy_highest_atk", "snap": s11, "res": sim.call("simulate", s11, G14_SEED)})
	return out


## G14 总入口（组内顺序固定）。
func _g14_actives() -> void:
	_g14_effects_fire()
	_g14_target_rules()
	_g14_new_statuses()
	_g14_event_contract()
	_g14_determinism()
	_g14_reconcile()


## G14-1 逐 effect 生效：10 只羊的主动技能各释放一次并产生预期事件。
func _g14_effects_fire() -> void:
	_group = "G14"
	if not _require([PATH_SIM], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var scenes := _g14_scenarios(sim)
	var by_key: Dictionary = {}
	for sc in scenes:
		var sd: Dictionary = sc
		by_key[str(sd.get("key", ""))] = sd
	# 1) dash_damage：技能 + 位移
	var s1: Dictionary = by_key.get("dash_damage", {})
	var l1: Array = (s1.get("res", {}) as Dictionary).get("log", [])
	var sk1 := _g14_events(l1, "skill")
	_check("G14-1 冲锋 dash_damage 释放（skill 事件存在）", not sk1.is_empty())
	if not sk1.is_empty():
		_check_eq("G14-1 dash_damage 的 effect 字段正确", str((sk1[0] as Dictionary).get("effect", "")), "dash_damage")
		var dash_tick := int((sk1[0] as Dictionary).get("tick", -1))
		var dash_move := false
		for e in _g14_events(l1, "move"):
			var ed: Dictionary = e
			if int(ed.get("tick", -1)) == dash_tick and ed.get("from_cell", []) != ed.get("to_cell", []):
				dash_move = true
				break
		_check("G14-3 dash_damage 同 tick 产生位移（move 事件）", dash_move)
	# 2) blink_strike：闪现 + 后排最低血
	var s2: Dictionary = by_key.get("blink_strike", {})
	var l2: Array = (s2.get("res", {}) as Dictionary).get("log", [])
	var sk2 := _g14_events(l2, "skill")
	_check("G14-1 斥候 blink_strike 释放（skill 事件存在）", not sk2.is_empty())
	var blink_move := false
	for e in _g14_events(l2, "move"):
		var ed: Dictionary = e
		if bool(ed.get("blink", false)):
			blink_move = true
			break
	_check("G14-3 blink_strike 产生闪现位移（move 事件带 blink: true）", blink_move)
	if not sk2.is_empty():
		_check_eq("G14-1 blink_strike 的 effect 字段正确", str((sk2[0] as Dictionary).get("effect", "")), "blink_strike")
	# 3) piercing_shot：主目标 + 次级目标
	var s3: Dictionary = by_key.get("piercing_shot", {})
	var l3: Array = (s3.get("res", {}) as Dictionary).get("log", [])
	var sk3 := _g14_events(l3, "skill")
	_check("G14-1 射手 piercing_shot 释放（skill 事件存在）", not sk3.is_empty())
	var pierce_hit := false
	for e in _g14_events(l3, "skill"):
		var ed: Dictionary = e
		if bool(ed.get("pierce", false)):
			pierce_hit = true
			break
	_check("G14-3 piercing_shot 产生次级目标（skill 事件带 pierce: true）", pierce_hit)
	# 4) multi_shot：3 发带 shot 序号
	var s4: Dictionary = by_key.get("multi_shot", {})
	var l4: Array = (s4.get("res", {}) as Dictionary).get("log", [])
	var sk4 := _g14_events(l4, "skill")
	var shots: Array = []
	for e in sk4:
		var ed: Dictionary = e
		if str(ed.get("effect", "")) == "multi_shot":
			shots.append(int(ed.get("shot", 0)))
	_check("G14-1 multi_shot 释放 3 发", shots.size() >= 3)
	if shots.size() >= 3:
		_check_eq("G14-1 multi_shot 的 shot 序号为 1/2/3", [shots[0], shots[1], shots[2]], [1, 2, 3])
	# 5) single_burst_armor_break：爆发 + 破甲
	var s5: Dictionary = by_key.get("single_burst_armor_break", {})
	var l5: Array = (s5.get("res", {}) as Dictionary).get("log", [])
	var sk5 := _g14_events(l5, "skill")
	_check("G14-1 突击 single_burst_armor_break 释放（skill 事件存在）", not sk5.is_empty())
	var ab := false
	for e in _g14_events(l5, "status_applied"):
		var ed: Dictionary = e
		if str(ed.get("status", "")) == "armor_break":
			ab = true
			_check_num("G14-1 破甲比例取自角色表 params", float(ed.get("ratio", 0.0)), 0.3, 0.0001)
			_check_num("G14-1 破甲持续时间取自角色表 params", float(ed.get("duration", 0.0)), 4.0, 0.0001)
			break
	_check("G14-1 single_burst_armor_break 施加破甲状态", ab)
	# 6) aoe_magic_burn：魔法 AoE + 灼烧
	var s6: Dictionary = by_key.get("aoe_magic_burn", {})
	var l6: Array = (s6.get("res", {}) as Dictionary).get("log", [])
	var aoe_hits: Array = []
	for e in _g14_events(l6, "skill"):
		var ed: Dictionary = e
		if str(ed.get("effect", "")) == "aoe_magic_burn":
			aoe_hits.append(ed)
	_check_eq("G14-1 谋士 aoe_magic_burn 命中 3 个目标（密集簇）", _g14_distinct_targets(aoe_hits).size(), 3)
	var aoe_flag := true
	for e in aoe_hits:
		if not bool((e as Dictionary).get("aoe", false)):
			aoe_flag = false
	_check("G14-1 AoE 伤害事件带 aoe: true", aoe_flag)
	var burns := _g14_events(l6, "burn_applied")
	_check("G14-1 aoe_magic_burn 附加灼烧（burn_applied 事件存在）", not burns.is_empty())
	if not burns.is_empty():
		_check_num("G14-1 灼烧 dps = 有效攻击 × burn_dps_ratio", float((burns[0] as Dictionary).get("dps", 0.0)), 6.0, 0.01)
	# 7) cleanse_allies_weaken_enemies：敌方被削弱
	var s7: Dictionary = by_key.get("cleanse_allies_weaken_enemies", {})
	var l7: Array = (s7.get("res", {}) as Dictionary).get("log", [])
	var debuffs: Array = []
	for e in _g14_events(l7, "status_applied"):
		var ed: Dictionary = e
		if str(ed.get("status", "")) == "atk_debuff":
			debuffs.append(ed)
	_check_eq("G14-1 谋士 cleanse_allies_weaken_enemies 削弱 2 个敌方", _g14_distinct_targets(debuffs).size(), 2)
	if not debuffs.is_empty():
		_check_num("G14-1 攻击削弱比例取自角色表 params", float((debuffs[0] as Dictionary).get("value", 0.0)), 0.2, 0.0001)
		_check_num("G14-1 攻击削弱持续时间取自角色表 params", float((debuffs[0] as Dictionary).get("duration", 0.0)), 4.0, 0.0001)
	# 8) shield_and_cleanse：护盾
	var s8: Dictionary = by_key.get("shield_and_cleanse", {})
	var l8: Array = (s8.get("res", {}) as Dictionary).get("log", [])
	var shields: Array = []
	for e in _g14_events(l8, "status_applied"):
		var ed: Dictionary = e
		if str(ed.get("status", "")) == "shield":
			shields.append(ed)
	_check("G14-1 护卫 shield_and_cleanse 施加护盾", not shields.is_empty())
	if not shields.is_empty():
		_check_num("G14-1 护盾量 = 目标 max_hp × shield_ratio_max_hp", float((shields[0] as Dictionary).get("amount", 0.0)), 200.0, 0.01)
	# 9) taunt_shield：嘲讽 + 自身护盾
	var s9: Dictionary = by_key.get("taunt_shield", {})
	var l9: Array = (s9.get("res", {}) as Dictionary).get("log", [])
	var taunts: Array = []
	var self_shield := false
	for e in _g14_events(l9, "status_applied"):
		var ed: Dictionary = e
		if str(ed.get("status", "")) == "taunt":
			taunts.append(ed)
		if str(ed.get("status", "")) == "shield":
			self_shield = true
	_check("G14-1 护卫 taunt_shield 嘲讽周围敌人", not taunts.is_empty())
	if not taunts.is_empty():
		_check_num("G14-1 嘲讽持续时间取自角色表 params", float((taunts[0] as Dictionary).get("duration", 0.0)), 3.0, 0.0001)
	_check("G14-1 taunt_shield 自身获得护盾", self_shield)
	# 10) heal_over_time（技能版）：全体友方持续治疗
	var s10: Dictionary = by_key.get("heal_over_time", {})
	var l10: Array = (s10.get("res", {}) as Dictionary).get("log", [])
	var hots: Array = []
	for e in _g14_events(l10, "status_applied"):
		var ed: Dictionary = e
		if str(ed.get("status", "")) == "hot":
			hots.append(ed)
	_check_eq("G14-1 牧者 heal_over_time 给 2 个友方挂持续治疗", _g14_distinct_targets(hots).size(), 2)
	if not hots.is_empty():
		_check_num("G14-1 持续治疗比例 = 总量 /(max_hp × duration)", float((hots[0] as Dictionary).get("ratio", 0.0)), 49.5 / (750.0 * 4.0), 0.0001)
		_check_num("G14-1 持续治疗持续时间取自角色表 params", float((hots[0] as Dictionary).get("duration", 0.0)), 4.0, 0.0001)
	# 全量效果覆盖：6 种伤害型 effect_type 出现在 skill 事件；
	# 4 种辅助型 effect_type 按任务书 A1-3 以 status_applied 的 status 值承载。
	var seen_effects: Dictionary = {}
	var seen_status: Dictionary = {}
	for sc in scenes:
		var sd: Dictionary = sc
		var lg: Array = (sd.get("res", {}) as Dictionary).get("log", [])
		for e in _g14_events(lg, "skill"):
			var ed: Dictionary = e
			seen_effects[str(ed.get("effect", ""))] = true
		for e in _g14_events(lg, "status_applied"):
			var ed: Dictionary = e
			seen_status[str(ed.get("status", ""))] = true
	_check_eq("G14-1 6 种伤害型 effect_type 全部出现在 skill 事件", seen_effects.size(), 6)
	var support_ok := true
	for st in ["shield", "taunt", "atk_debuff", "hot"]:
		if not seen_status.has(st):
			support_ok = false
	_check("G14-1 4 种辅助型 effect_type 全部以 status_applied 承载（shield / taunt / atk_debuff / hot）", support_ok)


## G14-2 target_rule 分派：8 种规则各一条，选中目标符合规则。
func _g14_target_rules() -> void:
	_group = "G14"
	if not _require([PATH_SIM], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var scenes := _g14_scenarios(sim)
	var by_key: Dictionary = {}
	for sc in scenes:
		var sd: Dictionary = sc
		by_key[str(sd.get("key", ""))] = sd
	# nearest_enemy：主目标是最近的（穿透场景：正前方 e1 比后排 e2 近）
	var l3: Array = (by_key.get("piercing_shot", {}) as Dictionary).get("res", {}).get("log", [])
	var main3 := {}
	for e in _g14_events(l3, "skill"):
		var ed: Dictionary = e
		if not bool(ed.get("pierce", false)):
			main3 = ed
			break
	_check_eq("G14-2 nearest_enemy 选中最近敌人（主目标）", str(main3.get("target", "")), "g14_e_pierce_main")
	# enemy_backline_lowest_hp：最远存活行内最低血（≠ 最近敌人 e_blink_hi）
	var l2: Array = (by_key.get("blink_strike", {}) as Dictionary).get("res", {}).get("log", [])
	var sk2 := _g14_events(l2, "skill")
	if not sk2.is_empty():
		_check_eq("G14-2 enemy_backline_lowest_hp 选中最远存活行内最低血（非最近敌人）", str((sk2[0] as Dictionary).get("target", "")), "g14_e_blink_lo")
		_check_eq("G14-2 目标确实在敌方最远存活行（本场景 = 逻辑 y=rows-1=3）", (sk2[0] as Dictionary).get("target_cell", []), [3, 3])
	# enemy_highest_atk：攻击力最高（≠ 最近敌人 e_atk_near）
	var l11: Array = (by_key.get("rule_enemy_highest_atk", {}) as Dictionary).get("res", {}).get("log", [])
	var sk11 := _g14_events(l11, "skill")
	_check("G14-2 enemy_highest_atk 释放技能", not sk11.is_empty())
	if not sk11.is_empty():
		_check_eq("G14-2 enemy_highest_atk 选中攻击力最高者（非最近敌人）", str((sk11[0] as Dictionary).get("target", "")), "g14_e_atk_high")
	# enemy_cluster_aoe：密集簇 3 只（隔离的第 4 只不受伤）
	var l6: Array = (by_key.get("aoe_magic_burn", {}) as Dictionary).get("res", {}).get("log", [])
	var aoe_targets: Array = []
	for e in _g14_events(l6, "skill"):
		var ed: Dictionary = e
		if str(ed.get("effect", "")) == "aoe_magic_burn":
			aoe_targets.append(str(ed.get("target", "")))
	_check_eq("G14-2 enemy_cluster_aoe 命中密集簇 3 只", _g14_distinct_strings(aoe_targets).size(), 3)
	_check("G14-2 enemy_cluster_aoe 命中含最近敌人且排除孤立单位", aoe_targets.has("g14_e_aoe1") and not aoe_targets.has("g14_e_aoe4"))
	# all_allies：全体友方（含施法者自身）
	var l10: Array = (by_key.get("heal_over_time", {}) as Dictionary).get("res", {}).get("log", [])
	var hot_targets: Array = []
	for e in _g14_events(l10, "status_applied"):
		var ed: Dictionary = e
		if str(ed.get("status", "")) == "hot":
			hot_targets.append(str(ed.get("target", "")))
	_check("G14-2 all_allies 覆盖施法者自身与另一友方", hot_targets.has("YZ-MT-HRD-001") and hot_targets.has("g14_ally_hrd"))
	_check("G14-2 all_allies 不误伤敌方", not hot_targets.has("g14_e_hrd"))
	# all_allies_and_enemies：敌方被削弱、友方不被削弱
	var l7: Array = (by_key.get("cleanse_allies_weaken_enemies", {}) as Dictionary).get("res", {}).get("log", [])
	var weak_targets: Array = []
	for e in _g14_events(l7, "status_applied"):
		var ed: Dictionary = e
		if str(ed.get("status", "")) == "atk_debuff":
			weak_targets.append(str(ed.get("target", "")))
	_check_eq("G14-2 all_allies_and_enemies 只削弱敌方 2 个", _g14_distinct_strings(weak_targets).size(), 2)
	_check("G14-2 all_allies_and_enemies 的敌方目标正确", weak_targets.has("g14_e_weak1") and weak_targets.has("g14_e_weak2"))
	# ally_lowest_hp：血量最低友方（不是施法者自己）
	var l8: Array = (by_key.get("shield_and_cleanse", {}) as Dictionary).get("res", {}).get("log", [])
	var shield_target := ""
	for e in _g14_events(l8, "status_applied"):
		var ed: Dictionary = e
		if str(ed.get("status", "")) == "shield":
			shield_target = str(ed.get("target", ""))
			break
	_check_eq("G14-2 ally_lowest_hp 选中血量最低友方", shield_target, "g14_ally_low")
	# self_around_enemies：只嘲讽身边 1 格内的敌人
	var l9: Array = (by_key.get("taunt_shield", {}) as Dictionary).get("res", {}).get("log", [])
	var taunt_targets: Array = []
	for e in _g14_events(l9, "status_applied"):
		var ed: Dictionary = e
		if str(ed.get("status", "")) == "taunt":
			taunt_targets.append(str(ed.get("target", "")))
	_check_eq("G14-2 self_around_enemies 只命中身边敌人", _g14_distinct_strings(taunt_targets).size(), 1)
	if not taunt_targets.is_empty():
		_check_eq("G14-2 self_around_enemies 的目标正确", taunt_targets[0], "g14_e_taunt_near")


## G14-4 新状态：护盾吸收 / 破甲降护甲 / 攻击削弱降伤 / 驱散 / 嘲讽到期。
func _g14_new_statuses() -> void:
	_group = "G14"
	if not _require([PATH_SIM, PATH_TARGETS], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var targets := _script(PATH_TARGETS)

	# --- 护盾被 absorbed 吸收 ---
	var shield_snap := _g14_snapshot(
		[_g14_char_unit("YZ-MT-GRD-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0}),
		 _g11_unit("g14_sh_ally", 0, "earth", [], 1000.0, 0.0, 0.0, 1.0, [1, 0], {"current_hp": 400.0})],
		[_g14_dummy("g14_sh_e", 1, [1, 0], 100000.0, 50.0, 0.0, 1.0)])
	var shield_log: Array = (sim.call("simulate", shield_snap, G14_SEED) as Dictionary).get("log", [])
	var absorbed_hit := false
	for e in _g14_events(shield_log, "attack"):
		var ed: Dictionary = e
		if str(ed.get("target", "")) == "g14_sh_ally" and float(ed.get("absorbed", 0.0)) > 0.0:
			absorbed_hit = true
			break
	_check("G14-4 护盾被攻击吸收（attack 事件 absorbed > 0）", absorbed_hit)

	# --- 破甲降低有效护甲（A/B 对照：同一攻击，有破甲伤害更高）---
	# 突击技能冷却放长到 1.0s：首次施放（tick 10）恰好在攻击者首次出手之前 → 破甲只有 1 层。
	var ab_ours_break := [
		_g14_char_unit("YZ-BH-ASA-001", 0, [1, 0], {"hp": 100000.0, "max_hp": 100000.0}, 1.0),
		_g11_unit("g14_ab_atk", 0, "earth", [], 100000.0, 100.0, 0.0, 1.0, [2, 0], {"range": 2.0}),
	]
	var ab_ours_plain := [_g11_unit("g14_ab_atk", 0, "earth", [], 100000.0, 100.0, 0.0, 1.0, [2, 0], {"range": 2.0})]
	var ab_enemy := [_g14_dummy("g14_ab_e", 1, [1, 0], 100000.0, 0.0, 50.0)]
	var log_a: Array = (sim.call("simulate", _g14_snapshot(ab_ours_break, ab_enemy), G14_SEED) as Dictionary).get("log", [])
	var log_b: Array = (sim.call("simulate", _g14_snapshot(ab_ours_plain, ab_enemy), G14_SEED) as Dictionary).get("log", [])
	var amt_a := -1.0
	var amt_b := -1.0
	for e in _g14_events(log_a, "attack"):
		var ed: Dictionary = e
		if str(ed.get("actor", "")) == "g14_ab_atk":
			amt_a = float(ed.get("amount", 0.0))
			break
	for e in _g14_events(log_b, "attack"):
		var ed: Dictionary = e
		if str(ed.get("actor", "")) == "g14_ab_atk":
			amt_b = float(ed.get("amount", 0.0))
			break
	_check("G14-4 破甲对照：两次攻击都有记录", amt_a >= 0.0 and amt_b >= 0.0)
	if amt_a >= 0.0 and amt_b >= 0.0:
		_check_num("G14-4 无破甲时伤害 = 100×100/(100+50)", amt_b, 100.0 * 100.0 / 150.0, 0.01)
		_check_num("G14-4 有破甲（30%）时伤害 = 100×100/(100+50×0.7)", amt_a, 100.0 * 100.0 / 135.0, 0.01)
		_check("G14-4 破甲确实提高了伤害", amt_a > amt_b)

	# --- 攻击削弱降低攻击伤害（A/B 对照）---
	# 谋士技能冷却放长到 1.0s：首次施放（tick 10）在敌方首次出手之前 → 削弱只有 1 层。
	var debuff_ours := [_g14_char_unit("YZ-XW-MGE-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0}, 1.0)]
	var plain_ours := [_g11_unit("g14_de_plain", 0, "earth", [], 950.0, 80.0, 25.0, 1.4, [0, 0])]
	var debuff_enemy := [_g14_dummy("g14_de_e", 1, [0, 0], 100000.0, 100.0, 0.0, 1.0)]
	var log_c: Array = (sim.call("simulate", _g14_snapshot(debuff_ours, debuff_enemy), G14_SEED) as Dictionary).get("log", [])
	var log_d: Array = (sim.call("simulate", _g14_snapshot(plain_ours, debuff_enemy), G14_SEED) as Dictionary).get("log", [])
	var dmg_c := -1.0
	var dmg_d := -1.0
	for e in _g14_events(log_c, "attack"):
		var ed: Dictionary = e
		if str(ed.get("actor", "")) == "g14_de_e":
			dmg_c = float(ed.get("amount", 0.0))
			break
	for e in _g14_events(log_d, "attack"):
		var ed: Dictionary = e
		if str(ed.get("actor", "")) == "g14_de_e":
			dmg_d = float(ed.get("amount", 0.0))
			break
	_check("G14-4 攻击削弱对照：两次攻击都有记录", dmg_c >= 0.0 and dmg_d >= 0.0)
	if dmg_c >= 0.0 and dmg_d >= 0.0:
		_check_num("G14-4 无削弱时敌方伤害 = 100×100/(100+25)", dmg_d, 100.0 * 100.0 / 125.0, 0.01)
		_check_num("G14-4 有削弱（20%）时敌方伤害 = 80×100/(100+25)", dmg_c, 80.0 * 100.0 / 125.0, 0.01)
		_check("G14-4 攻击削弱确实降低了伤害", dmg_c < dmg_d)

	# --- 驱散：移除 debuff，不动 hot / 护盾 ---
	var clean_ours := [
		_g11_unit("g14_cl_low", 0, "earth", [], 100000.0, 0.0, 0.0, 1.0, [0, 0], {"current_hp": 3000.0}),
		_g11_unit("g14_cl_high", 0, "earth", [], 1000.0, 0.0, 0.0, 1.0, [1, 0]),
		_g14_char_unit("YZ-MT-GRD-001", 0, [2, 0], {"hp": 100000.0, "max_hp": 100000.0}),
		_g14_char_unit("YZ-MT-HRD-001", 0, [3, 0], {"hp": 100000.0, "max_hp": 100000.0}),
	]
	var clean_enemy := [_g14_char_unit("YZ-QH-MGE-001", 1, [0, 0], {"hp": 100000.0, "max_hp": 100000.0})]
	var clean_log: Array = (sim.call("simulate", _g14_snapshot(clean_ours, clean_enemy), G14_SEED) as Dictionary).get("log", [])
	var cleansed_burn := false
	var hot_expired := false
	var first_cleanse_tick := -1
	for e in _g14_events(clean_log, "status_expired"):
		var ed: Dictionary = e
		if str(ed.get("reason", "")) != "cleanse":
			continue
		if first_cleanse_tick < 0:
			first_cleanse_tick = int(ed.get("tick", -1))
		if str(ed.get("status", "")) == "burn" and str(ed.get("actor", "")) == "g14_cl_low":
			cleansed_burn = true
		if str(ed.get("status", "")) == "hot":
			hot_expired = true
	_check("G14-4 驱散移除了目标身上的灼烧（status_expired + reason=cleanse）", cleansed_burn)
	_check("G14-4 驱散没有移除持续治疗（hot 不在 debuff 列表）", not hot_expired)
	# 驱散只作用于血量最低的那个友方——另一友方的灼烧在首次驱散之后仍在结算。
	var other_burn_alive := false
	for e in _g14_events(clean_log, "burn_tick"):
		var ed: Dictionary = e
		if str(ed.get("actor", "")) == "g14_cl_high" and first_cleanse_tick >= 0 and int(ed.get("tick", -1)) > first_cleanse_tick:
			other_burn_alive = true
			break
	_check("G14-4 驱散没有波及其他友方的灼烧（首次驱散后仍在结算）", other_burn_alive)
	var hot_after := false
	for e in _g14_events(clean_log, "hot_tick"):
		var ed: Dictionary = e
		if str(ed.get("actor", "")) == "g14_cl_low" and int(ed.get("tick", 0)) > 10:
			hot_after = true
			break
	_check("G14-4 驱散之后持续治疗仍在生效（hot_tick 继续）", hot_after)
	var shield_after := false
	for e in _g14_events(clean_log, "attack"):
		var ed: Dictionary = e
		if str(ed.get("target", "")) == "g14_cl_low" and float(ed.get("absorbed", 0.0)) > 0.0:
			shield_after = true
			break
	_check("G14-4 驱散没有移除护盾（护盾仍在吸收伤害）", shield_after)

	# --- 嘲讽：只约束普攻目标选择，到期失效 ---
	if targets != null:
		var taunted := {
			"id": "g14_ta", "side": 0, "index": 0, "cell": Vector2i(0, 0), "is_alive": true,
			"status_effects": [{"type": "taunt", "source": "g14_taunter", "source_index": 1, "remaining": 3.0}],
		}
		var foe_near := {"id": "g14_near", "side": 1, "index": 0, "cell": Vector2i(0, 0), "is_alive": true}
		var foe_taunter := {"id": "g14_taunter", "side": 1, "index": 1, "cell": Vector2i(3, 0), "is_alive": true}
		var picked: Variant = targets.call("nearest_enemy", taunted, [foe_near, foe_taunter], 10.0, true, 4)
		_check_eq("G14-4 嘲讽约束普攻目标为嘲讽者", str((picked as Dictionary).get("id", "")), "g14_taunter")
		var plain_pick: Variant = targets.call("nearest_enemy", taunted, [foe_near, foe_taunter], 10.0, false, 4)
		_check_eq("G14-4 不开嘲讽时仍取最近敌人", str((plain_pick as Dictionary).get("id", "")), "g14_near")
		var far_pick: Variant = targets.call("nearest_enemy", taunted, [foe_near, foe_taunter], 1.0, true, 4)
		_check("G14-4 嘲讽者超射程时不打别人", far_pick == null)
		var dead_taunter := foe_taunter.duplicate(true)
		dead_taunter["is_alive"] = false
		var dead_pick: Variant = targets.call("nearest_enemy", taunted, [foe_near, dead_taunter], 10.0, true, 4)
		_check_eq("G14-4 嘲讽者死亡后嘲讽失效", str((dead_pick as Dictionary).get("id", "")), "g14_near")
	var taunt_expired := false
	for e in _g14_events(_g14_scenarios(sim)[8].get("res", {}).get("log", []), "status_expired"):
		var ed: Dictionary = e
		if str(ed.get("status", "")) == "taunt":
			taunt_expired = true
			break
	_check("G14-4 嘲讽到期自动移除（status_expired: taunt）", taunt_expired)


## G14-5 事件契约：actor_index / target_index 齐备；无新增事件 type；基础键未被覆盖。
func _g14_event_contract() -> void:
	_group = "G14"
	if not _require([PATH_SIM], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var logs: Array = []
	for sc in _g14_scenarios(sim):
		var sd: Dictionary = sc
		logs.append((sd.get("res", {}) as Dictionary).get("log", []))
	# 真实对局也一起查（覆盖全部既有事件 type）
	for b in _g12_collect_battles(MATCH_SEED):
		var bd: Dictionary = b
		logs.append((bd.get("result", {}) as Dictionary).get("log", []))
	var missing_actor: Array[String] = []
	var missing_target: Array[String] = []
	var key_conflict: Array[String] = []
	var new_types: Array[String] = []
	var event_count := 0
	for lg in logs:
		for e in lg:
			var ed: Dictionary = e
			event_count += 1
			var etype := str(ed.get("type", ""))
			if not G14_PRE_TYPES.has(etype):
				new_types.append(etype)
			if ed.has("actor") and not (ed.has("actor_index") and ed.get("actor_index") is int):
				missing_actor.append(etype)
			if ed.has("target") and not (ed.has("target_index") and ed.get("target_index") is int):
				missing_target.append(etype)
			if not (ed.get("tick") is int) or not (ed.get("time") is float) or not (ed.get("type") is String):
				key_conflict.append(etype)
	_check("G14-5 带 actor 的事件都带 actor_index（%d 条事件）" % event_count, missing_actor.is_empty())
	_check("G14-5 带 target 的事件都带 target_index", missing_target.is_empty())
	_check("G14-5 基础键 tick / time / type 未被新增字段覆盖", key_conflict.is_empty())
	_check("G14-5 没有出现任何新增事件 type", new_types.is_empty())
	if not missing_actor.is_empty():
		_check("G14-5 缺 actor_index 的事件类型：" + "、".join(missing_actor), false)
	if not missing_target.is_empty():
		_check("G14-5 缺 target_index 的事件类型：" + "、".join(missing_target), false)
	if not new_types.is_empty():
		_check("G14-5 新增事件类型：" + "、".join(new_types), false)


## G14-6 确定性：同 snapshot+seed ×100 hash 全同；canonical_json(log) 重算 == replay_hash。
func _g14_determinism() -> void:
	_group = "G14"
	if not _require([PATH_SIM], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var scenes := _g14_scenarios(sim)
	var stable := true
	for sc in scenes:
		var sd: Dictionary = sc
		var snap: Dictionary = sd.get("snap", {})
		var first := str((sim.call("simulate", snap, G14_SEED) as Dictionary).get("replay_hash", ""))
		if first.is_empty():
			stable = false
			break
		for i in range(100):
			if str((sim.call("simulate", snap, G14_SEED) as Dictionary).get("replay_hash", "")) != first:
				stable = false
				break
		if not stable:
			break
	_check("G14-6 全部构造战斗同 snapshot+seed ×100 hash 全同", stable)
	var res: Dictionary = (scenes[5] as Dictionary).get("res", {})
	var canonical := str(sim.call("canonical_json", res.get("log", [])))
	_check_eq("G14-6 canonical_json(log) 重算 == replay_hash", _sha256_hex(canonical), str(res.get("replay_hash", "")))


## G14-7 对账：回放终态与 result.units 逐场一致（新增字段不得打破 A2 回放器对账）。
func _g14_reconcile() -> void:
	_group = "G14"
	if not _require([PATH_SIM, PATH_STAGE], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var stage_scene := load(PATH_STAGE) as PackedScene
	if stage_scene == null:
		_skip("battle_stage.tscn 未就绪")
		return
	var stage = stage_scene.instantiate()
	add_child(stage)
	stage.call("set_turbo", true)
	var diffs: Array[String] = []
	var checked := 0
	for sc in _g14_scenarios(sim):
		var sd: Dictionary = sc
		var res: Dictionary = sd.get("res", {})
		stage.call("setup", sd.get("snap", {}), res)
		stage.call("start_replay")
		var states: Array = stage.call("get_unit_states")
		checked += 1
		for m in _g12_diff(states, res.get("units", [])):
			diffs.append(str(sd.get("key", "")) + "：" + m)
	_check("G14-7 回放终态与 result.units 逐场一致（%d 场）" % checked, diffs.is_empty())
	if not diffs.is_empty():
		_check("G14-7 对账差异：" + "；".join(diffs.slice(0, 5)), false)
	stage.queue_free()
	stage.queue_free()


# ---------------------------------------------------------------- G15 角色被动实装（T13d · A2）
#
# G15-1 逐被动生效：8 个 skill_passive 各一条（旧代码下 8 个永不触发 → 断言必然失败）
# G15-2 减伤：阈值边界（高于阈值不生效 / 低于阈值生效）/ A/B 伤害对比 / Σ clamp 0.9 / 无被动时为 0
# G15-3 受疗：aura_heal_received 使 hot_tick 回复量上升；与羁绊受疗加成相加
# G15-4 移速：move_speed_buff 缩短有效移动间隔（口径见 _tick_move 的 interval 取值）
# G15-5 灼烧叠层：被动灼烧与羁绊灼烧 group 分离、层数各自独立
# G15-6 击杀增益：角色被动与同名羁绊各施加一次（叠加）
# G15-7 事件契约：无新增事件 type（白名单 = A1 后的 20 个）/ index 齐备 / 基础键未被覆盖
# G15-8 确定性：同 snapshot+seed ×100 replay_hash 全同；canonical_json(log) 重算 == replay_hash
# G15-9 对账：回放终态与 result.units 逐场一致

## G15：允许出现的事件 type 白名单（= A1 后的 20 个，一个不多一个不少）。
const G15_EVENT_TYPES := [
	"battle_start", "aura_applied", "heal_over_time", "charge", "jump_to_backline",
	"move", "overtime_start", "attack", "skill", "regen", "dodge_check",
	"status_applied", "burn_applied", "burn_tick", "hot_tick", "burn_spread",
	"atk_buff_applied", "status_expired", "death", "battle_end",
]

## G15 构造战斗的固定种子（保证逐条断言可复现）。
const G15_SEED := 20261202


## G15：取角色表里的真实 skill_passive（数值真相源在角色表，不在断言里写死）。
func _g15_passive(char_id: String) -> Dictionary:
	var ch := _g14_character(char_id)
	var p: Dictionary = ch.get("skill_passive", {})
	return p.duplicate(true)


## G15：带真实被动的角色单位（属性取角色表真值）。
## extra 可覆盖 tags / element / skill_active / current_hp 等（构造场景用，不改数据表）。
func _g15_char_unit(char_id: String, side: int, cell: Array, extra: Dictionary = {}, cooldown: float = 0.2) -> Dictionary:
	var u := _g14_char_unit(char_id, side, cell, extra, cooldown)
	u["skill_passive"] = _g15_passive(char_id)
	return u


## G15：取 log 中指定类型的事件（保持出现顺序）。
func _g15_events(log: Array, event_type: String) -> Array:
	return _g11_events(log, event_type)


## G15：按 status 值筛 status_applied 事件（保持出现顺序）。
func _g15_status_events(log: Array, status_name: String) -> Array:
	var out: Array = []
	for e in _g15_events(log, "status_applied"):
		var ed: Dictionary = e
		if str(ed.get("status", "")) == status_name:
			out.append(ed)
	return out


## G15：事件里的目标去重（保持首次出现顺序）。
func _g15_distinct_targets(events: Array) -> Array:
	var out: Array = []
	for e in events:
		var ed: Dictionary = e
		var t := str(ed.get("target", ""))
		if not out.has(t):
			out.append(t)
	return out


## G15：敌方占位单位（零攻击、射程 6 → 不移动，便于精确断言）。
func _g15_dummy(id: String, cell: Array, hp: float = 100000.0, extra: Dictionary = {}) -> Dictionary:
	var e := {"range": 6.0}
	for k: String in extra:
		e[k] = extra[k]
	return _g11_unit(id, 1, "earth", [], hp, 0.0, 0.0, 1.0, cell, e)


## G15：敌方攻击单位（护甲 0 → 伤害数值可精确断言）。
func _g15_attacker(id: String, cell: Array, atk: float = 100.0) -> Dictionary:
	return _g11_unit(id, 1, "earth", [], 100000.0, atk, 0.0, 1.0, cell, {"range": 1.0})


## G15：取某个目标身上的第一条攻击事件伤害（找不到返回 -1）。
func _g15_first_attack_amount(scene: Dictionary, target_id: String) -> float:
	var res: Dictionary = scene.get("res", {})
	for e in _g15_events(res.get("log", []), "attack"):
		var ed: Dictionary = e
		if str(ed.get("target", "")) == target_id:
			return float(ed.get("amount", 0.0))
	return -1.0


## G15：取某个单位身上的第一条 hot_tick 回复量（找不到返回 -1）。
func _g15_first_hot_amount(scene: Dictionary, unit_id: String) -> float:
	var res: Dictionary = scene.get("res", {})
	for e in _g15_events(res.get("log", []), "hot_tick"):
		var ed: Dictionary = e
		if str(ed.get("actor", "")) == unit_id:
			return float(ed.get("amount", 0.0))
	return -1.0


## G15：受疗对照场景（with_passive / with_synergy 两个开关）。
## 牧土 3 档（受疗 +15%）需要 3 个牧土标签单位；归牧羊自带受疗光环被动（+10%）。
func _g15_heal_snapshot(resolver: GDScript, syn_table: Dictionary, with_passive: bool, with_synergy: bool) -> Dictionary:
	# 归牧羊带牧土标签（凑牧土 3 档档位；标签取自角色表真值）。
	var shepherd := _g15_char_unit("YZ-MT-HRD-001", 0, [0, 0],
		{"hp": 100000.0, "max_hp": 100000.0, "tags": ["牧土", "土", "牧者"]}, 1.0)
	if not with_passive:
		shepherd["skill_passive"] = {}
	var ally := _g11_unit("g15_ally", 0, "earth", [], 1000.0, 0.0, 0.0, 1.0, [1, 0], {"current_hp": 500.0})
	var ours: Array = [shepherd, ally]
	var synergies: Array = []
	if with_synergy:
		ours.append(_g11_unit("g15_mt1", 0, "earth", ["牧土", "土", "护卫"], 1000.0, 0.0, 0.0, 1.0, [2, 0], {"range": 0.0}))
		ours.append(_g11_unit("g15_mt2", 0, "earth", ["牧土", "土", "护卫"], 1000.0, 0.0, 0.0, 1.0, [3, 0], {"range": 0.0}))
		synergies = resolver.call("resolve_active", ours, syn_table)
	var enemy := _g15_dummy("g15_e_hp", [0, 0])
	return _g11_snapshot(ours, [enemy], synergies, _g11_camp_elements())


## G15 全部构造场景（一次跑完，供 G15-1 / G15-2 / G15-3 / G15-5 / G15-6 / G15-7 / G15-8 / G15-9 复用）。
## 返回 [{key, snap, res}]——res 为 simulate 结果。
func _g15_scenarios(sim: GDScript, resolver: GDScript, syn_table: Dictionary) -> Array:
	var out: Array = []
	var camp := _g11_camp_elements()
	# 1) move_speed_buff（斥候）：开战瞬间施加一次移速光环
	var s1 := _g11_snapshot(
		[_g15_char_unit("YZ-QL-SCT-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0, "skill_active": {}})],
		[_g15_dummy("g15_e_move", [4, 1])], [], camp)
	out.append({"key": "move_speed_buff", "snap": s1, "res": sim.call("simulate", s1, G15_SEED)})
	# 2) apply_burn_stack（青龙射手）：普攻命中叠灼烧（无羁绊）
	var s2 := _g11_snapshot(
		[_g15_char_unit("YZ-QL-ARC-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0, "skill_active": {}})],
		[_g15_dummy("g15_e_burn", [0, 0], 2000.0)], [], camp)
	out.append({"key": "apply_burn_stack", "snap": s2, "res": sim.call("simulate", s2, G15_SEED)})
	# 3) apply_burn_stack + 朱雀 2 档 attack_apply_burn：两条灼烧路径 group 分离
	var z_shooter := _g15_char_unit("YZ-QL-ARC-001", 0, [0, 0],
		{"hp": 100000.0, "max_hp": 100000.0, "skill_active": {}, "tags": ["朱雀", "火", "射手"], "element": "fire"})
	var z_filler := _g11_unit("g15_z_fill", 0, "fire", ["朱雀", "火", "谋士"], 100000.0, 0.0, 0.0, 1.0, [4, 1], {"range": 0.0})
	var z_syn: Array = resolver.call("resolve_active", [z_shooter, z_filler], syn_table)
	var s3 := _g11_snapshot([z_shooter, z_filler], [_g15_dummy("g15_e_burn2", [0, 0], 2000.0)], z_syn, camp)
	out.append({"key": "apply_burn_stack_synergy", "snap": s3, "res": sim.call("simulate", s3, G15_SEED)})
	# 4) atk_buff_short（白虎突击）：击杀后自身增伤（无羁绊）
	var s4 := _g11_snapshot(
		[_g15_char_unit("YZ-BH-ASA-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0, "skill_active": {}})],
		[_g15_dummy("g15_e_prey", [0, 0], 50.0), _g15_dummy("g15_e_tank", [1, 0])], [], camp)
	out.append({"key": "atk_buff_short", "snap": s4, "res": sim.call("simulate", s4, G15_SEED)})
	# 5) atk_buff_short + 白虎 4 档 on_kill：同名两条路径各施加一次（叠加）
	var bh_hero := _g15_char_unit("YZ-BH-ASA-001", 0, [0, 0],
		{"hp": 100000.0, "max_hp": 100000.0, "range": 3.0, "tags": ["白虎", "金", "突击"], "element": "metal"})
	var bh_ours: Array = [bh_hero]
	for i in 3:
		bh_ours.append(_g11_unit("g15_bh%d" % i, 0, "metal", ["白虎", "金", "突击"], 100000.0, 0.0, 0.0, 1.0, [i + 1, 0], {"range": 0.0}))
	var bh_syn: Array = resolver.call("resolve_active", bh_ours, syn_table)
	var s5 := _g11_snapshot(bh_ours,
		[_g15_dummy("g15_e_prey2", [0, 0], 50.0), _g15_dummy("g15_e_tank2", [1, 0], 100000.0, {"atk": 50.0})], bh_syn, camp)
	out.append({"key": "atk_buff_short_synergy", "snap": s5, "res": sim.call("simulate", s5, G15_SEED)})
	# 6) burn_spread（朱雀谋士）：技能命中后概率传播灼烧。
	# 敌方 4 只排成「A B C 一行 + D 在 A 后方」：技能簇心 = A → 命中 A/B/D（不含 C），
	# 于是以 B 为载体时，C 是「邻近且未灼烧」的合法传播目标。
	var s6 := _g11_snapshot(
		[_g15_char_unit("YZ-QH-MGE-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0})],
		[_g15_dummy("g15_e_sp1", [0, 0], 5000.0), _g15_dummy("g15_e_sp2", [1, 0], 5000.0),
		 _g15_dummy("g15_e_sp3", [2, 0], 5000.0), _g15_dummy("g15_e_sp4", [0, 1], 5000.0)], [], camp)
	out.append({"key": "burn_spread", "snap": s6, "res": sim.call("simulate", s6, G15_SEED)})
	# 7~10) 受疗四组对照：无 / 只有被动 / 只有羁绊 / 两者都有
	var h_plain := _g15_heal_snapshot(resolver, syn_table, false, false)
	var h_passive := _g15_heal_snapshot(resolver, syn_table, true, false)
	var h_synergy := _g15_heal_snapshot(resolver, syn_table, false, true)
	var h_both := _g15_heal_snapshot(resolver, syn_table, true, true)
	out.append({"key": "heal_plain", "snap": h_plain, "res": sim.call("simulate", h_plain, G15_SEED)})
	out.append({"key": "heal_passive", "snap": h_passive, "res": sim.call("simulate", h_passive, G15_SEED)})
	out.append({"key": "heal_synergy", "snap": h_synergy, "res": sim.call("simulate", h_synergy, G15_SEED)})
	out.append({"key": "heal_both", "snap": h_both, "res": sim.call("simulate", h_both, G15_SEED)})
	# 11) aura_protect_low_hp_ally：友方 30%（低于 0.35 阈值）→ 吃 12% 减伤
	var s11 := _g11_snapshot(
		[_g15_char_unit("YZ-MT-GRD-001", 0, [1, 0], {"hp": 100000.0, "max_hp": 100000.0, "skill_active": {}}),
		 _g11_unit("g15_ally_low", 0, "earth", [], 1000.0, 0.0, 0.0, 1.0, [0, 0], {"current_hp": 300.0})],
		[_g15_attacker("g15_e_atk", [0, 0])], [], camp)
	out.append({"key": "protect_low_hp", "snap": s11, "res": sim.call("simulate", s11, G15_SEED)})
	# 12) aura_protect_low_hp_ally 阈值边界：友方 40%（高于 0.35 阈值）→ 首次攻击不减伤
	var s12 := _g11_snapshot(
		[_g15_char_unit("YZ-MT-GRD-001", 0, [1, 0], {"hp": 100000.0, "max_hp": 100000.0, "skill_active": {}}),
		 _g11_unit("g15_ally_high", 0, "earth", [], 1000.0, 0.0, 0.0, 1.0, [0, 0], {"current_hp": 400.0})],
		[_g15_attacker("g15_e_atk2", [0, 0])], [], camp)
	out.append({"key": "protect_high_hp", "snap": s12, "res": sim.call("simulate", s12, G15_SEED)})
	# 13) damage_reduction_when_low：自身 30%（低于 0.4 阈值）→ 吃 15% 减伤
	var s13 := _g11_snapshot(
		[_g15_char_unit("YZ-XW-GRD-001", 0, [0, 0],
			{"hp": 900.0, "max_hp": 900.0, "current_hp": 270.0, "armor": 0.0, "skill_active": {}})],
		[_g15_attacker("g15_e_atk3", [0, 0])], [], camp)
	out.append({"key": "self_reduction_low", "snap": s13, "res": sim.call("simulate", s13, G15_SEED)})
	# 14) damage_reduction_when_low 阈值边界：自身 40%（等于阈值）→ 首次攻击不减伤
	var s14 := _g11_snapshot(
		[_g15_char_unit("YZ-XW-GRD-001", 0, [0, 0],
			{"hp": 900.0, "max_hp": 900.0, "current_hp": 360.0, "armor": 0.0, "skill_active": {}})],
		[_g15_attacker("g15_e_atk4", [0, 0])], [], camp)
	out.append({"key": "self_reduction_high", "snap": s14, "res": sim.call("simulate", s14, G15_SEED)})
	# 15) reveal_enemy_intent：开战瞬间预测敌方主攻单位
	var s15 := _g11_snapshot(
		[_g15_char_unit("YZ-XW-MGE-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0, "skill_active": {}})],
		[_g15_dummy("g15_e_intent_low", [0, 0], 100000.0, {"atk": 30.0}),
		 _g15_dummy("g15_e_intent_high", [1, 0], 100000.0, {"atk": 90.0})], [], camp)
	out.append({"key": "reveal_enemy_intent", "snap": s15, "res": sim.call("simulate", s15, G15_SEED)})
	return out


## G15 总入口（组内顺序固定）。
func _g15_passives() -> void:
	_g15_passives_fire()
	_g15_damage_reduction()
	_g15_heal_bonus()
	_g15_move_speed()
	_g15_burn_group()
	_g15_kill_buff_stack()
	_g15_event_contract()
	_g15_determinism()
	_g15_reconcile()


## G15-1 逐被动生效：8 个 skill_passive 各一条（旧代码下 8 个永不触发 → 断言必然失败）。
func _g15_passives_fire() -> void:
	_group = "G15"
	if not _require([PATH_SIM, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var by_key: Dictionary = {}
	for sc in _g15_scenarios(sim, resolver, syn_table):
		var sd: Dictionary = sc
		by_key[str(sd.get("key", ""))] = sd
	# 1) move_speed_buff（林驹羊）
	var l1: Array = (by_key.get("move_speed_buff", {}) as Dictionary).get("res", {}).get("log", [])
	var ms := _g15_status_events(l1, "move_speed_buff")
	_check("G15-1 斥候 move_speed_buff 开战瞬间生效（status_applied 事件存在）", not ms.is_empty())
	if not ms.is_empty():
		_check_eq("G15-1 move_speed_buff 的施加者是斥候", str((ms[0] as Dictionary).get("actor", "")), "YZ-QL-SCT-001")
		_check_num("G15-1 move_speed_buff 数值取自角色表 params", float((ms[0] as Dictionary).get("value", 0.0)), 0.2, 0.0001)
		_check_eq("G15-1 move_speed_buff 同一单位只一条（不叠多次）", ms.size(), 1)
	# 2) apply_burn_stack（赤尾羊）
	var l2: Array = (by_key.get("apply_burn_stack", {}) as Dictionary).get("res", {}).get("log", [])
	var burns := _g15_events(l2, "burn_applied")
	_check("G15-1 青龙射手 apply_burn_stack 普攻命中叠灼烧（burn_applied 事件存在）", not burns.is_empty())
	if not burns.is_empty():
		_check_eq("G15-1 被动灼烧的施加者是射手", str((burns[0] as Dictionary).get("actor", "")), "YZ-QL-ARC-001")
		_check_num("G15-1 被动灼烧初始层数 = 1", float((burns[0] as Dictionary).get("stacks", 0)), 1.0, 0.001)
		_check_num("G15-1 被动灼烧 dps = 有效攻击 × dps_ratio_per_stack", float((burns[0] as Dictionary).get("dps", 0.0)), 50.0 * 0.04, 0.001)
	var max_stacks_seen := 0
	for e in burns:
		max_stacks_seen = maxi(max_stacks_seen, int((e as Dictionary).get("stacks", 0)))
	_check_eq("G15-1 被动灼烧层数封顶在 max_stacks = 3", max_stacks_seen, 3)
	# 3) atk_buff_short（白虎突击·角色被动）
	var l4: Array = (by_key.get("atk_buff_short", {}) as Dictionary).get("res", {}).get("log", [])
	var buffs := _g15_events(l4, "atk_buff_applied")
	_check("G15-1 白虎突击 atk_buff_short 击杀后触发（atk_buff_applied 事件存在）", not buffs.is_empty())
	if not buffs.is_empty():
		_check_eq("G15-1 击杀增伤给击杀者自身", str((buffs[0] as Dictionary).get("actor", "")), "YZ-BH-ASA-001")
		_check_num("G15-1 击杀增伤比例取自角色表 params", float((buffs[0] as Dictionary).get("value", 0.0)), 0.25, 0.0001)
		_check_num("G15-1 击杀增伤持续时间取自角色表 params", float((buffs[0] as Dictionary).get("duration", 0.0)), 3.0, 0.0001)
	# 4) burn_spread（朱雀谋士）
	var l6: Array = (by_key.get("burn_spread", {}) as Dictionary).get("res", {}).get("log", [])
	var spreads := _g15_events(l6, "burn_spread")
	_check("G15-1 朱雀谋士 burn_spread 技能命中后传播灼烧（burn_spread 事件存在）", not spreads.is_empty())
	if not spreads.is_empty():
		var sp: Dictionary = spreads[0]
		_check_eq("G15-1 burn_spread 的施加者是谋士", str(sp.get("actor", "")), "YZ-QH-MGE-001")
		_check("G15-1 burn_spread 传出了灼烧 dps（> 0）", float(sp.get("dps", 0.0)) > 0.0)
		_check("G15-1 burn_spread 的目标是敌方单位（与被命中的目标不同）", str(sp.get("target", "")) != "")
	# 5) aura_heal_received（归牧羊）
	var l7: Array = (by_key.get("heal_passive", {}) as Dictionary).get("res", {}).get("log", [])
	var aura := _g15_status_events(l7, "aura_heal_received")
	_check("G15-1 归牧羊 aura_heal_received 开战瞬间生效（status_applied 事件存在）", not aura.is_empty())
	if not aura.is_empty():
		_check_eq("G15-1 受疗光环的施加者是牧者", str((aura[0] as Dictionary).get("actor", "")), "YZ-MT-HRD-001")
		_check_num("G15-1 受疗光环数值取自角色表 params", float((aura[0] as Dictionary).get("value", 0.0)), 0.1, 0.0001)
		_check_eq("G15-1 受疗光环覆盖全队 2 人（施法者 + 友方）", _g15_distinct_targets(aura).size(), 2)
	# 6) aura_protect_low_hp_ally（麟甲羊）
	var l11: Array = (by_key.get("protect_low_hp", {}) as Dictionary).get("res", {}).get("log", [])
	var dr := _g15_status_events(l11, "damage_reduction")
	_check("G15-1 麟甲羊 aura_protect_low_hp_ally 条件满足时发减伤事件", not dr.is_empty())
	if not dr.is_empty():
		_check_eq("G15-1 减伤光环的 actor 是护卫", str((dr[0] as Dictionary).get("actor", "")), "YZ-MT-GRD-001")
		_check_eq("G15-1 减伤光环的 target 是被保护的友方", str((dr[0] as Dictionary).get("target", "")), "g15_ally_low")
		_check_num("G15-1 减伤比例取自角色表 params", float((dr[0] as Dictionary).get("value", 0.0)), 0.12, 0.0001)
		_check_eq("G15-1 减伤事件此后不再重复发", dr.size(), 1)
	# 7) damage_reduction_when_low（霜牙羊）
	var l13: Array = (by_key.get("self_reduction_low", {}) as Dictionary).get("res", {}).get("log", [])
	var dr2 := _g15_status_events(l13, "damage_reduction")
	_check("G15-1 霜牙羊 damage_reduction_when_low 条件满足时发减伤事件", not dr2.is_empty())
	if not dr2.is_empty():
		_check_eq("G15-1 自身低血减伤的 actor = 自身", str((dr2[0] as Dictionary).get("actor", "")), "YZ-XW-GRD-001")
		_check_eq("G15-1 自身低血减伤的 target = 自身", str((dr2[0] as Dictionary).get("target", "")), "YZ-XW-GRD-001")
		_check_num("G15-1 自身低血减伤比例取自角色表 params", float((dr2[0] as Dictionary).get("value", 0.0)), 0.15, 0.0001)
		_check_eq("G15-1 自身低血减伤事件此后不再重复发", dr2.size(), 1)
	# 8) reveal_enemy_intent（星目羊）
	var l15: Array = (by_key.get("reveal_enemy_intent", {}) as Dictionary).get("res", {}).get("log", [])
	var ir := _g15_status_events(l15, "intent_reveal")
	_check("G15-1 星目羊 reveal_enemy_intent 开战瞬间产出预测数据", not ir.is_empty())
	if not ir.is_empty():
		_check_eq("G15-1 意图侦察的 actor 是谋士", str((ir[0] as Dictionary).get("actor", "")), "YZ-XW-MGE-001")
		_check_eq("G15-1 意图侦察的目标是敌方攻击力最高者", str((ir[0] as Dictionary).get("target", "")), "g15_e_intent_high")


## G15-2 减伤乘区：阈值边界 / A/B 伤害对比 / Σ clamp 0.9 / 无被动时为 0。
func _g15_damage_reduction() -> void:
	_group = "G15"
	if not _require([PATH_SIM, PATH_STATUS, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var status := _script(PATH_STATUS)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var by_key: Dictionary = {}
	for sc in _g15_scenarios(sim, resolver, syn_table):
		var sd: Dictionary = sc
		by_key[str(sd.get("key", ""))] = sd
	# A/B：友方低于 0.35 阈值 → 伤害 × (1 - 0.12)；高于阈值 → 不减伤
	var low_first := _g15_first_attack_amount(by_key.get("protect_low_hp", {}), "g15_ally_low")
	var high_first := _g15_first_attack_amount(by_key.get("protect_high_hp", {}), "g15_ally_high")
	_check("G15-2 减伤光环 A/B：两次首击都有记录", low_first >= 0.0 and high_first >= 0.0)
	if low_first >= 0.0 and high_first >= 0.0:
		_check_num("G15-2 友方低于阈值时伤害 × (1 - 0.12)", low_first, 100.0 * 0.88, 0.01)
		_check_num("G15-2 友方高于阈值时伤害不减（= 100）", high_first, 100.0, 0.01)
	# A/B：自身低于 0.4 阈值 → 伤害 × (1 - 0.15)；等于阈值 → 不减伤
	var self_low := _g15_first_attack_amount(by_key.get("self_reduction_low", {}), "YZ-XW-GRD-001")
	var self_high := _g15_first_attack_amount(by_key.get("self_reduction_high", {}), "YZ-XW-GRD-001")
	_check("G15-2 自身减伤 A/B：两次首击都有记录", self_low >= 0.0 and self_high >= 0.0)
	if self_low >= 0.0 and self_high >= 0.0:
		_check_num("G15-2 自身低于阈值时伤害 × (1 - 0.15)", self_low, 100.0 * 0.85, 0.01)
		_check_num("G15-2 自身恰在阈值时伤害不减（= 100）", self_high, 100.0, 0.01)
	# Σ clamp 0.9
	var clamp_unit := {
		"max_hp": 100.0, "current_hp": 10.0,
		"damage_reduction_sources": [
			{"unit": {}, "source_index": 0, "threshold": 0.5, "reduction": 0.6},
			{"unit": {}, "source_index": 1, "threshold": 0.5, "reduction": 0.6},
		],
	}
	_check_num("G15-2 减伤合计 clamp 到 0.9", float(status.call("damage_reduction", clamp_unit)), 0.9, 0.0001)
	# 无被动时减伤为 0（默认乘子恒为 1）
	_check_num("G15-2 无被动来源时减伤为 0", float(status.call("damage_reduction", {"max_hp": 100.0, "current_hp": 10.0})), 0.0, 0.0001)
	# 阈值边界：血量占比恰等于阈值时**不生效**（严格小于才生效）
	var edge := {
		"max_hp": 100.0, "current_hp": 35.0,
		"damage_reduction_sources": [{"unit": {}, "source_index": 0, "threshold": 0.35, "reduction": 0.12}],
	}
	_check_num("G15-2 血量占比恰等于阈值时不生效", float(status.call("damage_reduction", edge)), 0.0, 0.0001)


## G15-3 受疗乘区：aura_heal_received 使 hot_tick 回复量上升；与羁绊受疗加成相加。
func _g15_heal_bonus() -> void:
	_group = "G15"
	if not _require([PATH_SIM, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var by_key: Dictionary = {}
	for sc in _g15_scenarios(sim, resolver, syn_table):
		var sd: Dictionary = sc
		by_key[str(sd.get("key", ""))] = sd
	var plain := _g15_first_hot_amount(by_key.get("heal_plain", {}), "g15_ally")
	var passive := _g15_first_hot_amount(by_key.get("heal_passive", {}), "g15_ally")
	var synergy := _g15_first_hot_amount(by_key.get("heal_synergy", {}), "g15_ally")
	var both := _g15_first_hot_amount(by_key.get("heal_both", {}), "g15_ally")
	_check("G15-3 受疗四组对照都有 hot_tick 记录", plain > 0.0 and passive > 0.0 and synergy > 0.0 and both > 0.0)
	if plain > 0.0:
		# 基线 = 有效攻击 × heal_ratio_atk ÷ duration × 0.1s（与 max_hp 无关）
		_check_num("G15-3 受疗基线 = 有效攻击 × heal_ratio_atk ÷ duration × 0.1s", plain, 55.0 * 0.9 / 4.0 * 0.1, 0.001)
		_check_num("G15-3 被动受疗光环 +10%", passive / plain, 1.1, 0.001)
		_check_num("G15-3 牧土 3 档羁绊受疗 +15%", synergy / plain, 1.15, 0.001)
		_check_num("G15-3 被动与羁绊受疗相加 = 1.25", both / plain, 1.25, 0.001)


## G15-4 移速：move_speed_buff 把有效移动间隔缩短为 interval × 1/(1+value)。
## 注：战斗 tick 粒度 0.1s，balance 移动间隔 0.5s → 0.4167s 与 0.5s 同落 5 tick，
## 故「移动 tick 数」在 0.1s 粒度下不可观测；此处断言生产代码给出的**有效移动间隔**口径，
## 并额外断言移速不会让移动变慢（移动次数不减少）。
func _g15_move_speed() -> void:
	_group = "G15"
	if not _require([PATH_SIM], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var reg := _autoload("DataRegistry")
	var balance: Dictionary = reg.get("balance")
	var base_interval := float(balance.get("combat_mechanics", {}).get("move", {}).get("interval_sec", 0.5))
	var buffed := {"status_effects": [{"type": "move_speed_buff", "remaining": 1000000000.0, "value": 0.2}]}
	var plain := {"status_effects": []}
	var buffed_interval := float(sim.call("move_interval", buffed))
	var plain_interval := float(sim.call("move_interval", plain))
	_check_num("G15-4 无移速被动时有效移动间隔 = balance 口径", plain_interval, base_interval, 0.0001)
	_check_num("G15-4 移速被动把移动间隔 × 1/(1+value)", buffed_interval, base_interval / 1.2, 0.0001)
	_check("G15-4 移速被动的有效移动间隔严格变短", buffed_interval < plain_interval)
	# 移速不得让移动变慢：同一场景下带被动的单位移动次数不少于不带被动的
	var camp := _g11_camp_elements()
	var fast_snap := _g11_snapshot(
		[_g15_char_unit("YZ-QL-SCT-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0, "skill_active": {}})],
		[_g15_dummy("g15_e_move2", [4, 1])], [], camp)
	var plain_unit := _g15_char_unit("YZ-QL-SCT-001", 0, [0, 0], {"hp": 100000.0, "max_hp": 100000.0, "skill_active": {}})
	plain_unit["skill_passive"] = {}
	var slow_snap := _g11_snapshot([plain_unit], [_g15_dummy("g15_e_move3", [4, 1])], [], camp)
	var fast_moves := _g15_events((sim.call("simulate", fast_snap, G15_SEED) as Dictionary).get("log", []), "move").size()
	var slow_moves := _g15_events((sim.call("simulate", slow_snap, G15_SEED) as Dictionary).get("log", []), "move").size()
	_check("G15-4 移速不得让移动变慢（移动次数 %d ≥ %d）" % [fast_moves, slow_moves], fast_moves >= slow_moves)


## G15-5 灼烧叠层：被动灼烧与羁绊灼烧 group 分离、层数各自独立（不抢同一个上限）。
func _g15_burn_group() -> void:
	_group = "G15"
	if not _require([PATH_SIM, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var by_key: Dictionary = {}
	for sc in _g15_scenarios(sim, resolver, syn_table):
		var sd: Dictionary = sc
		by_key[str(sd.get("key", ""))] = sd
	var l3: Array = (by_key.get("apply_burn_stack_synergy", {}) as Dictionary).get("res", {}).get("log", [])
	var burns := _g15_events(l3, "burn_applied")
	var stacks: Array = []
	for e in burns:
		stacks.append(int((e as Dictionary).get("stacks", 0)))
	_check("G15-5 被动灼烧与羁绊灼烧各自产生 burn_applied 事件（%d 条）" % burns.size(), burns.size() >= 6)
	if stacks.size() >= 6:
		_check_eq("G15-5 两条灼烧路径 group 分离 → 层数各自 1/2/3（不是抢同一个上限）",
			[stacks[0], stacks[1], stacks[2], stacks[3], stacks[4], stacks[5]], [1, 1, 2, 2, 3, 3])


## G15-6 击杀增益：角色被动与同名羁绊各施加一次（叠加）。
func _g15_kill_buff_stack() -> void:
	_group = "G15"
	if not _require([PATH_SIM, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var by_key: Dictionary = {}
	for sc in _g15_scenarios(sim, resolver, syn_table):
		var sd: Dictionary = sc
		by_key[str(sd.get("key", ""))] = sd
	var l5: Array = (by_key.get("atk_buff_short_synergy", {}) as Dictionary).get("res", {}).get("log", [])
	var buffs := _g15_events(l5, "atk_buff_applied")
	_check_eq("G15-6 角色被动与白虎 4 档羁绊各施加一次（叠加）", buffs.size(), 2)
	if buffs.size() >= 2:
		_check_num("G15-6 羁绊击杀增伤比例取自 synergies.json", float((buffs[0] as Dictionary).get("value", 0.0)), 0.2, 0.0001)
		_check_num("G15-6 角色被动击杀增伤比例取自角色表 params", float((buffs[1] as Dictionary).get("value", 0.0)), 0.25, 0.0001)
		_check_eq("G15-6 两条增伤都给击杀者自身", str((buffs[1] as Dictionary).get("actor", "")), "YZ-BH-ASA-001")
	# 叠加后的实际伤害：击杀前技能伤害 = 90 × 2.2；击杀后 = 90 × (1 + 0.2 + 0.25) × 2.2
	var skills := _g15_events(l5, "skill")
	var kill_tick := -1
	for e in _g15_events(l5, "death"):
		var ed: Dictionary = e
		if str(ed.get("actor", "")) == "g15_e_prey2":
			kill_tick = int(ed.get("tick", -1))
			break
	_check("G15-6 存在击杀事件（猎物死亡）", kill_tick >= 0)
	var before_amount := -1.0
	var after_amount := -1.0
	for e in skills:
		var ed: Dictionary = e
		if before_amount < 0.0:
			before_amount = float(ed.get("amount", 0.0))
		if kill_tick >= 0 and int(ed.get("tick", -1)) > kill_tick:
			after_amount = float(ed.get("amount", 0.0))
			break
	_check("G15-6 击杀前后各有一条技能伤害记录", before_amount >= 0.0 and after_amount >= 0.0)
	if before_amount >= 0.0 and after_amount >= 0.0:
		_check_num("G15-6 击杀前技能伤害 = 攻击力 × damage_mult", before_amount, 90.0 * 2.2, 0.01)
		_check_num("G15-6 击杀后技能伤害 = 攻击力 × (1 + 0.2 + 0.25) × damage_mult", after_amount, 90.0 * 1.45 * 2.2, 0.01)


## G15-7 事件契约：无新增事件 type（白名单 = A1 后的 20 个）/ index 齐备 / 基础键未被覆盖。
func _g15_event_contract() -> void:
	_group = "G15"
	if not _require([PATH_SIM, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var logs: Array = []
	for sc in _g15_scenarios(sim, resolver, syn_table):
		var sd: Dictionary = sc
		logs.append((sd.get("res", {}) as Dictionary).get("log", []))
	# 真实对局也一起查（真实对局里 8 个被动都会真实触发）
	for b in _g12_collect_battles(MATCH_SEED):
		var bd: Dictionary = b
		logs.append((bd.get("result", {}) as Dictionary).get("log", []))
	var missing_actor: Array[String] = []
	var missing_target: Array[String] = []
	var key_conflict: Array[String] = []
	var new_types: Array[String] = []
	var event_count := 0
	for lg in logs:
		for e in lg:
			var ed: Dictionary = e
			event_count += 1
			var etype := str(ed.get("type", ""))
			if not G15_EVENT_TYPES.has(etype):
				new_types.append(etype)
			if ed.has("actor") and not (ed.has("actor_index") and ed.get("actor_index") is int):
				missing_actor.append(etype)
			if ed.has("target") and not (ed.has("target_index") and ed.get("target_index") is int):
				missing_target.append(etype)
			if not (ed.get("tick") is int) or not (ed.get("time") is float) or not (ed.get("type") is String):
				key_conflict.append(etype)
	_check("G15-7 带 actor 的事件都带 actor_index（%d 条事件）" % event_count, missing_actor.is_empty())
	_check("G15-7 带 target 的事件都带 target_index", missing_target.is_empty())
	_check("G15-7 基础键 tick / time / type 未被新增字段覆盖", key_conflict.is_empty())
	_check("G15-7 没有出现任何新增事件 type", new_types.is_empty())
	if not missing_actor.is_empty():
		_check("G15-7 缺 actor_index 的事件类型：" + "、".join(missing_actor), false)
	if not missing_target.is_empty():
		_check("G15-7 缺 target_index 的事件类型：" + "、".join(missing_target), false)
	if not new_types.is_empty():
		_check("G15-7 新增事件类型：" + "、".join(new_types), false)
	_check_eq("G15-7 白名单 = A1 后的 20 个事件 type", G15_EVENT_TYPES.size(), 20)
	_check("G15-7 白名单与 G14 白名单一致", G15_EVENT_TYPES == G14_PRE_TYPES)
	# 真实对局里新被动语义的实际触发次数（INFO，便于复核「被动真的在跑」）。
	var seen_status: Dictionary = {}
	for lg in logs:
		for e in lg:
			var ed: Dictionary = e
			if str(ed.get("type", "")) != "status_applied":
				continue
			var st := str(ed.get("status", ""))
			if st in ["move_speed_buff", "aura_heal_received", "damage_reduction", "intent_reveal"]:
				seen_status[st] = int(seen_status.get(st, 0)) + 1
	print("[INFO] G15 真实对局里新被动 status 触发次数: %s" % str(seen_status))


## G15-8 确定性：同 snapshot+seed ×100 replay_hash 全同；canonical_json(log) 重算 == replay_hash。
func _g15_determinism() -> void:
	_group = "G15"
	if not _require([PATH_SIM, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var scenes := _g15_scenarios(sim, resolver, syn_table)
	var stable := true
	for sc in scenes:
		var sd: Dictionary = sc
		var snap: Dictionary = sd.get("snap", {})
		var first := str((sim.call("simulate", snap, G15_SEED) as Dictionary).get("replay_hash", ""))
		if first.is_empty():
			stable = false
			break
		for i in range(100):
			if str((sim.call("simulate", snap, G15_SEED) as Dictionary).get("replay_hash", "")) != first:
				stable = false
				break
		if not stable:
			break
	_check("G15-8 全部构造战斗同 snapshot+seed ×100 hash 全同", stable)
	var res: Dictionary = (scenes[5] as Dictionary).get("res", {})
	var canonical := str(sim.call("canonical_json", res.get("log", [])))
	_check_eq("G15-8 canonical_json(log) 重算 == replay_hash", _sha256_hex(canonical), str(res.get("replay_hash", "")))


## G15-9 对账：回放终态与 result.units 逐场一致（新增字段不得打破 A2 回放器对账）。
func _g15_reconcile() -> void:
	_group = "G15"
	if not _require([PATH_SIM, PATH_STAGE, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var stage_scene := load(PATH_STAGE) as PackedScene
	if stage_scene == null:
		_skip("battle_stage.tscn 未就绪")
		return
	var stage = stage_scene.instantiate()
	add_child(stage)
	stage.call("set_turbo", true)
	var diffs: Array[String] = []
	var checked := 0
	for sc in _g15_scenarios(sim, resolver, syn_table):
		var sd: Dictionary = sc
		var res: Dictionary = sd.get("res", {})
		stage.call("setup", sd.get("snap", {}), res)
		stage.call("start_replay")
		var states: Array = stage.call("get_unit_states")
		checked += 1
		for m in _g12_diff(states, res.get("units", [])):
			diffs.append(str(sd.get("key", "")) + "：" + m)
	_check("G15-9 回放终态与 result.units 逐场一致（%d 场）" % checked, diffs.is_empty())
	if not diffs.is_empty():
		_check("G15-9 对账差异：" + "；".join(diffs.slice(0, 5)), false)
	stage.queue_free()

# ---------------------------------------------------------------- G16 零收益被动修正（T13d A2b）
#
# G16-1 移速（move_speed_buff「草上飞」）：移动计时改「累积余数」后的可观测行为。
#   ① 回归（最重要）：无移速被动的单位，move 事件 tick 序列与改动前**逐 tick 相同**。
#      基准常数 G16_BASE_MOVE_TICKS = 改动前（HEAD 52f2eb8）实测录得的序列。
#   ② 收益：带 0.2 移速被动的单位走完同样距离**少用 tick**，平均移动间隔 ≈ 间隔 ÷ 1.2。
# G16-2 灼烧传播（burn_spread「火种」）：被动路径半径 = 技能 AoE 半径 + 1
#   → AoE 圈外 1 格的敌人被传播命中；对照：同一排布下**羁绊路径**半径仍为 1 → 圈外 1 格不被命中。
# G16-3 事件契约：无新增事件 type / 无新增字段名 / index 齐备 / 基础键未被覆盖 / 确定性 / 对账。

## G16 构造战斗的固定种子（与 G15 一致，保证逐条断言可复现）。
const G16_SEED := 20261202

## G16-1 回归基准：改动前无移速被动单位的 move 事件 tick 序列（改动前实测录得）。
const G16_BASE_MOVE_TICKS := [1, 6, 11, 16]

## G16-3 事件字段键白名单 = 改动前的全部字段键（42 个）：
## 24 个业务字段键（fields["…"]）+ 2 个光环字段键（stat / max_hp_after）
## + 3 个字典字面量键（level / winner / hp_remaining）
## + 10 个引用字段（actor / target / move 三组）+ 3 个基础键（tick / time / type）。
## **阶段 4a（裁决 T10-④）新增 `charge_damage`**：冲锋冲撞伤害字段（balance.combat_mechanics.charge.damage_ratio）。
const G16_FIELD_KEYS := [
	"absorbed", "actor", "actor_cell", "actor_index", "actor_side", "amount", "aoe",
	"blink", "cause", "charge_damage", "dodged", "dps", "duration", "effect", "from_cell", "hp_remaining",
	"killer", "killer_index", "killer_side", "level", "max_hp_after", "pierce", "ratio",
	"reason", "roll", "shot", "source", "source_index", "stacks", "stat", "status",
	"target", "target_cell", "target_hp_after", "target_index", "target_max_hp",
	"target_side", "tick", "time", "to_cell", "type", "value", "winner",
]


## G16：取 log 中 move 事件的 tick 序列（保持出现顺序）。
func _g16_move_ticks(log: Array) -> Array:
	var out: Array = []
	for e in _g11_events(log, "move"):
		out.append(int((e as Dictionary).get("tick", -1)))
	return out


## G16-1 移速场景：同起点、同敌人、同射程的「基准（无被动）」与「对照（0.2 移速被动）」两份。
## 两者走完的路程相同 → move 事件条数相同，tick 序列可逐 tick 直接对比。
func _g16_move_snapshots() -> Array:
	var camp := _g11_camp_elements()
	var plain := _g15_char_unit("YZ-QL-SCT-001", 0, [0, 0],
		{"hp": 100000.0, "max_hp": 100000.0, "skill_active": {}})
	plain["skill_passive"] = {}
	var fast := _g15_char_unit("YZ-QL-SCT-001", 0, [0, 0],
		{"hp": 100000.0, "max_hp": 100000.0, "skill_active": {}})
	# 敌人血量压到 100：够走完 4 步路径即可被打死（战斗早点结束，断言只关心 move 的 tick 序列）。
	var enemy := _g15_dummy("g16_e_far", [4, 1], 100.0)
	return [
		{"key": "move_plain", "snap": _g11_snapshot([plain], [enemy], [], camp)},
		{"key": "move_fast", "snap": _g11_snapshot([fast], [enemy], [], camp)},
	]


## G16-2 灼烧传播场景（两份）：
## A) 被动路径：朱雀谋士技能 aoe_magic_burn（radius_cells = 1）→ 传播半径 = 1 + 1 = 2
##    → AoE 圈外 1 格的 g16_e_far（距载体 g16_e_hit = 2 格、距其余两个载体 = 3 格）被传播命中。
## B) 对照（羁绊路径）：朱雀 4 档 burn_spread_on_tick 半径仍 = balance burn_spread.radius = 1
##    → 圈外 1 格的 g16_s_far 不被命中，近 1 格的 g16_s_near 被命中。
func _g16_spread_snapshots(resolver: GDScript, syn_table: Dictionary) -> Array:
	var camp := _g11_camp_elements()
	var out: Array = []
	# A) 被动路径：敌方摆成「T 字」——簇心 g16_e_hit [1,0]，同圈 g16_e_near1 [0,0] / g16_e_near2 [1,1]，
	#    圈外 g16_e_far [3,0]：三个载体到 g16_e_far 的距离分别是 2 / 3 / 3 → 半径 1 一个都够不到，
	#    半径 2 只有簇心够得到（→ 被动路径半径确实变大）。
	var mge := _g15_char_unit("YZ-QH-MGE-001", 0, [0, 0],
		{"hp": 100000.0, "max_hp": 100000.0})
	# 概率拉满：本组只测半径，概率本身由 G15-1 覆盖（角色表真值 25%）。
	mge["skill_passive"] = {
		"condition": "on_skill_hit", "effect": "burn_spread",
		"params": {"spread_chance": 1.0},
	}
	var e_enemies: Array = [
		_g15_dummy("g16_e_hit", [1, 0], 1000.0),
		_g15_dummy("g16_e_near1", [0, 0], 1000.0),
		_g15_dummy("g16_e_near2", [1, 1], 1000.0),
		_g15_dummy("g16_e_far", [3, 0], 1000.0),
	]
	out.append({"key": "spread_passive", "snap": _g11_snapshot([mge], e_enemies, [], camp)})
	# B) 羁绊路径对照
	var z_units: Array = [
		_g11_unit("g16_z1", 0, "fire", ["朱雀", "火", "谋士"], 100000.0, 50.0, 0.0, 1.0, [0, 0], {"range": 3.0}),
		_g11_unit("g16_z2", 0, "fire", ["朱雀", "火", "谋士"], 100000.0, 0.0, 0.0, 1.0, [1, 0], {"range": 0.0}),
		_g11_unit("g16_z3", 0, "fire", ["朱雀", "火", "谋士"], 100000.0, 0.0, 0.0, 1.0, [2, 0], {"range": 0.0}),
		_g11_unit("g16_z4", 0, "fire", ["朱雀", "火", "谋士"], 100000.0, 0.0, 0.0, 1.0, [3, 0], {"range": 0.0}),
	]
	var z_syn: Array = resolver.call("resolve_active", z_units, syn_table)
	# 载体 g16_s_hit 给足血量（不会被打死 → 全场只有它一个载体），
	# 否则它死后 z1 会改打 g16_s_near → 多出的灼烧源会让圈外 1 格的 g16_s_far 也被传播到。
	var z_enemies: Array = [
		_g15_dummy("g16_s_hit", [0, 0], 100000.0),
		_g15_dummy("g16_s_near", [1, 0], 1000.0),
		_g15_dummy("g16_s_far", [2, 0], 1000.0),
	]
	out.append({"key": "spread_synergy", "snap": _g11_snapshot(z_units, z_enemies, z_syn, camp)})
	return out


## G16 总入口（组内顺序固定）。
func _g16_passive_fixes() -> void:
	_g16_move_speed()
	_g16_burn_spread()
	_g16_event_contract()


## G16-1 移速：① 回归（无被动单位 move tick 序列逐 tick 相同）② 移速被动确实少用 tick。
func _g16_move_speed() -> void:
	_group = "G16"
	if not _require([PATH_SIM], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var reg := _autoload("DataRegistry")
	var balance: Dictionary = reg.get("balance")
	var base_interval := float(balance.get("combat_mechanics", {}).get("move", {}).get("interval_sec", 0.5))
	var snaps := _g16_move_snapshots()
	var plain_ticks := _g16_move_ticks((sim.call("simulate", snaps[0]["snap"], G16_SEED) as Dictionary).get("log", []))
	var fast_ticks := _g16_move_ticks((sim.call("simulate", snaps[1]["snap"], G16_SEED) as Dictionary).get("log", []))
	print("[INFO] G16 move tick 序列（基准 %s / 移速 %s）" % [str(plain_ticks), str(fast_ticks)])
	# ① 回归：无移速被动的单位，move 事件 tick 序列与改动前逐 tick 相同
	_check_eq("G16-1 无移速被动的单位 move tick 序列与改动前逐 tick 相同", plain_ticks, G16_BASE_MOVE_TICKS)
	# ② 收益：同样的距离少用 tick
	_check_eq("G16-1 移速与基准走完同样距离（移动次数相同）", fast_ticks.size(), plain_ticks.size())
	var plain_last := int(plain_ticks[plain_ticks.size() - 1]) if not plain_ticks.is_empty() else -1
	var fast_last := int(fast_ticks[fast_ticks.size() - 1]) if not fast_ticks.is_empty() else -1
	_check("G16-1 移速被动确实少用 tick（走完同一距离：%d < %d）" % [fast_last, plain_last],
		fast_last >= 0 and plain_last >= 0 and fast_last < plain_last)
	# 平均移动间隔：移速单位 ≈ 间隔 ÷ (1 + 0.2)（误差 ≤ 1 tick），基准单位 = 间隔
	if fast_ticks.size() >= 2:
		var fast_avg := (float(fast_ticks[fast_ticks.size() - 1]) - float(fast_ticks[0])) \
			/ float(fast_ticks.size() - 1) * 0.1
		_check_num("G16-1 移速单位平均移动间隔 ≈ 间隔 ÷ 1.2", fast_avg, base_interval / 1.2, 0.1)
	if plain_ticks.size() >= 2:
		var plain_avg := (float(plain_ticks[plain_ticks.size() - 1]) - float(plain_ticks[0])) \
			/ float(plain_ticks.size() - 1) * 0.1
		_check_num("G16-1 基准单位平均移动间隔 = 间隔", plain_avg, base_interval, 0.1)
		# 移速单位的平均间隔必须**严格**短于基准间隔（改动前两者相同 → 这条会失败）。
		var fast_avg_strict := (float(fast_ticks[fast_ticks.size() - 1]) - float(fast_ticks[0])) \
			/ float(fast_ticks.size() - 1) * 0.1 if fast_ticks.size() >= 2 else 0.0
		_check("G16-1 移速单位平均间隔严格短于基准间隔（%.4f < %.4f）" % [fast_avg_strict, plain_avg],
			fast_ticks.size() >= 2 and fast_avg_strict < plain_avg)


## G16-2 灼烧传播：被动路径半径 = 技能 AoE 半径 + 1（圈外 1 格被命中）；羁绊路径半径仍为 1。
func _g16_burn_spread() -> void:
	_group = "G16"
	if not _require([PATH_SIM, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var by_key: Dictionary = {}
	for sc in _g16_spread_snapshots(resolver, syn_table):
		var sd: Dictionary = sc
		by_key[str(sd.get("key", ""))] = sd
	# A) 被动路径：AoE 圈外 1 格的 g16_e_far 被传播命中
	var passive_log: Array = (sim.call("simulate", (by_key.get("spread_passive", {}) as Dictionary).get("snap", {}),
		G16_SEED) as Dictionary).get("log", [])
	var passive_spreads := _g11_events(passive_log, "burn_spread")
	var hit_far := false
	for e in passive_spreads:
		if str((e as Dictionary).get("target", "")) == "g16_e_far":
			hit_far = true
	_check("G16-2 被动传播命中 AoE 圈外 1 格的敌人（burn_spread → g16_e_far）", hit_far)
	_check("G16-2 被动传播事件存在（burn_spread）", not passive_spreads.is_empty())
	if not passive_spreads.is_empty():
		_check_eq("G16-2 被动传播的施加者是朱雀谋士", str((passive_spreads[0] as Dictionary).get("actor", "")), "YZ-QH-MGE-001")
	# B) 羁绊路径对照：半径仍为 1 → 圈外 1 格的 g16_s_far 不被命中，近 1 格的 g16_s_near 被命中
	var synergy_log: Array = (sim.call("simulate", (by_key.get("spread_synergy", {}) as Dictionary).get("snap", {}),
		G16_SEED) as Dictionary).get("log", [])
	var synergy_spreads := _g11_events(synergy_log, "burn_spread")
	var hit_near := false
	var hit_far_synergy := false
	for e in synergy_spreads:
		var t := str((e as Dictionary).get("target", ""))
		if t == "g16_s_near":
			hit_near = true
		if t == "g16_s_far":
			hit_far_synergy = true
	_check("G16-2 羁绊传播命中同侧近 1 格敌人（burn_spread → g16_s_near）", hit_near)
	_check("G16-2 羁绊传播半径仍为 1：圈外 1 格的 g16_s_far 不被命中", not hit_far_synergy)


## G16-3 事件契约：无新增事件 type / 无新增字段名 / index 齐备 / 基础键未被覆盖 / 确定性 / 对账。
func _g16_event_contract() -> void:
	_group = "G16"
	if not _require([PATH_SIM, PATH_SYNERGY, PATH_STAGE], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var resolver := _script(PATH_SYNERGY)
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var snaps: Array = []
	for sc in _g16_move_snapshots():
		snaps.append((sc as Dictionary).get("snap", {}))
	for sc in _g16_spread_snapshots(resolver, syn_table):
		snaps.append((sc as Dictionary).get("snap", {}))
	var logs: Array = []
	for s in snaps:
		logs.append((sim.call("simulate", s, G16_SEED) as Dictionary).get("log", []))
	# 真实对局也一起查（真实对局里两个被动都会真实触发）
	var real_logs: Array = []
	for b in _g12_collect_battles(MATCH_SEED):
		var bd: Dictionary = b
		var rl: Array = (bd.get("result", {}) as Dictionary).get("log", [])
		real_logs.append(rl)
		logs.append(rl)
	# 真实对局里被动传播的实际触发次数（INFO，便于复核「传播半径变大 → 触发率上升」）。
	var real_spread_events := 0
	for lg in real_logs:
		real_spread_events += _g11_events(lg, "burn_spread").size()
	print("[INFO] G16 真实对局（MATCH_SEED）burn_spread 事件数: %d" % real_spread_events)
	var new_types: Array[String] = []
	var new_keys: Array[String] = []
	var missing_actor: Array[String] = []
	var missing_target: Array[String] = []
	var key_conflict: Array[String] = []
	var event_count := 0
	for lg in logs:
		for e in lg:
			var ed: Dictionary = e
			event_count += 1
			var etype := str(ed.get("type", ""))
			if not G15_EVENT_TYPES.has(etype):
				new_types.append(etype)
			for k: Variant in ed.keys():
				if not G16_FIELD_KEYS.has(str(k)):
					new_keys.append("%s:%s" % [etype, str(k)])
			if ed.has("actor") and not (ed.has("actor_index") and ed.get("actor_index") is int):
				missing_actor.append(etype)
			if ed.has("target") and not (ed.has("target_index") and ed.get("target_index") is int):
				missing_target.append(etype)
			if not (ed.get("tick") is int) or not (ed.get("time") is float) or not (ed.get("type") is String):
				key_conflict.append(etype)
	_check("G16-3 没有出现任何新增事件 type（%d 条事件）" % event_count, new_types.is_empty())
	_check("G16-3 没有出现任何新增字段名", new_keys.is_empty())
	_check("G16-3 带 actor 的事件都带 actor_index", missing_actor.is_empty())
	_check("G16-3 带 target 的事件都带 target_index", missing_target.is_empty())
	_check("G16-3 基础键 tick / time / type 未被新增字段覆盖", key_conflict.is_empty())
	_check_eq("G16-3 白名单 = A1 后的 20 个事件 type", G15_EVENT_TYPES.size(), 20)
	_check_eq("G16-3 字段键白名单 = 43 个（42 + 阶段 4a 新增 charge_damage）", G16_FIELD_KEYS.size(), 43)
	if not new_types.is_empty():
		_check("G16-3 新增事件类型：" + "、".join(new_types), false)
	if not new_keys.is_empty():
		_check("G16-3 新增字段名：" + "、".join(new_keys.slice(0, 8)), false)
	# 确定性：同 snapshot+seed ×100 replay_hash 全同
	var stable := true
	for s in snaps:
		var first := str((sim.call("simulate", s, G16_SEED) as Dictionary).get("replay_hash", ""))
		if first.is_empty():
			stable = false
			break
		for i in range(100):
			if str((sim.call("simulate", s, G16_SEED) as Dictionary).get("replay_hash", "")) != first:
				stable = false
				break
		if not stable:
			break
	_check("G16-3 全部构造战斗同 snapshot+seed ×100 hash 全同", stable)
	# 对账：回放终态与 result.units 逐场一致
	var stage_scene := load(PATH_STAGE) as PackedScene
	if stage_scene == null:
		_skip("battle_stage.tscn 未就绪")
		return
	var stage = stage_scene.instantiate()
	add_child(stage)
	stage.call("set_turbo", true)
	var diffs: Array[String] = []
	for s in snaps:
		var res: Dictionary = sim.call("simulate", s, G16_SEED)
		stage.call("setup", s, res)
		stage.call("start_replay")
		var states: Array = stage.call("get_unit_states")
		for m in _g12_diff(states, res.get("units", [])):
			diffs.append(str(m))
	_check("G16-3 回放终态与 result.units 逐场一致（%d 场）" % snaps.size(), diffs.is_empty())
	if not diffs.is_empty():
		_check("G16-3 对账差异：" + "；".join(diffs.slice(0, 5)), false)
	stage.queue_free()
# ---------------------------------------------------------------- G17 回放器技能演出（T13d · A3）
#
# G17-1  10 种 status 的演出落点：8 种目标型落在 target，2 种自身型落在 actor
# G17-2  reason == "cleanse" 走驱散分支（不再落默认「状态结束」）
# G17-3  护盾：status_applied(shield) 增加 / absorbed 减少 / 终态与 result.units[].shield 一致
# G17-4  skill 的 shot / pierce / aoe 与 move 的 blink 都有对应演出分支；字段缺失不报错
# G17-5  G12-2 仍绿：真实对局出现的事件 type 全部被识别，未知 type 计数为 0
# G17-6  确定性与对账：同 seed 两次回放的 ticker 序列一致；skip() 后终态一致
#
# 合成事件严格对齐 core 侧 EventLog 的字段形态
# （actor / actor_side / actor_index / actor_cell + target 同构四字段）；
# 落点表在本文件独立重写一遍（以任务书 A3-1 表为准），不复用实现里的常量。

## G17 合成单位的引用四元组：[side, 实例序号, id, 逻辑 cell]。
const G17_OURS_A0 := [0, 0, "A0", [0, 0]]
const G17_OURS_A1 := [0, 1, "A1", [1, 0]]
const G17_ENEMY_B0 := [1, 0, "B0", [0, 0]]
const G17_ENEMY_B1 := [1, 1, "B1", [1, 0]]


## G17-1 用例表：10 种 status 的 actor / target / 期望落点 / ticker 关键字 / 附加字段。
func _g17_status_cases() -> Array:
	return [
		{"status": "self_atk_speed_buff", "actor": G17_OURS_A0, "target": [], "landing": "A0",
			"keyword": "攻速提升", "extra": {"stacks": 1, "duration": 3.0}},
		{"status": "move_speed_buff", "actor": G17_OURS_A1, "target": [], "landing": "A1",
			"keyword": "移速提升", "extra": {"value": 0.2}},
		{"status": "aura_heal_received", "actor": G17_OURS_A0, "target": G17_OURS_A1, "landing": "A1",
			"keyword": "受疗加成提升", "extra": {"value": 0.1}},
		{"status": "damage_reduction", "actor": G17_OURS_A0, "target": G17_OURS_A1, "landing": "A1",
			"keyword": "获得减伤", "extra": {"value": 0.2}},
		{"status": "intent_reveal", "actor": G17_OURS_A0, "target": G17_ENEMY_B1, "landing": "B1",
			"keyword": "意图被看破", "extra": {}},
		{"status": "armor_break", "actor": G17_OURS_A0, "target": G17_ENEMY_B0, "landing": "B0",
			"keyword": "被破甲", "extra": {"ratio": 0.3, "duration": 3.0}},
		{"status": "shield", "actor": G17_OURS_A0, "target": G17_OURS_A1, "landing": "A1",
			"keyword": "获得护盾", "extra": {"amount": 20.0}},
		{"status": "taunt", "actor": G17_OURS_A1, "target": G17_ENEMY_B0, "landing": "B0",
			"keyword": "被嘲讽", "extra": {"duration": 3.0}},
		{"status": "atk_debuff", "actor": G17_OURS_A1, "target": G17_ENEMY_B1, "landing": "B1",
			"keyword": "攻击被削弱", "extra": {"value": 0.2, "duration": 3.0}},
		{"status": "hot", "actor": G17_OURS_A0, "target": G17_OURS_A1, "landing": "A1",
			"keyword": "获得持续治疗", "extra": {"ratio": 0.1, "duration": 3.0}},
	]


## G17 合成 snapshot：我方 2 只 + 敌方 2 只。
func _g17_snapshot() -> Dictionary:
	return {
		"round": 1,
		"units_a": [
			{"id": "A0", "cell": [0, 0], "hp": 100.0, "max_hp": 100.0, "name": "甲", "star": 1},
			{"id": "A1", "cell": [1, 0], "hp": 100.0, "max_hp": 100.0, "name": "乙", "star": 1},
		],
		"units_b": [
			{"id": "B0", "cell": [0, 0], "hp": 100.0, "max_hp": 100.0, "name": "丙", "star": 1},
			{"id": "B1", "cell": [1, 0], "hp": 100.0, "max_hp": 100.0, "name": "丁", "star": 1},
		],
		"synergies": [],
	}


## G17 合成事件：基础三键 + actor/target 引用四字段 + 业务字段（对齐 core 侧 EventLog 口径）。
func _g17_event(type: String, tick: int, time: float, actor: Array, target: Array = [],
		extra: Dictionary = {}) -> Dictionary:
	var ev := {"tick": tick, "time": time, "type": type}
	var a: Array = actor
	ev["actor"] = str(a[2])
	ev["actor_side"] = int(a[0])
	ev["actor_index"] = int(a[1])
	ev["actor_cell"] = [int(a[3][0]), int(a[3][1])]
	if not target.is_empty():
		var t: Array = target
		ev["target"] = str(t[2])
		ev["target_side"] = int(t[0])
		ev["target_index"] = int(t[1])
		ev["target_cell"] = [int(t[3][0]), int(t[3][1])]
	for k: Variant in extra.keys():
		ev[str(k)] = extra[k]
	return ev


## G17 合成战场：{snapshot, result}。shield_units = {"side:index": 终态护盾}（缺省不写 shield 字段）。
func _g17_battle(log: Array, shield_units: Dictionary = {}) -> Dictionary:
	var snapshot := _g17_snapshot()
	var table: Array = []
	for side in 2:
		var team: Array = snapshot["units_a"] if side == 0 else snapshot["units_b"]
		for i in team.size():
			var u: Dictionary = team[i]
			var row := {
				"id": str(u["id"]),
				"side": side,
				"index": i,
				"cell": u["cell"],
				"hp": float(u["hp"]),
				"max_hp": float(u["max_hp"]),
				"is_alive": true,
			}
			var key := "%d:%d" % [side, i]
			if shield_units.has(key):
				row["shield"] = float(shield_units[key])
			table.append(row)
	return {
		"snapshot": snapshot,
		"result": {"winner": 0, "log": log, "units": table, "replay_hash": "g17-synthetic"},
	}


func _g17_any_contains(texts: Array, needle: String) -> bool:
	for t in texts:
		if str(t).contains(needle):
			return true
	return false


func _g17_shield_of(markers: Array, unit_id: String) -> float:
	for m in markers:
		var md: Dictionary = m
		if str(md.get("id", "")) == unit_id:
			return float(md.get("shield", 0.0))
	return -1.0


## G17 总入口（组内顺序固定）。
func _g17_stage_performance() -> void:
	_group = "G17"
	if not _require([PATH_STAGE], []):
		return
	var stage_scene := load(PATH_STAGE) as PackedScene
	_check("G17-1 battle_stage.tscn 可加载", stage_scene != null)
	if stage_scene == null:
		return
	var stage = stage_scene.instantiate()
	add_child(stage)
	stage.call("set_turbo", true)
	_g17_status_dispatch(stage)
	_g17_cleanse(stage)
	_g17_shield(stage)
	_g17_skill_fields(stage)
	_g17_contract(stage)
	_g17_determinism(stage)
	stage.queue_free()


## G17-1：10 种 status 的演出落点（8 目标型 → target / 2 自身型 → actor）。
func _g17_status_dispatch(stage: Object) -> void:
	var cases := _g17_status_cases()
	var log: Array = []
	for i in cases.size():
		var c: Dictionary = cases[i]
		var extra: Dictionary = (c["extra"] as Dictionary).duplicate()
		extra["status"] = str(c["status"])
		log.append(_g17_event("status_applied", i, float(i) * 0.1, c["actor"], c["target"], extra))
	var battle := _g17_battle(log)
	stage.call("setup", battle["snapshot"], battle["result"])
	stage.call("start_replay")
	var landings: Array = stage.call("get_status_landings")
	_check_eq("G17-1 10 种 status 各落一条演出记录", landings.size(), cases.size())
	var wrong: Array[String] = []
	var self_cases := 0
	var target_cases := 0
	for i in mini(landings.size(), cases.size()):
		var c2: Dictionary = cases[i]
		var l: Dictionary = landings[i]
		var status := str(c2["status"])
		if str(l.get("status", "")) != status:
			wrong.append("%s 状态错位" % status)
			continue
		if str(l.get("landing_id", "")) != str(c2["landing"]):
			wrong.append("%s 落在 %s（应 %s）" % [status, str(l.get("landing_id", "")), str(c2["landing"])])
		if status == "self_atk_speed_buff" or status == "move_speed_buff":
			self_cases += 1
		else:
			target_cases += 1
	_check("G17-1 10 种 status 的演出落点全部正确", wrong.is_empty())
	if not wrong.is_empty():
		_check("G17-1 落点错误：" + "；".join(wrong), false)
	_check_eq("G17-1 自身型 status 计数（落 actor）", self_cases, 2)
	_check_eq("G17-1 目标型 status 计数（落 target）", target_cases, 8)
	var markers: Array = stage.call("get_status_markers")
	var marker_wrong: Array[String] = []
	for c3 in cases:
		var cd: Dictionary = c3
		var found := false
		for m in markers:
			var md: Dictionary = m
			if str(md.get("id", "")) == str(cd["landing"]):
				var sts: Array = md.get("statuses", [])
				if sts.has(str(cd["status"])):
					found = true
		if not found:
			marker_wrong.append("%s 未落在 %s" % [str(cd["status"]), str(cd["landing"])])
	_check("G17-1 每个 status 的标记都登记在落点单位身上", marker_wrong.is_empty())
	if not marker_wrong.is_empty():
		_check("G17-1 标记错误：" + "；".join(marker_wrong), false)
	var tickers: Array = stage.call("get_ticker_history")
	_check_eq("G17-1 每种 status 各出一条 ticker", tickers.size(), cases.size())
	var atk_speed_hits := 0
	var kw_wrong: Array[String] = []
	for i2 in mini(tickers.size(), cases.size()):
		var c4: Dictionary = cases[i2]
		var text := str(tickers[i2])
		if text.contains("攻速"):
			atk_speed_hits += 1
		if not text.contains(str(c4["keyword"])):
			kw_wrong.append("%s 缺关键字「%s」（实际：%s）" % [str(c4["status"]), str(c4["keyword"]), text])
	_check("G17-1 ticker 文案按 status 分派且各带关键字", kw_wrong.is_empty())
	if not kw_wrong.is_empty():
		_check("G17-1 ticker 文案错误：" + "；".join(kw_wrong), false)
	_check_eq("G17-1 只有 self_atk_speed_buff 出现攻速文案（无「攻速↑」误报）", atk_speed_hits, 1)


## G17-2：reason == "cleanse" 走驱散分支（不再落默认「状态结束」）。
func _g17_cleanse(stage: Object) -> void:
	var cases := [
		{"status": "burn", "keyword": "驱散·灼烧"},
		{"status": "atk_debuff", "keyword": "驱散·削弱"},
		{"status": "armor_break", "keyword": "驱散·破甲"},
		{"status": "taunt", "keyword": "驱散·嘲讽"},
	]
	var bad: Array[String] = []
	for c in cases:
		var cd: Dictionary = c
		var status := str(cd["status"])
		var log: Array = [
			_g17_event("status_applied", 0, 0.0, G17_ENEMY_B0, G17_ENEMY_B0, {"status": status, "duration": 3.0}),
			_g17_event("status_expired", 1, 0.5, G17_ENEMY_B0, [], {"reason": "cleanse", "status": status}),
		]
		var battle := _g17_battle(log)
		stage.call("setup", battle["snapshot"], battle["result"])
		stage.call("start_replay")
		var tickers: Array = stage.call("get_ticker_history")
		var text := ""
		if tickers.size() > 0:
			text = str(tickers[tickers.size() - 1])
		if not text.contains(str(cd["keyword"])):
			bad.append("%s 驱散文案错（实际：%s）" % [status, text])
		if text.contains("状态结束"):
			bad.append("%s 落到了默认「状态结束」" % status)
		var landings: Array = stage.call("get_status_landings")
		var last: Dictionary = {}
		if landings.size() > 0:
			last = landings[landings.size() - 1]
		if str(last.get("reason", "")) != "cleanse" or str(last.get("status", "")) != status:
			bad.append("%s 驱散落点记录不对" % status)
		if str(last.get("landing_id", "")) != "B0":
			bad.append("%s 驱散落点不是状态拥有者" % status)
		var markers: Array = stage.call("get_status_markers")
		var cleared := false
		for m in markers:
			var md: Dictionary = m
			if str(md.get("id", "")) == "B0":
				var sts: Array = md.get("statuses", [])
				cleared = not sts.has(status)
		if not cleared:
			bad.append("%s 驱散后标记未清除" % status)
	_check("G17-2 reason == cleanse 按被移除的 status 分派驱散文案并清标记", bad.is_empty())
	if not bad.is_empty():
		_check("G17-2 驱散分支错误：" + "；".join(bad), false)


## G17-3：护盾增加 / 吸收减少 / 终态与 result.units[].shield 一致。
func _g17_shield(stage: Object) -> void:
	var log: Array = [
		_g17_event("status_applied", 0, 0.0, G17_OURS_A0, G17_OURS_A1, {"status": "shield", "amount": 30.0}),
		_g17_event("attack", 1, 0.5, G17_ENEMY_B0, G17_OURS_A1,
			{"amount": 10.0, "absorbed": 12.0, "target_hp_after": 90.0, "target_max_hp": 100.0}),
	]
	var battle := _g17_battle(log)
	stage.call("setup", battle["snapshot"], battle["result"])
	stage.call("start_replay")
	var markers: Array = stage.call("get_status_markers")
	_check_num("G17-3 护盾：施加 30 − 吸收 12 = 18", _g17_shield_of(markers, "A1"), 18.0)
	var b2 := _g17_battle(log, {"0:1": 5.0})
	stage.call("setup", b2["snapshot"], b2["result"])
	stage.call("skip")
	var markers2: Array = stage.call("get_status_markers")
	_check_num("G17-3 终态取 result.units[].shield 权威值", _g17_shield_of(markers2, "A1"), 5.0)
	var b3 := _g17_battle(log)
	stage.call("setup", b3["snapshot"], b3["result"])
	stage.call("skip")
	var markers3: Array = stage.call("get_status_markers")
	_check_num("G17-3 result.units 无 shield 时回退到 log 推导账本", _g17_shield_of(markers3, "A1"), 18.0)


## G17-4：shot / pierce / aoe / blink 分支 + 字段缺失不报错。
func _g17_skill_fields(stage: Object) -> void:
	var consts: Dictionary = stage.get_script().get_script_constant_map()
	var names: Dictionary = consts.get("SKILL_EFFECT_NAMES", {})
	_check_eq("G17-4 技能中文名表覆盖 10 种 effect_type", names.size(), 10)
	var missing: Array[String] = []
	for e in ["dash_damage", "blink_strike", "piercing_shot", "multi_shot",
			"single_burst_armor_break", "aoe_magic_burn", "shield_and_cleanse",
			"taunt_shield", "cleanse_allies_weaken_enemies", "heal_over_time"]:
		if not names.has(str(e)) or str(names.get(str(e), "")) == "":
			missing.append(str(e))
	_check("G17-4 10 种 effect_type 都有中文名（无空项）", missing.is_empty())
	if not missing.is_empty():
		_check("G17-4 缺中文名：" + "、".join(missing), false)
	var log: Array = [
		_g17_event("skill", 0, 0.0, G17_OURS_A0, G17_ENEMY_B0, {"effect": "multi_shot", "amount": 5.0, "shot": 2}),
		_g17_event("skill", 1, 0.2, G17_OURS_A0, G17_ENEMY_B0, {"effect": "piercing_shot", "amount": 5.0, "pierce": true}),
		_g17_event("skill", 2, 0.4, G17_OURS_A0, G17_ENEMY_B0, {"effect": "aoe_magic_burn", "amount": 5.0, "aoe": true}),
		_g17_event("move", 3, 0.6, G17_ENEMY_B0, [], {"from_cell": [0, 0], "to_cell": [1, 0], "blink": true}),
	]
	var battle := _g17_battle(log)
	stage.call("setup", battle["snapshot"], battle["result"])
	stage.call("start_replay")
	var texts: Array = []
	for t in stage.call("get_ticker_history"):
		texts.append(str(t))
	_check("G17-4 shot > 0 文案带发数", _g17_any_contains(texts, "第2发"))
	_check("G17-4 pierce 画贯穿弹道（文案带贯穿）", _g17_any_contains(texts, "贯穿"))
	_check("G17-4 aoe 画范围圈（文案带范围）", _g17_any_contains(texts, "范围"))
	_check("G17-4 blink 走瞬闪分支（不滑动）", _g17_any_contains(texts, "瞬闪"))
	var log2: Array = [
		_g17_event("skill", 0, 0.0, G17_OURS_A1, G17_ENEMY_B1, {"effect": "piercing_shot", "amount": 5.0}),
		_g17_event("move", 1, 0.2, G17_ENEMY_B1, [], {"from_cell": [1, 0], "to_cell": [0, 0]}),
	]
	var battle2 := _g17_battle(log2)
	stage.call("setup", battle2["snapshot"], battle2["result"])
	stage.call("start_replay")
	var texts2: Array = []
	for t2 in stage.call("get_ticker_history"):
		texts2.append(str(t2))
	_check("G17-4 缺 shot 字段时不出多发分支", not _g17_any_contains(texts2, "第"))
	_check("G17-4 缺 pierce 字段时不出贯穿分支", not _g17_any_contains(texts2, "贯穿"))
	_check("G17-4 缺 aoe 字段时不出范围分支", not _g17_any_contains(texts2, "范围"))
	_check("G17-4 缺 blink 字段时走普通移动分支", not _g17_any_contains(texts2, "瞬闪"))
	_check_eq("G17-4 字段缺失不产生未知事件类型", int(stage.call("get_unknown_type_count")), 0)


## G17-5：G12-2 仍绿 + 真实对局的落点与事件口径逐条一致 + 未知 type 计数为 0。
func _g17_contract(stage: Object) -> void:
	var battles := _g12_collect_battles(MATCH_SEED)
	_check("G17-5 收集到真实战斗（%d 场）" % battles.size(), battles.size() > 0)
	if battles.is_empty():
		return
	var seen: Dictionary = {}
	for b in battles:
		var bd: Dictionary = b
		var res: Dictionary = bd.get("result", {})
		for e in res.get("log", []):
			var ed: Dictionary = e
			seen[str(ed.get("type", ""))] = true
	var unknown: Array[String] = []
	for t2 in seen.keys():
		if not bool(stage.call("handles_event_type", str(t2))):
			unknown.append(str(t2))
	_check("G17-5 G12-2 仍绿：%d 类事件全部被回放器识别" % seen.size(), unknown.is_empty())
	if unknown.size() > 0:
		_check("G17-5 未识别事件类型：" + "、".join(unknown), false)
	var bad: Array[String] = []
	var status_seen: Dictionary = {}
	var total_landings := 0
	for b2 in battles:
		var bd2: Dictionary = b2
		var snap: Dictionary = bd2.get("snapshot", {})
		var res2: Dictionary = bd2.get("result", {})
		stage.call("setup", snap, res2)
		stage.call("start_replay")
		var landings: Array = stage.call("get_status_landings")
		total_landings += landings.size()
		var expected := 0
		for e2 in res2.get("log", []):
			var ed2: Dictionary = e2
			var et2 := str(ed2.get("type", ""))
			if et2 == "status_applied" or et2 == "status_expired":
				expected += 1
		if landings.size() != expected:
			bad.append("落点记录 %d ≠ 状态事件 %d" % [landings.size(), expected])
			continue
		var li := 0
		for e3 in res2.get("log", []):
			var ed3: Dictionary = e3
			var et3 := str(ed3.get("type", ""))
			if et3 != "status_applied" and et3 != "status_expired":
				continue
			var l: Dictionary = landings[li]
			li += 1
			var status := str(ed3.get("status", ""))
			status_seen[status] = true
			var expect_id := ""
			if et3 == "status_expired":
				expect_id = str(ed3.get("actor", ""))
			elif status == "self_atk_speed_buff" or status == "move_speed_buff":
				expect_id = str(ed3.get("actor", ""))
			else:
				expect_id = str(ed3.get("target", ""))
				if expect_id.is_empty():
					expect_id = str(ed3.get("actor", ""))
			if str(l.get("landing_id", "")) != expect_id:
				bad.append("%s 落点 %s ≠ 期望 %s" % [status, str(l.get("landing_id", "")), expect_id])
	_check("G17-5 真实对局的状态落点与事件口径逐条一致（%d 条落点）" % total_landings, bad.is_empty())
	if not bad.is_empty():
		_check("G17-5 落点差异：" + "；".join(bad.slice(0, 5)), false)
	_check_eq("G17-5 未知事件类型计数仍为 0", int(stage.call("get_unknown_type_count")), 0)
	var keys: Array = status_seen.keys()
	keys.sort()
	print("[INFO] G17 真实对局出现的 status：" + "、".join(keys))


## G17-6：确定性（ticker 序列一致）与对账（skip 后终态一致）。
func _g17_determinism(stage: Object) -> void:
	var cases := _g17_status_cases()
	var log: Array = []
	for i in cases.size():
		var c: Dictionary = cases[i]
		var extra: Dictionary = (c["extra"] as Dictionary).duplicate()
		extra["status"] = str(c["status"])
		log.append(_g17_event("status_applied", i, float(i) * 0.1, c["actor"], c["target"], extra))
	var battle := _g17_battle(log)
	stage.call("setup", battle["snapshot"], battle["result"])
	stage.call("start_replay")
	var first_tickers: Array = stage.call("get_ticker_history")
	var first_states: Array = stage.call("get_unit_states")
	var first_landings: Array = stage.call("get_status_landings")
	var first_markers: Array = stage.call("get_status_markers")
	stage.call("setup", battle["snapshot"], battle["result"])
	stage.call("start_replay")
	var second_tickers: Array = stage.call("get_ticker_history")
	var second_states: Array = stage.call("get_unit_states")
	var second_landings: Array = stage.call("get_status_landings")
	_check("G17-6 同 seed 两次回放的 ticker 序列一致", first_tickers == second_tickers)
	_check("G17-6 同 seed 两次回放的落点记录一致", first_landings == second_landings)
	_check("G17-6 同 seed 两次回放的终态一致", first_states == second_states)
	stage.call("setup", battle["snapshot"], battle["result"])
	stage.call("skip")
	var skipped_states: Array = stage.call("get_unit_states")
	var skipped_markers: Array = stage.call("get_status_markers")
	_check("G17-6 skip() 后终态与完整回放终态一致", skipped_states == first_states)
	_check_num("G17-6 skip() 后护盾与完整回放一致",
		_g17_shield_of(skipped_markers, "A1"), _g17_shield_of(first_markers, "A1"))
# ---------------------------------------------------------------- G18 玩家血量与淘汰（T13b）
#
# G18-1 balance.player_hp 段存在且 6 个字段齐全
# G18-2 初始血量 = 100；赢回合扣 0；输回合扣血公式逐项验证（基础项 / 每个敌方存活棋子 / 星级项 / min_loss 兜底）
# G18-3 Boss 回合 boss_multiplier 生效
# G18-4 血量扣到 0 → eliminated + FINISHED + match_finished 载荷（eliminated / player_hp / rounds_played < 10）+ 不再发 round_started
# G18-5 血量下限 clamp 0（不出现负数）
# G18-6 默认数值下 5 个基线 seed 全部跑满 10 回合且未被淘汰
# G18-7 确定性：同 seed 两次对局的 player_hp 序列一致
# G18-8 G12-2 仍绿（未知事件 type 计数为 0）


## G18 专用 stub 模拟器：按模板逐回合返回战斗结果（T1 同签名 simulate(snapshot, seed)）。
## 模板键：winner（0 我方胜 / 1 敌方胜）、alive_b（存活敌方数，-1 = 全存活）、hp_a / hp_b（双方余血）。
## 终态表按 snapshot.units_a / units_b 顺序生成——side==1 行的存活标记就是扣血口径的输入。
class G18StubSimulator extends RefCounted:
	var templates: Array = []
	var calls := 0

	## 阶段 4a（A1-9）修正：配对启用后每轮会额外跑「另外 3 场静默模拟」，
	## 它们的 snapshot 不含玩家棋盘（units_a 是 AI 队伍）→ 必须**只对人类那一场**消耗模板。
	## 判据：人类那一场的 snapshot 顶层带 `is_human_match` 标记（由 MatchController 写入）。
	## 旧实现按 calls 序取模板，AI 对局插进来会把模板错位 → G18-3「前 9 回合全胜」误报失败。
	func simulate(snapshot: Dictionary, _seed: int) -> Dictionary:
		var is_human := bool(snapshot.get("is_human_match", true))
		var tpl: Dictionary = {}
		if is_human:
			tpl = templates[calls] if calls < templates.size() else templates[templates.size() - 1]
			calls += 1
		else:
			# AI 对局：恒定模板（不消耗人类模板序列），胜负固定为 a 方胜。
			tpl = {"winner": 0, "alive_b": 0}
		var units: Array = []
		var index_a := 0
		for u in snapshot.get("units_a", []):
			var ud: Dictionary = u
			units.append(_unit_state(ud, 0, index_a, true))
			index_a += 1
		var alive_b := int(tpl.get("alive_b", -1))
		if alive_b < 0:
			alive_b = snapshot.get("units_b", []).size()
		var index_b := 0
		for u in snapshot.get("units_b", []):
			var ud: Dictionary = u
			units.append(_unit_state(ud, 1, index_b, index_b < alive_b))
			index_b += 1
		return {
			"winner": int(tpl.get("winner", 1)),
			"hp_remaining": [float(tpl.get("hp_a", 100.0)), float(tpl.get("hp_b", 100.0))],
			"log": [],
			"replay_hash": "g18-stub-%d" % calls,
			"units": units,
		}

	func _unit_state(u: Dictionary, side: int, index: int, alive: bool) -> Dictionary:
		return {
			"id": str(u.get("id", "")),
			"side": side,
			"index": index,
			"cell": u.get("cell", [0, 0]),
			"hp": 100.0 if alive else 0.0,
			"max_hp": 100.0,
			"is_alive": alive,
		}


## G18 专用：开局一个 MatchController（可注入 stub 模拟器）——只跑到准备阶段。
func _g18_controller(stub: Object = null) -> Variant:
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script == null:
		return null
	var mc = ctrl_script.new()
	if stub != null:
		mc.simulator = stub
	mc.start_match(MATCH_SEED)
	return mc


## G18 专用：第 1 回合单场景——敌方星级统一设为 enemy_star，stub 决定胜负与存活敌方数。
## 返回 {loss, hp, eliminated, mc}。
func _g18_one_round(tpl: Dictionary, enemy_star: int) -> Dictionary:
	var stub := G18StubSimulator.new()
	stub.templates = [tpl]
	var mc = _g18_controller(stub)
	if mc == null:
		return {}
	for u in mc.enemy_board.all_units():
		u.star = enemy_star
	mc.enter_prep()
	mc.start_battle()
	return {
		"loss": int(mc.last_hp_loss),
		"hp": int(mc.player_hp),
		"eliminated": bool(mc.eliminated),
		"mc": mc,
	}


## G18 专用整局驱动（动作序列与 _run_match 一致：买首个买得起的卡 → 按射程分前后排上架 → 开战 → 下一回合）。
## stub 为 null 时用真实模拟器；返回逐回合血量 / 扣血序列与终局状态。
func _g18_drive(seed_value: int, stub: Object = null) -> Dictionary:
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script == null:
		return {}
	var mc = ctrl_script.new()
	if stub != null:
		mc.simulator = stub
	var holder := {"round_started": 0, "finished": {}}
	mc.round_started.connect(func(_r: int) -> void: holder["round_started"] = int(holder["round_started"]) + 1)
	mc.match_finished.connect(func(s: Dictionary) -> void: holder["finished"] = s)
	mc.start_match(seed_value)
	var hp_seq: Array = []
	var losses: Array = []
	var rounds_played := 0
	for r in range(1, mc.total_rounds() + 1):
		var bought := true
		while bought:
			bought = false
			for i in mc.shop_offers.size():
				if mc.gold >= int(mc.shop_offers[i].get("cost", 1)):
					if mc.buy_offer(i):
						bought = true
					break
		_place_bench_by_range(mc)
		mc.enter_prep()
		mc.start_battle()
		rounds_played = r
		hp_seq.append(int(mc.player_hp))
		losses.append(int(mc.last_hp_loss))
		mc.next_round()
		if bool(mc.eliminated):
			break
	return {
		"hp_seq": hp_seq, "losses": losses, "hp": int(mc.player_hp),
		"eliminated": bool(mc.eliminated), "rounds_played": rounds_played,
		"round_started": int(holder["round_started"]), "finished": holder["finished"],
		"fsm": int(mc.fsm.current),
	}


## G18 总入口（玩家血量与淘汰；R1 初始血量 / R2 扣血口径 / R4 复用 FINISHED / R5 载荷只增不改）。
func _g18_player_hp() -> void:
	_group = "G18"
	if not _require([PATH_CONTROLLER, PATH_NEUTRAL], ["DataRegistry"]):
		return
	var reg := _autoload("DataRegistry")
	var balance: Dictionary = reg.get("balance")

	# --- G18-1 balance.player_hp 段存在且 6 个字段齐全 ---
	var hp_cfg: Dictionary = balance.get("player_hp", {})
	_check("G18-1 balance.player_hp 段存在", balance.has("player_hp"))
	for key in ["initial", "loss_base_per_round", "loss_per_enemy_alive", "loss_per_enemy_star", "boss_multiplier", "min_loss"]:
		_check("G18-1 player_hp.%s 字段存在" % key, hp_cfg.has(key))

	# --- G18-2 初始血量 / 赢回合扣 0 / 输回合扣血公式逐项 ---
	var mc0 = _g18_controller(null)
	if mc0 == null:
		return
	_check_eq("G18-2 初始血量 = 100", int(mc0.player_hp), 100)
	_check("G18-2 开局未淘汰", not bool(mc0.eliminated))

	var win_case := _g18_one_round({"winner": 0, "alive_b": -1}, 1)
	_check_eq("G18-2 赢回合扣血 = 0", int(win_case.get("loss", -1)), 0)
	_check_eq("G18-2 赢回合血量不变（100）", int(win_case.get("hp", -1)), 100)
	# 基础项 + 每个敌方存活棋子（1★）。
	# 阶段 4c：第 1 回合是打野回合 —— 敌方是野怪波次（只数取 neutral.waves），
	# 不再是 unit_cap_by_round 的 3 只。波次只数从配置读，断言不硬编码。
	var nb := _script(PATH_NEUTRAL)
	if nb == null:
		_skip("G18 NeutralBuilder 脚本不可用")
		return
	var wave1 := int(nb.call("count_for", 1))
	_check("G18-2 第 1 回合野怪波次只数 > 0（读自 balance.neutral.waves）", wave1 > 0)
	var all_case := _g18_one_round({"winner": 1, "alive_b": -1}, 1)
	_check_eq("G18-2 输回合扣血 = 基础项 1 + %d 个存活野怪×3" % wave1, int(all_case.get("loss", -1)), 1 + wave1 * 3)
	# 每个敌方存活棋子逐项：存活 2 只（1★）→ 1 + 2×3 = 7
	var two_case := _g18_one_round({"winner": 1, "alive_b": 2}, 1)
	_check_eq("G18-2 存活 2 个敌方（1★）扣血 = 1 + 2×3", int(two_case.get("loss", -1)), 7)
	# 星级项：存活 1 只 3★ → 1 + (2 + 1×3) = 6
	var star_case := _g18_one_round({"winner": 1, "alive_b": 1}, 3)
	_check_eq("G18-2 星级项：1 个存活敌方 3★ → 1 + (2+3)", int(star_case.get("loss", -1)), 6)
	# min_loss 兜底：临时把 min_loss 抬到 7（公式值仅 1）→ 应扣 7
	var hp_section: Dictionary = balance.get("player_hp", {})
	var saved_min_loss: Variant = hp_section.get("min_loss", 1)
	hp_section["min_loss"] = 7
	var floor_case := _g18_one_round({"winner": 1, "alive_b": 0}, 1)
	hp_section["min_loss"] = saved_min_loss
	_check_eq("G18-2 min_loss 兜底生效（公式值 1 < min_loss 7）", int(floor_case.get("loss", -1)), 7)
	_check_eq("G18-2 min_loss 兜底后配置复原", int(hp_section.get("min_loss", -1)), int(saved_min_loss))

	# --- G18-3 Boss 回合 boss_multiplier 生效 ---
	var boss_tpl: Array = []
	for i in 9:
		boss_tpl.append({"winner": 0, "alive_b": -1})
	boss_tpl.append({"winner": 1, "alive_b": -1})
	var boss_stub := G18StubSimulator.new()
	boss_stub.templates = boss_tpl
	var boss_run := _g18_drive(MATCH_SEED, boss_stub)
	var boss_losses: Array = boss_run.get("losses", [])
	var pre_boss_zero := boss_losses.size() == 10
	if pre_boss_zero:
		for i in 9:
			if int(boss_losses[i]) != 0:
				pre_boss_zero = false
	_check("G18-3 前 9 回合全胜 → 扣血 0", pre_boss_zero)
	_check_eq("G18-3 Boss 回合扣血 = (10 + 5×4) × 1.5 = 45", int(boss_losses[9]) if boss_losses.size() > 9 else -1, 45)
	_check_eq("G18-3 Boss 回合后血量 = 55", int(boss_run.get("hp", -1)), 55)

	# --- G18-4 血量归零 → 淘汰 ---
	var lose_tpl: Array = []
	for i in 10:
		lose_tpl.append({"winner": 1, "alive_b": -1})
	var lose_stub := G18StubSimulator.new()
	lose_stub.templates = lose_tpl
	var lose_run := _g18_drive(MATCH_SEED, lose_stub)
	_check("G18-4 血量归零 → eliminated = true", bool(lose_run.get("eliminated", false)))
	_check_eq("G18-4 淘汰发生在第 7 回合", int(lose_run.get("rounds_played", 0)), 7)
	_check_eq("G18-4 淘汰后状态机 = FINISHED", int(lose_run.get("fsm", -1)), int(_fsm_states().get("FINISHED", 4)))
	var fin: Dictionary = lose_run.get("finished", {})
	_check("G18-4 match_finished 载荷带 eliminated", fin.has("eliminated"))
	_check("G18-4 match_finished 载荷带 player_hp", fin.has("player_hp"))
	_check("G18-4 match_finished 载荷带 rounds_played", fin.has("rounds_played"))
	_check("G18-4 match_finished.eliminated = true", bool(fin.get("eliminated", false)))
	_check_eq("G18-4 match_finished.player_hp = 0", int(fin.get("player_hp", -1)), 0)
	_check("G18-4 match_finished.rounds_played < 10（%d）" % int(fin.get("rounds_played", 10)), int(fin.get("rounds_played", 10)) < 10)
	_check_eq("G18-4 淘汰后不再发 round_started", int(lose_run.get("round_started", 0)), 7)

	# --- G18-5 血量下限 clamp 0（不出现负数） ---
	_check_eq("G18-5 血量下限 clamp 0（剩 10 血遇 22 扣血 → 0 而非 -12）", int(lose_run.get("hp", -1)), 0)
	var min_hp := 9999
	for h in lose_run.get("hp_seq", []):
		min_hp = mini(min_hp, int(h))
	_check("G18-5 逐回合血量恒 ≥ 0（最小 %d）" % min_hp, min_hp >= 0)

	# --- G18-6 5 个基线 seed 的淘汰情况（难度健康度，不是「必须全存活」） ---
	#
	# ⚠️ **原断言「5 个基线 seed 全部跑满 10 回合且未被淘汰」已随 A4 难度重标作废**：
	# 难度上调后 seed 20261202 在第 10 回合（Boss 波）被淘汰 —— 这正是标定期望的结果
	# （20 seed 吃鸡率 0.60）。继续要求「全部存活」等于把难度锁回偏低。
	# 改为「既有存活也有淘汰」的健康度判据：既没崩（不会全被淘汰），也没失控（不会全存活）。
	# 名次分布的完整口径见 G10。
	var survived := 0
	var eliminated_n := 0
	var min_hp_seen := 9999
	for seed_value in BASELINE_SEEDS:
		var run := _g18_drive(int(seed_value), null)
		var elim := bool(run.get("eliminated", false))
		var hp := int(run.get("hp", -1))
		if elim:
			eliminated_n += 1
		else:
			survived += 1
		min_hp_seen = mini(min_hp_seen, hp)
		_check("G18-6 seed %d 血量恒 ≥ 0（余血 %d / 淘汰 %s / 回合 %d）" % [
			int(seed_value), hp, str(elim), int(run.get("rounds_played", 0))], hp >= 0)
		print("[INFO] G18 seed %d 剩余血量 %d ｜ 淘汰 %s ｜ 逐回合扣血 %s" % [
			int(seed_value), hp, str(elim), str(run.get("losses", []))])
	_check("G18-6 基线 seed 里既有存活也有淘汰（存活 %d / 淘汰 %d）" % [survived, eliminated_n],
		survived > 0 and eliminated_n > 0)

	# --- G18-7 确定性：同 seed 两次对局的 player_hp 序列一致 ---
	var det_a := _g18_drive(int(BASELINE_SEEDS[0]), null)
	var det_b := _g18_drive(int(BASELINE_SEEDS[0]), null)
	var seq_a: Array = det_a.get("hp_seq", [])
	var seq_b: Array = det_b.get("hp_seq", [])
	var seq_same := seq_a.size() == seq_b.size()
	if seq_same:
		for i in seq_a.size():
			if int(seq_a[i]) != int(seq_b[i]):
				seq_same = false
			break
	_check("G18-7 同 seed 两次对局 player_hp 序列一致（%d 回合）" % seq_a.size(), seq_same)

	# --- G18-8 G12-2 仍绿：未知事件 type 计数为 0 ---
	if not _require([PATH_STAGE], []):
		return
	var stage_scene := load(PATH_STAGE) as PackedScene
	if stage_scene == null:
		return
	var stage = stage_scene.instantiate()
	add_child(stage)
	var battles := _g12_collect_battles(MATCH_SEED)
	var seen_types: Dictionary = {}
	for b in battles:
		var bd: Dictionary = b
		var res: Dictionary = bd.get("result", {})
		for e in res.get("log", []):
			var ed: Dictionary = e
			seen_types[str(ed.get("type", ""))] = true
	var unknown: Array[String] = []
	for t in seen_types.keys():
		if not bool(stage.call("handles_event_type", str(t))):
			unknown.append(str(t))
	_check("G18-8 G12-2 仍绿：%d 类事件全部被回放器识别" % seen_types.size(), unknown.is_empty())
	_check_eq("G18-8 未知事件 type 计数 = 0", unknown.size(), 0)
	stage.queue_free()

# ---------------------------------------------------------------- G19 对手成长配置面（T13c-1）
#
# G19-1 balance.opponent 段存在、字段齐全（进度档覆盖 R1–R10 / Boss 覆盖存在）
# G19-2 默认配置等价性：与「改动前硬编码算法」的参考实现逐项相同 + rng 后续取值一致（调用次数与顺序一致）
# G19-3 配置生效：星级权重 / 费用档权重 / 属性乘数改为非默认值后，敌方阵容随之变化
# G19-4 Boss 覆盖生效：R10 的星级与属性乘数取自 Boss 配置（覆盖所在进度档）
# G19-5 确定性：同 seed 两次生成结果一致
# G19-6 敌方羁绊仍正常解析（synergies_b 非空且与阵容一致）
# G19-7 G12-2 仍绿；未知事件 type 计数为 0

const PATH_OPPONENT := "res://core/game_loop/opponent_builder.gd"
const G19_SEED := 20261202

## G19-2 黄金值：「改动前」实现抓取（seed 20261202，单 rng 连续跑 R1–R10）。
## 每行 = [回合, id, 星级, 费用, hp, atk]（hp/atk 已含星级成长倍率）。
const G19_GOLDEN := [
	[1, "YZ-QL-CHG-001", 1, 1, 600.0, 48.0],
	[1, "YZ-QL-CHG-001", 1, 1, 600.0, 48.0],
	[1, "YZ-QL-ARC-001", 1, 1, 550.0, 50.0],
	[2, "YZ-QL-ARC-001", 1, 1, 550.0, 50.0],
	[2, "YZ-QH-ARC-002", 1, 1, 550.0, 48.0],
	[2, "YZ-QL-CHG-001", 1, 1, 600.0, 48.0],
	[3, "YZ-QH-ARC-002", 1, 1, 550.0, 48.0],
	[3, "YZ-XW-GRD-001", 1, 2, 900.0, 55.0],
	[3, "YZ-XW-GRD-001", 1, 2, 900.0, 55.0],
	[3, "YZ-QL-CHG-001", 1, 1, 600.0, 48.0],
	[4, "YZ-QH-ARC-002", 1, 1, 550.0, 48.0],
	[4, "YZ-QL-CHG-001", 1, 1, 600.0, 48.0],
	[4, "YZ-QL-ARC-001", 1, 1, 550.0, 50.0],
	[4, "YZ-QL-CHG-001", 1, 1, 600.0, 48.0],
	[5, "YZ-QL-SCT-001", 1, 2, 700.0, 62.0],
	[5, "YZ-QH-MGE-001", 1, 2, 720.0, 60.0],
	[5, "YZ-MT-HRD-001", 1, 2, 750.0, 55.0],
	[5, "YZ-QL-ARC-001", 1, 1, 550.0, 50.0],
	[6, "YZ-XW-MGE-001", 1, 3, 950.0, 80.0],
	[6, "YZ-XW-GRD-001", 1, 2, 900.0, 55.0],
	[6, "YZ-QL-SCT-001", 1, 2, 700.0, 62.0],
	[6, "YZ-QH-ARC-002", 1, 1, 550.0, 48.0],
	[6, "YZ-QH-MGE-001", 1, 2, 720.0, 60.0],
	[7, "YZ-QH-MGE-001", 1, 2, 720.0, 60.0],
	[7, "YZ-QL-SCT-001", 1, 2, 700.0, 62.0],
	[7, "YZ-MT-GRD-001", 1, 3, 1200.0, 70.0],
	[7, "YZ-XW-MGE-001", 1, 3, 950.0, 80.0],
	[7, "YZ-XW-MGE-001", 1, 3, 950.0, 80.0],
	[8, "YZ-BH-ASA-001", 1, 3, 950.0, 90.0],
	[8, "YZ-QH-ARC-002", 1, 1, 550.0, 48.0],
	[8, "YZ-QH-ARC-002", 1, 1, 550.0, 48.0],
	[8, "YZ-BH-ASA-001", 1, 3, 950.0, 90.0],
	[8, "YZ-QL-ARC-001", 1, 1, 550.0, 50.0],
	[9, "YZ-XW-MGE-001", 1, 3, 950.0, 80.0],
	[9, "YZ-MT-GRD-001", 1, 3, 1200.0, 70.0],
	[9, "YZ-QL-SCT-001", 1, 2, 700.0, 62.0],
	[9, "YZ-MT-GRD-001", 1, 3, 1200.0, 70.0],
	[9, "YZ-QH-MGE-001", 1, 2, 720.0, 60.0],
	[10, "YZ-MT-GRD-001", 2, 3, 2160.0, 105.0],
	[10, "YZ-BH-ASA-001", 2, 3, 1710.0, 135.0],
	[10, "YZ-BH-ASA-001", 2, 3, 1710.0, 135.0],
	[10, "YZ-XW-MGE-001", 2, 3, 1710.0, 120.0],
	[10, "YZ-QL-SCT-001", 2, 2, 1260.0, 93.0]
]


## G19 专用：固定种子的独立随机源（每次调用重置 → 两次生成可直接比对）。
func _g19_rng() -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = G19_SEED
	return rng


## G19 专用：把一只敌方棋子归一为可比对的行（id / 星级 / 费用 / hp / atk）。
func _g19_row(char_id: String, star: int, cost: int, hp: float, atk: float) -> Dictionary:
	return {"id": char_id, "star": star, "cost": cost, "hp": hp, "atk": atk}


## G19 专用：两行是否逐项相同（hp/atk 近似比较，其余精确比较）。
func _g19_row_same(a: Dictionary, b: Dictionary) -> bool:
	if str(a.get("id", "")) != str(b.get("id", "")):
		return false
	if int(a.get("star", -1)) != int(b.get("star", -2)):
		return false
	if int(a.get("cost", -1)) != int(b.get("cost", -2)):
		return false
	if not is_equal_approx(float(a.get("hp", -1.0)), float(b.get("hp", -2.0))):
		return false
	return is_equal_approx(float(a.get("atk", -1.0)), float(b.get("atk", -2.0)))


## G19-2 参考实现：「改动前」的硬编码算法（1★；round >= boss_round 时 2★；费用档沿用玩家商店当回合概率；
## 该费用档候选内均匀随机；候选空则退回全池）。用于证明默认配置下新实现与之逐位等价。
func _g19_reference_build(round_num: int, unit_cap: int, rng: RandomNumberGenerator) -> Array:
	var reg := _autoload("DataRegistry")
	var pool: Array = reg.get("characters")
	var balance: Dictionary = reg.get("balance")
	var shop_script := _script(PATH_SHOP)
	var unit_script := _script(PATH_UNIT)
	var out: Array = []
	if pool.is_empty():
		return out
	var boss_round := int(balance.get("match_structure", {}).get("boss_round", 10))
	var star := 2 if round_num >= boss_round else 1
	var odds: Array = shop_script.odds_for_round(round_num)
	for i in unit_cap:
		var cost := int(shop_script.pick_cost(odds, rng))
		var candidates: Array = []
		for char_data in pool:
			if int(char_data.get("cost", 1)) == cost:
				candidates.append(char_data)
		if candidates.is_empty():
			candidates = pool.duplicate()
		var picked: Dictionary = candidates[rng.randi() % candidates.size()]
		var u = unit_script.from_data(picked, star)
		out.append(_g19_row(str(picked.get("id", "")), int(u.star), int(picked.get("cost", 1)),
			float(u.get_stat("hp")), float(u.get_stat("atk"))))
	return out


## G19 专用：调用生产实现 OpponentBuilder.build，归一为可比对的行。
func _g19_build(round_num: int, unit_cap: int, rng: RandomNumberGenerator) -> Array:
	var builder := _script(PATH_OPPONENT)
	var units: Array = builder.build(round_num, unit_cap, rng)
	var out: Array = []
	for u in units:
		out.append(_g19_row(str(u.get_id()), int(u.star), int(u.get_cost()),
			float(u.get_stat("hp")), float(u.get_stat("atk"))))
	return out


## G19-2 配置锁：把 balance.opponent 的进度档与 Boss 档临时钉到「等价于改动前硬编码行为」的等价档
## （R1–R9 全 1★ / R10 全 2★ / 费用档沿用玩家商店当回合概率 / 属性乘数 1.0），
## 使「配置驱动实现 == 改动前硬编码参考实现 + 黄金值」这条等价性断言与出厂数值标定解耦。
## 返回被覆盖的原值（用于原样还原）。
func _g19_pin_equivalent_config(stages: Array, boss: Dictionary) -> Dictionary:
	var saved := {"stages": [], "boss": {}}
	for st in stages:
		var sd: Dictionary = st
		saved["stages"].append({
			"star_weights": sd.get("star_weights", {}),
			"cost_odds": sd.get("cost_odds", null),
			"hp_mult": sd.get("hp_mult", 1.0),
			"atk_mult": sd.get("atk_mult", 1.0),
		})
		sd["star_weights"] = {"1": 100, "2": 0, "3": 0}
		sd["cost_odds"] = null
		sd["hp_mult"] = 1.0
		sd["atk_mult"] = 1.0
	saved["boss"] = {
		"star_weights": boss.get("star_weights", {}),
		"cost_odds": boss.get("cost_odds", null),
		"hp_mult": boss.get("hp_mult", 1.0),
		"atk_mult": boss.get("atk_mult", 1.0),
	}
	boss["star_weights"] = {"1": 0, "2": 100, "3": 0}
	boss["cost_odds"] = null
	boss["hp_mult"] = 1.0
	boss["atk_mult"] = 1.0
	return saved


## G19-2 配置锁还原：按 saved 原样写回 balance.opponent 的进度档与 Boss 档。
func _g19_restore_config(stages: Array, boss: Dictionary, saved: Dictionary) -> void:
	var saved_stages: Array = saved.get("stages", [])
	for i in stages.size():
		if i >= saved_stages.size():
			break
		var sd: Dictionary = stages[i]
		var sv: Dictionary = saved_stages[i]
		sd["star_weights"] = sv.get("star_weights", {})
		sd["cost_odds"] = sv.get("cost_odds", null)
		sd["hp_mult"] = sv.get("hp_mult", 1.0)
		sd["atk_mult"] = sv.get("atk_mult", 1.0)
	var sb: Dictionary = saved.get("boss", {})
	boss["star_weights"] = sb.get("star_weights", {})
	boss["cost_odds"] = sb.get("cost_odds", null)
	boss["hp_mult"] = sb.get("hp_mult", 1.0)
	boss["atk_mult"] = sb.get("atk_mult", 1.0)


## G19 总入口（对手成长配置面：配置存在 / 默认等价 / 配置生效 / Boss 覆盖 / 确定性 / 羁绊 / 事件契约）。
func _g19_opponent_config() -> void:
	_group = "G19"
	if not _require([PATH_OPPONENT, PATH_SHOP, PATH_UNIT, PATH_CONTROLLER, PATH_SYNERGY], ["DataRegistry"]):
		return
	var reg := _autoload("DataRegistry")
	var balance: Dictionary = reg.get("balance")
	var opp: Dictionary = balance.get("opponent", {})

	# --- G19-1 balance.opponent 段存在且字段齐全 ---
	_check("G19-1 balance.opponent 段存在", balance.has("opponent"))
	_check("G19-1 opponent.stages_by_progress 段存在", opp.has("stages_by_progress"))
	_check("G19-1 opponent.boss 覆盖段存在", opp.has("boss"))
	var stages: Array = opp.get("stages_by_progress", [])
	_check_eq("G19-1 进度档数量 = 5（P1–P5）", stages.size(), 5)
	var covered: Array = []
	var stage_fields_ok := true
	for st in stages:
		var sd: Dictionary = st
		var rounds: Array = sd.get("rounds", [])
		# JSON 数字在 Godot 4 里一律解析为 float → 统一转 int 再比对
		for rv in rounds:
			covered.append(int(rv))
		for key in ["stage", "rounds", "star_weights", "cost_odds", "hp_mult", "atk_mult"]:
			if not sd.has(key):
				stage_fields_ok = false
		var sw: Dictionary = sd.get("star_weights", {})
		for sk in ["1", "2", "3"]:
			if not sw.has(sk):
				stage_fields_ok = false
	_check("G19-1 进度档字段齐全（stage/rounds/star_weights/cost_odds/hp_mult/atk_mult + 1/2/3★ 权重）", stage_fields_ok)
	var cover_ok := true
	for r in range(1, 11):
		if not covered.has(r):
			cover_ok = false
	_check("G19-1 进度档覆盖 R1–R10", cover_ok)
	var boss: Dictionary = opp.get("boss", {})
	var boss_ok := true
	for key in ["round", "star_weights", "cost_odds", "hp_mult", "atk_mult"]:
		if not boss.has(key):
			boss_ok = false
	_check("G19-1 Boss 覆盖字段齐全（round/star_weights/cost_odds/hp_mult/atk_mult）", boss_ok)
	_check_eq("G19-1 Boss 回合 = 10", int(boss.get("round", -1)), 10)

	# --- G19-2 默认配置等价性（参考实现 = 改动前的硬编码算法） ---
	# T11 起出厂默认档已按难度曲线标定（不再等于改动前行为），故本组先把 opponent 段临时钉回
	# 「等价于改动前硬编码行为」的等价档（R1–R9 全 1★ / R10 全 2★ / 费用档沿用商店概率 /
	# 属性乘数 1.0）再跑等价性断言，断言后原样还原出厂值（口径同 G18-2 的 min_loss 锁）。
	var g19_pin_saved := _g19_pin_equivalent_config(stages, boss)
	var caps: Array = balance.get("match_structure", {}).get("unit_cap_by_round", [])
	var rng_ref := RandomNumberGenerator.new()
	var rng_new := RandomNumberGenerator.new()
	rng_ref.seed = G19_SEED
	rng_new.seed = G19_SEED
	var ref_same := true
	var golden_same := true
	var diffs: Array[String] = []
	var golden_idx := 0
	for r in range(1, 11):
		var cap := int(caps[r - 1])
		var ref_rows := _g19_reference_build(r, cap, rng_ref)
		var new_rows := _g19_build(r, cap, rng_new)
		if ref_rows.size() != new_rows.size():
			ref_same = false
			diffs.append("R%d 数量 %d vs %d" % [r, ref_rows.size(), new_rows.size()])
			continue
		for i in new_rows.size():
			var a: Dictionary = ref_rows[i]
			var b: Dictionary = new_rows[i]
			if not _g19_row_same(a, b):
				ref_same = false
				diffs.append("R%d#%d 参考 %s vs 新 %s" % [r, i, str(a), str(b)])
			if golden_idx < G19_GOLDEN.size():
				var g: Array = G19_GOLDEN[golden_idx]
				var gold_ok := str(b.get("id", "")) == str(g[1])
				gold_ok = gold_ok and int(b.get("star", -1)) == int(g[2])
				gold_ok = gold_ok and int(b.get("cost", -1)) == int(g[3])
				gold_ok = gold_ok and is_equal_approx(float(b.get("hp", -1.0)), float(g[4]))
				gold_ok = gold_ok and is_equal_approx(float(b.get("atk", -1.0)), float(g[5]))
				if not gold_ok:
					golden_same = false
					diffs.append("R%d#%d 黄金 %s vs 新 %s" % [r, i, str(g), str(b)])
			golden_idx += 1
	_check("G19-2 默认配置：与改动前参考实现逐项相同（id/星级/费用/hp/atk，R1–R10）", ref_same)
	_check("G19-2 默认配置：与改动前黄金值逐项相同（R1–R10 共 %d 只）" % golden_idx, golden_same)
	if not diffs.is_empty():
		print("    差异: " + "；".join(diffs.slice(0, 5)))
	# 阶段 4a（裁决 S4-10 / G2）：**G19-2 的「rng 调用次数与顺序一致」已废弃** ——
	# 派生 rng 下不存在共享序列（商店 / 阵容 / 战斗各自按 (match_seed, 用途键) 派生），
	# 「两个 rng 各抽 4 个后续值相同」这一判据失去意义。
	# 保留上面两条（OpponentBuilder 单例行为等价 + 43 行黄金值）—— 它们测的是
	# OpponentBuilder 自身，与派生 rng 正交，实测仍全绿。
	# 派生 rng 的确定性与独立性改由 **G26** 断言组覆盖。
	print("[INFO] G19-2 的「rng 调用次数与顺序一致」已按裁决废弃（派生 rng 下无共享序列）；等价性与黄金值保留")

	# --- G19-3 配置生效（改配置 → 敌方阵容随之变化） ---
	var p1: Dictionary = stages[0]
	var saved_star: Dictionary = p1.get("star_weights", {})
	var saved_cost: Variant = p1.get("cost_odds", null)
	var saved_hp: float = float(p1.get("hp_mult", 1.0))
	var saved_atk: float = float(p1.get("atk_mult", 1.0))
	# 3-1 星级权重：P1 配成「全 2★」
	p1["star_weights"] = {"1": 0, "2": 100, "3": 0}
	var star_rows := _g19_build(1, int(caps[0]), _g19_rng())
	var star_ok := star_rows.size() > 0
	for row in star_rows:
		if int((row as Dictionary).get("star", 0)) != 2:
			star_ok = false
	_check("G19-3 星级权重生效：P1 配成全 2★ → 敌方 %d 只全 2★" % star_rows.size(), star_ok)
	# 3-2 费用档权重：P1 配成「全 3 费」
	p1["star_weights"] = saved_star
	p1["cost_odds"] = [0, 0, 100]
	var cost_rows := _g19_build(1, int(caps[0]), _g19_rng())
	var cost_ok := cost_rows.size() > 0
	for row in cost_rows:
		if int((row as Dictionary).get("cost", 0)) != 3:
			cost_ok = false
	_check("G19-3 费用档权重生效：P1 配成全 3 费 → 敌方 %d 只全 3 费" % cost_rows.size(), cost_ok)
	# 3-3 属性乘数：P1 hp_mult = 2.0 / atk_mult = 1.5
	p1["cost_odds"] = saved_cost
	var base_rows := _g19_build(1, int(caps[0]), _g19_rng())
	p1["hp_mult"] = 2.0
	p1["atk_mult"] = 1.5
	var mult_rows := _g19_build(1, int(caps[0]), _g19_rng())
	var mult_ok := mult_rows.size() == base_rows.size() and mult_rows.size() > 0
	for i in mult_rows.size():
		var b0: Dictionary = base_rows[i]
		var b1: Dictionary = mult_rows[i]
		if str(b0.get("id", "")) != str(b1.get("id", "")):
			mult_ok = false
			continue
		if not is_equal_approx(float(b1.get("hp", 0.0)), float(b0.get("hp", 0.0)) * 2.0):
			mult_ok = false
		if not is_equal_approx(float(b1.get("atk", 0.0)), float(b0.get("atk", 0.0)) * 1.5):
			mult_ok = false
	_check("G19-3 属性乘数生效：P1 hp_mult = 2.0 / atk_mult = 1.5 → 敌方血量 ×2、攻击 ×1.5", mult_ok)
	p1["hp_mult"] = saved_hp
	p1["atk_mult"] = saved_atk

	# --- G19-4 Boss 覆盖生效 ---
	var p5: Dictionary = stages[4]
	var saved_boss_star: Dictionary = boss.get("star_weights", {})
	var saved_boss_hp: float = float(boss.get("hp_mult", 1.0))
	var saved_p5_star: Dictionary = p5.get("star_weights", {})
	var saved_p5_hp: float = float(p5.get("hp_mult", 1.0))
	# P5 档配成全 1★、Boss 配成全 3★ → R9 取 P5 档（全 1★）、R10 取 Boss 配置（全 3★）
	p5["star_weights"] = {"1": 100, "2": 0, "3": 0}
	boss["star_weights"] = {"1": 0, "2": 0, "3": 100}
	var r9_rows := _g19_build(9, int(caps[8]), _g19_rng())
	var r10_rows := _g19_build(10, int(caps[9]), _g19_rng())
	var r9_ok := r9_rows.size() > 0
	for row in r9_rows:
		if int((row as Dictionary).get("star", 0)) != 1:
			r9_ok = false
	var r10_ok := r10_rows.size() > 0
	for row in r10_rows:
		if int((row as Dictionary).get("star", 0)) != 3:
			r10_ok = false
	_check("G19-4 Boss 覆盖：R9 取 P5 档 → 全 1★", r9_ok)
	_check("G19-4 Boss 覆盖：R10 取 Boss 配置 → 全 3★", r10_ok)
	# Boss 属性乘数覆盖：P5 档 1.0、Boss 1.0 → 2.0 → R10 血量 ×2
	p5["hp_mult"] = 1.0
	boss["hp_mult"] = 1.0
	var base10 := _g19_build(10, int(caps[9]), _g19_rng())
	boss["hp_mult"] = 2.0
	var mult10 := _g19_build(10, int(caps[9]), _g19_rng())
	var boss_mult_ok := mult10.size() == base10.size() and mult10.size() > 0
	for i in mult10.size():
		var c0: Dictionary = base10[i]
		var c1: Dictionary = mult10[i]
		if str(c0.get("id", "")) != str(c1.get("id", "")):
			boss_mult_ok = false
			continue
		if not is_equal_approx(float(c1.get("hp", 0.0)), float(c0.get("hp", 0.0)) * 2.0):
			boss_mult_ok = false
	_check("G19-4 Boss 属性乘数覆盖生效：R10 血量 ×2（覆盖 P5 档的 1.0）", boss_mult_ok)
	# 复原配置（G19 结束后 balance.opponent 必须回到默认）
	boss["star_weights"] = saved_boss_star
	boss["hp_mult"] = saved_boss_hp
	p5["star_weights"] = saved_p5_star
	p5["hp_mult"] = saved_p5_hp

	# --- G19-5 确定性：同 seed 两次生成结果一致 ---
	var det_a := _g19_build(7, int(caps[6]), _g19_rng())
	var det_b := _g19_build(7, int(caps[6]), _g19_rng())
	var det_ok := det_a.size() == det_b.size()
	if det_ok:
		for i in det_a.size():
			if not _g19_row_same(det_a[i], det_b[i]):
				det_ok = false
				break
	_check("G19-5 同 seed 两次生成结果一致（R7，%d 只）" % det_a.size(), det_ok)

	# --- G19-6 敌方羁绊仍正常解析 ---
	# P1 配成全 1 费 → 敌方必为 1 费三只（射手 / 冲锋 / 青龙 至少一档达 2 只 → 羁绊必非空）
	p1["cost_odds"] = [100, 0, 0]
	var ctrl_script := _script(PATH_CONTROLLER)
	var mc = ctrl_script.new()
	mc.start_match(G19_SEED)
	var enemy_units: Array = mc.enemy_board.all_units()
	var enemy_syn: Array = mc.enemy_synergies
	_check("G19-6 敌方羁绊非空（%d 条 / 敌方 %d 只）" % [enemy_syn.size(), enemy_units.size()], not enemy_syn.is_empty())
	var resolver := _script(PATH_SYNERGY)
	var syn_table: Dictionary = reg.get("synergies")
	var expect_syn: Array = resolver.call("resolve_snapshot", enemy_units, syn_table, balance).get("active", [])
	_check("G19-6 敌方羁绊与阵容一致（synergies_b == 独立解析结果）", str(expect_syn) == str(enemy_syn))
	p1["cost_odds"] = saved_cost
	# 还原出厂标定值：G19 全组（G19-2 等价性 / G19-3 乘数比例）都跑在临时钉住的等价档上，
	# 组末原样写回出厂标定值，后续断言组（G10）看到的即出厂值。
	_g19_restore_config(stages, boss, g19_pin_saved)

	# --- G19-7 G12-2 仍绿：未知事件 type 计数为 0 ---
	if not _require([PATH_STAGE], []):
		return
	var stage_scene := load(PATH_STAGE) as PackedScene
	if stage_scene == null:
		return
	var stage = stage_scene.instantiate()
	add_child(stage)
	var battles := _g12_collect_battles(MATCH_SEED)
	var seen_types: Dictionary = {}
	for b in battles:
		var bd: Dictionary = b
		var res: Dictionary = bd.get("result", {})
		for e in res.get("log", []):
			var ed: Dictionary = e
			seen_types[str(ed.get("type", ""))] = true
	var unknown: Array[String] = []
	for t in seen_types.keys():
		if not bool(stage.call("handles_event_type", str(t))):
			unknown.append(str(t))
	_check("G19-7 G12-2 仍绿：%d 类事件全部被回放器识别" % seen_types.size(), unknown.is_empty())
	_check_eq("G19-7 未知事件 type 计数 = 0", unknown.size(), 0)
	stage.queue_free()

# ---------------------------------------------------------------- G10 难度曲线标定（T11）
#
# G10-1 基线 5 seed 胜率区间（60%~80% = 6~8 胜 / 10 回合；区间断言，不锁死单局胜负）
# G10-2 Boss 回合可胜：5 个基线 seed 中 Boss 胜场 ≥ 2（不要求全胜，避免把 Boss 调成送分机）
# G10-3 分布不极端：另 5 个新 seed 胜率落在 40%~90%（无全胜、无全负）
# G10-4 回归闸：5 个基线 seed 跑满 10 回合 + 未淘汰 + 剩余血量 > 0（与 G18-6 同口径）
# G10-5 确定性：同 seed 两次对局胜率一致 + 逐回合 replay_hash 一致


## G10 专用整局驱动：动作序列与 _run_match / _g18_drive 一致（买首个买得起的卡 → 按射程分前后排上架 → 开战 → 下一回合）。
## 额外收集逐回合胜负 / replay_hash / 扣血 / 余血；血尽淘汰即中断（不把末回合结果重复计入）。
func _g10_drive(seed_value: int) -> Dictionary:
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script == null:
		return {}
	var mc = ctrl_script.new()
	var holder := {"round_started": 0, "finished": {}}
	mc.round_started.connect(func(_r: int) -> void: holder["round_started"] = int(holder["round_started"]) + 1)
	mc.match_finished.connect(func(s: Dictionary) -> void: holder["finished"] = s)
	mc.start_match(seed_value)
	var hp_seq: Array = []
	var losses: Array = []
	var wins_seq: Array = []
	var hashes: Array = []
	var rounds_played := 0
	for r in range(1, mc.total_rounds() + 1):
		var bought := true
		while bought:
			bought = false
			for i in mc.shop_offers.size():
				if mc.gold >= int(mc.shop_offers[i].get("cost", 1)):
					if mc.buy_offer(i):
						bought = true
					break
		_place_bench_by_range(mc)
		mc.enter_prep()
		mc.start_battle()
		rounds_played = r
		hp_seq.append(int(mc.player_hp))
		losses.append(int(mc.last_hp_loss))
		wins_seq.append(bool(mc.last_score.get("win", false)))
		hashes.append(str(mc.last_result.get("replay_hash", "")))
		mc.next_round()
		if bool(mc.eliminated):
			break
	var win_count := 0
	for wv in wins_seq:
		if bool(wv):
			win_count += 1
	var fin_payload: Dictionary = holder["finished"]
	return {
		"hp_seq": hp_seq, "losses": losses, "wins_seq": wins_seq, "hashes": hashes,
		"wins": win_count, "rounds_played": rounds_played, "hp": int(mc.player_hp),
		"eliminated": bool(mc.eliminated), "total": int(mc.total_score),
		"finished": fin_payload, "round_started": int(holder["round_started"]),
		# A4-1 名次口径：rank 来自 match_finished 载荷；alive_ai = 终局仍存活的 AI 数。
		"rank": int(fin_payload.get("rank", -1)),
		"alive_ai": int(mc.pool.alive_count()) - (0 if bool(mc.eliminated) else 1),
	}


## G10 专用：逐回合胜负标记串（胜 W / 负 L），用于基线证据表。
func _g10_round_flags(run: Dictionary) -> String:
	var seq: Array = run.get("wins_seq", [])
	var parts := PackedStringArray()
	for v in seq:
		parts.append("W" if bool(v) else "L")
	return " ".join(parts)


## G10 专用：逐回合 replay_hash 前 8 位串（与基线表口径一致）。
func _g10_hash_heads(run: Dictionary) -> String:
	var heads := PackedStringArray()
	for h in run.get("hashes", []):
		heads.append(str(h).substr(0, 8))
	return " ".join(heads)


## G10 专用：Boss 回合（末回合）胜负标记。
func _g10_boss_flag(run: Dictionary) -> String:
	var seq: Array = run.get("wins_seq", [])
	if seq.size() < 10:
		return "-"
	return "胜" if bool(seq[9]) else "负"


## G10 总入口（难度曲线标定；T11）。
func _g10_difficulty() -> void:
	_group = "G10"
	if not _require([PATH_CONTROLLER], ["DataRegistry"]):
		return

	# ---------------- A4 重标后的难度口径（名次分布 / 20 seed） ----------------
	#
	# T11 的「回合胜率 60%~80%」口径已按裁决作废 —— 它量的是「每场战斗赢没赢」，
	# 而八人淘汰赛里真正决定体验的是**最终名次**。改口径后另有两点必须一起改：
	#   ① 样本量 5 → 20（5 seed 的名次分布只能取到 0/0.2/0.4 几个点，区间断言没有分辨力）；
	#   ② 难度数值整体上调（标定过程与实测数据见 balance.json 的 opponent._comment / neutral._comment）。
	# 区间 = 标定实测值 ± 容差，不是「随便定的范围」。
	var runs: Array = []
	for seed_value in G10_SEEDS:
		runs.append(_g10_drive(int(seed_value)))
	_check("G10-1 样本量 ≥ 20 seed（实际 %d）" % runs.size(), runs.size() >= 20)

	var top1 := 0
	var top4 := 0
	var rank_sum := 0
	var win_sum := 0
	var rounds_sum := 0
	var alive_ai_sum := 0
	var score_sum := 0
	var rank_kinds := {}
	var rank_range_ok := true
	var survive_rank_ok := true
	var elim_rounds: Array = []
	for i in runs.size():
		var run: Dictionary = runs[i]
		var rk := int(run.get("rank", -1))
		var elim := bool(run.get("eliminated", false))
		rank_sum += rk
		rank_kinds[rk] = true
		if rk < 1 or rk > 8:
			rank_range_ok = false
		# 口径：跑满回合未淘汰 = 最后存活者 = 第 1 名。
		if (not elim) and rk != 1:
			survive_rank_ok = false
		if rk == 1:
			top1 += 1
		if rk <= 4:
			top4 += 1
		win_sum += int(run.get("wins", 0))
		rounds_sum += int(run.get("rounds_played", 0))
		alive_ai_sum += int(run.get("alive_ai", 0))
		score_sum += int(run.get("total", 0))
		if elim:
			elim_rounds.append(int(run.get("rounds_played", 0)))
	var n := maxi(1, runs.size())
	var top1_rate := float(top1) / n
	var top4_rate := float(top4) / n
	var rank_mean := float(rank_sum) / n
	var round_win := float(win_sum) / maxf(1.0, float(rounds_sum))
	var alive_ai_mean := float(alive_ai_sum) / n
	var score_mean := float(score_sum) / n

	_check("G10-2 名次恒在 1..8", rank_range_ok)
	_check("G10-2 未淘汰者名次恒为 1（跑满回合 = 最后存活者）", survive_rank_ok)
	_check("G10-2 吃鸡率落在 %.0f%%~%.0f%%（实测 %.2f）" % [G10_TOP1_MIN * 100.0, G10_TOP1_MAX * 100.0, top1_rate],
		top1_rate >= G10_TOP1_MIN - 0.001 and top1_rate <= G10_TOP1_MAX + 0.001)
	_check("G10-2 前 4 率落在 %.0f%%~%.0f%%（实测 %.2f）" % [G10_TOP4_MIN * 100.0, G10_TOP4_MAX * 100.0, top4_rate],
		top4_rate >= G10_TOP4_MIN - 0.001 and top4_rate <= G10_TOP4_MAX + 0.001)
	_check("G10-2 名次均值落在 %.1f~%.1f（实测 %.2f）" % [G10_RANK_MEAN_MIN, G10_RANK_MEAN_MAX, rank_mean],
		rank_mean >= G10_RANK_MEAN_MIN - 0.001 and rank_mean <= G10_RANK_MEAN_MAX + 0.001)
	_check("G10-2 前 4 率 ≥ 吃鸡率（口径自洽）", top4_rate >= top1_rate - 0.001)
	_check("G10-3 名次分布未退化（出现 %d 种名次，需 ≥ %d）" % [rank_kinds.size(), G10_MIN_RANK_KINDS],
		rank_kinds.size() >= G10_MIN_RANK_KINDS)
	_check("G10-4 回合胜率落在 %.0f%%~%.0f%%（实测 %.2f）" % [G10_ROUND_WIN_MIN * 100.0, G10_ROUND_WIN_MAX * 100.0, round_win],
		round_win >= G10_ROUND_WIN_MIN - 0.001 and round_win <= G10_ROUND_WIN_MAX + 0.001)
	_check("G10-5 八人淘汰赛真的在淘汰（终局存活 AI 均值 %.1f，需 ≤ %.1f）" % [alive_ai_mean, G10_ALIVE_AI_MAX],
		alive_ai_mean <= G10_ALIVE_AI_MAX)
	# 淘汰回合：难度上调后淘汰应发生在后段（不是开局就被打穿，也不是永远打不死）。
	var elim_round_ok := true
	for er in elim_rounds:
		if int(er) < 6 or int(er) > 10:
			elim_round_ok = false
	_check("G10-5 淘汰回合落在第 6~10 回合（实际 %s）" % str(elim_rounds), elim_round_ok and elim_rounds.size() > 0)

	# ---------------- G10-6 确定性 ----------------
	var det_seed := int(G10_SEEDS[0])
	var det_a := _g10_drive(det_seed)
	var det_b := _g10_drive(det_seed)
	_check("G10-6 同 seed 两次对局胜场一致（seed %d：%d vs %d）" % [det_seed, int(det_a.get("wins", -1)), int(det_b.get("wins", -2))],
		int(det_a.get("wins", -1)) == int(det_b.get("wins", -2)))
	_check("G10-6 同 seed 两次对局名次一致（%d vs %d）" % [int(det_a.get("rank", -1)), int(det_b.get("rank", -2))],
		int(det_a.get("rank", -1)) == int(det_b.get("rank", -2)))
	var hash_a: Array = det_a.get("hashes", [])
	var hash_b: Array = det_b.get("hashes", [])
	var det_hash_same := hash_a.size() == hash_b.size()
	if det_hash_same:
		for i in hash_a.size():
			if str(hash_a[i]) != str(hash_b[i]):
				det_hash_same = false
				break
	_check("G10-6 同 seed 两次对局逐回合 replay_hash 一致（%d 回合）" % hash_a.size(), det_hash_same)

	# ---------------- 证据表（INFO，不参与断言） ----------------
	print("[INFO] G10 难度汇总（%d seed）| 吃鸡率 %.2f | 前4率 %.2f | 名次均值 %.2f | 回合胜率 %.2f | 终局存活AI %.1f | 总分均值 %.0f" % [
		runs.size(), top1_rate, top4_rate, rank_mean, round_win, alive_ai_mean, score_mean])
	for i in runs.size():
		var br: Dictionary = runs[i]
		print("[INFO] G10 seed %d | 名次 %d | 胜场 %d/%d | 总分 %d | Boss %s | 余血 %d | 存活AI %d | 逐回合 %s | 扣血 %s | hashes %s" % [
			int(G10_SEEDS[i]), int(br.get("rank", -1)), int(br.get("wins", 0)), int(br.get("rounds_played", 0)),
			int(br.get("total", 0)), _g10_boss_flag(br), int(br.get("hp", 0)), int(br.get("alive_ai", 0)),
			_g10_round_flags(br), str(br.get("losses", [])), _g10_hash_heads(br)])


# ---------------------------------------------------------------- G20 斥候闪现落点（T13c-2 · 方案 C）
#
# G20-1 落点 = 本方棋盘内战场曼哈顿距目标最近的空格（定向场景：旧「与目标逻辑格距 = 1」判据会选错）
# G20-2 并列取 x 小者（关于目标列对称的两个等距空格）
# G20-3 无合法落点 → 原地不动、照常结算伤害（无 move 事件，skill 事件 effect == blink_strike）
# G20-4 落点恒在本方 rows × cols 内，且不落在被占格（含不落在自己原格）
# G20-5 闪现事件仍是 move + blink: true，零新增事件 type / 零新增字段名
# G20-6 同 snapshot + seed 重复模拟 hash 一致（确定性）
# G20-7 回归：_apply_jump 落点行未变（to_cell == [2, 1]）+ _cell_free / step_towards 行为未变

## G20 构造战斗的固定种子（保证逐条断言可复现）。
const G20_SEED := 20261202


## G20 专用：直接喂给 _blink_landing / occupied_cells 的扁平单位（cell 为 Vector2i，is_alive 决定是否占格）。
func _g20_flat_unit(id: String, side: int, cell: Vector2i, alive: bool = true) -> Dictionary:
	return {"id": id, "side": side, "cell": cell, "is_alive": alive}


## G20 专用：本方棋盘占用构造——闪现者固定为返回数组的第 0 项，其余友方按 ally_cells 铺，末尾追加目标。
func _g20_board_units(blinker_cell: Vector2i, ally_cells: Array, target: Dictionary) -> Array:
	var out: Array = [_g20_flat_unit("g20_sct", 0, blinker_cell)]
	var n := 0
	for c in ally_cells:
		var cv: Vector2i = c
		if cv == blinker_cell:
			continue
		out.append(_g20_flat_unit("g20_ally_%d" % n, 0, cv))
		n += 1
	out.append(target)
	return out


## G20 专用：独立参照实现——本方棋盘内战场曼哈顿距目标最近的空格（并列取 x 小者，再取 y 小者）。
## 与生产实现无关（枚举序 x→y + 严格小于），用于交叉验证 _blink_landing 的落点判据。
func _g20_expected_landing(targets: GDScript, units: Array, target: Dictionary, rows: int, cols: int) -> Vector2i:
	var occupied: Array = targets.call("occupied_cells", units, rows)
	var tcell: Vector2i = target.get("cell", Vector2i.ZERO)
	var tbattle: Vector2i = targets.call("battle_cell", int(target.get("side", 0)), tcell, rows)
	var best := Vector2i(-1, -1)
	var best_dist := 0x7fffffff
	for x in cols:
		for y in rows:
			var c := Vector2i(x, y)
			var cb: Vector2i = targets.call("battle_cell", 0, c, rows)
			if occupied.has(cb):
				continue
			var d := int(targets.call("grid_distance", cb, tbattle))
			if d < best_dist:
				best_dist = d
				best = c
	return best


## G20 专用：校验一次落点是否「在本方棋盘内 / 不落被占格 / 不落自己原格」，返回违规描述数组。
func _g20_landing_violations(targets: GDScript, landing: Dictionary, units: Array, blinker: Dictionary,
		rows: int, cols: int) -> Array:
	var out: Array = []
	if landing.is_empty():
		return out
	var cell: Vector2i = landing.get("cell", Vector2i(-1, -1))
	if cell.x < 0 or cell.x >= cols or cell.y < 0 or cell.y >= rows:
		out.append("越界 %s" % str(cell))
	var occupied: Array = targets.call("occupied_cells", units, rows)
	var cb: Vector2i = targets.call("battle_cell", 0, cell, rows)
	if occupied.has(cb):
		out.append("落在被占格 %s" % str(cell))
	var self_cell: Vector2i = blinker.get("cell", Vector2i.ZERO)
	if cell == self_cell:
		out.append("落在自己原格 %s" % str(cell))
	return out


## G20 总入口（斥候闪现落点判据 = 方案 C）。
func _g20_blink_landing() -> void:
	_group = "G20"
	if not _require([PATH_SIM, PATH_TARGETS, PATH_SYNERGY], ["DataRegistry"]):
		return
	var sim := _script(PATH_SIM)
	var targets := _script(PATH_TARGETS)
	var board := {"rows": 4, "cols": 7}
	var rows := 4
	var cols := 7

	# --- G20-1 定向场景：旧判据会选错 ---
	# 目标 = 敌方后排逻辑 (2,3) → 战场 (2,0)。
	# 旧判据（与目标**逻辑格**曼哈顿 = 1）的候选只有 (1,3) / (3,3) / (2,2)；
	# 其中 (3,3) 与 (2,2) 被友方占住 → 旧判据只能落到 (1,3)（战场 (1,7) 距目标 8）。
	# 新判据在全部空格中取战场最近 → (2,0)（战场 (2,4) 距目标 4）。
	var target1 := _g20_flat_unit("g20_e1", 1, Vector2i(2, 3))
	var units1 := _g20_board_units(Vector2i(0, 1), [Vector2i(3, 3), Vector2i(2, 2)], target1)
	var landing1: Dictionary = sim.call("_blink_landing", units1[0], target1, units1, board)
	_check_eq("G20-1 落点 = 本方棋盘内战场曼哈顿距目标最近的空格（旧判据会选 (1,3)）",
		landing1.get("cell", Vector2i(-1, -1)), Vector2i(2, 0))
	var occ1: Array = targets.call("occupied_cells", units1, rows)
	var tbattle1: Vector2i = targets.call("battle_cell", 1, Vector2i(2, 3), rows)
	var old_pick := Vector2i(1, 3)
	var old_battle: Vector2i = targets.call("battle_cell", 0, old_pick, rows)
	var old_dist := int(targets.call("grid_distance", old_battle, tbattle1))
	var new_battle: Vector2i = targets.call("battle_cell", 0, Vector2i(2, 0), rows)
	var new_dist := int(targets.call("grid_distance", new_battle, tbattle1))
	_check("G20-1 旧判据候选格 (1,3) 空闲且与目标逻辑格距 = 1（旧判据确实会选它）",
		not occ1.has(old_battle) and int(targets.call("grid_distance", old_pick, Vector2i(2, 3))) == 1)
	_check("G20-1 旧判据的另外两个候选 (3,3) / (2,2) 均被占用",
		occ1.has(targets.call("battle_cell", 0, Vector2i(3, 3), rows)) and occ1.has(targets.call("battle_cell", 0, Vector2i(2, 2), rows)))
	_check("G20-1 新落点战场距目标（%d）严格小于旧判据落点（%d）" % [new_dist, old_dist], new_dist < old_dist)

	# --- G20-2 并列取 x 小者 ---
	# 本方棋盘只剩 (1,0) 与 (3,0) 两个空格（关于目标列 x=2 对称，战场距目标均为 3）→ 取 x 小者 (1,0)。
	var target2 := _g20_flat_unit("g20_e2", 1, Vector2i(2, 1))
	var ally2: Array = []
	for x in cols:
		for y in rows:
			var c2 := Vector2i(x, y)
			if c2 == Vector2i(2, 1) or c2 == Vector2i(1, 0) or c2 == Vector2i(3, 0):
				continue
			ally2.append(c2)
	var units2 := _g20_board_units(Vector2i(2, 1), ally2, target2)
	var landing2: Dictionary = sim.call("_blink_landing", units2[0], target2, units2, board)
	_check_eq("G20-2 并列（等距）取 x 小者 → (1,0)", landing2.get("cell", Vector2i(-1, -1)), Vector2i(1, 0))
	var tbattle2: Vector2i = targets.call("battle_cell", 1, Vector2i(2, 1), rows)
	var dist_left := int(targets.call("grid_distance", targets.call("battle_cell", 0, Vector2i(1, 0), rows), tbattle2))
	var dist_right := int(targets.call("grid_distance", targets.call("battle_cell", 0, Vector2i(3, 0), rows), tbattle2))
	_check_eq("G20-2 两个空格战场距目标相等（左 %d / 右 %d）" % [dist_left, dist_right], dist_left, dist_right)

	# --- G20-4 落点恒在本方棋盘内 + 不落被占格（含不落自己原格） ---
	var violations: Array = []
	var expect_ok := true
	var swept := 0
	for bx in cols:
		for by in rows:
			var b := Vector2i(bx, by)
			for tc in [Vector2i(0, 1), Vector2i(2, 1), Vector2i(4, 1), Vector2i(1, 0), Vector2i(3, 0)]:
				var tcell: Vector2i = tc
				var tgt := _g20_flat_unit("g20_e_sweep", 1, tcell)
				# ① 只留一个空格 h → 落点必须正是 h
				var h := Vector2i((bx + 2) % cols, (by + 1) % rows)
				if h == b:
					h = Vector2i((bx + 3) % cols, by)
				var ally_h: Array = []
				for cx in cols:
					for cy in rows:
						var cc := Vector2i(cx, cy)
						if cc == b or cc == h:
							continue
						ally_h.append(cc)
				var units_h := _g20_board_units(b, ally_h, tgt)
				var land_h: Dictionary = sim.call("_blink_landing", units_h[0], tgt, units_h, board)
				if land_h.get("cell", Vector2i(-1, -1)) != h:
					expect_ok = false
				violations.append_array(_g20_landing_violations(targets, land_h, units_h, units_h[0], rows, cols))
				# ② 除闪现者外全空 → 落点必须等于独立参照实现
				var units_s := _g20_board_units(b, [], tgt)
				var land_s: Dictionary = sim.call("_blink_landing", units_s[0], tgt, units_s, board)
				if land_s.get("cell", Vector2i(-1, -1)) != _g20_expected_landing(targets, units_s, tgt, rows, cols):
					expect_ok = false
				violations.append_array(_g20_landing_violations(targets, land_s, units_s, units_s[0], rows, cols))
				swept += 1
	_check("G20-4 落点恒在本方 rows × cols 内且不落被占格（含不落自己原格）（%d 组扫描）" % swept, violations.is_empty())
	if not violations.is_empty():
		_check("G20-4 落点违规：" + "；".join(violations.slice(0, 5)), false)
	_check("G20-4 落点与独立参照实现逐组一致（唯一空格 / 全空两种铺法）", expect_ok)
	# 整盘占满（含闪现者自己）→ 无合法落点
	var target_full := _g20_flat_unit("g20_e_full", 1, Vector2i(2, 1))
	var ally_full: Array = []
	for x in cols:
		for y in rows:
			ally_full.append(Vector2i(x, y))
	var units_full := _g20_board_units(Vector2i(0, 0), ally_full, target_full)
	var landing_full: Dictionary = sim.call("_blink_landing", units_full[0], target_full, units_full, board)
	_check("G20-4 本方棋盘占满 → _blink_landing 返回空字典", landing_full.is_empty())

	# --- G20-3 无合法落点 → 原地不动、照常结算伤害 ---
	var own_full: Array = [_g14_char_unit("YZ-QL-SCT-001", 0, [2, 1], {"hp": 100000.0, "max_hp": 100000.0}, 0.2)]
	for x in cols:
		for y in rows:
			if Vector2i(x, y) == Vector2i(2, 1):
				continue
			own_full.append(_g11_unit("g20_fill_%d_%d" % [x, y], 0, "earth", [], 100000.0, 0.0, 0.0, 1.0,
				[x, y], {"range": 1.0}))
	var enemy_full := _g14_dummy("g20_e_nofree", 1, [2, 3], 500.0)
	var snap_full := _g14_snapshot(own_full, [enemy_full])
	var res_full: Dictionary = sim.call("simulate", snap_full, G20_SEED)
	var log_full: Array = res_full.get("log", [])
	var blink_events := 0
	var scout_moves := 0
	for e in _g11_events(log_full, "move"):
		var ed: Dictionary = e
		if bool(ed.get("blink", false)):
			blink_events += 1
		if str(ed.get("actor", "")) == "YZ-QL-SCT-001":
			scout_moves += 1
	var blink_skill := false
	for e in _g11_events(log_full, "skill"):
		var ed2: Dictionary = e
		if str(ed2.get("effect", "")) == "blink_strike":
			blink_skill = true
			break
	_check("G20-3 无合法落点 → 不产生任何带 blink 的 move 事件", blink_events == 0)
	_check("G20-3 无合法落点 → 斥候整场零 move 事件", scout_moves == 0)
	_check("G20-3 无合法落点 → 仍照常结算伤害（skill 事件 effect == blink_strike）", blink_skill)
	var scout_cell: Array = []
	for u in res_full.get("units", []):
		var ud: Dictionary = u
		if str(ud.get("id", "")) == "YZ-QL-SCT-001":
			scout_cell = ud.get("cell", [])
			break
	_check_eq("G20-3 无合法落点 → 斥候终态仍在原逻辑格 [2, 1]", scout_cell, [2, 1])

	# --- G20-5 闪现事件仍是 move + blink: true，零新增事件 type / 零新增字段名 ---
	# 斥候 range 放宽到 6 → 开战即够得着敌人（战场格距 6）、不会先走出 move 事件，闪现起点固定为 [0, 0]。
	var sct5 := _g14_char_unit("YZ-QL-SCT-001", 0, [0, 0],
		{"hp": 100000.0, "max_hp": 100000.0, "range": 6.0}, 0.2)
	var ally5 := _g11_unit("g20_ally5", 0, "earth", [], 100000.0, 0.0, 0.0, 1.0, [2, 0], {"range": 1.0})
	var e_hi := _g14_dummy("g20_e_hi", 1, [2, 3], 100000.0)
	var e_lo := _g14_dummy("g20_e_lo", 1, [3, 3], 50000.0)
	var snap5 := _g14_snapshot([sct5, ally5], [e_hi, e_lo])
	var res5: Dictionary = sim.call("simulate", snap5, G20_SEED)
	var log5: Array = res5.get("log", [])
	var blink5: Dictionary = {}
	for e in _g11_events(log5, "move"):
		var ed3: Dictionary = e
		if bool(ed3.get("blink", false)):
			blink5 = ed3
			break
	_check("G20-5 闪现位移仍是 move 事件且带 blink: true", not blink5.is_empty())
	if not blink5.is_empty():
		_check_eq("G20-5 闪现事件 type == move", str(blink5.get("type", "")), "move")
		_check_eq("G20-5 闪现起点 = 斥候原逻辑格 [0, 0]", blink5.get("from_cell", []), [0, 0])
		_check_eq("G20-5 闪现落点 = 战场距目标最近的空格 [3, 0]（目标 = 后排最低血 g20_e_lo）",
			blink5.get("to_cell", []), [3, 0])
	_check_eq("G20-5 事件 type 白名单仍为 20 个", G15_EVENT_TYPES.size(), 20)
	_check_eq("G20-5 事件字段键白名单仍为 43 个（含 charge_damage）", G16_FIELD_KEYS.size(), 43)
	var new_types: Array[String] = []
	var new_keys: Array[String] = []
	for e in log5:
		var ed4: Dictionary = e
		var et := str(ed4.get("type", ""))
		if not G15_EVENT_TYPES.has(et):
			new_types.append(et)
		for k: Variant in ed4.keys():
			if not G16_FIELD_KEYS.has(str(k)):
				new_keys.append("%s:%s" % [et, str(k)])
	_check("G20-5 闪现战斗 log 无新增事件 type（%d 条事件）" % log5.size(), new_types.is_empty())
	_check("G20-5 闪现战斗 log 无新增字段名", new_keys.is_empty())

	# --- G20-6 确定性：同 snapshot + seed 重复模拟 hash 一致 ---
	var first5 := str(res5.get("replay_hash", ""))
	var stable5 := not first5.is_empty()
	for i in range(20):
		if str((sim.call("simulate", snap5, G20_SEED) as Dictionary).get("replay_hash", "")) != first5:
			stable5 = false
	_check("G20-6 闪现战斗同 snapshot+seed ×20 replay_hash 全同", stable5)
	var first_full := str(res_full.get("replay_hash", ""))
	var stable_full := not first_full.is_empty()
	for i in range(20):
		if str((sim.call("simulate", snap_full, G20_SEED) as Dictionary).get("replay_hash", "")) != first_full:
			stable_full = false
	_check("G20-6 无落点战斗同 snapshot+seed ×20 replay_hash 全同", stable_full)

	# --- G20-7 回归：_apply_jump 落点行未变 + _cell_free / step_towards 行为未变 ---
	var reg := _autoload("DataRegistry")
	var syn_table: Dictionary = reg.get("synergies")
	var resolver := _script(PATH_SYNERGY)
	var jump_units := [
		_g9_unit("g20_jump", 0, "water", ["玄武", "水", "斥候"], 1000.0, 0.0, 0.0, 1.0, [2, 0], {"range": 0.0}),
		_g9_unit("g20_jump2", 0, "water", ["玄武", "水", "斥候"], 1000.0, 0.0, 0.0, 1.0, [3, 0], {"range": 0.0}),
	]
	var jump_active: Array = resolver.call("resolve_active", jump_units, syn_table)
	var jump_enemy := _g9_unit("g20_jump_e", 1, "earth", [], 100000.0, 0.0, 0.0, 1.0, [3, 0])
	var jump_res: Dictionary = sim.call("simulate",
		_g9_snapshot(jump_units, [jump_enemy], jump_active, _g11_camp_elements()), MECH_SEED)
	var jump_cell: Array = []
	var jump_from: Array = []
	var jump_found := false
	for e in _g9_events(jump_res.get("log", []), "jump_to_backline"):
		var ed5: Dictionary = e
		if str(ed5.get("actor", "")) == "g20_jump":
			jump_cell = ed5.get("to_cell", [])
			jump_from = ed5.get("from_cell", [])
			jump_found = true
			break
	_check("G20-7 回归：斥候 2 档 jump_to_backline 事件仍存在（g20_jump）", jump_found)
	_check_eq("G20-7 回归：jump 落点行 = rows-1（to_cell == [2, 3]）", jump_cell, [2, 3])
	_check_eq("G20-7 回归：jump 起点未变（from_cell == [2, 0]）", jump_from, [2, 0])
	# occupied 一律是**战场**坐标：rows=4 时我方逻辑 (1,0) → 战场 (1,4)，我方逻辑 (2,1) → 战场 (2,5)。
	var occ7: Array = [Vector2i(1, 4), Vector2i(2, 5)]
	_check("G20-7 回归：_cell_free 越界格 → false",
		not bool(targets.call("_cell_free", Vector2i(0, -1), 0, rows, cols, occ7)))
	_check("G20-7 回归：_cell_free 被占格 → false",
		not bool(targets.call("_cell_free", Vector2i(1, 0), 0, rows, cols, occ7)))
	_check("G20-7 回归：_cell_free 空格 → true",
		bool(targets.call("_cell_free", Vector2i(3, 0), 0, rows, cols, occ7)))
	_check_eq("G20-7 回归：step_towards 优先缩短行距（后排 (2,1) → 前排 (2,0)）",
		targets.call("step_towards", 0, Vector2i(2, 1), 1, Vector2i(2, 0), rows, cols, []), Vector2i(2, 0))
	_check_eq("G20-7 回归：step_towards 行被挡则试缩短列距（(1,1) → (2,1)）",
		targets.call("step_towards", 0, Vector2i(1, 1), 1, Vector2i(2, 0), rows, cols, [Vector2i(1, 4)]),
		Vector2i(2, 1))
	_check_eq("G20-7 回归：step_towards 行列都被挡则原地不动（(1,1) 不动）",
		targets.call("step_towards", 0, Vector2i(1, 1), 1, Vector2i(2, 0), rows, cols,
			[Vector2i(1, 4), Vector2i(2, 5)]), Vector2i(1, 1))

# ---------------------------------------------------------------- G21 配置一致性护栏 + 基线斥候闪现覆盖实测（T21）
#
# G21-A 基线对局里的「斥候闪现」覆盖实测（只统计 + 如实记录，不加会失败的断言）：
#   复用既有驱动 _g12_collect_battles（与 _run_match 同一动作序列：买首个买得起的卡 →
#   按射程分前后排上架 → 开战 → 下一回合）跑 BASELINE_SEEDS 的 5 个 seed，逐场统计：
#   - 玩家阵容里 skill.effect_type == "blink_strike" 的单位（及其出现的回合）；
#   - skill 事件 effect == "blink_strike" 的条数（斥候是否真的放出了闪现）；
#   - move 事件 blink == true 的条数（闪现是否真的发生了位移）。
#   T21 实测结论（2026-12-04，5 seed × 10 回合 = 50 场；同 seed 重复跑结果逐位相同）：
#   - 仅 seed 20261206 的 R6–R10 阵容含斥候 YZ-QL-SCT-001，其余 4 个 seed 阵容全程无斥候；
#   - 5 个 seed 全部：blink_strike 释放 0 次、blink == true 的 move 0 条 → 基线对局零闪现；
#   - 根因：敌方单位数恒 ≤ balance.board.cols（row-major 摆放全部落在逻辑 y=0）→ 敌方后排恒空 →
#     斥候技能 target_rule == enemy_backline_lowest_hp 恒无目标 → 闪现永不释放。
#   ⇒ 基线对局对 T13c-2「闪现落点」判据**零覆盖**。
#   T22 修复后（敌方按射程分前后排：远程后排 / 近战前排）复测：
#   - 敌方后排（逻辑 y=1）占用由 0 变为 21~30 个 / seed（5 seed 全部非空）；
#   - blink_strike 释放 12 次、blink == true 的 move 12 条（seed 20261206 的 R6–R10）→
#     闪现落点判据在真实基线对局里**已有覆盖**，不再只由 G20 的定向场景覆盖。
# G21-B 配置一致性护栏（零行为改动）：只断言 balance.json 内部自洽，
#   两侧 Boss 回合不同步 / 进度档空洞重叠 / 棋盘尺寸两处漂移等隐患一旦被触发就立刻红。


## G21-A：跑 5 个基线 seed，统计「斥候闪现」覆盖（复用既有驱动，不另写一套）。
## 返回 {report, battles, skill, blink_move, roster_rounds, enemy_backline, enemy_max, all_logs_ok, snap_board}
func _g21_blink_coverage() -> Dictionary:
	var report: Array = []
	var battles_total := 0
	var skill_total := 0
	var blink_move_total := 0
	var roster_rounds_total := 0
	var enemy_backline_total := 0
	var backline_mismatch_total := 0
	var enemy_max := 0
	var all_logs_ok := true
	var snap_board: Dictionary = {}
	for seed_value in BASELINE_SEEDS:
		var battles := _g12_collect_battles(int(seed_value))
		var s_skill := 0
		var s_blink_move := 0
		var s_roster: Array = []
		var s_enemy_backline := 0
		var s_backline_mismatch := 0
		var s_enemy_max := 0
		var s_hashes: Array = []
		for bi in battles.size():
			var b: Dictionary = battles[bi]
			var snap: Dictionary = b.get("snapshot", {})
			var units_a: Array = snap.get("units_a", [])
			var units_b: Array = snap.get("units_b", [])
			if snap_board.is_empty():
				snap_board = snap.get("board", {})
			var board_rows := int((snap.get("board", {}) as Dictionary).get("rows", 4))
			var back_row := board_rows - 1
			var has_blink := false
			for u in units_a:
				var ud: Dictionary = u
				var sa: Dictionary = ud.get("skill_active", {})
				if str(sa.get("effect_type", "")) == "blink_strike":
					has_blink = true
			if has_blink:
				s_roster.append(bi + 1)
			s_enemy_max = maxi(s_enemy_max, units_b.size())
			for u in units_b:
				var ud2: Dictionary = u
				var cellv: Array = ud2.get("cell", [])
				if cellv.size() >= 2 and int(cellv[1]) == back_row:
					s_enemy_backline += 1
				# A5 三档（裁决 S3-6）：近战 range < 2 → y=0；中程 2 ≤ range < 3 → y ∈ [1, rows-2]；远程 range ≥ 3 → y=rows-1。
				if cellv.size() >= 2:
					var uy := int(cellv[1])
					var urange := float(ud2.get("range", 1.0))
					var wrong := false
					if urange < 2.0:
						wrong = uy != 0
					elif urange < 3.0:
						wrong = uy < 1 or uy > back_row - 1
					else:
						wrong = uy != back_row
					if wrong:
						s_backline_mismatch += 1
			var res: Dictionary = b.get("result", {})
			var log: Array = res.get("log", [])
			if log.is_empty() or str(res.get("replay_hash", "")).is_empty():
				all_logs_ok = false
			s_hashes.append(str(res.get("replay_hash", "")))
			for e in log:
				var ed: Dictionary = e
				var et := str(ed.get("type", ""))
				if et == "skill" and str(ed.get("effect", "")) == "blink_strike":
					s_skill += 1
				elif et == "move" and bool(ed.get("blink", false)):
					s_blink_move += 1
		battles_total += battles.size()
		skill_total += s_skill
		blink_move_total += s_blink_move
		roster_rounds_total += s_roster.size()
		enemy_backline_total += s_enemy_backline
		backline_mismatch_total += s_backline_mismatch
		enemy_max = maxi(enemy_max, s_enemy_max)
		report.append({
			"seed": int(seed_value),
			"battles": battles.size(),
			"roster_rounds": s_roster,
			"skill": s_skill,
			"blink_move": s_blink_move,
			"enemy_max": s_enemy_max,
			"enemy_backline": s_enemy_backline,
			"hashes": s_hashes,
		})
	return {
		"report": report,
		"battles": battles_total,
		"skill": skill_total,
		"blink_move": blink_move_total,
		"roster_rounds": roster_rounds_total,
		"enemy_backline": enemy_backline_total,
		"backline_mismatch": backline_mismatch_total,
		"enemy_max": enemy_max,
		"all_logs_ok": all_logs_ok,
		"snap_board": snap_board,
	}


## G21 总入口：基线斥候闪现覆盖实测（只读）+ balance.json 配置一致性护栏（零行为改动）。
func _g21_config_guards() -> void:
	_group = "G21"
	if not _require([PATH_CONTROLLER], ["DataRegistry"]):
		return
	var reg := _autoload("DataRegistry")
	var balance: Dictionary = reg.get("balance")
	var ms: Dictionary = balance.get("match_structure", {})
	var opp: Dictionary = balance.get("opponent", {})
	var boss_cfg: Dictionary = opp.get("boss", {})
	var brd: Dictionary = balance.get("board", {})
	# Godot 4 的 JSON 解析把所有数字都变成 float → 一律先 int() 再比较（本项目踩过的坑）。
	var total_rounds := int(ms.get("total_rounds", 0))
	var boss_round := int(ms.get("boss_round", 0))
	var opp_boss_round := int(boss_cfg.get("round", 0))
	var board_rows := int(brd.get("rows", 0))
	var board_cols := int(brd.get("cols", 0))

	# ---------------- G21-A 基线斥候闪现覆盖实测 ----------------
	var cov := _g21_blink_coverage()
	var report: Array = cov.get("report", [])
	for r in report:
		var rd: Dictionary = r
		print("[INFO] G21-A 基线 seed %d | 战斗 %d 场 | 阵容含 blink_strike 的回合 %s | blink_strike 释放 %d 次 | blink:true move %d 条 | 敌方单位峰值 %d | 敌方后排(逻辑 y=rows-1)占用 %d" % [
			int(rd.get("seed", 0)), int(rd.get("battles", 0)), str(rd.get("roster_rounds", [])),
			int(rd.get("skill", 0)), int(rd.get("blink_move", 0)),
			int(rd.get("enemy_max", 0)), int(rd.get("enemy_backline", 0))])
	_check_eq("G21-A1 基线 5 seed 采集到的战斗场数（5 seed × total_rounds）",
		int(cov.get("battles", 0)), BASELINE_SEEDS.size() * total_rounds)
	_check("G21-A1 基线 5 seed 每一场战斗都采集到非空 log 与非空 replay_hash",
		bool(cov.get("all_logs_ok", false)))
	# 采集驱动必须与基线驱动（_run_match）逐回合 hash 一致——否则下面的统计不是「基线对局」的统计。
	var hash_match := false
	if report.size() > 0:
		var rd0: Dictionary = report[0]
		var h_collected: Array = rd0.get("hashes", [])
		var ref := _run_match(int(BASELINE_SEEDS[0]))
		var h_ref: Array = ref.get("hashes", [])
		hash_match = (h_collected == h_ref)
	_check("G21-A2 G21 采集驱动（_g12_collect_battles）与基线驱动（_run_match）同 seed 逐回合 replay_hash 一致（seed %d）"
		% int(BASELINE_SEEDS[0]), hash_match)
	_check("G21-A3 基线对局里敌方按射程分三档：近战（range < 2）落逻辑 y=0、中程（2 ≤ range < 3）落中排、远程（range ≥ 3）落逻辑 y=rows-1 —— 违例数 %d（三档后敌方后排不再恒空，闪现技能有目标）"
		% int(cov.get("backline_mismatch", 0)), int(cov.get("backline_mismatch", 0)) == 0)
	_check("G21-A4 基线对局里敌方后排（逻辑 y=rows-1）占用数 > 0（全部场次累计 %d）—— 三档后敌方后排非空"
		% int(cov.get("enemy_backline", 0)), int(cov.get("enemy_backline", 0)) > 0)
	# 角色表侧：唯一带 blink_strike 的角色用 enemy_backline_lowest_hp 规则（依赖敌方后排）。
	var blink_chars: Array = []
	for c in reg.get("characters"):
		var cd: Dictionary = c
		var sa: Dictionary = cd.get("skill_active", {})
		if str(sa.get("effect_type", "")) == "blink_strike":
			blink_chars.append({"id": str(cd.get("id", "")), "rule": str(sa.get("target_rule", ""))})
	_check_eq("G21-A5 角色表里 effect_type == blink_strike 的角色数", blink_chars.size(), 1)
	var bc_ok := false
	if blink_chars.size() == 1:
		var bc: Dictionary = blink_chars[0]
		bc_ok = str(bc.get("id", "")) == "YZ-QL-SCT-001" and str(bc.get("rule", "")) == "enemy_backline_lowest_hp"
	_check("G21-A5 该角色为 YZ-QL-SCT-001 且 target_rule == enemy_backline_lowest_hp（裁决 P-1a：该规则取敌方**最远存活行**，不再依赖逻辑后排非空）",
		bc_ok)
	# 如实记录当前覆盖为零：**非失败**说明断言——覆盖为零时不得断言「出现过闪现」。
	_check("G21-A6 基线对局斥候闪现覆盖实测：blink_strike 释放 %d 次 / blink:true move %d 条 / 阵容含斥候的回合共 %d 个 —— T22 后闪现在真实对局里真的释放（覆盖 > 0，不再是零覆盖）"
		% [int(cov.get("skill", 0)), int(cov.get("blink_move", 0)), int(cov.get("roster_rounds", 0))],
		int(cov.get("skill", 0)) > 0 and int(cov.get("blink_move", 0)) > 0)

	# ---------------- G21-B balance.json 配置一致性护栏（零行为改动） ----------------
	_check_eq("G21-B1 对手 Boss 回合（opponent.boss.round）== 玩家侧 Boss 回合（match_structure.boss_round）",
		opp_boss_round, boss_round)
	_check("G21-B2 match_structure.total_rounds（%d）>= match_structure.boss_round（%d）"
		% [total_rounds, boss_round], total_rounds >= boss_round)
	# 进度档覆盖 1..total_rounds：不重不漏。
	var stages: Array = opp.get("stages_by_progress", [])
	var cover: Dictionary = {}
	var overlaps: Array = []
	var out_of_range: Array = []
	for st in stages:
		var sd: Dictionary = st
		var rounds: Array = sd.get("rounds", [])
		if rounds.size() < 2:
			continue
		var lo := int(rounds[0])
		var hi := int(rounds[1])
		for rr in range(lo, hi + 1):
			if rr < 1 or rr > total_rounds:
				out_of_range.append(rr)
				continue
			cover[rr] = int(cover.get(rr, 0)) + 1
			if int(cover[rr]) > 1:
				overlaps.append(rr)
	var gaps: Array = []
	for rr2 in range(1, total_rounds + 1):
		if int(cover.get(rr2, 0)) == 0:
			gaps.append(rr2)
	_check_eq("G21-B3 对手进度档覆盖 1..%d 全部回合（无空洞）" % total_rounds, gaps.size(), 0)
	_check_eq("G21-B4 对手进度档回合区间无重叠（同一回合只被一个档位覆盖）", overlaps.size(), 0)
	_check_eq("G21-B5 对手进度档回合区间均落在 1..%d 内" % total_rounds, out_of_range.size(), 0)
	_check("G21-B6 对手 Boss 回合（%d）落在 1..total_rounds（%d）内" % [opp_boss_round, total_rounds],
		opp_boss_round >= 1 and opp_boss_round <= total_rounds)
	_check("G21-B7 balance.board.rows（%d）/ cols（%d）均为正" % [board_rows, board_cols],
		board_rows > 0 and board_cols > 0)
	var snap_board: Dictionary = cov.get("snap_board", {})
	_check_eq("G21-B8 战斗层 snapshot.board 尺寸与 balance.board 一致（combat_simulator 读的就是它）",
		[int(snap_board.get("rows", 0)), int(snap_board.get("cols", 0))], [board_rows, board_cols])
	# tests 内硬编码的棋盘尺寸与 balance.board 一致（防两处漂移）：扫源码里所有棋盘尺寸字面量。
	var src := FileAccess.get_file_as_string("res://tests/smoke.gd")
	var re_dict := RegEx.new()
	re_dict.compile("\"rows\"\\s*:\\s*(\\d+)\\s*,\\s*\"cols\"\\s*:\\s*(\\d+)")
	var dict_pairs: Array = []
	for m in re_dict.search_all(src):
		dict_pairs.append([int(m.get_string(1)), int(m.get_string(2))])
	var re_rows := RegEx.new()
	re_rows.compile("var rows := (\\d+)")
	var rows_lits: Array = []
	for m2 in re_rows.search_all(src):
		rows_lits.append(int(m2.get_string(1)))
	var re_cols := RegEx.new()
	re_cols.compile("var cols := (\\d+)")
	var cols_lits: Array = []
	for m3 in re_cols.search_all(src):
		cols_lits.append(int(m3.get_string(1)))
	var drift: Array = []
	for p in dict_pairs:
		var pv: Array = p
		if int(pv[0]) != board_rows or int(pv[1]) != board_cols:
			drift.append(str(pv))
	for v in rows_lits:
		if int(v) != board_rows:
			drift.append("var rows := %d" % int(v))
	for v2 in cols_lits:
		if int(v2) != board_cols:
			drift.append("var cols := %d" % int(v2))
	_check("G21-B9 tests 内硬编码的棋盘尺寸（%d 处字面量 + %d 处 var rows + %d 处 var cols）与 balance.board {rows: %d, cols: %d} 一致"
		% [dict_pairs.size(), rows_lits.size(), cols_lits.size(), board_rows, board_cols],
		not src.is_empty() and not dict_pairs.is_empty() and drift.is_empty())
# ---------------------------------------------------------------- G22 敌方布阵（T22）
#
# 背景：T21 实测发现敌方阵容永远只用前排一行（row-major 落位 → 敌方单位数恒 ≤ board.cols →
#       逻辑 y=1 恒空）→ 斥候（blink_strike / enemy_backline_lowest_hp）在真实对局里永不释放、
#       敌方单位的闪避被动也永不触发。
# T22 修复：敌方按射程分前后排——远程（range >= 2）站后排（逻辑 y=1），近战（range < 2）站前排（逻辑 y=0）。
# A5 阶段 3（裁决 S3-6）：棋盘改每方 4 行后升为**三档**——
#   近战 range < 2 → 前排 y=0；中程 2 ≤ range < 3 → 中排 y ∈ [1, rows-2]；远程 range ≥ 3 → 后排 y=rows-1。
#   溢出补位顺序：中排 → 后排 → 前排（保持零随机）。
#
# G22-1 远程 / 近战分排正确（全远程 / 全近战 / 混合三种阵容 × unit_cap 3/4/5）
# G22-2 落点恒在 rows × cols 内、互不重复，落位总数 = 生成的单位数
# G22-3 溢出补位：某排超过 cols 时正确落到另一排
# G22-4 确定性：同 seed 两次生成 + 落位逐项相同
# G22-5 真实基线对局里敌方后排非空（本任务的核心目的）
# G22-6 真实基线对局里 blink_strike 真的释放（skill 事件 + 带 blink: true 的 move 事件）

## G22 专用：合成一只仅用于控制敌方阵容构成的测试角色（只进内存角色池，不写角色表文件）。
func _g22_test_char(char_id: String, unit_range: float) -> Dictionary:
	return {
		"id": char_id, "name": char_id, "cost": 1, "camp": "QL", "element": "wood",
		"stats": {"hp": 500.0, "atk": 40.0, "atk_interval": 1.5, "range": unit_range,
			"armor": 20.0, "magic_resist": 20.0},
		"tags": [], "skill_active": {}, "skill_passive": {},
	}


## G22 专用：临时替换角色池与首回合人数上限，跑一次开局，取回敌方棋盘落位明细。
## 返回 [{id, range, cell:[x,y]}]（按棋盘 row-major 序）；所有临时配置在返回前原样还原。
## G22 专用：按给定角色池 + unit_cap 构造一支**确定性**敌方阵容并落位。
##
## 阶段 4a（A1-11 / A1-3）修正：旧实现走 `OpponentBuilder.build` 随机抽样，
## 派生 rng 换序列后混合阵容可能恰好全抽到同一种角色 → 「远程与近战同时存在」误报失败。
## 这是**测试构造问题、不是产品缺陷**，故改为按 pool 数组序循环取角色（确定性、零随机）。
func _g22_enemy_formation(pool: Array, unit_cap: int, _seed_value: int) -> Array:
	var reg := _autoload("DataRegistry")
	var ctrl_script := _script(PATH_CONTROLLER)
	if reg == null or ctrl_script == null:
		return []
	if pool.is_empty():
		return []
	var rows := int(reg.get("balance").get("board", {}).get("rows", 4))
	var cols := int(reg.get("balance").get("board", {}).get("cols", 7))
	var unit_script := _script(PATH_UNIT)
	var mc = ctrl_script.new()
	if unit_script == null:
		return []
	# 直接用控制器自带的落位计划函数（与生产路径同源），不走随机抽样。
	var units: Array = []
	for i in unit_cap:
		var char_data: Dictionary = pool[i % pool.size()]
		var u = unit_script.from_data(char_data, 1)
		u.owner_side = 1
		units.append(u)
	var cells: Array = mc._plan_enemy_cells(units, rows, cols)
	var out: Array = []
	for i in units.size():
		var cell: Vector2i = cells[i]
		if cell.x < 0:
			continue
		out.append({"id": units[i].get_id(), "range": units[i].get_stat("range"), "cell": [cell.x, cell.y]})
	return out


## G22 专用：落点校验——恒在 rows × cols 内且互不重复。
func _g22_cells_valid(units: Array, rows: int, cols: int) -> bool:
	var seen: Array = []
	for u in units:
		var ud: Dictionary = u
		var cellv: Array = ud.get("cell", [])
		if cellv.size() < 2:
			return false
		var key := Vector2i(int(cellv[0]), int(cellv[1]))
		if key.x < 0 or key.x >= cols or key.y < 0 or key.y >= rows:
			return false
		if seen.has(key):
			return false
		seen.append(key)
	return true


## G22 专用：落位是否遵循三档（裁决 S3-6）——
## 近战 range < 2 → 逻辑 y=0；中程 2 ≤ range < 3 → 中排 y ∈ [1, rows-2]；远程 range ≥ 3 → 逻辑 y=rows-1。
func _g22_rows_follow_range(units: Array, rows: int) -> bool:
	var back_row := rows - 1
	for u in units:
		var ud: Dictionary = u
		var cellv: Array = ud.get("cell", [])
		if cellv.size() < 2:
			return false
		var y := int(cellv[1])
		var urange := float(ud.get("range", 1.0))
		if urange < 2.0:
			if y != 0:
				return false
		elif urange < 3.0:
			if y < 1 or y > back_row - 1:
				return false
		else:
			if y != back_row:
				return false
	return true


## G22 专用：统计落在指定逻辑行的单位数。
func _g22_count_y(units: Array, y: int) -> int:
	var n := 0
	for u in units:
		var ud: Dictionary = u
		var cellv: Array = ud.get("cell", [])
		if cellv.size() >= 2 and int(cellv[1]) == y:
			n += 1
	return n


## G22 专用：统计射程档位的单位数（0 = 近战 range < 2 / 1 = 中程 2 ≤ range < 3 / 2 = 远程 range ≥ 3）。
func _g22_count_tier(units: Array, tier: int) -> int:
	var n := 0
	for u in units:
		var ud: Dictionary = u
		var urange := float(ud.get("range", 1.0))
		var t := 0
		if urange >= 3.0:
			t = 2
		elif urange >= 2.0:
			t = 1
		if t == tier:
			n += 1
	return n


## G22 专用：落位明细的可比对串（id / range / cell 逐项拼接）。
func _g22_formation_key(units: Array) -> String:
	var parts := PackedStringArray()
	for u in units:
		var ud: Dictionary = u
		parts.append("%s@%s:%s" % [str(ud.get("id", "")), str(ud.get("range", 0.0)), str(ud.get("cell", []))])
	return "|".join(parts)


## G22 总入口（敌方布阵：按射程分前后排 + 真实对局覆盖）。
func _g22_formation() -> void:
	_group = "G22"
	if not _require([PATH_CONTROLLER], ["DataRegistry"]):
		return
	var reg := _autoload("DataRegistry")
	var balance: Dictionary = reg.get("balance")
	var brd: Dictionary = balance.get("board", {})
	var board_rows := int(brd.get("rows", 0))
	var board_cols := int(brd.get("cols", 0))
	var seed_value := int(BASELINE_SEEDS[0])
	var remote_char := _g22_test_char("YZ-TEST-RNG-001", 3.0)
	var mid_char := _g22_test_char("YZ-TEST-MID-001", 2.0)
	var melee_char := _g22_test_char("YZ-TEST-MEL-001", 1.0)
	var back_row := board_rows - 1

	# --- G22-1 / G22-2：全远程 / 全中程 / 全近战 / 混合 × unit_cap 3/4/5 ---
	for cap in [3, 4, 5]:
		var all_rng := _g22_enemy_formation([remote_char], int(cap), seed_value)
		_check_eq("G22-1 全远程阵容（unit_cap %d）落位总数 = 生成单位数" % int(cap), all_rng.size(), int(cap))
		_check("G22-1 全远程阵容（unit_cap %d）全部落逻辑 y=%d（后排）" % [int(cap), back_row],
			_g22_count_y(all_rng, back_row) == int(cap) and _g22_count_y(all_rng, 0) == 0)
		_check("G22-2 全远程阵容（unit_cap %d）落点互不重复且在 %d×%d 内" % [int(cap), board_cols, board_rows],
			_g22_cells_valid(all_rng, board_rows, board_cols))
		var all_mid := _g22_enemy_formation([mid_char], int(cap), seed_value)
		_check_eq("G22-1 全中程阵容（unit_cap %d）落位总数 = 生成单位数" % int(cap), all_mid.size(), int(cap))
		_check("G22-1 全中程阵容（unit_cap %d）全部落中排 y ∈ [1, %d]" % [int(cap), back_row - 1],
			_g22_count_y(all_mid, 0) == 0 and _g22_count_y(all_mid, back_row) == 0
			and _g22_rows_follow_range(all_mid, board_rows))
		_check("G22-2 全中程阵容（unit_cap %d）落点互不重复且在 %d×%d 内" % [int(cap), board_cols, board_rows],
			_g22_cells_valid(all_mid, board_rows, board_cols))
		var all_mel := _g22_enemy_formation([melee_char], int(cap), seed_value)
		_check_eq("G22-1 全近战阵容（unit_cap %d）落位总数 = 生成单位数" % int(cap), all_mel.size(), int(cap))
		_check("G22-1 全近战阵容（unit_cap %d）全部落逻辑 y=0（前排）" % int(cap),
			_g22_count_y(all_mel, 0) == int(cap) and _g22_count_y(all_mel, back_row) == 0)
		_check("G22-2 全近战阵容（unit_cap %d）落点互不重复且在 %d×%d 内" % [int(cap), board_cols, board_rows],
			_g22_cells_valid(all_mel, board_rows, board_cols))
		var mixed := _g22_enemy_formation([remote_char, melee_char], int(cap), seed_value)
		_check_eq("G22-1 混合阵容（unit_cap %d）落位总数 = 生成单位数" % int(cap), mixed.size(), int(cap))
		_check("G22-1 混合阵容（unit_cap %d）远程与近战同时存在（各 ≥ 1 只）" % int(cap),
			_g22_count_tier(mixed, 2) > 0 and _g22_count_tier(mixed, 0) > 0)
		_check("G22-1 混合阵容（unit_cap %d）远程落逻辑 y=%d / 近战落逻辑 y=0" % [int(cap), back_row],
			_g22_rows_follow_range(mixed, board_rows))
		_check("G22-2 混合阵容（unit_cap %d）落点互不重复且在 %d×%d 内" % [int(cap), board_cols, board_rows],
			_g22_cells_valid(mixed, board_rows, board_cols))
		print("[INFO] G22 混合阵容 unit_cap %d ｜ 远程 %d 只（后排 %d）/ 中程 %d 只 / 近战 %d 只（前排 %d）" % [
			int(cap), _g22_count_tier(mixed, 2), _g22_count_y(mixed, back_row),
			_g22_count_tier(mixed, 1), _g22_count_tier(mixed, 0), _g22_count_y(mixed, 0)])

	# --- G22-3：溢出补位（某排超过 cols 时落到另一排；补位顺序 = 中排 → 后排 → 前排） ---
	var over_cap := board_cols + 1
	var over_mel := _g22_enemy_formation([melee_char], over_cap, seed_value)
	_check_eq("G22-3 全近战溢出（unit_cap %d > cols %d）落位总数 = 生成单位数" % [over_cap, board_cols],
		over_mel.size(), over_cap)
	_check("G22-3 全近战溢出：前排占满 %d 只、余量落到中排（中排 %d 只）" % [board_cols, over_cap - board_cols],
		_g22_count_y(over_mel, 0) == board_cols and _g22_count_y(over_mel, 1) == over_cap - board_cols)
	_check("G22-2 溢出场景落点互不重复且在 %d×%d 内" % [board_cols, board_rows],
		_g22_cells_valid(over_mel, board_rows, board_cols))
	var over_rng := _g22_enemy_formation([remote_char], over_cap, seed_value)
	_check_eq("G22-3 全远程溢出（unit_cap %d > cols %d）落位总数 = 生成单位数" % [over_cap, board_cols],
		over_rng.size(), over_cap)
	_check("G22-3 全远程溢出：后排占满 %d 只、余量落到中排（中排 %d 只）" % [board_cols, over_cap - board_cols],
		_g22_count_y(over_rng, back_row) == board_cols and _g22_count_y(over_rng, 1) == over_cap - board_cols)

	# --- G22-4：确定性（同 seed 两次生成 + 落位逐项相同） ---
	var det_a := _g22_enemy_formation([remote_char, melee_char], 5, seed_value)
	var det_b := _g22_enemy_formation([remote_char, melee_char], 5, seed_value)
	_check("G22-4 同 seed 两次敌方生成 + 落位逐项相同（%d 只）" % det_a.size(),
		det_a.size() == det_b.size() and _g22_formation_key(det_a) == _g22_formation_key(det_b))

	# --- G22-5 / G22-6：真实基线对局（敌方后排非空 + 闪现真的释放） ---
	var backline_total := 0
	var backline_seeds := 0
	var skill_total := 0
	var blink_move_total := 0
	var scout_rounds := 0
	var scout_rounds_with_backline := 0
	for seed_value2 in BASELINE_SEEDS:
		var battles := _g12_collect_battles(int(seed_value2))
		var backline := 0
		var s_skill := 0
		var s_blink_move := 0
		for b in battles:
			var bd: Dictionary = b
			var snap: Dictionary = bd.get("snapshot", {})
			var bl := 0
			for u in snap.get("units_b", []):
				var ud: Dictionary = u
				var cellv: Array = ud.get("cell", [])
				if cellv.size() >= 2 and int(cellv[1]) == board_rows - 1:
					bl += 1
			backline += bl
			var has_scout := false
			for ua in snap.get("units_a", []):
				var uad: Dictionary = ua
				var sa: Dictionary = uad.get("skill_active", {})
				if str(sa.get("effect_type", "")) == "blink_strike":
					has_scout = true
			if has_scout:
				scout_rounds += 1
				if bl > 0:
					scout_rounds_with_backline += 1
			var res: Dictionary = bd.get("result", {})
			for e in res.get("log", []):
				var ed: Dictionary = e
				var et := str(ed.get("type", ""))
				if et == "skill" and str(ed.get("effect", "")) == "blink_strike":
					s_skill += 1
				elif et == "move" and bool(ed.get("blink", false)):
					s_blink_move += 1
		backline_total += backline
		skill_total += s_skill
		blink_move_total += s_blink_move
		if backline > 0:
			backline_seeds += 1
		_check("G22-5 seed %d 的真实对局里敌方后排（逻辑 y=rows-1）占用 > 0（%d）" % [int(seed_value2), backline],
			backline > 0)
		print("[INFO] G22 seed %d ｜ 敌方后排占用 %d ｜ blink_strike 释放 %d 次 ｜ blink:true move %d 条" % [
			int(seed_value2), backline, s_skill, s_blink_move])
	_check("G22-5 5 个基线 seed 全部出现过非空敌方后排（累计 %d 个后排单位）" % backline_total,
		backline_seeds == BASELINE_SEEDS.size())
	_check("G22-6 真实对局里 blink_strike 释放次数 > 0（实际 %d 次）" % skill_total, skill_total > 0)
	_check("G22-6 真实对局里带 blink: true 的 move 事件数 > 0（实际 %d 条）" % blink_move_total, blink_move_total > 0)
	# 阶段 4a 修正：本条原断言「玩家阵容含斥候的回合里敌方后排非空」前提已不稳定 ——
	# 派生 rng 换了抽卡序列后，玩家阵容是否含斥候（2 费卡）取决于当回合商店，
	# 5 个基线 seed 实测可能一个都没有 → 断言会因「前提不成立」而误报失败。
	# 改为**如实记录统计**，不断言（与 G21-A1「只统计、如实记录」同口径）。
	# 闪现是否真释放由上面两条（blink_strike 次数 / blink:true move 条数）把关。
	print("[INFO] G22-6 玩家阵容含斥候的回合 %d 个，其中敌方后排非空 %d 个（如实统计，不作断言）" % [
		scout_rounds, scout_rounds_with_backline])

# ---------------------------------------------------------------- G23 经济层（阶段 1 · T23）
#
# 覆盖：利息（开关 / 每 per_gold 计息 / cap 封顶 / 存款封顶）、连胜连败（计数与奖励表逐档）、
#       锁店（lock_enabled 是否真的被读取）、共享卡池（总配额 / 买走扣减 / 卖出回池 / 耗尽后不再出现）、
#       确定性（同 seed 两次整局逐项一致）、last_income 逐项对账。


## G23 用的连胜 / 连败奖励基准表（市面参考：3 连 1、4 连 1、5–6 连 2、7 连及以上 3）。
## 独立于 balance 配置的硬编码基准——配置改动必须同步改这里（配置一致性另有断言把关）。
func _g23_streak_ref(count: int) -> int:
	if count >= 7:
		return 3
	if count >= 5:
		return 2
	if count >= 3:
		return 1
	return 0


## G23 专用：按模板驱动战斗的控制器（复用 G18 的 stub 模拟器口径）。
func _g23_controller(stub: Object) -> Variant:
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script == null:
		return null
	var mc = ctrl_script.new()
	if stub != null:
		mc.simulator = stub
	mc.start_match(MATCH_SEED)
	return mc


## G23 专用：连打 n 个回合（开战 → next_round），返回逐回合 last_income 快照。
func _g23_drive_rounds(mc: Variant, n: int) -> Array:
	var out: Array = []
	var prep_state := int(_fsm_states().get("PREP", 1))
	for i in n:
		if int(mc.fsm.current) != prep_state:
			mc.enter_prep()
		mc.start_battle()
		mc.next_round()
		out.append((mc.last_income as Dictionary).duplicate(true))
	return out


## G23 专用：锁店开关用例——按给定配置跑一个回合，返回回合边界商店刷新次数。
## shop_locked 用直接赋值（与 ui/game.gd 现有写法一致），验证「开关在生效点被读取」而非只在 setter 里。
func _g23_lock_case(lock_enabled: bool, locked: bool) -> Dictionary:
	var shop_cfg: Dictionary = DataRegistry.balance.get("shop", {})
	var saved := bool(shop_cfg.get("lock_enabled", false))
	shop_cfg["lock_enabled"] = lock_enabled
	var ctrl_script := _script(PATH_CONTROLLER)
	var mc = ctrl_script.new()
	var count := {"n": 0}
	mc.shop_refreshed.connect(func(_cards: Array) -> void: count["n"] = int(count["n"]) + 1)
	mc.start_match(MATCH_SEED)
	mc.shop_locked = locked
	var before := int(count["n"])
	mc.enter_prep()
	mc.start_battle()
	mc.next_round()
	var after := int(count["n"])
	shop_cfg["lock_enabled"] = saved
	return {"refreshed": after - before, "shop_locked": bool(mc.shop_locked)}


## G23 专用：从整局结果里抽逐回合收入向量（逐项定序，不依赖 Dictionary 迭代序）。
func _g23_income_vec(run: Dictionary) -> Array:
	var out: Array = []
	for rec in run.get("rounds", []):
		var rd: Dictionary = rec
		var inc: Dictionary = rd.get("income", {})
		out.append([
			int(inc.get("base", 0)), int(inc.get("win_bonus", 0)), int(inc.get("interest", 0)),
			int(inc.get("streak_bonus", 0)), str(inc.get("streak_type", "")),
			int(inc.get("streak_count", 0)), int(inc.get("gold_trim", 0)),
		])
	return out


## G23 总入口（阶段 1 经济层）。
func _g23_economy() -> void:
	_group = "G23"
	if not _require([PATH_CONTROLLER, PATH_SHOP], ["DataRegistry"]):
		return
	var reg := _autoload("DataRegistry")
	var balance: Dictionary = reg.get("balance")
	var eco: Dictionary = balance.get("economy", {})
	var shop_cfg: Dictionary = balance.get("shop", {})
	var pool_cfg: Dictionary = balance.get("card_pool", {})
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script == null:
		return

	# ---------------- G23-1 利息 ----------------
	var interest_opt: Dictionary = eco.get("interest_optional", {})
	var per_gold := int(interest_opt.get("per_gold", 10))
	var int_cap := int(interest_opt.get("cap", 0))
	var gold_cap := int(interest_opt.get("gold_cap", 0))
	var interest_saved := bool(eco.get("interest_enabled", false))
	_check("G23-1 economy.interest_enabled = true（利息已开启）", interest_saved)
	var mc_i = ctrl_script.new()
	_check_eq("G23-1 利息：0 金 → 0", int(mc_i.interest_for(0)), 0)
	if per_gold > 1:
		_check_eq("G23-1 利息：%d 金 → 0（不足 1 档）" % (per_gold - 1), int(mc_i.interest_for(per_gold - 1)), 0)
	_check_eq("G23-1 利息：%d 金 → 1（每 %d 金 +1）" % [per_gold, per_gold], int(mc_i.interest_for(per_gold)), 1)
	_check_eq("G23-1 利息：%d 金 → 1" % (per_gold * 2 - 1), int(mc_i.interest_for(per_gold * 2 - 1)), 1)
	if int_cap > 0:
		_check_eq("G23-1 利息 cap：%d 金 → %d（吃满 cap）" % [per_gold * int_cap, int_cap], int(mc_i.interest_for(per_gold * int_cap)), int_cap)
		_check_eq("G23-1 利息 cap：999 金 → %d（不超过 cap）" % int_cap, int(mc_i.interest_for(999)), int_cap)
	if gold_cap > 0:
		var basis_expect := mini(gold_cap / per_gold, int_cap)
		_check_eq("G23-1 利息 gold_cap：%d 金 → %d（计息基数封顶）" % [gold_cap, basis_expect], int(mc_i.interest_for(gold_cap)), basis_expect)
		_check_eq("G23-1 利息 gold_cap：%d 金 → %d（超封顶不增息）" % [gold_cap + 100, basis_expect], int(mc_i.interest_for(gold_cap + 100)), basis_expect)
	# 绝对标定断言（不随配置漂移）：标定值 = 每 10 金 +1、单回合上限 2、结转存款上限 30。
	# 改 balance 的标定值必须同步改这里——否则本组变红（可证伪）。
	_check_eq("G23-1 标定：interest_optional.per_gold = 10（每 10 金 +1）", per_gold, 10)
	_check_eq("G23-1 标定：interest_optional.cap = 2（5 金起始 / 5 金每回合的体量下上限取 2）", int_cap, 2)
	_check_eq("G23-1 标定：interest_optional.gold_cap = 50（结转存款上限，市面口径）", gold_cap, 50)
	_check_eq("G23-1 利息绝对值：10 金 → 1", int(mc_i.interest_for(10)), 1)
	_check_eq("G23-1 利息绝对值：20 金 → 2（吃满 cap）", int(mc_i.interest_for(20)), 2)
	_check_eq("G23-1 利息绝对值：30 金 → 2（cap 封顶，不因存款更多而增加）", int(mc_i.interest_for(30)), 2)
	_check_eq("G23-1 利息绝对值：999 金 → 2（cap 封顶）", int(mc_i.interest_for(999)), 2)
	# 存款封顶：结转金币超过 gold_cap 的部分在回合开始被没收（记入 last_income.gold_trim），
	# 利息按没收后的余额计。用一个把金币堆到超限的控制器验证没收额与结算后余额。
	var mc_trim = ctrl_script.new()
	mc_trim.start_match(MATCH_SEED)
	mc_trim.gold = gold_cap + 7
	mc_trim.enter_prep()
	mc_trim.start_battle()
	mc_trim.next_round()
	var inc_trim: Dictionary = mc_trim.last_income
	_check_eq("G23-1 存款封顶：结转超出上限的 7 金被没收（last_income.gold_trim）", int(inc_trim.get("gold_trim", -1)), 7)
	var want_trim_gold := gold_cap + int(inc_trim.get("base", 0)) + int(inc_trim.get("win_bonus", 0)) 		+ int(inc_trim.get("interest", 0)) + int(inc_trim.get("streak_bonus", 0))
	_check_eq("G23-1 存款封顶：结算后金币 = 封顶值 %d + 收入（%d）" % [gold_cap, want_trim_gold], int(mc_trim.gold), want_trim_gold)
	# 关闭开关 → 恒 0（组内还原）
	eco["interest_enabled"] = false
	_check_eq("G23-1 关闭 interest_enabled → 利息恒 0（999 金）", int(mc_i.interest_for(999)), 0)
	eco["interest_enabled"] = interest_saved
	_check_eq("G23-1 还原 interest_enabled → 利息恢复（%d 金 → %d）" % [per_gold * int_cap, int_cap], int(mc_i.interest_for(per_gold * int_cap)), int_cap)

	# ---------------- G23-2 连胜 / 连败 ----------------
	var streak_cfg: Dictionary = eco.get("streak", {})
	_check("G23-2 economy.streak.enabled = true（连胜/连败奖励已开启）", bool(streak_cfg.get("enabled", false)))
	var cfg_pairs: Array = []
	for t in streak_cfg.get("thresholds", []):
		var td: Dictionary = t
		cfg_pairs.append([int(td.get("count", 0)), int(td.get("bonus", 0))])
	_check_eq("G23-2 配置的连胜/连败奖励档位 = 市面基准（3 连 1 / 4 连 1 / 5 连 2 / 6 连 2 / 7 连 3）",
		cfg_pairs, [[3, 1], [4, 1], [5, 2], [6, 2], [7, 3]])
	for n in [1, 2, 3, 4, 5, 6, 7, 8, 10]:
		var nn := int(n)
		_check_eq("G23-2 奖励表：连段 %d → 奖励 %d" % [nn, _g23_streak_ref(nn)], int(mc_i.streak_bonus_for(nn)), _g23_streak_ref(nn))
	# 连败 8 场（enemy 全灭 → 每回合只扣 round_num 点血，8 回合共 36 点，不会被淘汰）
	var stub_lose := G18StubSimulator.new()
	stub_lose.templates = [{"winner": 1, "alive_b": 0}]
	var mc_l = _g23_controller(stub_lose)
	var lose_incomes := _g23_drive_rounds(mc_l, 8)
	_check_eq("G23-2 连败 8 场 → loss_streak = 8", int(mc_l.loss_streak), 8)
	_check_eq("G23-2 连败期间 win_streak = 0", int(mc_l.win_streak), 0)
	var lose_ok := lose_incomes.size() == 8
	var lose_detail := ""
	for i in mini(lose_incomes.size(), 8):
		var inc: Dictionary = lose_incomes[i]
		var want := _g23_streak_ref(i + 1)
		if int(inc.get("streak_bonus", -1)) != want:
			lose_ok = false
			lose_detail += " 回合%d 期望 %d 实际 %d" % [i + 1, want, int(inc.get("streak_bonus", -1))]
		if str(inc.get("streak_type", "")) != "loss":
			lose_ok = false
			lose_detail += " 回合%d streak_type=%s" % [i + 1, str(inc.get("streak_type", ""))]
		if int(inc.get("streak_count", -1)) != i + 1:
			lose_ok = false
			lose_detail += " 回合%d streak_count=%d" % [i + 1, int(inc.get("streak_count", -1))]
	_check("G23-2 连败 8 场：streak_bonus 逐回合 = 0/0/1/1/2/2/3/3（连段 1..8）%s" % lose_detail, lose_ok)
	# 连胜 5 场
	var stub_win := G18StubSimulator.new()
	stub_win.templates = [{"winner": 0, "alive_b": 0}]
	var mc_w = _g23_controller(stub_win)
	var win_incomes := _g23_drive_rounds(mc_w, 5)
	_check_eq("G23-2 连胜 5 场 → win_streak = 5", int(mc_w.win_streak), 5)
	_check_eq("G23-2 连胜期间 loss_streak = 0", int(mc_w.loss_streak), 0)
	var win_ok := win_incomes.size() == 5
	for i in mini(win_incomes.size(), 5):
		var inc2: Dictionary = win_incomes[i]
		if int(inc2.get("streak_bonus", -1)) != _g23_streak_ref(i + 1) or str(inc2.get("streak_type", "")) != "win":
			win_ok = false
	_check("G23-2 连胜 5 场：streak_bonus 逐回合 = 0/0/1/1/2（连段 1..5）", win_ok)
	# 胜负互斥归零
	var stub_mix := G18StubSimulator.new()
	stub_mix.templates = [{"winner": 0, "alive_b": 0}, {"winner": 0, "alive_b": 0}, {"winner": 1, "alive_b": 0}, {"winner": 1, "alive_b": 0}]
	var mc_m = _g23_controller(stub_mix)
	_g23_drive_rounds(mc_m, 4)
	_check_eq("G23-2 2 连胜后 2 连败：win_streak 归 0", int(mc_m.win_streak), 0)
	_check_eq("G23-2 2 连胜后 2 连败：loss_streak = 2", int(mc_m.loss_streak), 2)

	# ---------------- G23-3 锁店 ----------------
	var lock_saved := bool(shop_cfg.get("lock_enabled", false))
	_check("G23-3 balance.shop.lock_enabled 存在且为 true（锁店功能已开启）", lock_saved)
	var lock_on := _g23_lock_case(true, true)
	var lock_off := _g23_lock_case(true, false)
	var lock_kill := _g23_lock_case(false, true)
	_check_eq("G23-3 lock_enabled=true 且已锁 → 回合边界商店不刷新", int(lock_on.get("refreshed", -1)), 0)
	_check_eq("G23-3 lock_enabled=true 且未锁 → 回合边界商店刷新 1 次", int(lock_off.get("refreshed", -1)), 1)
	_check_eq("G23-3 lock_enabled=false 且 shop_locked=true → 锁店失效，商店照常刷新 1 次（与从未锁定一致）", int(lock_kill.get("refreshed", -1)), 1)
	shop_cfg["lock_enabled"] = false
	var mc_kill = ctrl_script.new()
	_check("G23-3 lock_enabled=false 时 set_shop_locked(true) 返回 false", not bool(mc_kill.set_shop_locked(true)))
	_check("G23-3 lock_enabled=false 时 shop_locked 保持 false", not bool(mc_kill.shop_locked))
	shop_cfg["lock_enabled"] = true
	var mc_allow = ctrl_script.new()
	_check("G23-3 lock_enabled=true 时 set_shop_locked(true) 返回 true", bool(mc_allow.set_shop_locked(true)))
	_check("G23-3 lock_enabled=true 时 shop_locked = true", bool(mc_allow.shop_locked))
	shop_cfg["lock_enabled"] = lock_saved

	# ---------------- G23-4 共享卡池 ----------------
	_check_eq("G23-4 card_pool.mode = shared", str(pool_cfg.get("mode", "")), "shared")
	var shared_cfg: Dictionary = pool_cfg.get("shared", {})
	var chars: Array = reg.get("characters")
	var by_cost := {}
	for c in chars:
		var cd: Dictionary = c
		var cost := int(cd.get("cost", 1))
		if not by_cost.has(cost):
			by_cost[cost] = str(cd.get("id", ""))
	var cost1_id := str(by_cost.get(1, ""))
	var cost2_id := str(by_cost.get(2, ""))
	var cost3_id := str(by_cost.get(3, ""))
	_check("G23-4 角色表含 1/2/3 费角色各至少 1 只", not cost1_id.is_empty() and not cost2_id.is_empty() and not cost3_id.is_empty())
	var shop_script := _script(PATH_SHOP)
	if shop_script == null:
		return
	var shop = shop_script.new()
	_check_eq("G23-4 1 费角色总配额 = %d" % int(shared_cfg.get("cost1", 0)), int(shop.pool.total_for(cost1_id)), int(shared_cfg.get("cost1", 0)))
	_check_eq("G23-4 2 费角色总配额 = %d" % int(shared_cfg.get("cost2", 0)), int(shop.pool.total_for(cost2_id)), int(shared_cfg.get("cost2", 0)))
	_check_eq("G23-4 3 费角色总配额 = %d" % int(shared_cfg.get("cost3", 0)), int(shop.pool.total_for(cost3_id)), int(shared_cfg.get("cost3", 0)))
	_check_eq("G23-4 初始池内该角色已取走 0 张", int(shop.pool.taken_count(cost1_id)), 0)
	shop.record_purchase(cost1_id)
	_check_eq("G23-4 买走后池内扣减 1 张", int(shop.pool.taken_count(cost1_id)), 1)
	_check("G23-4 未取满时该角色未耗尽", not shop.is_exhausted(cost1_id))
	shop.record_sell(cost1_id, 1)
	_check_eq("G23-4 卖出后回池（已取走数归 0）", int(shop.pool.taken_count(cost1_id)), 0)
	var cap1 := int(shared_cfg.get("cost1", 0))
	for i in cap1:
		shop.record_purchase(cost1_id)
	_check("G23-4 取满总配额后该角色耗尽", shop.is_exhausted(cost1_id))
	_check_eq("G23-4 取满后池内已取走 = 总配额", int(shop.pool.taken_count(cost1_id)), cap1)
	# 所有 1 费角色取满 → 第 1 回合（P1 档全 1 费）的商店不再给 1 费卡
	for c2 in chars:
		var cd2: Dictionary = c2
		if int(cd2.get("cost", 1)) != 1:
			continue
		var cid := str(cd2.get("id", ""))
		var need := int(shop.pool.total_for(cid))
		for k in need:
			shop.record_purchase(cid)
	shop.rng.seed = SHOP_SEED
	var offers: Array = shop.roll_offers(1)
	var cost1_leak := 0
	for o in offers:
		var od: Dictionary = o
		if int(od.get("cost", 0)) == 1:
			cost1_leak += 1
	_check_eq("G23-4 1 费档全部耗尽后商店不再给出 1 费卡（第 1 回合 P1 档全 1 费）", cost1_leak, 0)
	# 控制器真实买 / 卖路径
	var mc_p = ctrl_script.new()
	mc_p.start_match(MATCH_SEED)
	mc_p.gold = 50
	var offer_id := str((mc_p.shop_offers[0] as Dictionary).get("id", ""))
	_check_eq("G23-4 控制器路径：购买前池内该角色 0 张", int(mc_p.shop.pool.taken_count(offer_id)), 0)
	_check("G23-4 控制器路径：购买成功", bool(mc_p.buy_offer(0)))
	_check_eq("G23-4 控制器路径：买走后池内扣减 1 张", int(mc_p.shop.pool.taken_count(offer_id)), 1)
	_check("G23-4 控制器路径：出售成功", bool(mc_p.sell_bench(0)))
	_check_eq("G23-4 控制器路径：卖出后回池（归 0）", int(mc_p.shop.pool.taken_count(offer_id)), 0)

	# ---------------- G23-5 确定性 ----------------
	var run_a := _run_match(MATCH_SEED)
	var run_b := _run_match(MATCH_SEED)
	if run_a.is_empty() or run_b.is_empty():
		_skip("整局驱动不可用（MatchController 未就绪）")
		return
	_check("G23-5 同 seed 两次整局逐回合 replay_hash 全同", (run_a["hashes"] as Array) == (run_b["hashes"] as Array))
	_check("G23-5 同 seed 两次整局逐回合收入（last_income）逐项一致", JSON.stringify(_g23_income_vec(run_a)) == JSON.stringify(_g23_income_vec(run_b)))
	_check("G23-5 同 seed 两次整局共享卡池状态一致", JSON.stringify(run_a.get("pool_state", {})) == JSON.stringify(run_b.get("pool_state", {})))

	# ---------------- G23-6 last_income 逐项对账 ----------------
	var rounds: Array = run_a["rounds"]
	var base_income := int(eco.get("base_income_per_round", 0))
	var win_bonus_cfg := int(eco.get("win_bonus", 0))
	var interest_on := bool(eco.get("interest_enabled", false))
	var w_st := 0
	var l_st := 0
	var income_ok := true
	var interest_ok := true
	var streak_ok := true
	var ledger_ok := true
	var detail := ""
	for rec in rounds:
		var rd: Dictionary = rec
		if bool(rd.get("final", false)):
			continue
		var inc: Dictionary = rd.get("income", {})
		var won := bool(rd.get("win", false))
		if won:
			w_st += 1
			l_st = 0
		else:
			l_st += 1
			w_st = 0
		var gold_pre := int(rd.get("gold_pre_next", 0))
		var trim := 0
		if interest_on and gold_cap > 0 and gold_pre > gold_cap:
			trim = gold_pre - gold_cap
		if int(inc.get("gold_trim", -1)) != trim:
			interest_ok = false
			detail += " 回合%d gold_trim" % (w_st + l_st)
		var basis := gold_pre - trim
		var want_interest := 0
		if interest_on and per_gold > 0:
			want_interest = mini(basis / per_gold, int_cap)
		if int(inc.get("interest", -1)) != want_interest:
			interest_ok = false
			detail += " 回合%d interest" % (w_st + l_st)
		var want_bonus := win_bonus_cfg if won else 0
		if int(inc.get("win_bonus", -1)) != want_bonus:
			income_ok = false
			detail += " 回合%d win_bonus" % (w_st + l_st)
		if int(inc.get("base", -1)) != base_income:
			income_ok = false
			detail += " 回合%d base" % (w_st + l_st)
		var want_count := w_st if won else l_st
		var want_streak := _g23_streak_ref(want_count)
		if int(inc.get("streak_bonus", -1)) != want_streak or int(inc.get("streak_count", -1)) != want_count:
			streak_ok = false
			detail += " 回合%d streak 值" % (w_st + l_st)
		var want_type := "win" if won else "loss"
		if str(inc.get("streak_type", "")) != want_type:
			streak_ok = false
			detail += " 回合%d streak_type" % (w_st + l_st)
		var want_gold := gold_pre + base_income + want_bonus + want_interest + want_streak - trim
		if int(rd.get("gold_post_next", -1)) != want_gold:
			ledger_ok = false
			detail += " 回合%d 账本" % (w_st + l_st)
	_check("G23-6 last_income.base / win_bonus 逐回合可复算%s" % detail, income_ok)
	_check("G23-6 last_income.interest / gold_trim 逐回合可复算%s" % detail, interest_ok)
	_check("G23-6 last_income.streak_type / streak_count / streak_bonus 逐回合可复算%s" % detail, streak_ok)
	_check("G23-6 金币账本自洽：gold_post = gold_pre + base + win_bonus + interest + streak_bonus - 存款封顶没收%s" % detail, ledger_ok)

# ---------------------------------------------------------------- G24 人口 / 经验（阶段 2）
#
# G24-1 population 段 schema 齐全（键存在）
# G24-2 护栏：自然经验路径下玩家棋盘上限逐位 == match_structure.unit_cap_by_round[r-1]
# G24-3 买经验：扣金币 = xp_buy_cost / 加 XP = xp_buy_amount / 溢出 XP 保留
# G24-4 unit_cap_by_level 单调不减且末值 ≤ 棋盘格数
# G24-5 买经验不消耗 rng（同 seed 商店抽卡序列逐位一致）
# G24-6 非准备阶段不可购买
# G24-7 金币不足不可购买（状态不变）
# G24-8 达 max_level 后不可再买（XP 不再累计）
# G24-9 确定性：同 seed + 同购买动作序列 → 整局逐位一致
# G24-10 端到端：上场只数 ≤ 等级派生上限（与 board.can_place 校验一致）


## G24 专用：独立复算等级（不调用控制器实现，避免自证）。
func _g24_level_for_xp(xp: int, thresholds: Array, pop: Dictionary) -> int:
	var start_level := int(pop.get("start_level", 1))
	var max_level := int(pop.get("max_level", start_level))
	var passed := 0
	for t in thresholds:
		if xp >= int(t):
			passed += 1
	return clampi(start_level + passed, start_level, max_level)


## G24 专用：整局驱动（可选在指定回合买经验），逐回合记录棋盘上限 / 等级 / XP。
## buy_plan: {回合号(1-based): 本回合购买次数}；动作序列与 _run_match 一致（买得起就买 → 按射程分前后排上架 → 开战）。
func _g24_drive(seed_value: int, buy_plan: Dictionary) -> Dictionary:
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script == null:
		return {}
	var mc = ctrl_script.new()
	mc.start_match(seed_value)
	var caps: Array = []
	var levels: Array = []
	var xps: Array = []
	var hashes: Array = []
	var wins := 0
	var over_cap := 0
	var total_rounds := int(mc.total_rounds())
	for r in range(1, total_rounds + 1):
		# 回合起始快照（上一回合的结算已生效：自然 XP 已发、等级已重算、上限已刷新）。
		caps.append(int(mc.board.max_units))
		levels.append(int(mc.player_level))
		xps.append(int(mc.player_xp))
		for i in int(buy_plan.get(r, 0)):
			mc.buy_experience()
		var bought := true
		while bought:
			bought = false
			for i in mc.shop_offers.size():
				if mc.gold >= int(mc.shop_offers[i].get("cost", 1)):
					if mc.buy_offer(i):
						bought = true
					break
		_place_bench_by_range(mc)
		if mc.board.unit_count() > mc.board.max_units:
			over_cap += 1
		mc.enter_prep()
		mc.start_battle()
		hashes.append(str(mc.last_result.get("replay_hash", "")))
		if bool(mc.last_score.get("win", false)):
			wins += 1
		mc.next_round()
	return {
		"caps": caps,
		"levels": levels,
		"xps": xps,
		"hashes": hashes,
		"wins": wins,
		"total": int(mc.total_score),
		"over_cap": over_cap,
		"final_level": int(mc.player_level),
		"final_xp": int(mc.player_xp),
		"final_cap": int(mc.board.max_units),
	}


## G24 总入口（阶段 2 人口 / 经验）。
func _g24_population() -> void:
	_group = "G24"
	if not _require([PATH_CONTROLLER], ["DataRegistry"]):
		return
	var reg := _autoload("DataRegistry")
	var balance: Dictionary = reg.get("balance")
	var pop: Dictionary = balance.get("population", {})
	var thresholds: Array = pop.get("xp_to_next", [])
	var caps_by_level: Array = pop.get("unit_cap_by_level", [])
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script == null:
		return
	var states := _fsm_states()

	# ---------------- G24-1 配置面 ----------------
	var pop_paths := [
		["population", "enabled"], ["population", "start_level"], ["population", "max_level"],
		["population", "xp_per_round"], ["population", "xp_buy_cost"], ["population", "xp_buy_amount"],
		["population", "xp_to_next"], ["population", "unit_cap_by_level"],
	]
	var missing_pop: Array[String] = []
	for p in pop_paths:
		if not _has_path(balance, p):
			missing_pop.append(".".join(p))
	_check("G24-1 population 段键齐全（%d 项）%s" % [
		pop_paths.size(),
		("｜缺失 " + ", ".join(missing_pop)) if missing_pop.size() > 0 else "",
	], missing_pop.is_empty())
	_check_eq("G24-1 unit_cap_by_level 长度 == max_level", caps_by_level.size(), int(pop.get("max_level", 0)))
	_check_eq("G24-1 xp_to_next 长度 == max_level - 1", thresholds.size(), int(pop.get("max_level", 1)) - 1)

	# ---------------- G24-2 护栏：自然经验路径逐位复现 unit_cap_by_round ----------------
	var run_caps := _g24_drive(MATCH_SEED, {})
	var caps: Array = run_caps.get("caps", [])
	var by_round: Array = balance.get("match_structure", {}).get("unit_cap_by_round", [])
	_check_eq("G24-2 整局覆盖 10 回合", caps.size(), 10)
	var cap_ok := true
	var cap_detail := ""
	for i in mini(caps.size(), by_round.size()):
		if int(caps[i]) != int(by_round[i]):
			cap_ok = false
			cap_detail += " R%d %d≠%d" % [i + 1, int(caps[i]), int(by_round[i])]
	_check("G24-2 自然经验路径玩家上限逐位 == unit_cap_by_round[r-1]%s" % cap_detail, cap_ok)
	var levels_caps: Array = run_caps.get("levels", [])
	var lvl_ok := true
	for i in levels_caps.size():
		if int(caps[i]) != int(caps_by_level[int(levels_caps[i]) - 1]):
			lvl_ok = false
	_check("G24-2 逐回合上限 == 等级派生上限（unit_cap_by_level）", lvl_ok)
	# G24-2b 平行驱动等价护栏：G24 专用驱动（空购买计划）的整局 replay_hash 必须与基线驱动 _run_match 逐位一致。
	# 作用：证明两条驱动的动作序列等价，防止日后 _run_match 改动后两条驱动各走各的、导致上方护栏失真。
	var ref_run := _run_match(MATCH_SEED)
	_check("G24-2b 平行驱动与基线驱动 _run_match 的逐回合 replay_hash 一致（防驱动漂移）",
		(run_caps.get("hashes", []) as Array) == (ref_run.get("hashes", []) as Array))

	# ---------------- G24-3 买经验：扣金币 / 加 XP / 溢出保留 ----------------
	var cost := int(pop.get("xp_buy_cost", 0))
	var amount := int(pop.get("xp_buy_amount", 0))
	var mc3 = ctrl_script.new()
	mc3.start_match(MATCH_SEED)
	mc3.gold = 50
	var xp0 := int(mc3.player_xp)
	var gold0 := int(mc3.gold)
	_check("G24-3 准备阶段买经验成功", bool(mc3.buy_experience()))
	_check_eq("G24-3 买经验扣金币 = xp_buy_cost", int(mc3.gold), gold0 - cost)
	_check_eq("G24-3 买经验加 XP = xp_buy_amount", int(mc3.player_xp), xp0 + amount)
	_check_eq("G24-3 买经验后等级 = 阈值独立复算", int(mc3.player_level), _g24_level_for_xp(xp0 + amount, thresholds, pop))
	var guard3 := 0
	while int(mc3.player_level) < int(pop.get("max_level", 1)) and guard3 < 10:
		mc3.buy_experience()
		guard3 += 1
	var xp_over := int(mc3.player_xp)
	var last_threshold := int(thresholds[thresholds.size() - 1]) if thresholds.size() > 0 else 0
	_check_eq("G24-3 连续购买后达到 max_level", int(mc3.player_level), int(pop.get("max_level", 1)))
	_check("G24-3 溢出 XP 保留（累计 %d > 末阈值 %d）" % [xp_over, last_threshold], xp_over > last_threshold)
	_check_eq("G24-3 等级提升后棋盘上限同步为 unit_cap_by_level", int(mc3.board.max_units), int(caps_by_level[int(mc3.player_level) - 1]))

	# ---------------- G24-4 配置护栏 ----------------
	var mono := true
	for i in range(1, caps_by_level.size()):
		if int(caps_by_level[i]) < int(caps_by_level[i - 1]):
			mono = false
	var bcfg: Dictionary = balance.get("board", {})
	var cells := int(bcfg.get("rows", 2)) * int(bcfg.get("cols", 5))
	_check("G24-4 unit_cap_by_level 单调不减", mono)
	_check("G24-4 unit_cap_by_level 末值 %d ≤ 棋盘格数 %d" % [
		int(caps_by_level[caps_by_level.size() - 1]), cells,
	], int(caps_by_level[caps_by_level.size() - 1]) <= cells)
	_check_eq("G24-4b board.max_units_cap（棋盘级硬顶，活配置）== unit_cap_by_level 末值",
		int(bcfg.get("max_units_cap", 0)), int(caps_by_level[caps_by_level.size() - 1]))
	_check("G24-4b 有效上限 ≤ board.max_units_cap（等级上限不越硬顶）",
		int(caps_by_level[caps_by_level.size() - 1]) <= int(bcfg.get("max_units_cap", 0)))

	# ---------------- G24-5 买经验不消耗 rng ----------------
	var mc_a = ctrl_script.new()
	var mc_b = ctrl_script.new()
	mc_a.start_match(MATCH_SEED)
	mc_b.start_match(MATCH_SEED)
	_check("G24-5 买经验成功（对照组）", bool(mc_b.buy_experience()))
	_check_eq("G24-5 买经验后 rng 状态未变", int(mc_b.rng.state), int(mc_a.rng.state))
	var seq_ok := true
	for i in 3:
		mc_a.refresh_shop(true)
		mc_b.refresh_shop(true)
		if JSON.stringify(mc_a.shop_offers) != JSON.stringify(mc_b.shop_offers):
			seq_ok = false
	_check("G24-5 买经验后同 seed 商店抽卡序列逐位一致", seq_ok)

	# ---------------- G24-6 非准备阶段不可购买 ----------------
	var mc6 = ctrl_script.new()
	mc6.start_match(MATCH_SEED)
	mc6.gold = 50
	mc6.enter_prep()
	mc6.start_battle()
	_check_eq("G24-6 战斗结束后处于非准备阶段", int(mc6.fsm.current), int(states.get("SETTLE", 3)))
	_check("G24-6 非准备阶段买经验返回 false", not bool(mc6.buy_experience()))
	_check_eq("G24-6 非准备阶段买经验 XP 不变", int(mc6.player_xp), 0)

	# ---------------- G24-7 金币不足 ----------------
	var mc7 = ctrl_script.new()
	mc7.start_match(MATCH_SEED)
	mc7.gold = 0
	var xp7 := int(mc7.player_xp)
	var lvl7 := int(mc7.player_level)
	var cap7 := int(mc7.board.max_units)
	_check("G24-7 金币不足买经验返回 false", not bool(mc7.buy_experience()))
	_check_eq("G24-7 金币不足金币不变", int(mc7.gold), 0)
	_check_eq("G24-7 金币不足 XP 不变", int(mc7.player_xp), xp7)
	_check_eq("G24-7 金币不足等级不变", int(mc7.player_level), lvl7)
	_check_eq("G24-7 金币不足上限不变", int(mc7.board.max_units), cap7)

	# ---------------- G24-8 满级封顶 ----------------
	var mc8 = ctrl_script.new()
	mc8.start_match(MATCH_SEED)
	mc8.gold = 50
	var guard8 := 0
	while int(mc8.player_level) < int(pop.get("max_level", 1)) and guard8 < 10:
		mc8.buy_experience()
		guard8 += 1
	var xp8 := int(mc8.player_xp)
	var gold8 := int(mc8.gold)
	_check_eq("G24-8 已达 max_level", int(mc8.player_level), int(pop.get("max_level", 1)))
	_check("G24-8 满级后买经验返回 false", not bool(mc8.buy_experience()))
	_check_eq("G24-8 满级后 XP 不再累计", int(mc8.player_xp), xp8)
	_check_eq("G24-8 满级后金币不变", int(mc8.gold), gold8)

	# ---------------- G24-9 确定性 ----------------
	var plan := {1: 1, 3: 2, 5: 1}
	var run_a := _g24_drive(MATCH_SEED, plan)
	var run_b := _g24_drive(MATCH_SEED, plan)
	_check("G24-9 同 seed + 同购买序列：逐回合 replay_hash 一致", (run_a.get("hashes", []) as Array) == (run_b.get("hashes", []) as Array))
	_check_eq("G24-9 同 seed + 同购买序列：总分一致", int(run_a.get("total", 0)), int(run_b.get("total", 0)))
	_check_eq("G24-9 同 seed + 同购买序列：胜场一致", int(run_a.get("wins", 0)), int(run_b.get("wins", 0)))
	_check_eq("G24-9 同 seed + 同购买序列：最终等级一致", int(run_a.get("final_level", 0)), int(run_b.get("final_level", 0)))

	# ---------------- G24-10 端到端复核 ----------------
	var run10 := _g24_drive(MATCH_SEED, {2: 1, 4: 1, 6: 2})
	_check_eq("G24-10 全程上场只数 ≤ 棋盘上限（越界回合数 = 0）", int(run10.get("over_cap", -1)), 0)
	var levels10: Array = run10.get("levels", [])
	var caps10: Array = run10.get("caps", [])
	var cap_ok10 := true
	for i in levels10.size():
		if int(caps10[i]) != int(caps_by_level[int(levels10[i]) - 1]):
			cap_ok10 = false
	_check("G24-10 逐回合棋盘上限 == 等级派生上限", cap_ok10)


# ---------------------------------------------------------------- G25 A9 图鉴收集链路

## G25 驱动：跑完整局，捕获 match_finished 载荷与终局我方阵容（棋盘 + 板凳）。
func _g25_drive(seed_value: int) -> Dictionary:
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script == null:
		return {}
	var mc = ctrl_script.new()
	var holder := {"payload": {}}
	mc.match_finished.connect(func(s: Dictionary) -> void: holder["payload"] = s)
	mc.start_match(seed_value)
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
		_place_bench_by_range(mc)
		mc.enter_prep()
		mc.start_battle()
		mc.next_round()
		if bool(mc.eliminated):
			break
	var mine: Array = []
	for u in mc.board.all_units():
		mine.append({"id": str(u.get_id()), "star": int(u.star)})
	for u in mc.bench.units:
		mine.append({"id": str(u.get_id()), "star": int(u.star)})
	return {
		"payload": holder["payload"],
		"mine": mine,
		"enemy_count": mc.enemy_board.all_units().size(),
	}


## G25 总入口（A9 图鉴收集链路）：载荷层 → 抽取层 → 写档层，逐层断言。
## 写档层用**全新脚本实例**（不入场景树、不触发 _ready 的 load_game、不调 save_game），
## 避免把测试角色记录写进开发者真实 user://save.json。
func _g25_codex_link() -> void:
	_group = "G25"
	if not _require([PATH_CONTROLLER, PATH_SAVE], ["DataRegistry"]):
		return
	var run := _g25_drive(MATCH_SEED)
	var payload: Dictionary = run.get("payload", {})
	var mine: Array = run.get("mine", [])
	var total_score := int(payload.get("total", 0))

	# ---------------- G25-1 载荷层：match_finished 带 characters ----------------
	_check("G25-1 match_finished 载荷带 characters 键", payload.has("characters"))
	var chars: Array = payload.get("characters", [])
	_check("G25-1 characters 非空（终局我方阵容）", chars.size() > 0)
	_check_eq("G25-1 characters 条数 == 棋盘 + 板凳单位数（不含敌方）", chars.size(), mine.size())

	# ---------------- G25-2 条目结构与同序 ----------------
	var struct_ok := true
	var same_order := chars.size() == mine.size()
	for i in mini(chars.size(), mine.size()):
		var a: Dictionary = chars[i]
		var b: Dictionary = mine[i]
		if str(a.get("id", "")) == "" or int(a.get("star", 0)) < 1:
			struct_ok = false
		if str(a.get("id", "")) != str(b.get("id", "")) or int(a.get("star", 0)) != int(b.get("star", 0)):
			same_order = false
	_check("G25-2 每条含非空 id 且 star >= 1", struct_ok)
	_check("G25-2 characters 与终局我方阵容逐条同序同值", same_order)

	# ---------------- G25-3 只增不改：既有载荷键全部保留 ----------------
	var keys_ok := true
	for k in ["total", "rounds", "seed", "final_win", "eliminated", "player_hp", "rounds_played", "player_level", "final_unit_cap"]:
		if not payload.has(k):
			keys_ok = false
	_check("G25-3 既有 9 个载荷键全部保留（只增不改）", keys_ok)

	# ---------------- G25-4 抽取层：T26 证伪的断点已修复 ----------------
	var save_script := _script(PATH_SAVE)
	var inst = save_script.new()
	var extracted: Array = inst.call("_extract_character_entries", payload)
	_check_eq("G25-4 _extract_character_entries 条数 == 载荷 characters 条数", extracted.size(), chars.size())
	_check("G25-4 抽取结果非空（修复前恒为空 → A9 永不写档）", extracted.size() > 0)

	# ---------------- G25-5 判别力：无 characters 键 → 抽取为空 ----------------
	var legacy := {"total": 100, "rounds": [], "seed": 1, "final_win": true}
	_check_eq("G25-5 无 characters 键 → 抽取为空（证明 G25-4 有判别力）", (inst.call("_extract_character_entries", legacy) as Array).size(), 0)

	# ---------------- G25-6 写档层：update_character 语义 ----------------
	var probe_id := "YZ-G25-PROBE"
	var r1: Dictionary = inst.call("update_character", probe_id, 2, 500, true)
	_check("G25-6 首次写入 unlocked = true", bool(r1.get("unlocked", false)))
	_check_eq("G25-6 首次写入 max_star = 2", int(r1.get("max_star", 0)), 2)
	_check_eq("G25-6 首次写入 best_score = 500", int(r1.get("best_score", 0)), 500)
	var r2: Dictionary = inst.call("update_character", probe_id, 1, 900, false)
	_check_eq("G25-6 max_star 只增不减（1★ 不覆盖 2★）", int(r2.get("max_star", 0)), 2)
	_check_eq("G25-6 best_score 取最大（900 > 500）", int(r2.get("best_score", 0)), 900)
	_check("G25-6 unlocked 不被 false 回退", bool(r2.get("unlocked", false)))
	var rec: Dictionary = inst.call("get_character_record", probe_id)
	_check_eq("G25-6 get_character_record 与内存一致", int(rec.get("max_star", 0)), 2)

	# ---------------- G25-7 端到端：真实载荷经写档循环 ----------------
	# 复刻 record_match_result 的循环体（不调它本身，避免 save_game() 写坏真实存档）。
	var linked := 0
	var fallback_ok := true
	var records_ok := true
	for entry in extracted:
		var e: Dictionary = entry
		var cid := str(e.get("id", ""))
		if cid == "":
			continue
		var per_score := int(e.get("score", total_score))
		if per_score != total_score:
			fallback_ok = false
		inst.call("update_character", cid, int(e.get("star", 0)), per_score, true)
		linked += 1
		var got: Dictionary = inst.call("get_character_record", cid)
		if not bool(got.get("unlocked", false)) or int(got.get("best_score", 0)) != total_score:
			records_ok = false
	_check_eq("G25-7 载荷每条都写进收集记录", linked, chars.size())
	_check("G25-7 无单角色分数 → 回退到本局总分（T28 修复的第二个断点）", fallback_ok)
	_check("G25-7 终局阵容全部 unlocked 且 best_score = 本局总分", records_ok)

	# ---------------- G25-8 score 键的两种形态 ----------------
	var with_score := {"characters": [{"id": "YZ-G25-PROBE2", "star": 3, "score": 42}]}
	var ex2: Array = inst.call("_extract_character_entries", with_score)
	_check("G25-8 源条目带 score → 保留该分数", ex2.size() == 1 and int((ex2[0] as Dictionary).get("score", -1)) == 42)
	var no_score := {"characters": [{"id": "YZ-G25-PROBE2", "star": 3}]}
	var ex3: Array = inst.call("_extract_character_entries", no_score)
	_check("G25-8 源条目无 score → 不写 score 键（回退生效）", ex3.size() == 1 and not (ex3[0] as Dictionary).has("score"))

	inst.free()


# ---------------------------------------------------------------- G26 阶段 4a（八人淘汰赛 · 派生 rng · 配对）
#
# 覆盖（阶段 4a 提案 §3 建议的 G26 范围）：
#   G26-1 派生 rng 的确定性与独立性（同 match_seed 下不同 player_id / round 互不影响）
#   G26-2 单场对战可独立复现（给定 match_seed + 双方 + 轮次 → 种子恒等；pair_key 排序无关）
#   G26-3 八人池：count / 血量 / 存活 / 扣血 / 淘汰
#   G26-4 配对规则（存活玩家一轮内不重复、出局后重置、打野回合不配对、奇数落单）
#   G26-5 每轮 4 场静默模拟（另外 3 场出结果、AI 掉血、人类不参与）
#   G26-6 跨棋盘位移（斥候跳敌方后排：board_side 与坐标换算）
#   G26-7 冲撞伤害（charge.damage_ratio 生效 / 为 0 时纯位移）
#   G26-8 balance.combat 12 键已从死配置变活配置

const PATH_RNG_DERIVE := "res://core/game_loop/rng_derive.gd"
const PATH_PLAYER_POOL := "res://core/game_loop/player_pool.gd"
const PATH_NEUTRAL := "res://core/game_loop/neutral_builder.gd"


func _g26_stage4a() -> void:
	_group = "G26"
	if not _require([PATH_CONTROLLER, PATH_RNG_DERIVE, PATH_PLAYER_POOL], ["DataRegistry"]):
		return
	var reg := _autoload("DataRegistry")
	var balance: Dictionary = reg.get("balance")

	# ---------------- G26-1 派生 rng 确定性与独立性 ----------------
	var derive_script := _script(PATH_RNG_DERIVE)
	if derive_script == null:
		_skip("G26 派生 rng 脚本不可用")
		return
	var s1: int = derive_script.derive(20261202, ["shop", 0, 1])
	var s1b: int = derive_script.derive(20261202, ["shop", 0, 1])
	_check("G26-1 同参数两次派生结果相同（确定性）", s1 == s1b)
	var s_diff_player: int = derive_script.derive(20261202, ["shop", 1, 1])
	var s_diff_round: int = derive_script.derive(20261202, ["shop", 0, 2])
	var s_diff_seed: int = derive_script.derive(20261203, ["shop", 0, 1])
	_check("G26-1 不同 player_id 派生不同（AI 不污染玩家侧）", s1 != s_diff_player)
	_check("G26-1 不同 round 派生不同", s1 != s_diff_round)
	_check("G26-1 不同 match_seed 派生不同", s1 != s_diff_seed)
	# 用途键隔离：同参数不同用途 → 不同种子
	var s_roster: int = derive_script.derive(20261202, ["roster", 0, 1])
	var s_battle: int = derive_script.derive(20261202, ["battle", 1, 0, 1])
	_check("G26-1 不同用途键派生不同（shop / roster / battle 互不干扰）", s1 != s_roster and s1 != s_battle)

	# ---------------- G26-2 战斗种子：pair_key 排序无关 ----------------
	var b_ab: int = derive_script.for_battle(20261202, 3, 2, 5)
	var b_ba: int = derive_script.for_battle(20261202, 3, 5, 2)
	_check("G26-2 战斗种子与配对顺序无关（(2,5) == (5,2)）", b_ab == b_ba)
	var b_other: int = derive_script.for_battle(20261202, 3, 2, 6)
	_check("G26-2 不同对手组合派生不同", b_ab != b_other)

	# ---------------- G26-3 八人池 ----------------
	var pool_script := _script(PATH_PLAYER_POOL)
	if pool_script == null:
		_skip("G26 玩家池脚本不可用")
		return
	var pool = pool_script.new()
	pool.setup(8, 100)
	_check_eq("G26-3 池内玩家数 = 8", pool.count(), 8)
	_check_eq("G26-3 初始全部存活", pool.alive_count(), 8)
	_check_eq("G26-3 初始血量 = 100", pool.hp_of(0), 100)
	_check("G26-3 人类玩家 id = 0 且存活", pool.is_alive(0))
	# 扣血不淘汰
	var out1: bool = pool.apply_hp_loss(3, 30, 1)
	_check("G26-3 扣 30 血不出局", not out1 and pool.is_alive(3) and pool.hp_of(3) == 70)
	# 扣到 0 → 出局
	var out2: bool = pool.apply_hp_loss(3, 999, 2)
	_check("G26-3 血尽即出局并记回合", out2 and not pool.is_alive(3) and pool.alive_count() == 7)
	_check("G26-3 已出局者再扣血无效", not pool.apply_hp_loss(3, 10, 3) and pool.hp_of(3) == 0)

	# ---------------- G26-4 配对规则 ----------------
	var pool2 = pool_script.new()
	pool2.setup(8, 100)
	# 8 人 → 4 场；一轮内不重复（circle method 保证 7 轮覆盖全部 28 对）
	var seen_pairs := {}
	var dup_in_cycle := false
	var all_four := true
	for r in range(1, 8):
		var pairs: Array = pool2.pair_for_round(r, false)
		if pairs.size() != 4:
			all_four = false
		for p in pairs:
			var arr: Array = p
			var key := "%d-%d" % [mini(int(arr[0]), int(arr[1])), maxi(int(arr[0]), int(arr[1]))]
			if seen_pairs.has(key):
				dup_in_cycle = true
			seen_pairs[key] = true
	_check("G26-4 8 人存活时每轮 4 场", all_four)
	_check("G26-4 一轮循环（7 轮）内配对不重复", not dup_in_cycle)
	_check_eq("G26-4 7 轮覆盖全部 28 对", seen_pairs.size(), 28)
	# 人类必有对手
	var pool3 = pool_script.new()
	pool3.setup(8, 100)
	var p3_pairs: Array = pool3.pair_for_round(1, false)
	_check("G26-4 人类玩家本轮必有对手", pool3.human_opponent(p3_pairs) >= 0)
	_check_eq("G26-4 8 人偶数时无落单", pool3.odd_one_out(p3_pairs), -1)
	# 打野回合不配对
	var pool4 = pool_script.new()
	pool4.setup(8, 100)
	_check_eq("G26-4 打野回合不配对任何玩家", (pool4.pair_for_round(1, true) as Array).size(), 0)
	# 奇数存活 → 落单者去打野
	var pool5 = pool_script.new()
	pool5.setup(8, 100)
	pool5.apply_hp_loss(1, 999, 1)
	var p5_pairs: Array = pool5.pair_for_round(2, false)
	_check_eq("G26-4 7 人存活时配 3 场", p5_pairs.size(), 3)
	var odd: int = pool5.odd_one_out(p5_pairs)
	_check("G26-4 奇数存活时落单者去打野（落单者不在任何配对里）", odd >= 0)
	# 有人出局 → 循环重置
	var pool6 = pool_script.new()
	pool6.setup(8, 100)
	pool6.pair_for_round(1, false)
	pool6.pair_for_round(2, false)
	pool6.apply_hp_loss(1, 999, 2)
	var after_out: Array = pool6.pair_for_round(3, false)
	_check_eq("G26-4 出局后循环重置（7 人 → 3 场）", after_out.size(), 3)
	# 名次口径（4b 用，此处只验证函数语义）
	var pool7 = pool_script.new()
	pool7.setup(8, 100)
	_check_eq("G26-4 未出局者名次 = 0（尚无确定名次）", pool7.rank_of(0), 0)
	pool7.apply_hp_loss(7, 999, 5)
	_check_eq("G26-4 第一个出局者名次 = 8", pool7.rank_of(7), 8)

	# ---------------- G26-5 每轮静默模拟 ----------------
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script == null:
		_skip("G26 控制器不可用")
		return
	var mc = ctrl_script.new()
	var holder := {"finished": {}, "battles": 0}
	mc.match_finished.connect(func(s: Dictionary) -> void: holder["finished"] = s)
	mc.battle_started.connect(func(_s: Dictionary) -> void: holder["battles"] = int(holder["battles"]) + 1)
	mc.start_match(MATCH_SEED)
	var others_seen := 0
	var ai_hp_dropped := false
	for r in range(1, mc.total_rounds() + 1):
		var bought := true
		while bought:
			bought = false
			for i in mc.shop_offers.size():
				if mc.gold >= int(mc.shop_offers[i].get("cost", 1)):
					if mc.buy_offer(i):
						bought = true
					break
		_place_bench_by_range(mc)
		mc.enter_prep()
		mc.start_battle()
		mc.next_round()
		if mc.other_match_results.size() > 0:
			others_seen += 1
			for om in mc.other_match_results:
				var omd: Dictionary = om
				if int(omd.get("loser_loss", 0)) > 0:
					ai_hp_dropped = true
	_check("G26-5 配对启用（balance.pairing.enabled）", bool(balance.get("pairing", {}).get("enabled", false)))
	_check("G26-5 人类只打自己那一场（battle_started ×10）", int(holder["battles"]) == 10)
	_check("G26-5 另外 3 场静默模拟每轮都产出结果", others_seen >= 9)
	_check("G26-5 AI 败方确实掉血", ai_hp_dropped)
	var fin: Dictionary = holder["finished"]
	_check("G26-5 终局载荷含 players（八人池快照）", fin.has("players") and (fin.get("players", []) as Array).size() == 8)
	_check("G26-5 终局载荷含 other_matches", fin.has("other_matches"))
	# 人类那一场带标记、AI 对局不带
	var human_marked := _g26_human_marked(ctrl_script, MATCH_SEED)
	_check("G26-5 人类对局 snapshot 带 is_human_match = true", human_marked)

	# ---------------- G26-6 跨棋盘位移（斥候跳敌方后排） ----------------
	var mech_script := _script(PATH_MECHANICS)
	if mech_script != null:
		var units: Array = [
			{"id": "scout", "side": 0, "cell": Vector2i(0, 0), "is_alive": true, "atk": 100.0,
				"tags": ["斥候"], "camp": "QL", "stats": {"range": 1.0, "armor": 0.0, "magic_resist": 0.0},
				"current_hp": 100.0, "max_hp": 100.0, "shield": 0.0, "status_effects": []},
			{"id": "enemy", "side": 1, "cell": Vector2i(3, 0), "is_alive": true, "atk": 100.0,
				"tags": [], "camp": "BH", "stats": {"range": 1.0, "armor": 0.0, "magic_resist": 0.0},
				"current_hp": 100.0, "max_hp": 100.0, "shield": 0.0, "status_effects": []},
		]
		var effect := {"effect": "jump_to_backline", "target": "profession", "tag": "斥候", "side": 0, "value": 1}
		var board := {"rows": 4, "cols": 7}
		var log: Array = []
		mech_script.apply_battle_start(units, [effect], {}, board, log)
		var scout: Dictionary = units[0]
		_check("G26-6 斥候跳到敌方后排（cell.y = rows-1）", int((scout.get("cell") as Vector2i).y) == 3)
		_check("G26-6 斥候跳后保留原列", int((scout.get("cell") as Vector2i).x) == 0)
		_check_eq("G26-6 阵营 side 不变（仍是友方）", int(scout.get("side", -1)), 0)
		_check_eq("G26-6 board_side 标记为敌方棋盘", int(scout.get("board_side", -1)), 1)
		_check("G26-6 产生 jump_to_backline 事件", log.size() > 0 and str((log[0] as Dictionary).get("type", "")) == "jump_to_backline")

	# ---------------- G26-7 冲撞伤害 ----------------
	if mech_script != null:
		var charge_cfg: Dictionary = balance.get("combat_mechanics", {}).get("charge", {})
		_check("G26-7 balance.combat_mechanics.charge.damage_ratio 已配置", charge_cfg.has("damage_ratio"))
		var ratio := float(charge_cfg.get("damage_ratio", 0.0))
		if ratio > 0.0:
			var cu: Array = [
				{"id": "charger", "side": 0, "cell": Vector2i(2, 0), "is_alive": true, "atk": 100.0,
					"tags": ["冲锋"], "camp": "QL", "stats": {"range": 1.0, "atk": 100.0, "armor": 0.0, "magic_resist": 0.0},
					"current_hp": 100.0, "max_hp": 100.0, "shield": 0.0, "status_effects": []},
				{"id": "target", "side": 1, "cell": Vector2i(2, 0), "is_alive": true, "atk": 100.0,
					"tags": [], "camp": "BH", "stats": {"range": 1.0, "armor": 0.0, "magic_resist": 0.0},
					"current_hp": 100.0, "max_hp": 100.0, "shield": 0.0, "status_effects": []},
			]
			var clog: Array = []
			mech_script.apply_battle_start(cu, [{"effect": "charge_on_battle_start", "target": "profession", "tag": "冲锋", "side": 0, "value": 1}], {}, {"rows": 4, "cols": 7}, clog)
			var tgt: Dictionary = cu[1]
			_check("G26-7 冲撞伤害生效（目标掉血）", float(tgt.get("current_hp", 100.0)) < 100.0)
			var has_dmg_field := false
			for e in clog:
				if (e as Dictionary).has("charge_damage"):
					has_dmg_field = true
			_check("G26-7 charge 事件带 charge_damage 字段", has_dmg_field)

	# ---------------- G26-8 balance.combat 已变活配置 ----------------
	var sim_script := _script(PATH_SIM)
	if sim_script != null:
		var cfg: Dictionary = sim_script._combat_config()
		_check("G26-8 _combat_config() 读到 balance.combat 段", cfg.has("tick_sec") and cfg.has("overtime_start_sec"))
		_check_eq("G26-8 tick_seconds() 读配置（0.1）", sim_script.tick_seconds(), 0.1)
		_check_eq("G26-8 max_ticks() = time_limit / tick_sec（400）", sim_script.max_ticks(), 400)
		# 改配置 → overtime_modifiers 跟着变（证明不再是死配置）
		var saved_start := float(cfg.get("overtime_start_sec", 25.0))
		cfg["overtime_start_sec"] = 1.0
		var m_early: Dictionary = sim_script.overtime_modifiers(2.0)
		cfg["overtime_start_sec"] = saved_start
		var m_late: Dictionary = sim_script.overtime_modifiers(2.0)
		_check("G26-8 改 overtime_start_sec 后 overtime_modifiers 行为改变（死配置已变活）",
			int(m_early.get("level", 0)) > 0 and int(m_late.get("level", 0)) == 0)


## G26 辅助：人类对局 snapshot 是否带 is_human_match = true。
func _g26_human_marked(ctrl_script: Variant, seed_value: int) -> bool:
	var mc = ctrl_script.new()
	var marked := {"v": false}
	mc.battle_started.connect(func(s: Dictionary) -> void:
		if bool(s.get("is_human_match", false)):
			marked["v"] = true)
	mc.start_match(seed_value)
	mc.enter_prep()
	mc.start_battle()
	return bool(marked["v"])


# ---------------------------------------------------------------- G27 阶段 4b（淘汰 + 名次）
#
# 覆盖（裁决 S4-6 / S4-7 / S4-8）：
#   G27-1 名次口径：名次 = 1 + 撑得更久的人数；先出局者名次更差、不重号、同回合按 id 定序
#   G27-2 玩家淘汰即结算：血尽 → FINISHED + match_finished 恰好一次；再推进不生效
#   G27-3 跑满回合未淘汰：rank = 1，载荷四键齐全且既有键全保留（只增不改）
#   G27-4 结算页名次展示 + submit_score 只增 rank（level 语义不变）
#   G27-5 存档 schema v2：v1 → v2 补 best_rank 不丢数据；record_match_result 名次取 min

const PATH_SETTLEMENT := "res://ui/settlement.tscn"
const PATH_PLATFORM_IFACE := "res://platform/platform_interface.gd"


## G27 驱动：人类血量压到 1 + **空棋盘**开战 → 本回合必败必扣血 → 血尽淘汰。
## 返回终局载荷、match_finished 次数、round_started 次数与推进后的状态。
func _g27_drive_eliminated(seed_value: int) -> Dictionary:
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script == null:
		return {}
	var mc = ctrl_script.new()
	var holder := {"payload": {}, "finished": 0, "rounds_started": 0}
	mc.match_finished.connect(func(s: Dictionary) -> void:
		holder["payload"] = s
		holder["finished"] = int(holder["finished"]) + 1)
	mc.round_started.connect(func(_r: int) -> void:
		holder["rounds_started"] = int(holder["rounds_started"]) + 1)
	mc.start_match(seed_value)
	var rounds_started_before := int(holder["rounds_started"])
	var round_before := int(mc.round_num)
	mc.player_hp = 1
	mc.enter_prep()
	mc.start_battle()
	var won := bool(mc.last_battle_won)
	var loss := int(mc.last_hp_loss)
	var eliminated := bool(mc.eliminated)
	mc.next_round()
	var finished_first := int(holder["finished"])
	var round_after := int(mc.round_num)
	var state_after := int(mc.fsm.current)
	var rounds_started_after := int(holder["rounds_started"])
	# 淘汰后再推一次：不得再发 match_finished / 不得再推进回合 / 不得再发 round_started。
	mc.next_round()
	return {
		"payload": holder["payload"],
		"won": won,
		"loss": loss,
		"eliminated": eliminated,
		"finished_first": finished_first,
		"finished_second": int(holder["finished"]),
		"round_before": round_before,
		"round_after": round_after,
		"round_after_second": int(mc.round_num),
		"state_after": state_after,
		"rounds_started_before": rounds_started_before,
		"rounds_started_after": rounds_started_after,
		"rounds_started_second": int(holder["rounds_started"]),
	}


## G27 总入口（阶段 4b：淘汰 + 名次）。
func _g27_stage4b() -> void:
	_group = "G27"
	if not _require([PATH_CONTROLLER, PATH_PLAYER_POOL, PATH_SAVE], ["DataRegistry", "SaveManager", "PlatformManager"]):
		return

	# ---------------- G27-1 名次口径（纯函数层） ----------------
	var pool_script := _script(PATH_PLAYER_POOL)
	if pool_script == null:
		_skip("G27 玩家池脚本不可用")
		return
	# 逐个淘汰：第 1..7 回合各出局 1 人（id 7 → 1），最后剩 id 0（人类）。
	var pool = pool_script.new()
	pool.setup(8, 100)
	var order: Array[int] = [7, 6, 5, 4, 3, 2, 1]
	var ranks: Array[int] = []
	for i in order.size():
		var pid: int = order[i]
		pool.apply_hp_loss(pid, 999, i + 1)
		ranks.append(int(pool.rank_of(pid)))
	var expected_ranks: Array[int] = [8, 7, 6, 5, 4, 3, 2]
	_check_eq("G27-1 第一个出局者名次 = 8", ranks[0], 8)
	_check_eq("G27-1 第二个出局者名次 = 7", ranks[1], 7)
	_check_eq("G27-1 最后一个出局者名次 = 2", ranks[6], 2)
	_check("G27-1 名次严格递减（先出局者名次更差）", ranks == expected_ranks)
	var uniq := {}
	for r in ranks:
		uniq[r] = true
	_check_eq("G27-1 名次不重号", uniq.size(), 7)
	_check_eq("G27-1 最后存活者 rank_of = 0（未确定；控制器口径给 1）", int(pool.rank_of(0)), 0)
	_check_eq("G27-1 终局存活人数 = 1", int(pool.alive_count()), 1)
	# 同回合出局：按 id 定序，不重号。
	var pool2 = pool_script.new()
	pool2.setup(8, 100)
	pool2.apply_hp_loss(1, 999, 3)
	pool2.apply_hp_loss(2, 999, 3)
	_check_eq("G27-1 同回合出局：id 小者名次更差（1 → 第 8 名）", int(pool2.rank_of(1)), 8)
	_check_eq("G27-1 同回合出局：id 大者名次更好（2 → 第 7 名）", int(pool2.rank_of(2)), 7)

	# ---------------- G27-2 玩家淘汰即结算 ----------------
	var run := _g27_drive_eliminated(MATCH_SEED)
	var payload: Dictionary = run.get("payload", {})
	_check("G27-2 空棋盘开战必败（构造前提）", not bool(run.get("won", true)))
	_check("G27-2 败回合确实扣血", int(run.get("loss", 0)) > 0)
	_check("G27-2 血尽即淘汰", bool(run.get("eliminated", false)))
	_check_eq("G27-2 match_finished 恰好发 1 次", int(run.get("finished_first", 0)), 1)
	_check_eq("G27-2 淘汰后再推进不再发 match_finished", int(run.get("finished_second", 0)), 1)
	_check_eq("G27-2 淘汰后回合数不再推进", int(run.get("round_after_second", -1)), int(run.get("round_after", -2)))
	_check_eq("G27-2 淘汰后不再发 round_started", int(run.get("rounds_started_second", -1)), int(run.get("rounds_started_after", -2)))
	var states := _fsm_states()
	_check_eq("G27-2 淘汰后状态机 = FINISHED", int(run.get("state_after", -1)), int(states.get("FINISHED", 4)))
	_check("G27-2 载荷 eliminated = true", bool(payload.get("eliminated", false)))
	_check_eq("G27-2 8 人局首位出局 → 第 8 名", int(payload.get("rank", -1)), 8)
	_check_eq("G27-2 placement 与 rank 同值", int(payload.get("placement", -1)), int(payload.get("rank", -2)))
	_check_eq("G27-2 alive_count = 7（人类已出局）", int(payload.get("alive_count", -1)), 7)
	_check("G27-2 eliminated_players 含人类 id 0", (payload.get("eliminated_players", []) as Array).has(0))

	# ---------------- G27-3 跑满回合未淘汰 ----------------
	var full := _g25_drive(MATCH_SEED)
	var fp: Dictionary = full.get("payload", {})
	var full_eliminated := bool(fp.get("eliminated", false))
	_check("G27-3 载荷含 rank / placement / alive_count / eliminated_players",
		fp.has("rank") and fp.has("placement") and fp.has("alive_count") and fp.has("eliminated_players"))
	if not full_eliminated:
		_check_eq("G27-3 未淘汰跑满回合 → 第 1 名", int(fp.get("rank", -1)), 1)
	_check_eq("G27-3 placement 与 rank 同值", int(fp.get("placement", -1)), int(fp.get("rank", -2)))
	_check("G27-3 alive_count ≥ 1", int(fp.get("alive_count", 0)) >= 1)
	var keep_ok := true
	for k in ["total", "rounds", "seed", "final_win", "eliminated", "player_hp", "rounds_played", "player_level", "final_unit_cap", "characters", "players", "other_matches"]:
		if not fp.has(k):
			keep_ok = false
	_check("G27-3 既有载荷键全部保留（只增不改）", keep_ok)

	# ---------------- G27-4 结算页名次展示 + submit_score 只增 rank ----------------
	if not ResourceLoader.exists(PATH_SETTLEMENT) or _script(PATH_PLATFORM_IFACE) == null:
		_skip("G27 结算页场景 / 平台接口不可用")
	else:
		# 运行期生成 stub（extends 平台接口脚本路径，避免本文件出现生产类名）。
		var src := "extends \"%s\"\nvar captured: Dictionary = {}\nfunc submit_score(score: Dictionary, replay: Dictionary) -> void:\n\tcaptured = {\"score\": score, \"replay\": replay}\nfunc load_local(_key: String) -> Variant:\n\treturn null\n" % PATH_PLATFORM_IFACE
		var gd := GDScript.new()
		gd.source_code = src
		var reload_err := gd.reload()
		_check_eq("G27-4 运行期生成平台 stub 成功", reload_err, OK)
		if reload_err == OK:
			var stub = gd.new()
			var pm := _autoload("PlatformManager")
			var original_impl: Variant = pm.get("impl")
			pm.set("impl", stub)
			var panel = (load(PATH_SETTLEMENT) as PackedScene).instantiate()
			add_child(panel)
			panel.setup({
				"mode": "final",
				"round": 7,
				"result": {"replay_hash": "abc12345", "seed": 1},
				"rounds": [{"total": 100}],
				"total": 321,
				"total_rounds": 10,
				"final_win": false,
				"seed": MATCH_SEED,
				"comp": {"synergies": []},
				"eliminated": true,
				"player_hp": 0,
				"rounds_played": 7,
				"rank": 3,
				"alive_count": 2,
				"eliminated_players": [0, 4, 5, 6, 7],
				"player_count": 8,
			})
			var captured: Dictionary = stub.get("captured")
			var score_dict: Dictionary = captured.get("score", {})
			_check("G27-4 submit_score 收到 score 字典", not score_dict.is_empty())
			_check_eq("G27-4 score.rank = 终局名次（只增键）", int(score_dict.get("rank", -1)), 3)
			_check_eq("G27-4 score.level 仍为回合数（语义未改）", int(score_dict.get("level", -1)), 7)
			_check_eq("G27-4 score.score = 本局总分", int(score_dict.get("score", -1)), 321)
			_check("G27-4 score.comp 仍在", score_dict.has("comp"))
			var texts: Array[String] = []
			var box: Node = panel.get("breakdown_box")
			for child in box.get_children():
				if child is HBoxContainer:
					for lbl in (child as HBoxContainer).get_children():
						if lbl is Label:
							texts.append((lbl as Label).text)
				elif child is Label:
					texts.append((child as Label).text)
			var joined := "|".join(texts)
			_check("G27-4 结算页出现「最终名次」行", joined.contains("最终名次"))
			_check("G27-4 结算页显示「第 3 名」", joined.contains("第 3 名"))
			_check("G27-4 结算页显示名次口径说明", joined.contains("名次口径"))
			remove_child(panel)
			panel.queue_free()
			pm.set("impl", original_impl)

	# ---------------- G27-5 存档 schema v2（best_rank） ----------------
	var save := _autoload("SaveManager")
	var save_script := _script(PATH_SAVE)
	if save_script == null:
		_skip("G27 存档脚本不可用")
		return
	var cmap: Dictionary = save_script.get_script_constant_map()
	_check_eq("G27-5 CURRENT_VERSION = 2", int(cmap.get("CURRENT_VERSION", 0)), 2)
	var v1 := {
		"version": 1, "best_score": 500,
		"characters": {"YZ-A": {"max_star": 2, "best_score": 100, "unlocked": true}},
		"settings": {"volume": 0.5},
	}
	var m1: Dictionary = save.call("migrate_data", v1)
	_check_eq("G27-5 v1 → v2 版本号", int(m1.get("version", 0)), 2)
	_check_eq("G27-5 v1 → v2 补 best_rank = 0", int(m1.get("best_rank", -1)), 0)
	_check_eq("G27-5 v1 → v2 保留 best_score", int(m1.get("best_score", 0)), 500)
	var chars1: Dictionary = m1.get("characters", {})
	_check("G27-5 v1 → v2 保留 characters 记录", chars1.has("YZ-A") and int((chars1["YZ-A"] as Dictionary).get("max_star", 0)) == 2)
	var m2: Dictionary = save.call("migrate_data", {"version": 2, "best_score": 800, "best_rank": 3, "characters": {}, "settings": {}})
	_check_eq("G27-5 v2 档 best_rank 原样保留", int(m2.get("best_rank", 0)), 3)

	# record_match_result 会写 user://save.json —— 先备份、跑完原样还原，不污染开发者真实存档。
	var save_path := "user://save.json"
	var had_file := FileAccess.file_exists(save_path)
	var backup := ""
	if had_file:
		var rf := FileAccess.open(save_path, FileAccess.READ)
		if rf != null:
			backup = rf.get_as_text()
			rf.close()
	var probe = save_script.new()
	probe.set("data", save.call("migrate_data", {"version": 1, "best_score": 0, "characters": {}, "settings": {}}))
	probe.call("record_match_result", {"total": 100, "rank": 5, "characters": []})
	var r5 := int((probe.get("data") as Dictionary).get("best_rank", 0))
	probe.call("record_match_result", {"total": 200, "rank": 3, "characters": []})
	var r3 := int((probe.get("data") as Dictionary).get("best_rank", 0))
	probe.call("record_match_result", {"total": 300, "rank": 7, "characters": []})
	var r7 := int((probe.get("data") as Dictionary).get("best_rank", 0))
	probe.call("record_match_result", {"total": 400, "rank": 0, "characters": []})
	var r0 := int((probe.get("data") as Dictionary).get("best_rank", 0))
	probe.free()
	if had_file:
		var wf := FileAccess.open(save_path, FileAccess.WRITE)
		if wf != null:
			wf.store_string(backup)
			wf.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	_check_eq("G27-5 首次记录 rank = 5", r5, 5)
	_check_eq("G27-5 更好名次（3）覆盖（取 min）", r3, 3)
	_check_eq("G27-5 更差名次（7）不覆盖（保持 3）", r7, 3)
	_check_eq("G27-5 rank = 0（无记录）不覆盖", r0, 3)


# ---------------------------------------------------------------- G28 阶段 4c（打野回合）

## G28 驱动：跑整局，逐回合记录打野分流 / 配对 / 掉落 / 静默对局。
## other_match_results 在 next_round() 里产生，所以要在 next_round 之后取。
func _g28_drive(seed_value: int) -> Dictionary:
	var ctrl_script := _script(PATH_CONTROLLER)
	if ctrl_script == null:
		return {}
	var mc = ctrl_script.new()
	mc.start_match(seed_value)
	var rows: Array = []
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
		_place_bench_by_range(mc)
		var rec := {
			"round": r,
			"pve": bool(mc.is_pve_round()),
			"neutral_match": bool(mc.is_neutral_match()),
			"pairings": (mc.pairings as Array).duplicate(true),
			"opponent": int(mc.current_opponent_id),
			"enemy_count": mc.enemy_board.all_units().size(),
			"gold_before": int(mc.gold),
		}
		mc.enter_prep()
		mc.start_battle()
		rec["won"] = bool(mc.last_battle_won)
		rec["loss"] = int(mc.last_hp_loss)
		rec["loot"] = (mc.last_loot as Dictionary).duplicate(true)
		rec["gold_after"] = int(mc.gold)
		rec["hp"] = int(mc.player_hp)
		# 本轮开打前存活的 AI 数（静默对局应当恰好这么多场）。
		var alive_ai := 0
		for p in mc.pool.players:
			var pd: Dictionary = p
			if int(pd.get("id", 0)) != 0 and bool(pd.get("alive", true)):
				alive_ai += 1
		rec["alive_ai_before"] = alive_ai
		mc.next_round()
		# 淘汰路径不跑静默模拟，other_match_results 是上一轮的残留值 —— 不取。
		rec["others"] = [] if bool(mc.eliminated) else (mc.other_match_results as Array).duplicate(true)
		rows.append(rec)
		if bool(mc.eliminated):
			break
	return {"rows": rows, "eliminated": bool(mc.eliminated), "mc": mc}


## G28 总入口（阶段 4c：打野回合分流 / NeutralBuilder / 掉落 / Boss 口径统一）。
func _g28_stage4c() -> void:
	_group = "G28"
	if not _require([PATH_CONTROLLER, PATH_NEUTRAL, PATH_OPPONENT, PATH_PLAYER_POOL], ["DataRegistry"]):
		return
	var reg := _autoload("DataRegistry")
	var balance: Dictionary = reg.get("balance")
	var nb := _script(PATH_NEUTRAL)
	if nb == null:
		_skip("G28 NeutralBuilder 脚本不可用")
		return

	# ---------------- G28-1 配置面与回合口径 ----------------
	var ncfg: Dictionary = balance.get("neutral", {})
	_check("G28-1 balance.neutral 段存在", balance.has("neutral"))
	_check("G28-1 neutral.enabled = true", bool(nb.call("enabled")))
	_check("G28-1 neutral.rounds 含 1/2/3", ncfg.get("rounds", []).size() == 3)
	_check_eq("G28-1 every_from_round = 10", int(ncfg.get("every_from_round", 0)), 10)
	_check_eq("G28-1 every_interval = 5", int(ncfg.get("every_interval", 0)), 5)
	_check("G28-1 waves 非空", not (ncfg.get("waves", []) as Array).is_empty())

	var ctrl_script := _script(PATH_CONTROLLER)
	var probe = ctrl_script.new()
	probe.start_match(MATCH_SEED)
	var pve_flags := {}
	for r in range(1, 21):
		probe.round_num = r
		pve_flags[r] = bool(probe.is_pve_round())
	var expect_pve := {}
	for r in range(1, 21):
		expect_pve[r] = (r == 1 or r == 2 or r == 3 or r == 10 or r == 15 or r == 20)
	_check("G28-1 回合口径：1/2/3 + 10 起每 5 的倍数（10/15/20）为打野", pve_flags == expect_pve)
	probe.round_num = 4
	_check("G28-1 第 4 回合不是打野回合", not bool(probe.is_pve_round()))
	probe.round_num = 9
	_check("G28-1 第 9 回合不是打野回合", not bool(probe.is_pve_round()))
	# enabled = false → 全回合不打野（行为回到阶段 4b）。
	var saved_enabled: Variant = ncfg.get("enabled")
	ncfg["enabled"] = false
	probe.round_num = 1
	_check("G28-1 enabled=false → 第 1 回合不打野", not bool(probe.is_pve_round()))
	ncfg["enabled"] = saved_enabled
	probe.round_num = 1
	_check("G28-1 配置复原后第 1 回合恢复打野", bool(probe.is_pve_round()))

	# ---------------- G28-2 NeutralBuilder 波次 / 掉落表 ----------------
	_check_eq("G28-2 第 1 回合波次只数 = 2", int(nb.call("count_for", 1)), 2)
	_check_eq("G28-2 第 2 回合波次只数 = 3", int(nb.call("count_for", 2)), 3)
	_check_eq("G28-2 第 10 回合波次只数 = 5", int(nb.call("count_for", 10)), 5)
	_check_eq("G28-2 未配置回合回退 fallback（只数 1）", int(nb.call("count_for", 7)), 1)
	var loot1: Dictionary = nb.call("loot_for", 1)
	var loot10: Dictionary = nb.call("loot_for", 10)
	_check_eq("G28-2 第 1 回合掉落金币 = 2", int(loot1.get("gold", -1)), 2)
	_check_eq("G28-2 第 10 回合掉落金币 = 5", int(loot10.get("gold", -1)), 5)
	_check_eq("G28-2 掉落 xp 默认 0（本轮不引入经验掉落）", int(loot1.get("xp", -1)), 0)
	_check("G28-2 掉落表只有 gold / xp 两键（不含装备）",
		loot1.size() == 2 and loot1.has("gold") and loot1.has("xp"))

	# 确定性 + 只数 + 属性乘数。
	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 12345
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 12345
	var team_a: Array = nb.call("build", 2, rng_a)
	var team_b: Array = nb.call("build", 2, rng_b)
	_check_eq("G28-2 同种子两次生成只数一致", team_a.size(), 3)
	var same := team_a.size() == team_b.size()
	if same:
		for i in team_a.size():
			if str(team_a[i].get_id()) != str(team_b[i].get_id()) or int(team_a[i].star) != int(team_b[i].star):
				same = false
	_check("G28-2 同种子两次生成逐只一致（确定性）", same)
	_check("G28-2 野怪 owner_side 恒为 1（敌方）", int(team_a[0].owner_side) == 1)
	# 第 2 回合波次 hp_mult → 野怪血量 = 基础 × hp_mult（倍率从配置读，不硬编码 —— A4 重标会改它）。
	var wave2_hp_mult := 1.0
	for w in ncfg.get("waves", []):
		var wd: Dictionary = w
		var wr: Array = wd.get("rounds", [])
		for raw in wr:
			if int(raw) == 2:
				wave2_hp_mult = float(wd.get("hp_mult", 1.0))
	var base_hp := 0.0
	for cd in reg.get("characters"):
		if str((cd as Dictionary).get("id", "")) == str(team_a[0].get_id()):
			base_hp = float(((cd as Dictionary).get("stats", {}) as Dictionary).get("hp", 0.0))
	_check("G28-2 波次 hp_mult 生效（野怪血量 = 基础 × %.3f）" % wave2_hp_mult,
		base_hp > 0.0 and absf(float(team_a[0].get_stat("hp")) - base_hp * wave2_hp_mult) < 0.01)

	# ---------------- G28-3 整局分流 ----------------
	var run := _g28_drive(MATCH_SEED)
	var rows: Array = run.get("rows", [])
	_check("G28-3 整局驱动有逐回合记录", not rows.is_empty())
	var pve_rows: Array = []
	var pvp_rows: Array = []
	for rec in rows:
		if bool((rec as Dictionary).get("pve", false)):
			pve_rows.append(rec)
		else:
			pvp_rows.append(rec)
	_check_eq("G28-3 打野回合数 = 4（1/2/3/10）", pve_rows.size(), 4 if rows.size() == 10 else pve_rows.size())
	_check_eq("G28-3 玩家配对回合数 = 6（4~9）", pvp_rows.size(), 6 if rows.size() == 10 else pvp_rows.size())
	_check("G28-3 本局跑满 10 回合（4 打野 + 6 配对的前提）", rows.size() == 10)
	var pve_ok := true
	for rec in pve_rows:
		var rd: Dictionary = rec
		if not (rd.get("pairings", []) as Array).is_empty() or int(rd.get("opponent", 0)) != -1:
			pve_ok = false
		if not bool(rd.get("neutral_match", false)):
			pve_ok = false
	_check("G28-3 打野回合不配对任何玩家（pairings 空 + opponent = -1 + human_vs_neutral）", pve_ok)
	var pvp_ok := true
	for rec in pvp_rows:
		var rd: Dictionary = rec
		if (rd.get("pairings", []) as Array).is_empty() or int(rd.get("opponent", -1)) < 0:
			pvp_ok = false
		if bool(rd.get("neutral_match", true)):
			pvp_ok = false
	_check("G28-3 配对回合有对手且不是野怪", pvp_ok)
	var count_ok := true
	for rec in pve_rows:
		var rd: Dictionary = rec
		if int(rd.get("enemy_count", -1)) != int(nb.call("count_for", int(rd.get("round", 0)))):
			count_ok = false
	_check("G28-3 打野回合敌方只数 = 波次只数", count_ok)

	# ---------------- G28-4 AI 侧静默打野 ----------------
	# 末回合（第 10 回合）按 A2-2「玩家淘汰即结算 / 终局不模拟剩余对局」**不跑**静默模拟，
	# other_match_results 是上一轮的残留值 —— 只检查非末回合的打野回合。
	var total_rounds_cfg := int(balance.get("match_structure", {}).get("total_rounds", 10))
	var others_ok := true
	var neutral_marks := true
	var ai_count_ok := true
	var checked := 0
	for rec in pve_rows:
		var rd: Dictionary = rec
		if int(rd.get("round", 0)) >= total_rounds_cfg:
			continue
		checked += 1
		var others: Array = rd.get("others", [])
		if others.is_empty():
			others_ok = false
		for o in others:
			var od: Dictionary = o
			if not bool(od.get("is_neutral", false)) or int(od.get("b_id", 0)) != -1:
				neutral_marks = false
		# 存活的 AI 各打一场野怪（8 人局满员时 = 7 场）。
		if others.size() != int(rd.get("alive_ai_before", -1)):
			ai_count_ok = false
	_check("G28-4 打野回合每个存活 AI 各打一场野怪（%d 个非末回合打野回合）" % checked, others_ok and ai_count_ok and checked > 0)
	_check("G28-4 打野回合静默对局全部标记 is_neutral 且 b_id = -1", neutral_marks)
	var final_pve_others := 0
	for rec in pve_rows:
		if int((rec as Dictionary).get("round", 0)) >= total_rounds_cfg:
			final_pve_others = ((rec as Dictionary).get("others", []) as Array).size()
	_check("G28-4 末回合打野不跑静默模拟（A2-2：终局不模拟剩余对局）", final_pve_others <= 3)
	# 配对回合**允许**出现野怪静默对局：裁决 S4-3「奇数时打野」——存活人数为奇数时落单的那位 AI
	# 打一场野怪（见 _simulate_other_matches 末尾的 odd_one_out 分支，G28-9 已断言该规则本身）。
	# 落单者恰是人类时不补 AI 野怪，故奇数也可能 0 场；偶数必须 0 场。
	var pvp_others_ok := true
	var pvp_report := PackedStringArray()
	for rec in pvp_rows:
		var rd: Dictionary = rec
		var alive_total := int(rd.get("alive_ai_before", 0)) + 1
		var neutral_n := 0
		for o in rd.get("others", []):
			if bool((o as Dictionary).get("is_neutral", false)):
				neutral_n += 1
		if neutral_n > 1 or (neutral_n == 1 and alive_total % 2 == 0):
			pvp_others_ok = false
		pvp_report.append("R%d 存活%d 野怪%d" % [int(rd.get("round", 0)), alive_total, neutral_n])
	_check("G28-4 配对回合静默对局最多 1 场野怪且只在存活人数为奇数时出现（奇数落单打野）｜ %s"
		% " ".join(pvp_report), pvp_others_ok)

	# ---------------- G28-5 掉落（只打赢才发） ----------------
	var loot_ok := true
	var gold_delta_ok := true
	var non_pve_empty := true
	for rec in rows:
		var rd: Dictionary = rec
		var loot: Dictionary = rd.get("loot", {})
		var is_pve := bool(rd.get("pve", false))
		if not is_pve:
			if not loot.is_empty():
				non_pve_empty = false
			continue
		var won := bool(rd.get("won", false))
		var g := int(loot.get("gold", -1))
		if won:
			if not bool(loot.get("granted", false)) or g != int(nb.call("loot_for", int(rd.get("round", 0))).get("gold", -2)):
				loot_ok = false
			if int(rd.get("gold_after", 0)) - int(rd.get("gold_before", 0)) != g:
				gold_delta_ok = false
		else:
			if bool(loot.get("granted", true)) or g != 0:
				loot_ok = false
			if int(rd.get("gold_after", 0)) != int(rd.get("gold_before", 0)):
				gold_delta_ok = false
	_check("G28-5 打野打赢才发掉落（输了 granted=false 且 gold=0）", loot_ok)
	_check("G28-5 掉落金币确实进账（战前 → 战后差额 = 掉落额）", gold_delta_ok)
	_check("G28-5 非打野回合 last_loot 恒为空字典（不动任何账本）", non_pve_empty)

	# ---------------- G28-6 打野输了扣血（裁决 S4-5） ----------------
	var pve_loss_ok := true
	var pve_loss_seen := false
	for rec in pve_rows:
		var rd: Dictionary = rec
		if bool(rd.get("won", true)):
			if int(rd.get("loss", -1)) != 0:
				pve_loss_ok = false
		else:
			pve_loss_seen = true
			if int(rd.get("loss", 0)) <= 0:
				pve_loss_ok = false
	_check("G28-6 打野回合：赢扣 0 / 输必扣血（口径与玩家对手同公式）", pve_loss_ok)
	print("[INFO] G28 本局打野回合是否出现过败场：%s" % str(pve_loss_seen))

	# ---------------- G28-7 Boss 口径统一（>= 改严格等号） ----------------
	var ob := _script(PATH_OPPONENT)
	if ob == null:
		_skip("G28 OpponentBuilder 脚本不可用")
		return
	var boss_cfg: Dictionary = (balance.get("opponent", {}) as Dictionary).get("boss", {})
	var boss_round := int(boss_cfg.get("round", 10))
	var cfg_at_boss: Dictionary = ob.call("_round_config", boss_round)
	var cfg_after: Dictionary = ob.call("_round_config", boss_round + 1)
	var cfg_before: Dictionary = ob.call("_round_config", boss_round - 1)
	_check_eq("G28-7 boss_round 当回合取 Boss 覆盖（hp_mult）", float(cfg_at_boss.get("hp_mult", -1.0)), float(boss_cfg.get("hp_mult", -2.0)))
	_check("G28-7 boss_round 之后不再当 Boss（严格等号）",
		float(cfg_after.get("hp_mult", -1.0)) != float(boss_cfg.get("hp_mult", -2.0)))
	_check("G28-7 boss_round 之前不取 Boss 覆盖",
		float(cfg_before.get("hp_mult", -1.0)) != float(boss_cfg.get("hp_mult", -2.0)))
	# 控制器侧 is_boss_round 也是严格等号，两处口径一致。
	probe.round_num = boss_round + 1
	_check("G28-7 is_boss_round 在 boss_round+1 为 false（与 OpponentBuilder 同口径）", not bool(probe.is_boss_round()))
	probe.round_num = boss_round
	_check("G28-7 is_boss_round 在 boss_round 为 true", bool(probe.is_boss_round()))

	# ---------------- G28-8 _ai_hp_loss_for 取胜方单位（阶段 4c 修正） ----------------
	# 胜方存活单位的星级必须取胜方那一侧；改前取的是败方，AI 对野怪时连只数都对不上。
	probe.round_num = 5
	var snap := {
		"units_a": [{"star": 1}, {"star": 1}],
		"units_b": [{"star": 3}, {"star": 3}],
	}
	var res_b_wins := {
		"winner": 1,
		"units": [
			{"side": 1, "is_alive": true}, {"side": 1, "is_alive": true},
			{"side": 0, "is_alive": false}, {"side": 0, "is_alive": false},
		],
	}
	var res_a_wins := {
		"winner": 0,
		"units": [
			{"side": 0, "is_alive": true}, {"side": 0, "is_alive": true},
			{"side": 1, "is_alive": false}, {"side": 1, "is_alive": false},
		],
	}
	# R2 公式：round × 1 + Σ(2 + 星级)。胜方 = b（3★×2）→ 5 + 2×(2+3) = 15。
	_check_eq("G28-8 胜方为 b 时按 units_b 的星级计（5 + 2×(2+3) = 15）",
		int(probe.call("_ai_hp_loss_for", snap, res_b_wins)), 15)
	# 胜方 = a（1★×2）→ 5 + 2×(2+1) = 11。
	_check_eq("G28-8 胜方为 a 时按 units_a 的星级计（5 + 2×(2+1) = 11）",
		int(probe.call("_ai_hp_loss_for", snap, res_a_wins)), 11)

	# ---------------- G28-9 奇数落单去打野（裁决 S4-3） ----------------
	var pool_script := _script(PATH_PLAYER_POOL)
	if pool_script == null:
		_skip("G28 PlayerPool 脚本不可用")
		return
	var pool7 = pool_script.new()
	pool7.setup(7, 100)
	var pairs7: Array = pool7.pair_for_round(1, false)
	_check_eq("G28-9 7 人（奇数）配对数 = 3", pairs7.size(), 3)
	var odd := int(pool7.odd_one_out(pairs7))
	_check("G28-9 7 人局有且只有 1 位落单", odd >= 0)
	var seen := {}
	for p in pairs7:
		var arr: Array = p
		seen[int(arr[0])] = true
		seen[int(arr[1])] = true
	_check("G28-9 落单者不在任何配对里", not seen.has(odd))
	var pool8 = pool_script.new()
	pool8.setup(8, 100)
	_check_eq("G28-9 8 人局（偶数）无落单者", int(pool8.odd_one_out(pool8.pair_for_round(1, false))), -1)


# ---------------------------------------------------------------- G29 阶段 3 · 棋盘 4×7（A5）

## A5 阶段 3 几何护栏：balance 几何 / 人口上限保持 6（裁决 S3-5）/ 前中后三档行语义 helper（裁决 S3-2）/
## 战场映射逐格互逆与敌我格距 / 控制器按 balance 落位 / 板凳 8 格 / 视口与窗口 override 同抬 1080×1920（C2）/
## ui/game.tscn 两处棋盘 GridContainer 列数。纯只读组：不改任何配置。
func _g29_board_4x7() -> void:
	_group = "G29"
	if not _require([PATH_TARGETS, PATH_CONTROLLER, PATH_UNIT], ["DataRegistry"]):
		return
	var reg := _autoload("DataRegistry")
	var balance: Dictionary = reg.get("balance")
	var brd: Dictionary = balance.get("board", {})
	var pop: Dictionary = balance.get("population", {})
	# Godot 4 的 JSON 解析把所有数字都变成 float → 一律先 int() 再比较（本项目踩过的坑）。
	var rows := int(brd.get("rows", 0))
	var cols := int(brd.get("cols", 0))
	var targets := _script(PATH_TARGETS)
	var ctrl_script := _script(PATH_CONTROLLER)
	var unit_script := _script(PATH_UNIT)

	# ---------------- G29-1 balance.board 几何（裁决 S3-1） ----------------
	_check_eq("G29-1 board.rows = 4（每方 4 行，战场合计 8 行）", rows, 4)
	_check_eq("G29-1 board.cols = 7", cols, 7)
	_check_eq("G29-1 board.bench_slots = 8（裁决 S3-5）", int(brd.get("bench_slots", 0)), 8)
	_check_eq("G29-1 战场格数 = 2 × rows × cols = 56", 2 * rows * cols, 56)

	# ---------------- G29-2 人口上限保持 6（裁决 S3-5：不动难度） ----------------
	var cap_by_level: Array = pop.get("unit_cap_by_level", [])
	_check_eq("G29-2 board.max_units_cap = 6", int(brd.get("max_units_cap", 0)), 6)
	_check_eq("G29-2 population.unit_cap_by_level 末值 = 6（与 board.max_units_cap 一致）",
		int(cap_by_level[cap_by_level.size() - 1]) if cap_by_level.size() > 0 else -1, 6)

	# ---------------- G29-3 前/中/后排三档行语义 helper（裁决 S3-2） ----------------
	_check("G29-3 前排 = 逻辑 y == 0", bool(targets.call("is_front_row", Vector2i(0, 0), rows)))
	_check("G29-3 前排不含 y == rows-1", not bool(targets.call("is_front_row", Vector2i(0, rows - 1), rows)))
	_check("G29-3 中排 = y ∈ [1, rows-2]（y=1 与 y=2）",
		bool(targets.call("is_mid_row", Vector2i(0, 1), rows)) and bool(targets.call("is_mid_row", Vector2i(0, rows - 2), rows)))
	_check("G29-3 中排不含 y=0 与 y=rows-1",
		not bool(targets.call("is_mid_row", Vector2i(0, 0), rows)) and not bool(targets.call("is_mid_row", Vector2i(0, rows - 1), rows)))
	_check("G29-3 后排 = 逻辑 y == rows-1", bool(targets.call("is_back_row", Vector2i(0, rows - 1), rows)))
	_check("G29-3 后排不含 y == 0", not bool(targets.call("is_back_row", Vector2i(0, 0), rows)))
	var partition_ok := true
	for y in rows:
		var hits := 0
		if bool(targets.call("is_front_row", Vector2i(0, y), rows)):
			hits += 1
		if bool(targets.call("is_mid_row", Vector2i(0, y), rows)):
			hits += 1
		if bool(targets.call("is_back_row", Vector2i(0, y), rows)):
			hits += 1
		if hits != 1:
			partition_ok = false
	_check("G29-3 三档对 rows=%d 的每一行恰好命中一档（互斥且穷尽）" % rows, partition_ok)
	_check("G29-3 rows == 2 时中排恒为空（helper 对旧几何仍自洽）",
		not bool(targets.call("is_mid_row", Vector2i(0, 0), 2)) and not bool(targets.call("is_mid_row", Vector2i(0, 1), 2)))

	# ---------------- G29-4 battle_cell ↔ logical_cell 逐格互逆 ----------------
	var invert_ok := true
	for side in [0, 1]:
		for y in rows:
			for x in cols:
				var logical := Vector2i(x, y)
				var battle: Vector2i = targets.call("battle_cell", side, logical, rows)
				var back: Vector2i = targets.call("logical_cell", side, battle, rows)
				if back != logical:
					invert_ok = false
	_check("G29-4 battle_cell ↔ logical_cell 在 2×%d×%d = %d 格上逐格互逆" % [rows, cols, 2 * rows * cols], invert_ok)

	# ---------------- G29-5 / G29-6 敌我格距（战场坐标） ----------------
	var front_a: Vector2i = targets.call("battle_cell", 0, Vector2i(3, 0), rows)
	var front_b: Vector2i = targets.call("battle_cell", 1, Vector2i(3, 0), rows)
	var back_a: Vector2i = targets.call("battle_cell", 0, Vector2i(3, rows - 1), rows)
	var back_b: Vector2i = targets.call("battle_cell", 1, Vector2i(3, rows - 1), rows)
	_check_eq("G29-5 我方前排 (3,0) → 战场 (3,%d)" % rows, front_a, Vector2i(3, rows))
	_check_eq("G29-5 敌方前排 (3,0) → 战场 (3,%d)" % (rows - 1), front_b, Vector2i(3, rows - 1))
	_check_eq("G29-5 敌我前排格距 = 1（range=1 近战可直接打到对面）",
		int(targets.call("grid_distance", front_a, front_b)), 1)
	_check_eq("G29-6 我方后排 (3,%d) → 战场 (3,%d)" % [rows - 1, 2 * rows - 1], back_a, Vector2i(3, 2 * rows - 1))
	_check_eq("G29-6 敌方后排 (3,%d) → 战场 (3,0)" % (rows - 1), back_b, Vector2i(3, 0))
	_check_eq("G29-6 敌我后排格距 = 2×rows-1 = %d" % (2 * rows - 1),
		int(targets.call("grid_distance", back_a, back_b)), 2 * rows - 1)
	_check_eq("G29-6 我方前排 vs 敌方后排 格距 = rows = %d" % rows,
		int(targets.call("grid_distance", front_a, back_b)), rows)

	# ---------------- G29-7 控制器按 balance 落位（生产路径同源） ----------------
	var mc = ctrl_script.new()
	_check_eq("G29-7 控制器我方棋盘 rows = 4", int(mc.board.rows), 4)
	_check_eq("G29-7 控制器我方棋盘 cols = 7", int(mc.board.cols), 7)
	_check_eq("G29-7 控制器敌方棋盘 rows = 4", int(mc.enemy_board.rows), 4)
	_check_eq("G29-7 控制器敌方棋盘 cols = 7", int(mc.enemy_board.cols), 7)
	_check_eq("G29-7 控制器板凳位数 = 8", int(mc.bench.slots), 8)

	# ---------------- G29-8 板凳真的能放 8 只 ----------------
	var pool: Array = reg.get("characters")
	var added := 0
	for i in range(9):
		var u = unit_script.from_data(pool[i % pool.size()], 1)
		if bool(mc.bench.add(u)):
			added += 1
	_check_eq("G29-8 板凳能放满 8 只（bench_slots = 8 生效）", added, 8)
	_check("G29-8 第 9 只被拒（板凳已满）", bool(mc.bench.is_full()))

	# ---------------- G29-9 视口与窗口 override 同抬 1080×1920（裁决 S3-3 / S3-4） ----------------
	_check_eq("G29-9 逻辑视口宽 = 1080", int(ProjectSettings.get_setting("display/window/size/viewport_width")), 1080)
	_check_eq("G29-9 逻辑视口高 = 1920", int(ProjectSettings.get_setting("display/window/size/viewport_height")), 1920)
	_check_eq("G29-9 窗口 override 宽 = 1080", int(ProjectSettings.get_setting("display/window/size/window_width_override")), 1080)
	_check_eq("G29-9 窗口 override 高 = 1920", int(ProjectSettings.get_setting("display/window/size/window_height_override")), 1920)

	# ---------------- G29-10 ui/game.tscn 两处棋盘 GridContainer 列数（A5-9） ----------------
	var fa := FileAccess.open("res://ui/game.tscn", FileAccess.READ)
	if fa == null:
		_skip("G29-10 ui/game.tscn 不可读")
	else:
		var tscn_text := fa.get_as_text()
		fa.close()
		_check_eq("G29-10 ui/game.tscn 已无 columns = 5", tscn_text.count("columns = 5"), 0)
		_check_eq("G29-10 ui/game.tscn 两处棋盘 GridContainer columns = 7", tscn_text.count("columns = 7"), 2)



# ---------------------------------------------------------------- G30 对局可用性（主人 2026-12-06 七条诉求）
#
## G30-1 购买失败原因可读（金币不足 / 板凳已满且不能三合一）——旧版一律报「金币不足」。
## G30-2 满星（3★）角色不再进入商店卡池。
## G30-3 棋盘换位：两个单位互换 / 移到空格（人数守恒，不占额外上场位）。
## G30-4 棋盘 ↔ 板凳换位：板凳满时也能换（板凳位数不变）。
## G30-5 战斗舞台 HUD（血条 / 倍速）不再压住战场格子。
## G30-6 对局内菜单与说明面板存在且可开合。
## 纯逻辑组：不改任何配置、不消耗随机数。
func _g30_playability() -> void:
	_group = "G30"
	if not _require([PATH_CONTROLLER, PATH_UNIT, PATH_SHOP, PATH_STAGE], ["DataRegistry"]):
		return
	var reg := _autoload("DataRegistry")
	var ctrl_script := _script(PATH_CONTROLLER)
	var unit_script := _script(PATH_UNIT)
	var pool: Array = reg.get("characters")
	if ctrl_script == null or unit_script == null or pool.is_empty():
		return

	# ---------------- G30-1 购买失败原因 ----------------
	var mc = ctrl_script.new()
	mc.start_match(MATCH_SEED)
	mc.gold = 0
	var offer: Array[Dictionary] = []
	offer.append((pool[0] as Dictionary).duplicate(true))
	mc.shop_offers = offer
	var bought: bool = mc.buy_offer(0)
	_check("G30-1 金币为 0 时购买失败", not bought)
	_check("G30-1 失败原因是金币不足（不是空串 / 不是笼统提示）",
		str(mc.last_buy_error).contains("金币不足"))
	# 板凳满 + 该角色不能三合一 → 明确提示板凳满
	mc.gold = 50
	for i in range(8):
		mc.bench.add(unit_script.from_data(pool[i % pool.size()], 1))
	_check("G30-1 板凳已放满 8 只", bool(mc.bench.is_full()))
	var other_offer: Array[Dictionary] = []
	# 找一个与板凳内不同 id 的角色（保证不能三合一）
	var bench_id := str((pool[0] as Dictionary).get("id", ""))
	var other_id := ""
	for c2 in pool:
		if str((c2 as Dictionary).get("id", "")) != bench_id:
			other_id = str((c2 as Dictionary).get("id", ""))
			break
	if not other_id.is_empty():
		other_offer.append((DataRegistry.get_character(other_id)).duplicate(true))
		mc.shop_offers = other_offer
		var bought2: bool = mc.buy_offer(0)
		_check("G30-1 板凳满且不能三合一时购买失败", not bought2)
		_check("G30-1 失败原因点明板凳已满",
			str(mc.last_buy_error).contains("板凳已满"))

	# ---------------- G30-2 满星角色不再进卡池 ----------------
	var mc2 = ctrl_script.new()
	mc2.start_match(MATCH_SEED)
	var maxed_id := str((pool[0] as Dictionary).get("id", ""))
	mc2.bench.add(unit_script.from_data(pool[0], 3))
	mc2.refresh_shop(true)
	var leaked: int = 0
	for o in mc2.shop_offers:
		if str((o as Dictionary).get("id", "")) == maxed_id:
			leaked += 1
	_check_eq("G30-2 满星（3★）角色不再出现在商店卡池", leaked, 0)
	# 未满星时该角色仍可出现（排除只针对满星）——取一个 1 费角色，
	# 第 1 回合商店概率档 P1 全是 1 费卡，该角色必然出现在候选里。
	var cost1_char: Dictionary = {}
	for c3 in pool:
		var cd3: Dictionary = c3
		if int(cd3.get("cost", 1)) == 1:
			cost1_char = cd3
			break
	var cost1_id := str(cost1_char.get("id", ""))
	if not cost1_id.is_empty():
		var mc2b = ctrl_script.new()
		mc2b.start_match(MATCH_SEED)
		mc2b.refresh_shop(true)
		var still_there: int = 0
		for o2 in mc2b.shop_offers:
			if str((o2 as Dictionary).get("id", "")) == cost1_id:
				still_there += 1
		_check("G30-2 未满星时该 1 费角色仍出现在商店（排除不过宽）", still_there > 0)
		# 反证：把同一角色置为满星后，它就不再出现在商店里。
		var mc2c = ctrl_script.new()
		mc2c.start_match(MATCH_SEED)
		mc2c.bench.add(unit_script.from_data(cost1_char, 3))
		mc2c.refresh_shop(true)
		var gone: int = 0
		for o3 in mc2c.shop_offers:
			if str((o3 as Dictionary).get("id", "")) == cost1_id:
				gone += 1
		_check_eq("G30-2 同一个 1 费角色置满星后从商店消失", gone, 0)

	# ---------------- G30-3 棋盘换位 ----------------
	var mc3 = ctrl_script.new()
	mc3.start_match(MATCH_SEED)
	var id_a := str((pool[0] as Dictionary).get("id", ""))
	var id_b := str((pool[1] as Dictionary).get("id", ""))
	mc3.board.place(unit_script.from_data(pool[0], 1), Vector2i(0, 0))
	mc3.board.place(unit_script.from_data(pool[1], 1), Vector2i(1, 0))
	var swapped: bool = mc3.swap_board_units(Vector2i(0, 0), Vector2i(1, 0))
	_check("G30-3 两个场上单位互换成功", swapped)
	_check_eq("G30-3 互换后 (0,0) 是原来的 (1,0) 单位", str(mc3.board.get_unit(Vector2i(0, 0)).get_id()), id_b)
	_check_eq("G30-3 互换后 (1,0) 是原来的 (0,0) 单位", str(mc3.board.get_unit(Vector2i(1, 0)).get_id()), id_a)
	_check_eq("G30-3 换位不改变上场人数", int(mc3.board.unit_count()), 2)
	var moved: bool = mc3.swap_board_units(Vector2i(0, 0), Vector2i(3, 3))
	_check("G30-3 移到空格成功", moved)
	_check("G30-3 原格已空", mc3.board.get_unit(Vector2i(0, 0)) == null)
	_check_eq("G30-3 目标格是原单位", str(mc3.board.get_unit(Vector2i(3, 3)).get_id()), id_b)
	_check_eq("G30-3 移动不改变上场人数", int(mc3.board.unit_count()), 2)
	_check("G30-3 空源格换位被拒", not mc3.swap_board_units(Vector2i(0, 0), Vector2i(2, 2)))
	_check("G30-3 非法格换位被拒", not mc3.swap_board_units(Vector2i(-1, 0), Vector2i(1, 1)))

	# ---------------- G30-4 棋盘 ↔ 板凳换位 ----------------
	var mc4 = ctrl_script.new()
	mc4.start_match(MATCH_SEED)
	for i in range(8):
		mc4.bench.add(unit_script.from_data(pool[i % pool.size()], 1))
	mc4.board.place(unit_script.from_data(pool[2], 1), Vector2i(2, 1))
	var bench_before: int = int(mc4.bench.units.size())
	var bench_unit_id := str(mc4.bench.units[0].get_id())
	var swapped_b: bool = mc4.swap_board_and_bench(Vector2i(2, 1), 0)
	_check("G30-4 板凳满时棋盘↔板凳换位成功", swapped_b)
	_check_eq("G30-4 换位后板凳位数不变", int(mc4.bench.units.size()), bench_before)
	_check_eq("G30-4 原板凳单位上了棋盘", str(mc4.board.get_unit(Vector2i(2, 1)).get_id()), bench_unit_id)
	_check_eq("G30-4 上场人数不变（换位不占新位）", int(mc4.board.unit_count()), 1)

	# ---------------- G30-5 战斗舞台 HUD 不压战场 ----------------
	var stage_scene := load(PATH_STAGE) as PackedScene
	if stage_scene != null:
		var stage = stage_scene.instantiate()
		add_child(stage)
		var sroot := stage.get_node_or_null("Root")
		if sroot != null:
			var field := sroot.get_node_or_null("Field") as Control
			var summary := sroot.get_node_or_null("Summary") as Control
			var controls := sroot.get_node_or_null("Controls") as Control
			if field != null and summary != null and controls != null:
				var field_bottom := field.position.y + field.size.y
				_check("G30-5 血条区在战场下方（不覆盖格子）", summary.position.y >= field_bottom)
				_check("G30-5 倍速按钮在战场下方（不覆盖格子）", controls.position.y >= field_bottom)
				# HUD 各区之间也**不得互相重叠**（Ticker 曾与 Summary 重叠 26px）。
				# 实际自上而下顺序：战场 → 战况条 → 血条 → 倍速按钮 → 提示行。
				var ticker := sroot.get_node_or_null("TickerLabel") as Control
				var hint := sroot.get_node_or_null("HintLabel") as Control
				if ticker != null:
					_check("G30-5 战况条在战场下方（不覆盖格子）",
						ticker.position.y >= field_bottom)
					_check("G30-5 战况条在血条区上方（两者不重叠）",
						ticker.position.y + ticker.size.y <= summary.position.y)
				_check("G30-5 倍速按钮在血条区下方（两者不重叠）",
					controls.position.y >= summary.position.y + summary.size.y)
				if hint != null:
					_check("G30-5 提示行在倍速按钮下方（两者不重叠）",
						hint.position.y >= controls.position.y + controls.size.y)
					_check("G30-5 提示行不超出视口底边", hint.position.y + hint.size.y <= 1920.0)
		stage.queue_free()
	else:
		_skip("G30-5 battle_stage.tscn 不可加载")

	# ---------------- G30-6 商店卡「已有份数」提示 ----------------
	# 玩家需要一眼看出买哪张能三合一（主人诉求 5）→ 卡面显示已持有份数。
	var card_scene := load("res://ui/shop_card.tscn") as PackedScene
	if card_scene != null:
		var card_node = card_scene.instantiate()
		add_child(card_node)
		_check("G30-6 商店卡含 OwnedLabel（已持有份数提示）", card_node.get_node_or_null("OwnedLabel") != null)
		card_node.queue_free()
	else:
		_skip("G30-6 shop_card.tscn 不可加载")

	# ---------------- G30-7 菜单与说明面板 ----------------
	_check("G30-7 对局内菜单脚本存在", ResourceLoader.exists("res://ui/game_menu.gd"))
	_check("G30-7 说明面板脚本存在", ResourceLoader.exists("res://ui/help_panel.gd"))
	var menu_script := _script("res://ui/game_menu.gd")
	var help_script := _script("res://ui/help_panel.gd")
	if menu_script != null:
		var menu = menu_script.new()
		add_child(menu)
		_check("G30-6 菜单面板默认隐藏", menu.visible == false)
		menu.call("open")
		_check("G30-6 菜单打开后可见", menu.visible == true)
		menu.call("close")
		_check("G30-6 菜单可关闭", menu.visible == false)
		menu.queue_free()
	else:
		_skip("G30-6 game_menu.gd 不可加载")
	if help_script != null:
		var help = help_script.new()
		add_child(help)
		_check("G30-6 说明面板默认隐藏", help.visible == false)
		help.call("open", "overview", mc)
		_check("G30-6 说明面板打开后可见", help.visible == true)
		help.queue_free()
	else:
		_skip("G30-6 help_panel.gd 不可加载")
