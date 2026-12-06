class_name MatchController
extends RefCounted
## 单局流程编排：10 回合状态机（准备 SHOP⇄PREP → 战斗 → 结算 → 下一回合 / 终局）、
## 经济（基础 5 + 胜 1 + 利息 + 连胜/连败奖励）、商店（含锁店与共享卡池）、三合一升星、
## 布阵校验、战斗发起、分数结算。
## 数值唯一来源 balance.json；随机仅走 seeded RandomNumberGenerator（start_match 注入种子）。
## 战斗按总纲契约调用 CombatSimulator.simulate(snapshot, seed)；T1 未落地时回退占位结果，
## 也可经 simulator 属性注入任何同签名实现（测试 stub / 回放复算）。

# --- 总纲契约信号 ---
signal round_started(round: int)
signal shop_refreshed(cards: Array)
# T13a A1-6：回合开始即生成对手，开战前可见（载荷含 units_b + synergies_b）。
signal opponent_ready(snapshot: Dictionary)
signal battle_started(snapshot: Dictionary)
signal battle_finished(result: Dictionary)
signal match_finished(score: Dictionary)
# T13b（additive，不改既有信号名与签名）：玩家血量变化通知（hp = 变化后血量，loss = 本回合扣血）。
signal player_hp_changed(hp: int, loss: int, round: int)
# 阶段 2 人口/经验（additive，不改既有信号名与签名）：等级 / 累计经验 / 玩家上场上限变化通知。
signal population_changed(level: int, xp: int, unit_cap: int)
# D2 收紧（2026-12-02，T5 迁移完成后主会话执行）：deprecated 信号 round_advanced/gold_changed/score_settled 已移除。

var fsm := MatchStateMachine.new()
var board: BoardModel
var bench: BenchModel
var enemy_board: BoardModel
var shop: ShopModel
var simulator: Object = null          # T1 CombatSimulator 或同签名 stub；null 时内部取 CombatSimulator
var rng := RandomNumberGenerator.new()
var match_seed: int = 0
var round_num: int = 1
var gold: int = 5
var shop_offers: Array[Dictionary] = []
## 最近一次购买失败的原因（供 UI 给出准确提示，取代旧的一律「金币不足」）。
var last_buy_error: String = ""
var shop_locked: bool = false
var active_synergies: Array[Dictionary] = []
var enemy_synergies: Array[Dictionary] = []   # T13a A1-4：敌方也有自己的羁绊表
var element_mods: Dictionary = {}     # T3 五行修正，随 snapshot 传给战斗层
var last_result: Dictionary = {}
var last_income: Dictionary = {}      # {base, win_bonus, interest, streak_bonus, streak_type, streak_count, gold_trim}
var last_score: Dictionary = {}       # 当回合分数分解（ScoreCalculator）
# 阶段 4c：本回合打野掉落 {gold, xp, granted}；非打野回合为空字典。
var last_loot: Dictionary = {}
var round_scores: Array[Dictionary] = []
var total_score: int = 0
var last_battle_won: bool = false
# 阶段 1 经济层：连胜 / 连败计数（胜与负分别累计；一方归零、另一方累计）。
var win_streak: int = 0
var loss_streak: int = 0
# T13b 玩家血量与淘汰（R1/R2）：初始取 balance.player_hp.initial，血尽即淘汰（复用 FINISHED 态，R4）。
var player_hp: int = 100
var last_hp_loss: int = 0
var eliminated: bool = false
# 阶段 2 人口/经验：等级 = 玩家可上场只数上限；经验为累计制（跨阈值保留溢出）。
var player_level: int = 1
var player_xp: int = 0
# --- 阶段 4a：八人淘汰赛对手池 + 配对 + 派生 rng ---
# pool = 8 个玩家实体（id 0 = 人类）；pairings = 本轮配对 [[a_id, b_id], ...]；
# current_opponent_id = 人类本轮对手（-1 = 无对手：打野回合 / 人类已出局）。
var pool: PlayerPool = PlayerPool.new()
var pairings: Array = []
var current_opponent_id: int = -1
# 阶段 4c：人类本轮那一场打的是不是野怪（整回合 PVE，或 PvP 回合里人类落单去打野）。
# 与 is_pve_round() 的区别：is_pve_round() 说的是「整回合所有玩家都打野」，
# human_vs_neutral 说的是「人类自己这一场的对手是野怪」—— 后者决定布阵 / 战斗种子 / 掉落。
var human_vs_neutral: bool = false
# 本轮另外几场静默模拟的结果（不含人类自己那一场）：
# [{a_id, b_id, winner_id, a_loss, b_loss, replay_hash}]，供 UI / 测试 / 复核使用。
var other_match_results: Array[Dictionary] = []

func _init() -> void:
	var eco: Dictionary = DataRegistry.balance.get("economy", {})
	gold = int(eco.get("start_gold", 5))
	player_hp = int(DataRegistry.balance.get("player_hp", {}).get("initial", 100))
	var b: Dictionary = DataRegistry.balance.get("board", {})
	var rows := int(b.get("rows", 4))
	var cols := int(b.get("cols", 7))
	var cap := int(b.get("max_units_start", 3))
	board = BoardModel.new(rows, cols, cap)
	enemy_board = BoardModel.new(rows, cols, cap)
	bench = BenchModel.new(int(b.get("bench_slots", 8)))
	shop = ShopModel.new()

