class_name MatchController
extends RefCounted
## 单局流程编排：10 回合状态机（准备 SHOP⇄PREP → 战斗 → 结算 → 下一回合 / 终局）、
## 经济（基础 5 + 胜 1 + 可选利息）、商店、三合一升星、布阵校验、战斗发起、分数结算。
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
var shop_locked: bool = false
var active_synergies: Array[Dictionary] = []
var enemy_synergies: Array[Dictionary] = []   # T13a A1-4：敌方也有自己的羁绊表
var element_mods: Dictionary = {}     # T3 五行修正，随 snapshot 传给战斗层
var last_result: Dictionary = {}
var last_income: Dictionary = {}      # {base, win_bonus, interest}
var last_score: Dictionary = {}       # 当回合分数分解（ScoreCalculator）
var round_scores: Array[Dictionary] = []
var total_score: int = 0
var last_battle_won: bool = false

func _init() -> void:
	var eco: Dictionary = DataRegistry.balance.get("economy", {})
	gold = int(eco.get("start_gold", 5))
	var b: Dictionary = DataRegistry.balance.get("board", {})
	var rows := int(b.get("rows", 2))
	var cols := int(b.get("cols", 5))
	var cap := int(b.get("max_units_start", 3))
	board = BoardModel.new(rows, cols, cap)
	enemy_board = BoardModel.new(rows, cols, cap)
	bench = BenchModel.new(int(b.get("bench_slots", 6)))
	shop = ShopModel.new()

func start_match(seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	match_seed = int(rng.seed)
	shop.rng = rng
	shop.reset_pool()
	fsm.reset()
	round_num = 1
	gold = int(DataRegistry.balance.get("economy", {}).get("start_gold", 5))
	var b: Dictionary = DataRegistry.balance.get("board", {})
	board = BoardModel.new(int(b.get("rows", 2)), int(b.get("cols", 5)), unit_cap_for_round(1))
	enemy_board = BoardModel.new(int(b.get("rows", 2)), int(b.get("cols", 5)), unit_cap_for_round(1))
	bench = BenchModel.new(int(b.get("bench_slots", 6)))
	shop_offers.clear()
	shop_locked = false
	active_synergies.clear()
	element_mods.clear()
	round_scores.clear()
	last_result = {}
	last_income = {}
	last_score = {}
	total_score = 0
	last_battle_won = false
	refresh_shop(true)
	_prepare_opponent()
	round_started.emit(round_num)

func total_rounds() -> int:
	return int(DataRegistry.balance.get("match_structure", {}).get("total_rounds", 10))

func is_boss_round() -> bool:
	return round_num == int(DataRegistry.balance.get("match_structure", {}).get("boss_round", 10))

func unit_cap_for_round(r: int) -> int:
	var caps: Array = DataRegistry.balance.get("match_structure", {}).get("unit_cap_by_round", [3, 3, 4, 4, 4, 5, 5, 5, 5, 5])
	return int(caps[clampi(r - 1, 0, caps.size() - 1)])

func _in_preparation() -> bool:
	return fsm.current == MatchStateMachine.State.SHOP or fsm.current == MatchStateMachine.State.PREP

func enter_prep() -> bool:
	return fsm.transition(MatchStateMachine.State.PREP)

func back_to_shop() -> bool:
	return fsm.transition(MatchStateMachine.State.SHOP)

func _add_gold(delta: int) -> void:
	gold += delta

# --- 商店与经济 ---

func refresh_shop(free: bool = false) -> void:
	if not _in_preparation():
		return
	if not free:
		var cost := int(DataRegistry.balance.get("economy", {}).get("refresh_cost", 2))
		if gold < cost:
			return
		_add_gold(-cost)
	shop_offers = shop.roll_offers(round_num)
	shop_refreshed.emit(shop_offers)

func buy_offer(index: int) -> bool:
	if not _in_preparation():
		return false
	if index < 0 or index >= shop_offers.size():
		return false
	var offer: Dictionary = shop_offers[index]
	var id := str(offer.get("id", ""))
	var cost := int(offer.get("cost", 1))
	if gold < cost:
		return false
	var unit := UnitInstance.from_data(offer)
	if bench.is_full():
		# 满员仅当新卡能立即参与三合一才允许购买（合成后净减 2 格）
		if _collect_units(id, unit.star).size() < 2:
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
	var battle_seed := int(rng.randi())
	var result := _simulate(snapshot, battle_seed)
	result["round"] = round_num
	result["is_boss_round"] = is_boss_round()
	result["seed"] = battle_seed
	last_battle_won = int(result.get("winner", 1)) == 0
	result["win"] = last_battle_won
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
func _prepare_opponent() -> void:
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


func _build_enemy_board() -> void:
	var b: Dictionary = DataRegistry.balance.get("board", {})
	var cap := unit_cap_for_round(round_num)
	enemy_board = BoardModel.new(int(b.get("rows", 2)), int(b.get("cols", 5)), cap)
	var units := OpponentBuilder.build(round_num, cap, rng)
	for i in units.size():
		var cell := Vector2i(i % enemy_board.cols, i / enemy_board.cols)  # 前排 y=0 从左到右，再后排
		enemy_board.place(units[i], cell)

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

func next_round() -> void:
	if fsm.current != MatchStateMachine.State.SETTLE:
		return
	if round_num >= total_rounds():
		fsm.transition(MatchStateMachine.State.FINISHED)
		match_finished.emit({
			"total": total_score,
			"rounds": round_scores.duplicate(true),
			"seed": match_seed,
			"final_win": last_battle_won,
		})
		return
	var eco: Dictionary = DataRegistry.balance.get("economy", {})
	var base := int(eco.get("base_income_per_round", 5))
	var win_bonus := int(eco.get("win_bonus", 1)) if last_battle_won else 0
	var interest := 0
	var interest_enabled := bool(eco.get("interest_enabled", false))
	if interest_enabled:
		var opt: Dictionary = eco.get("interest_optional", {})
		var per_gold := int(opt.get("per_gold", 10))
		if per_gold > 0:
			interest = mini(gold / per_gold, int(opt.get("cap", 3)))
	last_income = {"base": base, "win_bonus": win_bonus, "interest": interest}
	_add_gold(base + win_bonus + interest)
	if interest_enabled:
		# 金币上限 30 仅在利息开启时生效（R02 §5.5）
		gold = mini(gold, int(eco.get("interest_optional", {}).get("gold_cap", 30)))
	round_num += 1
	board.set_max_units(unit_cap_for_round(round_num))
	fsm.transition(MatchStateMachine.State.SHOP)
	if not shop_locked:
		refresh_shop(true)
	_prepare_opponent()
	round_started.emit(round_num)