func start_match(seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	match_seed = int(rng.seed)
	# 阶段 4a：共享 rng 实例不再用于商店 / 阵容 / 战斗种子（三者改为 RngDerive 派生）；
	# 保留 shop.rng 赋值只为兼容直接读它的旧代码路径。
	shop.rng = rng
	shop.reset_pool()
	fsm.reset()
	round_num = 1
	gold = int(DataRegistry.balance.get("economy", {}).get("start_gold", 5))
	# 阶段 2：每局重置等级 / 累计经验（等级由 XP 推导，初始取 population.start_level）。
	var pop := population_config()
	player_level = clampi(int(pop.get("start_level", 1)), 1, int(pop.get("max_level", 1)))
	player_xp = 0
	var b: Dictionary = DataRegistry.balance.get("board", {})
	# 玩家棋盘上限改由等级派生（人口段关闭时回退回合查表 = 旧行为）。
	board = BoardModel.new(int(b.get("rows", 4)), int(b.get("cols", 7)), player_unit_cap())
	enemy_board = BoardModel.new(int(b.get("rows", 4)), int(b.get("cols", 7)), unit_cap_for_round(1))
	bench = BenchModel.new(int(b.get("bench_slots", 8)))
	shop_offers.clear()
	shop_locked = false
	active_synergies.clear()
	element_mods.clear()
	round_scores.clear()
	last_result = {}
	last_income = {}
	last_score = {}
	last_loot = {}
	total_score = 0
	last_battle_won = false
	# 阶段 1：连胜 / 连败计数每局重置。
	win_streak = 0
	loss_streak = 0
	# T13b：每局重置玩家血量与淘汰标记（初始值取 balance.player_hp.initial）。
	player_hp = int(DataRegistry.balance.get("player_hp", {}).get("initial", 100))
	last_hp_loss = 0
	eliminated = false
	# 阶段 4a：建 8 人池（id 0 = 人类）+ 清空配对状态。
	_setup_pool()
	pairings = []
	current_opponent_id = -1
	human_vs_neutral = false
	other_match_results.clear()
	refresh_shop(true)
	_prepare_opponent()
	round_started.emit(round_num)


# --- 阶段 4a：玩家池 / 配对 / 派生 rng ---

## 玩家池配置段（balance.players）。
func players_config() -> Dictionary:
	return DataRegistry.balance.get("players", {})


## 配对配置段（balance.pairing）。
func pairing_config() -> Dictionary:
	return DataRegistry.balance.get("pairing", {})


## 配对是否启用（balance.pairing.enabled）。关闭时退回「每回合重抽一次性脚本队」旧行为。
func pairing_enabled() -> bool:
	return bool(pairing_config().get("enabled", false))


## 建池：玩家数取 balance.players.count（默认 8）；AI 血量取 ai_hp_initial，
## 为 0 时沿用 balance.player_hp.initial（与人类同口径）。
func _setup_pool() -> void:
	var cfg := players_config()
	var count := int(cfg.get("count", 8))
	var ai_hp := int(cfg.get("ai_hp_initial", 0))
	if ai_hp <= 0:
		ai_hp = int(DataRegistry.balance.get("player_hp", {}).get("initial", 100))
	pool.setup(count, ai_hp)
	# 人类玩家血量与池内 id 0 同步（单一数据源）。
	if pool.count() > 0:
		pool.players[PlayerPool.HUMAN_ID]["hp"] = player_hp


## 本回合是否为打野回合（阶段 4c 落地；balance.neutral.enabled = false 时恒 false）。
## 口径已裁决：第 1/2/3 回合与 10 起每 5 的倍数回合为 PVE。
## 配置来源 balance.neutral：rounds（显式列表）+ every_from_round / every_interval（周期）。
func is_pve_round() -> bool:
	if not NeutralBuilder.enabled():
		return false
	var cfg: Dictionary = NeutralBuilder.config()
	var rounds: Array = cfg.get("rounds", [])
	# JSON 数字是 float，逐项 int() 比较（`has()` 对 int/float 不成立，实测会漏判）。
	for raw in rounds:
		if int(raw) == round_num:
			return true
	var every := int(cfg.get("every_from_round", 0))
	if every > 0 and round_num >= every:
		var interval := maxi(1, int(cfg.get("every_interval", 5)))
		if (round_num - every) % interval == 0:
			return true
	return false

## 人类本轮那一场的对手是不是野怪（阶段 4c）。
## true 的两种来源：整回合 PVE（is_pve_round），或 PvP 回合里奇数落单（裁决 S4-3「奇数时打野」）。
func is_neutral_match() -> bool:
	return human_vs_neutral

func total_rounds() -> int:
	return int(DataRegistry.balance.get("match_structure", {}).get("total_rounds", 10))

func is_boss_round() -> bool:
	return round_num == int(DataRegistry.balance.get("match_structure", {}).get("boss_round", 10))

func unit_cap_for_round(r: int) -> int:
	var caps: Array = DataRegistry.balance.get("match_structure", {}).get("unit_cap_by_round", [3, 3, 4, 4, 4, 5, 5, 5, 5, 5])
	return int(caps[clampi(r - 1, 0, caps.size() - 1)])


## --- 阶段 2 人口 / 经验（balance.population）---
##
## 口径分离：unit_cap_for_round 只服务**敌方**阵容规模（值不动，G19 / G22 继续读它）；
## 玩家侧上阵上限改由「等级 = 累计 XP 推导」派生（unit_cap_for_level）。

## 人口配置段（balance.population）。
func population_config() -> Dictionary:
	return DataRegistry.balance.get("population", {})


## 等级推导：level = start_level + (xp_to_next 中 ≤ xp 的项数)，再 clamp 到 [start_level, max_level]。
## 阈值表按「≤ xp 计数」处理，不依赖数组顺序，也不依赖 Dictionary 迭代序。
func player_level_for_xp(xp: int) -> int:
	var cfg := population_config()
	var start_level := int(cfg.get("start_level", 1))
	var max_level := int(cfg.get("max_level", start_level))
	var passed := 0
	for t in cfg.get("xp_to_next", []):
		if xp >= int(t):
			passed += 1
	return clampi(start_level + passed, start_level, max_level)


## 等级 → 玩家可上场只数上限（索引 = level - 1），并 clamp 到棋盘格数（rows × cols）。
## 等级本身已由 max_level 封顶；这里只做数值兜底（配置写错时不越界）。
func unit_cap_for_level(level: int) -> int:
	var cfg := population_config()
	var caps: Array = cfg.get("unit_cap_by_level", [])
	if caps.is_empty():
		return unit_cap_for_round(1)
	var lv := clampi(level, 1, int(cfg.get("max_level", 1)))
	var cap := int(caps[clampi(lv - 1, 0, caps.size() - 1)])
	var b: Dictionary = DataRegistry.balance.get("board", {})
	var cells := int(b.get("rows", 4)) * int(b.get("cols", 7))
	# board.max_units_cap = 棋盘级人数硬顶（活配置；0 = 不额外封顶）。
	var hard_cap := int(b.get("max_units_cap", 0))
	if hard_cap > 0:
		cap = mini(cap, hard_cap)
	return mini(cap, cells)


## 当前玩家上阵上限：人口段启用 → 等级派生；关闭 → 回退回合查表（旧行为）。
func player_unit_cap() -> int:
	var cfg := population_config()
	if not bool(cfg.get("enabled", false)):
		return unit_cap_for_round(round_num)
	return unit_cap_for_level(player_level)


## 自然经验发放（回合结束结算点，即 next_round 内）：每回合 +xp_per_round，累计制（溢出保留）。
func grant_round_xp() -> void:
	var cfg := population_config()
	if not bool(cfg.get("enabled", false)):
		return
	player_xp += int(cfg.get("xp_per_round", 0))
	player_level = player_level_for_xp(player_xp)


## 买经验（准备阶段专用，与买卡 / 刷新同一窗口）：扣 xp_buy_cost 金、加 xp_buy_amount XP、
## 重算等级；等级提升则立即放开棋盘上限。**全程不消耗任何随机数**（保基线硬约束）。
## 失败（非准备阶段 / 金币不足 / 已满级）→ 返回 false 且状态完全不变。
func buy_experience() -> bool:
	if not _in_preparation():
		return false
	var cfg := population_config()
	if not bool(cfg.get("enabled", false)):
		return false
	var cost := int(cfg.get("xp_buy_cost", 0))
	var amount := int(cfg.get("xp_buy_amount", 0))
	if gold < cost:
		return false
	if player_level >= int(cfg.get("max_level", 1)):
		return false
	_add_gold(-cost)
	player_xp += amount
	player_level = player_level_for_xp(player_xp)
	board.set_max_units(player_unit_cap())
	population_changed.emit(player_level, player_xp, player_unit_cap())
	return true

func _in_preparation() -> bool:
	return fsm.current == MatchStateMachine.State.SHOP or fsm.current == MatchStateMachine.State.PREP

func enter_prep() -> bool:
	return fsm.transition(MatchStateMachine.State.PREP)

func back_to_shop() -> bool:
	return fsm.transition(MatchStateMachine.State.SHOP)

func _add_gold(delta: int) -> void:
	gold += delta


# --- 阶段 1 经济层：利息 / 连胜连败 / 锁店 ---

## 利息：每 per_gold 金 +1，上限 cap；计息基数受 gold_cap 封顶。
## interest_enabled 关闭时恒为 0（断言组可临时改配置验证，组内还原）。
func interest_for(current_gold: int) -> int:
	var eco: Dictionary = DataRegistry.balance.get("economy", {})
	if not bool(eco.get("interest_enabled", false)):
		return 0
	var opt: Dictionary = eco.get("interest_optional", {})
	var per_gold := int(opt.get("per_gold", 10))
	if per_gold <= 0:
		return 0
	var gold_cap := int(opt.get("gold_cap", 0))
	var basis := current_gold
	if gold_cap > 0:
		basis = mini(basis, gold_cap)
	return mini(basis / per_gold, int(opt.get("cap", 0)))

## 连胜 / 连败奖励：按连段数取档（balance.economy.streak.thresholds）。
## 取「count ≤ 连段数」中 count 最大的一档；连段数小于最小档 → 0；超过表内最大档 → 取最大档。
func streak_bonus_for(count: int) -> int:
	if count <= 0:
		return 0
	var scfg: Dictionary = DataRegistry.balance.get("economy", {}).get("streak", {})
	if not bool(scfg.get("enabled", false)):
		return 0
	var thresholds: Array = scfg.get("thresholds", [])
	var best_count := 0
	var bonus := 0
	for t in thresholds:
		var td: Dictionary = t
		var c := int(td.get("count", 0))
		if c <= 0 or c > count:
			continue
		if c > best_count:
			best_count = c
			bonus = int(td.get("bonus", 0))
	return bonus

## 连胜 / 连败计数：胜 → win_streak 累加、loss_streak 归零；败 → 反之。
func _update_streak() -> void:
	if last_battle_won:
		win_streak += 1
		loss_streak = 0
	else:
		loss_streak += 1
		win_streak = 0

## 锁店开关（balance.shop.lock_enabled）：false 时锁店功能整体失效（每回合商店照常刷新）。
func shop_lock_enabled() -> bool:
	return bool(DataRegistry.balance.get("shop", {}).get("lock_enabled", false))

## 设置锁店（UI 可用）；锁店功能关闭时返回 false 且不改变状态。
func set_shop_locked(value: bool) -> bool:
	if not shop_lock_enabled():
		shop_locked = false
		return false
	shop_locked = value
	return true

## 切换锁店（UI 可用）。
func toggle_shop_lock() -> bool:
	return set_shop_locked(not shop_locked)

# --- 商店与经济 ---

## 星级上限（3★ 封顶）：满星角色不再进入商店卡池。
const MAX_STAR := 3

func refresh_shop(free: bool = false) -> void:
	if not _in_preparation():
		return
	if not free:
		var cost := int(DataRegistry.balance.get("economy", {}).get("refresh_cost", 2))
		if gold < cost:
			return
		_add_gold(-cost)
	# 阶段 4a（A1-2）：商店改派生 rng —— derive(match_seed, "shop", player_id, round)。
	# 每次刷新独立派生，不受 AI 侧消费与配对变化影响。
	shop.rng = RngDerive.for_shop(match_seed, PlayerPool.HUMAN_ID, round_num)
	# 满星（3★）角色不再进卡池（只影响候选集合，不额外消耗随机数）。
	shop.excluded_ids = _player_max_star_ids()
	shop_offers = shop.roll_offers(round_num)
	shop_refreshed.emit(shop_offers)

func buy_offer(index: int) -> bool:
	last_buy_error = ""
	if not _in_preparation():
		last_buy_error = "当前阶段不能买卡"
		return false
	if index < 0 or index >= shop_offers.size():
		last_buy_error = "商店里没有这张卡"
		return false
	var offer: Dictionary = shop_offers[index]
	var id := str(offer.get("id", ""))
	var cost := int(offer.get("cost", 1))
	if gold < cost:
		last_buy_error = "金币不足（这张要 %d 金，现在 %d 金）" % [cost, gold]
		return false
	var unit := UnitInstance.from_data(offer)
	if bench.is_full():
		# 满员仅当新卡能立即参与三合一才允许购买（合成后净减 2 格）
		if _collect_units(id, unit.star).size() < 2:
			last_buy_error = "板凳已满（%d/%d），且这张还不能三合一——先卖出或撤下上场" % [
				bench.units.size(), bench.slots]
			return false
		_add_gold(-cost)
		shop.record_purchase(id)
		shop_offers.remove_at(index)
		_merge_with_new_unit(unit)
	else:
		_add_gold(-cost)
		shop.record_purchase(id)
		shop_offers.remove_at(index)
		bench.add(unit)
		_try_merge(id)
	shop_refreshed.emit(shop_offers)
	return true

func sell_bench(index: int) -> bool:
	if not _in_preparation():
		return false
	var u := bench.remove_at(index)
	if u == null:
		return false
	_refund_unit(u)
	return true

func sell_board_unit(cell: Vector2i) -> bool:
	if not _in_preparation():
		return false
	var u := board.remove(cell)
	if u == null:
		return false
	_refund_unit(u)
	return true

func _refund_unit(u: UnitInstance) -> void:
	_add_gold(u.get_sell_refund())
	shop.record_sell(u.get_id(), u.invested_cards)

# --- 布阵（格占用/上限由 BoardModel 校验） ---

func place_from_bench(bench_index: int, cell: Vector2i) -> bool:
	if not _in_preparation():
		return false
	if bench_index < 0 or bench_index >= bench.units.size():
		return false
	if not board.can_place(cell):
		return false
	var u := bench.remove_at(bench_index)
	return board.place(u, cell)

func board_to_bench(cell: Vector2i) -> bool:
	if not _in_preparation():
		return false
	if bench.is_full():
		return false
	var u := board.remove(cell)
	if u == null:
		return false
	return bench.add(u)

## 玩家已持有的满星（3★）角色 id 列表：满星角色不再进入商店卡池。
## 遍历顺序固定（棋盘 row-major → 板凳序），同 seed 同状态恒等输出。
func _player_max_star_ids() -> Array[String]:
	var out: Array[String] = []
	for u in board.all_units():
		var uid := str(u.get_id())
		if u.star >= MAX_STAR and not out.has(uid):
			out.append(uid)
	for u in bench.units:
		var bid := str(u.get_id())
		if u.star >= MAX_STAR and not out.has(bid):
			out.append(bid)
	return out


## 棋盘换位：把 from 格的棋子移到 to 格；to 格有棋子则两者交换。
## 人数不变（不占额外上场位），因此不受 max_units 上限影响。
## 非法格 / 空源格 → false，状态不变。
func swap_board_units(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if not _in_preparation():
		return false
	if not board.is_valid_cell(from_cell) or not board.is_valid_cell(to_cell):
		return false
	if from_cell == to_cell:
		return false
	var u := board.get_unit(from_cell)
	if u == null:
		return false
	var other := board.get_unit(to_cell)
	board.remove(from_cell)
	if other != null:
		board.remove(to_cell)
	# u 去 to_cell、other 回 from_cell（真正互换位置）。
	board.cells[to_cell] = u
	u.cell = to_cell
	if other != null:
		board.cells[from_cell] = other
		other.cell = from_cell
	return true


## 棋盘与板凳换位：把棋盘 from 格的棋子与板凳 index 位的棋子互换位置。
## 板凳位 → 棋盘格、棋盘格 → 板凳位，人数守恒（不受 bench 满 / 上场上限影响）。
func swap_board_and_bench(from_cell: Vector2i, bench_index: int) -> bool:
	if not _in_preparation():
		return false
	if not board.is_valid_cell(from_cell):
		return false
	if bench_index < 0 or bench_index >= bench.units.size():
		return false
	var u := board.get_unit(from_cell)
	if u == null:
		return false
	var b := bench.units[bench_index]
	board.remove(from_cell)
	bench.units.remove_at(bench_index)
	# b 上场占 from_cell，u 回板凳原位（板凳位数不变 → 板凳满时也能换）。
	board.cells[from_cell] = b
	b.cell = from_cell
	bench.units.insert(bench_index, u)
	u.cell = Vector2i(-1, -1)
	return true


# --- 三合一升星（棋盘+板凳联合，连锁自动合成，3★ 封顶） ---

## 收集顺序固定：棋盘 row-major 优先（保留站位），随后板凳数组序。
func _collect_units(id: String, star: int) -> Array[UnitInstance]:
	var result: Array[UnitInstance] = []
	result.append_array(board.find_units(id, star))
	result.append_array(bench.find_units(id, star))
	return result

func _remove_unit(u: UnitInstance) -> void:
	if board.is_valid_cell(u.cell) and board.get_unit(u.cell) == u:
		board.remove(u.cell)
	else:
		bench.remove_unit(u)

func _upgrade(keep: UnitInstance, extra_invested: int) -> void:
	keep.star += 1
	keep.invested_cards += extra_invested
	keep.current_hp = keep.get_stat("hp")

func _try_merge(id: String) -> void:
	for star in [1, 2]:
		while true:
			var group := _collect_units(id, star)
			if group.size() < 3:
				break
			var keep: UnitInstance = group[0]
			var consumed_a: UnitInstance = group[1]
			var consumed_b: UnitInstance = group[2]
			_remove_unit(consumed_a)
			_remove_unit(consumed_b)
			_upgrade(keep, consumed_a.invested_cards + consumed_b.invested_cards)

func _merge_with_new_unit(unit: UnitInstance) -> void:
	var group := _collect_units(unit.get_id(), unit.star)
	var keep: UnitInstance = group[0]
	var other: UnitInstance = group[1]
	_remove_unit(other)
	_upgrade(keep, other.invested_cards + 1)
	_try_merge(unit.get_id())

# --- 战斗 ---

func start_battle() -> void:
	if not fsm.transition(MatchStateMachine.State.BATTLE):
		return
	_resolve_synergies()
	for u in board.all_units():
		u.owner_side = 0
		u.reset_for_battle()
	# T13a A1-6：敌方棋盘已在回合开始生成（_prepare_opponent），此处复用，不再重新抽。
	var snapshot := _make_snapshot()
	battle_started.emit(snapshot)
	# 阶段 4a（A1-4）：战斗种子改派生 —— derive(match_seed, "battle", round, min(a,b), max(a,b))。
	# pair_key 排序 → 与配对顺序无关；同一对在同一轮永远同一场。
	var battle_seed := _battle_seed_for(PlayerPool.HUMAN_ID, current_opponent_id)
	var result := _simulate(snapshot, battle_seed)
	result["round"] = round_num
	result["is_boss_round"] = is_boss_round()
	result["seed"] = battle_seed
	last_battle_won = int(result.get("winner", 1)) == 0
	result["win"] = last_battle_won
	# 阶段 1：连段数在战斗结果落定后立即更新，供下一回合收入结算取档。
	_update_streak()
	last_result = result
	battle_finished.emit(result)
	_settle(result)

## T1 契约：simulate(snapshot, seed) -> {winner, hp_remaining, log, replay_hash}。
## T1 未落地前回退占位（不伪造战斗数值）；T1 合并后此路径自动切换到真实模拟。
func _simulate(snapshot: Dictionary, battle_seed: int) -> Dictionary:
	var sim: Object = simulator
	if sim == null:
		sim = CombatSimulator.new()
	if sim.has_method("simulate"):
		return sim.simulate(snapshot, battle_seed)
	return {"winner": 1, "hp_remaining": [], "log": [], "replay_hash": "", "placeholder": true}


## 战斗种子（阶段 4a · A1-4）：derive(match_seed, "battle", round, min(a,b), max(a,b))。
## 对手 id 为 -1（配对关闭 / 打野回合）时退化为单方键，仍是确定性的。
## 阶段 4c：打野回合改用独立的 "neutral" 键空间 —— 不会与任何玩家配对撞种子。
func _battle_seed_for(a_id: int, b_id: int) -> int:
	if is_neutral_match():
		return RngDerive.for_neutral_battle(match_seed, round_num, a_id)
	if b_id < 0:
		return RngDerive.derive(match_seed, ["battle", round_num, a_id])
	return RngDerive.for_battle(match_seed, round_num, a_id, b_id)


# --- 阶段 4a（A1-9）：另外 3 场静默模拟 ---

## 跑本轮「除人类以外」的所有对局：静默跑 CombatSimulator.simulate，
## 只取胜负与扣血，不产可视化回放。玩家只打自己那一场（start_battle）。
## 结果写入 other_match_results；AI 血量在池里扣（apply_hp_loss）。
## 打野回合（is_pve_round）不配对玩家 → 改为每个存活 AI 各自打同一波野怪（见 _simulate_ai_neutral_matches）。
func _simulate_other_matches() -> void:
	other_match_results.clear()
	if not pairing_enabled():
		return
	if not bool(pairing_config().get("simulate_other_matches", true)):
		return
	if is_pve_round():
		_simulate_ai_neutral_matches()
		return
	for pair in pairings:
		var arr: Array = pair
		var a_id := int(arr[0])
		var b_id := int(arr[1])
		if a_id == PlayerPool.HUMAN_ID or b_id == PlayerPool.HUMAN_ID:
			continue
		var board_a := build_roster_board(a_id)
		var board_b := build_roster_board(b_id)
		var snap := _make_ai_snapshot(board_a, board_b)
		var seed_value := RngDerive.for_battle(match_seed, round_num, a_id, b_id)
		var res := _simulate(snap, seed_value)
		var winner_side := int(res.get("winner", 1))
		var winner_id := a_id if winner_side == 0 else b_id
		var loser_id := b_id if winner_side == 0 else a_id
		var loss := _ai_hp_loss_for(snap, res)
		var loser_out := pool.apply_hp_loss(loser_id, loss, round_num)
		other_match_results.append({
			"a_id": a_id,
			"b_id": b_id,
			"winner_id": winner_id,
			"loser_id": loser_id,
			"loser_loss": loss,
			"loser_eliminated": loser_out,
			"replay_hash": str(res.get("replay_hash", "")),
			"seed": seed_value,
		})
	# 奇数存活时落单的那位（裁决 S4-3「奇数时打野」）：人类落单已在 start_battle 里打过野怪，
	# 这里只补 AI 落单者 —— 否则该 AI 本轮既不扣血也不赢，淘汰节奏会被凭空吞掉一轮。
	var odd := pool.odd_one_out(pairings)
	if odd >= 0 and odd != PlayerPool.HUMAN_ID:
		_simulate_ai_neutral_for(odd, build_neutral_board())


## 打野回合的 AI 侧（阶段 4c）：每个存活 AI 各自打**同一波野怪**（与人类那一场同源），
## 输了按 R2 口径扣血。AI 无经济状态，野怪掉落对 AI 直接丢弃（不记入任何账本）。
##
## 为什么不是「AI 打野回合什么都不做」：口径参考 Dota Auto Chess（全员打野）；若 AI 在打野回合
## 完全不动，10 回合里有 4 回合（1/2/3/10）淘汰进度为零，八人淘汰节奏会被稀释。
## 打野回合**不配对玩家**（pairings 为空），不改变「谁打谁」——只把对手换成野怪。
func _simulate_ai_neutral_matches() -> void:
	var neutral_board := build_neutral_board()
	for p in pool.players:
		var pd: Dictionary = p
		var pid := int(pd.get("id", 0))
		if pid == PlayerPool.HUMAN_ID:
			continue
		if not bool(pd.get("alive", true)):
			continue
		_simulate_ai_neutral_for(pid, neutral_board)


## 单个 AI 打一波野怪（静默）：AI 在 side 0、野怪在 side 1；AI 输了按 R2 口径扣血。
## 打野回合全员走这里；PvP 回合里奇数落单的那位 AI 也走这里（裁决 S4-3）。
func _simulate_ai_neutral_for(pid: int, neutral_board: BoardModel) -> void:
	var board_a := build_roster_board(pid)
	var snap := _make_ai_snapshot(board_a, neutral_board)
	var seed_value := RngDerive.for_neutral_battle(match_seed, round_num, pid)
	var res := _simulate(snap, seed_value)
	var ai_won := int(res.get("winner", 1)) == 0
	var loss := 0 if ai_won else _ai_hp_loss_for(snap, res)
	var out := pool.apply_hp_loss(pid, loss, round_num)
	other_match_results.append({
		"a_id": pid,
		"b_id": -1,
		"is_neutral": true,
		"winner_id": pid if ai_won else -1,
		"loser_id": -1 if ai_won else pid,
		"loser_loss": loss,
		"loser_eliminated": out,
		"replay_hash": str(res.get("replay_hash", "")),
		"seed": seed_value,
	})


## AI 对局快照（双方都是脚本队）：units_a = a 方、units_b = b 方，各自解析羁绊。
func _make_ai_snapshot(board_a: BoardModel, board_b: BoardModel) -> Dictionary:
	var units_a: Array[Dictionary] = []
	for u in board_a.all_units():
		units_a.append(u.to_snapshot())
	var units_b: Array[Dictionary] = []
	for u in board_b.all_units():
		units_b.append(u.to_snapshot())
	var syn_a := SynergyResolver.resolve_snapshot(board_a.all_units(), DataRegistry.synergies, DataRegistry.balance)
	var syn_b := SynergyResolver.resolve_snapshot(board_b.all_units(), DataRegistry.synergies, DataRegistry.balance)
	var mods: Dictionary = (syn_a.get("element_mods", {}) as Dictionary).duplicate(true)
	mods.merge(syn_b.get("element_mods", {}), true)
	return {
		"version": 1,
		"round": round_num,
		"is_boss_round": is_boss_round(),
		# 阶段 4a：显式标记为 AI 对局（人类那一场带 is_human_match = true）。
		"is_human_match": false,
		"board": {"rows": board_a.rows, "cols": board_a.cols},
		"units_a": units_a,
		"units_b": units_b,
		"synergies": syn_a.get("active", []),
		"synergies_b": syn_b.get("active", []),
		"element_mods": mods,
		"camp_elements": DataRegistry.synergies.get("element_synergy", {}).get("camp_elements", {}),
	}


## AI 败方扣血：与人类同口径（R2 公式），按「败方视角的存活敌方」计。
## 复用 _player_hp_loss 的系数，但不依赖本控制器的人类棋盘状态。
func _ai_hp_loss_for(snapshot: Dictionary, result: Dictionary) -> int:
	var cfg := _player_hp_config()
	var per_alive := int(cfg.get("loss_per_enemy_alive", 2))
	var per_star := int(cfg.get("loss_per_enemy_star", 1))
	var total := round_num * int(cfg.get("loss_base_per_round", 1))
	var winner_side := int(result.get("winner", 1))
	# 败方是 winner_side 的对面；其「存活敌方」= **胜方**存活单位。
	# 单位列表必须取胜方那一侧（units_b 当 winner_side == 1，否则 units_a）——
	# 存活标记本来就来自胜方的终态行，单位星级必须同源，否则会把败方的星级算到胜方头上
	# （AI 对 AI 时双方只数相同、只是星级可能不同；AI 对野怪时连只数都不同）。
	var units: Array = snapshot.get("units_b" if winner_side == 1 else "units_a", [])
	var alive_flags: Array[bool] = []
	for row in result.get("units", []):
		var rd: Dictionary = row
		if int(rd.get("side", -1)) != winner_side:
			continue
		alive_flags.append(bool(rd.get("is_alive", false)))
	for i in mini(units.size(), alive_flags.size()):
		if alive_flags[i]:
			var ud: Dictionary = units[i]
			var star := int(ud.get("star", 1))
			total += per_alive + per_star * star
	var loss := maxi(int(cfg.get("min_loss", 1)), total)
	if is_boss_round():
		loss = int(roundf(float(loss) * float(cfg.get("boss_multiplier", 1.0))))
	return loss

## 总纲契约单一形态（D2 收紧）：resolve_snapshot(units) -> {active, element_mods}。
## T13a A1-4：双方各自解析——我方 active_synergies，敌方 enemy_synergies；
## element_mods 已按 side 分键（"0" / "1"），合并两侧即可。
func _resolve_synergies() -> void:
	var mine := SynergyResolver.resolve_snapshot(board.all_units(), DataRegistry.synergies, DataRegistry.balance)
	var theirs := SynergyResolver.resolve_snapshot(enemy_board.all_units(), DataRegistry.synergies, DataRegistry.balance)
	active_synergies.assign(mine.get("active", []))
	enemy_synergies.assign(theirs.get("active", []))
	var mine_mods: Dictionary = mine.get("element_mods", {})
	var theirs_mods: Dictionary = theirs.get("element_mods", {})
	element_mods = mine_mods.duplicate(true)
	element_mods.merge(theirs_mods, true)

## T13a A1-6：对手预生成——回合开始（round_started 之前）就把敌方棋盘抽好并解析羁绊，
## 玩家开战前即可看到对手阵容；start_battle() 复用已生成的棋盘，不再重新抽。
## RNG 消耗顺序因此改变（确定性基线随之变化，见 A1-9）。
##
## 阶段 4a（A1-8）：先配对再生成对手 —— 人类本轮对手由配对结果决定，
## 对手阵容 = f(match_seed, opponent_id, round)（A2 纯函数）。
## 配对关闭（balance.pairing.enabled = false）时退回旧行为：current_opponent_id = -1，
## 阵容按 HUMAN_ID 派生（等价于「每回合重抽一个一次性脚本队」）。
func _prepare_opponent() -> void:
	human_vs_neutral = false
	if is_pve_round():
		# 阶段 4c（裁决 S4-3）：打野回合**不配对任何玩家** —— 人类与所有 AI 各自打同一波野怪。
		pairings = []
		current_opponent_id = -1
		human_vs_neutral = true
	elif pairing_enabled():
		pairings = pool.pair_for_round(round_num, false)
		current_opponent_id = pool.human_opponent(pairings)
		if current_opponent_id < 0:
			# 奇数存活且人类落单（裁决 S4-3「奇数时打野」）：人类这一场改打野怪。
			human_vs_neutral = true
	else:
		pairings = []
		current_opponent_id = -1
	_build_enemy_board()
	var resolved := SynergyResolver.resolve_snapshot(enemy_board.all_units(), DataRegistry.synergies, DataRegistry.balance)
	enemy_synergies.assign(resolved.get("active", []))
	opponent_ready.emit(_make_opponent_snapshot())


## 战前对手快照：units_b + synergies_b。
func _make_opponent_snapshot() -> Dictionary:
	var units_b: Array[Dictionary] = []
	for u in enemy_board.all_units():
		units_b.append(u.to_snapshot())
	return {
		"units_b": units_b,
		"synergies_b": enemy_synergies.duplicate(true),
	}


## 敌方布阵（T22 两档 → A5 阶段 3 三档，裁决 S3-6）：
##   近战 range < 2 → 前排（逻辑 y = 0）；中程 2 ≤ range < 3 → 中排（y ∈ [1, rows-2]）；
##   远程 range ≥ 3 → 后排（y = rows - 1）。
## 落位规则（确定性、零随机、零 rng 消耗）：
##   (1) 取单位顺序：按 (range 降序, 原数组序)——同 range 保持 OpponentBuilder.build() 返回的数组序；
##      实现用「逐位取最大值 + 同值取原序最前」，不依赖 sort 的稳定性，也不依赖 Dictionary 迭代序。
##   (2) 落位：按上面的三档各归各档；本档占满就按「中排 → 后排 → 前排」溢出补位。
##   (3) 列序：每排从 x=0 起递增占位（保持「前排 y=0 从左到右」的既有习惯）；中排先铺 y=1 再铺 y=2。
##   (4) 落点恒在本方 rows × cols 内且互不重复；棋盘占满后不再落位（该单位留在场外）。
##   (5) 降级口径：rows ≤ 2 时中排不存在 → 中程回落后排（与阶段 3 前的两档口径一致）；rows == 1 时全落前排。
## range 取自单位自身数据（UnitInstance.get_stat("range")），与战斗层 _effective_reach / nearest_enemy
## 读的是同一来源：战斗 snapshot 的 "range" 字段即由它生成（星级成长倍率同步生效）。
##
## 阶段 4a（A1-3 / A1-7）：对手阵容改派生 rng —— derive(match_seed, "roster", player_id, round)。
## 同一对手在同一轮永远是同一队（A2 纯函数，无跨回合状态）。
##
## 阶段 4c：打野回合改走 NeutralBuilder —— 野怪队 = f(match_seed, round)（**键里不含 player_id**，
## 全场所有玩家打同一波）；棋盘人数上限放宽到 max(敌方阵容规模, 野怪只数)，保证野怪全部落位。
func _build_enemy_board() -> void:
	var b: Dictionary = DataRegistry.balance.get("board", {})
	var cap := unit_cap_for_round(round_num)
	var rows := int(b.get("rows", 4))
	var cols := int(b.get("cols", 7))
	var units: Array[UnitInstance] = []
	if is_neutral_match():
		cap = maxi(cap, NeutralBuilder.count_for(round_num))
		units = NeutralBuilder.build(round_num, RngDerive.for_neutral(match_seed, round_num))
	else:
		var owner_id := current_opponent_id if current_opponent_id >= 0 else PlayerPool.HUMAN_ID
		var roster_rng := RngDerive.for_roster(match_seed, owner_id, round_num)
		units = OpponentBuilder.build(round_num, cap, roster_rng)
	enemy_board = BoardModel.new(rows, cols, cap)
	var cells := _plan_enemy_cells(units, rows, cols)
	for i in units.size():
		var cell: Vector2i = cells[i]
		if not enemy_board.can_place(cell):
			continue
		enemy_board.place(units[i], cell)


## 为指定玩家生成一队（供另外 3 场静默模拟用）：返回已落位的 BoardModel。
## 阵容与 _build_enemy_board 同源（同一 derive 键 → 同一队），只是 owner_id 不同。
func build_roster_board(player_id: int) -> BoardModel:
	var b: Dictionary = DataRegistry.balance.get("board", {})
	var cap := unit_cap_for_round(round_num)
	var rows := int(b.get("rows", 4))
	var cols := int(b.get("cols", 7))
	var bm := BoardModel.new(rows, cols, cap)
	var roster_rng := RngDerive.for_roster(match_seed, player_id, round_num)
	var units := OpponentBuilder.build(round_num, cap, roster_rng)
	var cells := _plan_enemy_cells(units, rows, cols)
	for i in units.size():
		var cell: Vector2i = cells[i]
		if not bm.can_place(cell):
			continue
		bm.place(units[i], cell)
	return bm


## 打野回合的野怪队（供 AI 静默打野用）：与人类那一场同源（同一 derive 键 → 同一波）。
func build_neutral_board() -> BoardModel:
	var b: Dictionary = DataRegistry.balance.get("board", {})
	var cap := maxi(unit_cap_for_round(round_num), NeutralBuilder.count_for(round_num))
	var rows := int(b.get("rows", 4))
	var cols := int(b.get("cols", 7))
	var bm := BoardModel.new(rows, cols, cap)
	var units := NeutralBuilder.build(round_num, RngDerive.for_neutral(match_seed, round_num))
	var cells := _plan_enemy_cells(units, rows, cols)
	for i in units.size():
		var cell: Vector2i = cells[i]
		if not bm.can_place(cell):
			continue
		bm.place(units[i], cell)
	return bm


## 敌方落位计划（纯函数）：输入敌方单位数组，输出与之一一对应的目标逻辑格——
## 返回数组的第 i 项就是 units[i] 的落点（**与入参同序**，不按排序后的顺序返回）。
## Vector2i(-1,-1) = 棋盘已满、无可用落点（该单位不落位）。
## 不消耗随机数、不修改入参、不读全局状态 → 相同输入恒等输出。
func _plan_enemy_cells(units: Array, rows: int, cols: int) -> Array:
	var order: Array = []
	var used: Array = []
	for i in units.size():
		used.append(false)
	var picked := 0
	while picked < units.size():
		var best := -1
		for i in units.size():
			if bool(used[i]):
				continue
			if best == -1 or _unit_range(units[i]) > _unit_range(units[best]):
				best = i
		if best < 0:
			break
		used[best] = true
		order.append(best)
		picked += 1
	var out: Array = []
	for i in units.size():
		out.append(Vector2i(-1, -1))
	# 三档各自的游标：前排 y=0 / 中排 y∈[1, rows-2] / 后排 y=rows-1。
	# 中排按「先 y=1 再 y=2」逐行铺，每行从 x=0 起。
	var front_x := 0
	var back_x := 0
	var mid_row := 1
	var mid_col := 0
	var mid_last := rows - 2
	var has_mid := mid_last >= 1
	var has_back := rows >= 2
	var back_row := rows - 1
	for idx in order:
		var reach := _unit_range(units[idx])
		var cell := Vector2i(-1, -1)
		if reach >= 3.0:
			if has_back and back_x < cols:
				cell = Vector2i(back_x, back_row)
				back_x += 1
		elif reach >= 2.0 and has_mid:
			cell = Vector2i(mid_col, mid_row)
			mid_col += 1
			if mid_col >= cols:
				mid_col = 0
				mid_row += 1
		elif front_x < cols:
			cell = Vector2i(front_x, 0)
			front_x += 1
		# 溢出补位：本档已满 → 中排 → 后排 → 前排（保持零随机、落点互不重复）。
		if cell == Vector2i(-1, -1):
			if has_mid and mid_row <= mid_last:
				cell = Vector2i(mid_col, mid_row)
				mid_col += 1
				if mid_col >= cols:
					mid_col = 0
					mid_row += 1
			elif has_back and back_x < cols:
				cell = Vector2i(back_x, back_row)
				back_x += 1
			elif front_x < cols:
				cell = Vector2i(front_x, 0)
				front_x += 1
		out[idx] = cell
	return out


## 单位射程（与战斗层同源：UnitInstance.get_stat("range") → data.stats.range × 星级成长倍率）。
static func _unit_range(unit: Variant) -> float:
	if unit is Dictionary:
		var d: Dictionary = unit
		var stats: Dictionary = d.get("stats", {})
		return float(stats.get("range", 1.0))
	if unit is Object and unit.has_method("get_stat"):
		return float(unit.call("get_stat", "range"))
	return 1.0

func _make_snapshot() -> Dictionary:
	var units_a: Array[Dictionary] = []
	for u in board.all_units():
		units_a.append(u.to_snapshot())
	var units_b: Array[Dictionary] = []
	for u in enemy_board.all_units():
		units_b.append(u.to_snapshot())
	return {
		"version": 1,
		"round": round_num,
		"is_boss_round": is_boss_round(),
		# 阶段 4a：标记「这是人类玩家那一场」—— 另外 3 场静默模拟不带此键。
		# 测试 stub 用它区分「消耗模板序列的人类对局」与「AI 对局」（见 tests/smoke.gd G18StubSimulator）。
		"is_human_match": true,
		# 阶段 4c：人类这一场的对手是不是野怪（整回合 PVE，或 PvP 回合里奇数落单）。
		"is_neutral_match": is_neutral_match(),
		"board": {"rows": board.rows, "cols": board.cols},
		"units_a": units_a,
		"units_b": units_b,
		"synergies": active_synergies.duplicate(true),
		# T13a A1-4：敌方羁绊（我方 synergies 键名保持不变，避免破既有 snapshot 断言）。
		"synergies_b": enemy_synergies.duplicate(true),
		"element_mods": element_mods.duplicate(true),
		# T1b 战斗层效果接入用：羁绊 tag（中文阵营名）→ 五行元素映射（主会话预置，D6）
		"camp_elements": DataRegistry.synergies.get("element_synergy", {}).get("camp_elements", {}),
	}

func _settle(result: Dictionary) -> void:
	fsm.transition(MatchStateMachine.State.SETTLE)
	last_score = ScoreCalculator.round_score(
		last_battle_won,
		result.get("hp_remaining", []),
		board.all_units(),
		active_synergies,
		round_num >= total_rounds(),
		round_num
	)
	round_scores.append(last_score)
	total_score += int(last_score.get("total", 0))
	# T13b：战斗结果已定，按 R2 口径扣玩家血量（血尽即淘汰）。
	_apply_player_hp_loss(result)
	# 阶段 4c（裁决 S4-4）：打野掉落 —— 只金币（+ 可选经验），不含装备；只在打赢时发放。
	last_loot = _apply_neutral_loot()


## 打野掉落（阶段 4c · 裁决 S4-4）：只给金币（+ 可选经验），**不含装备**。
## 打野回合打赢才发；输了不给；非打野回合恒返回空字典且不动任何账本。
## 发放时点 = 战斗结算（_settle），早于 next_round 的收入结算 → 掉落金币计入当期利息基数。
## 返回 {gold, xp, granted}；非打野回合返回 {}。
func _apply_neutral_loot() -> Dictionary:
	if not is_neutral_match():
		return {}
	var loot := NeutralBuilder.loot_for(round_num)
	if not last_battle_won:
		return {"gold": 0, "xp": 0, "granted": false}
	var gold_gain := int(loot.get("gold", 0))
	var xp_gain := int(loot.get("xp", 0))
	if gold_gain > 0:
		_add_gold(gold_gain)
	if xp_gain > 0:
		player_xp += xp_gain
		player_level = player_level_for_xp(player_xp)
		board.set_max_units(player_unit_cap())
	return {"gold": gold_gain, "xp": xp_gain, "granted": true}

## --- 玩家血量与淘汰（T13b · R1/R2）---

## 玩家血量配置段（balance.player_hp）。
func _player_hp_config() -> Dictionary:
	return DataRegistry.balance.get("player_hp", {})

## 战斗结算后扣玩家血量（R2 口径）：
## 仅未获胜回合扣血（winner != 0，含平局）；赢回合扣 0。
## loss = max(min_loss, round_num × loss_base_per_round + Σ存活敌方(loss_per_enemy_alive + loss_per_enemy_star × star))
## Boss 回合整体 × boss_multiplier；血量下限 clamp 0，血尽即淘汰（eliminated）。
func _apply_player_hp_loss(result: Dictionary) -> void:
	last_hp_loss = 0
	if not last_battle_won:
		last_hp_loss = _player_hp_loss(result)
		player_hp = maxi(0, player_hp - last_hp_loss)
		if player_hp <= 0:
			eliminated = true
	player_hp_changed.emit(player_hp, last_hp_loss, round_num)

## 本回合玩家扣血量（R2 公式；min_loss 兜底在乘 boss_multiplier 之前）。
func _player_hp_loss(result: Dictionary) -> int:
	var cfg := _player_hp_config()
	var per_alive := int(cfg.get("loss_per_enemy_alive", 2))
	var per_star := int(cfg.get("loss_per_enemy_star", 1))
	var total := round_num * int(cfg.get("loss_base_per_round", 1))
	for star in _enemy_alive_stars(result):
		total += per_alive + per_star * star
	var loss := maxi(int(cfg.get("min_loss", 1)), total)
	if is_boss_round():
		loss = int(roundf(float(loss) * float(cfg.get("boss_multiplier", 1.0))))
	return loss

## 存活敌方棋子的星级列表（R2 的 Σ 项）。
## 终态表 result.units 的 side==1 行与 battle_started.snapshot.units_b 同序，
## 也即 enemy_board.all_units() 的 row-major 序；缺终态表时按「无存活敌方」处理。
func _enemy_alive_stars(result: Dictionary) -> Array[int]:
	var stars: Array[int] = []
	var enemies := enemy_board.all_units()
	var alive_flags: Array[bool] = []
	for row in result.get("units", []):
		var rd: Dictionary = row
		if int(rd.get("side", -1)) != 1:
			continue
		alive_flags.append(bool(rd.get("is_alive", false)))
	for i in mini(enemies.size(), alive_flags.size()):
		if alive_flags[i]:
			stars.append(int(enemies[i].star))
	return stars

## 终局玩家阵容（A9 图鉴收集记录数据源）：棋盘 row-major + 板凳序，固定遍历序。
## 只含我方单位（board / bench），不含 enemy_board；元素为 {id, star}。
## 同一角色出现多条（不同星级）时，SaveManager.update_character 取 max（星级 / 分数只增不减）。
## 纯读取，不消耗随机数、不改任何状态——不影响 replay_hash 与 5 seed 基线。
func _final_roster_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for u in board.all_units():
		out.append({"id": str(u.get_id()), "star": int(u.star)})
	for u in bench.units:
		out.append({"id": str(u.get_id()), "star": int(u.star)})
	return out


## 终局载荷（只增不改）：既有 9 键 + T28 的 characters 键语义与类型全不动；
## 阶段 4a 追加 players / other_matches；阶段 4b 追加 rank / placement / eliminated_players。
##
## 名次口径（裁决 S4-6）：玩家淘汰即结算 → 名次 = 当时存活人数 + 1；
## 跑满全部回合且未淘汰 → 视为存活到终局，名次按池内最终存活情况定。
func _match_finished_payload() -> Dictionary:
	return {
		"total": total_score,
		"rounds": round_scores.duplicate(true),
		"seed": match_seed,
		"final_win": last_battle_won,
		# T13b R5：只增不改——既有键 total / rounds / seed / final_win 语义与类型不变。
		"eliminated": eliminated,
		"player_hp": player_hp,
		"rounds_played": round_scores.size(),
		# 阶段 2（只增不改）：最终等级与玩家上场上限，供结算页展示。
		"player_level": player_level,
		"final_unit_cap": player_unit_cap(),
		# T28（只增不改）：终局玩家阵容，供 SaveManager 写 A9 图鉴收集记录。
		"characters": _final_roster_entries(),
		# 阶段 4a（只增不改）：八人池快照 + 本轮其他对局结果。
		"players": pool.players.duplicate(true),
		"other_matches": other_match_results.duplicate(true),
		# 阶段 4b（只增不改，裁决 S4-6）：名次 / 存活人数 / 已淘汰名单。
		"rank": _final_rank(),
		"placement": _final_rank(),
		"alive_count": pool.alive_count(),
		"eliminated_players": _eliminated_player_ids(),
	}


## 终局名次（裁决 S4-6）：
## - 玩家已淘汰 → pool.rank_of(0)（= 当时存活人数 + 1，由 PlayerPool 按出局回合推算）；
## - 玩家跑满回合未淘汰 → 1（视为本局存活到终局；八人局完整淘汰链由 4c/后续补全）。
func _final_rank() -> int:
	if pool.count() == 0:
		return 1
	if eliminated:
		var r := pool.rank_of(PlayerPool.HUMAN_ID)
		return r if r > 0 else pool.alive_count() + 1
	return 1


## 已淘汰玩家 id 列表（按 id 升序，固定顺序）。
func _eliminated_player_ids() -> Array[int]:
	var out: Array[int] = []
	for p in pool.players:
		var pd: Dictionary = p
		if not bool(pd.get("alive", true)):
			out.append(int(pd.get("id", 0)))
	return out


## 把人类玩家当前血量 / 淘汰状态同步进八人池（单一数据源）。
## 纯记账：不消耗随机数、不改棋盘 → 不影响 replay_hash 与 5 seed 基线。
## 必须在任何终局载荷（rank / alive_count / eliminated_players）之前调用。
func _sync_human_into_pool() -> void:
	if pool.count() == 0:
		return
	var me: Dictionary = pool.players[PlayerPool.HUMAN_ID]
	me["hp"] = player_hp
	if eliminated:
		me["alive"] = false
		me["eliminated_round"] = round_num


func next_round() -> void:
	if fsm.current != MatchStateMachine.State.SETTLE:
		return
	# T13b R4：淘汰复用 FINISHED 态（不新增状态机状态）；淘汰路径不发收入、不进下一回合、不发 round_started。
	if eliminated or round_num >= total_rounds():
		# 阶段 4b：终局前先把人类状态同步进池（单一数据源）——
		# 否则 rank_of(0) 仍认为人类存活 → 名次会回退成 alive_count()+1（8 人局误报第 9 名）。
		_sync_human_into_pool()
		fsm.transition(MatchStateMachine.State.FINISHED)
		match_finished.emit(_match_finished_payload())
		return
	# 阶段 4a（裁决 S4-9）：SETTLE → PAIRING —— 配对 + 另外 3 场静默模拟 + 淘汰判定。
	# 人类自己那一场已在 start_battle / _settle 里结算完。
	fsm.transition(MatchStateMachine.State.PAIRING)
	# 人类血量同步进池（单一数据源），再跑其他对局。
	_sync_human_into_pool()
	_simulate_other_matches()
	# 人类在 PAIRING 里被判定出局（自己那场已淘汰）→ 直接终局。
	if eliminated:
		fsm.transition(MatchStateMachine.State.FINISHED)
		match_finished.emit(_match_finished_payload())
		return
	var eco: Dictionary = DataRegistry.balance.get("economy", {})
	var base := int(eco.get("base_income_per_round", 5))
	var win_bonus := int(eco.get("win_bonus", 1)) if last_battle_won else 0
	var interest_enabled := bool(eco.get("interest_enabled", false))
	var interest_opt: Dictionary = eco.get("interest_optional", {})
	# 存款封顶（仅利息开启时生效）：上一回合结转超过 gold_cap 的部分在回合开始被没收，
	# 利息按没收后的余额计；被没收的数额记入 last_income.gold_trim（金币账本需扣这一项）。
	var gold_trim := 0
	if interest_enabled:
		var gold_cap := int(interest_opt.get("gold_cap", 0))
		if gold_cap > 0 and gold > gold_cap:
			gold_trim = gold - gold_cap
			gold = gold_cap
	var interest := interest_for(gold)
	# 连胜 / 连败奖励：按本回合结束时的连段数取档（胜与负分别累计，一方归零）。
	var streak_type := "none"
	var streak_count := 0
	var streak_bonus := 0
	var streak_cfg: Dictionary = eco.get("streak", {})
	if bool(streak_cfg.get("enabled", false)):
		if last_battle_won and bool(streak_cfg.get("apply_to_win", true)):
			streak_type = "win"
			streak_count = win_streak
		elif (not last_battle_won) and bool(streak_cfg.get("apply_to_loss", true)):
			streak_type = "loss"
			streak_count = loss_streak
		streak_bonus = streak_bonus_for(streak_count)
	last_income = {
		"base": base,
		"win_bonus": win_bonus,
		"interest": interest,
		"streak_bonus": streak_bonus,
		"streak_type": streak_type,
		"streak_count": streak_count,
		"gold_trim": gold_trim,
	}
	_add_gold(base + win_bonus + interest + streak_bonus)
	round_num += 1
	# 阶段 2：回合结束结算点发自然 XP → 重算等级 → 刷新玩家棋盘上限（等级派生）。
	grant_round_xp()
	board.set_max_units(player_unit_cap())
	fsm.transition(MatchStateMachine.State.SHOP)
	# 锁店：lock_enabled 关闭时锁店整体失效（商店照常刷新）；开启且已锁 → 保留本回合商店。
	if not (shop_lock_enabled() and shop_locked):
		refresh_shop(true)
	_prepare_opponent()
	round_started.emit(round_num)
