class_name MatchController
extends RefCounted
## 单局流程编排：回合推进、经济、商店、布阵校验、战斗发起、结算得分。
## 占位框架：字段与流程入口已立住，具体规则按 GDD 4.5/4.7/5.4 逐步实现。

signal round_advanced(round_num: int)
signal gold_changed(gold: int)
signal shop_refreshed(offers: Array)
signal battle_finished(result: Dictionary)
signal score_settled(score: int)

var fsm := MatchStateMachine.new()
var board := BoardModel.new()
var bench := BenchModel.new()
var round_num: int = 1
var gold: int = 5
var shop_offers: Array[Dictionary] = []
var shop_locked: bool = false
var active_synergies: Array[Dictionary] = []
var combat: CombatSimulator = null      # 战斗模拟实例（M1 接入逐 tick 推进）
var enemy_board := BoardModel.new()     # 敌方预设阵容（MVP 为固定规则 AI）

func _init() -> void:
	var eco: Dictionary = DataRegistry.balance.get("economy", {})
	gold = int(eco.get("start_gold", 5))
	var b: Dictionary = DataRegistry.balance.get("board", {})
	board = BoardModel.new(int(b.get("rows", 2)), int(b.get("cols", 5)), int(b.get("max_units_start", 3)))
	bench = BenchModel.new(int(b.get("bench_slots", 6)))

func start_match() -> void:
	fsm.reset()
	round_num = 1
	refresh_shop(true)
	# TODO: 初始化关卡/敌方阵容配置（MVP 为预设阵容）

func refresh_shop(free: bool = false) -> void:
	if not free:
		var cost := int(DataRegistry.balance.get("economy", {}).get("refresh_cost", 2))
		if gold < cost:
			return
		gold -= cost
		gold_changed.emit(gold)
	shop_offers = _roll_offers()
	shop_refreshed.emit(shop_offers)

func _roll_offers() -> Array[Dictionary]:
	# 占位：按 stage 概率抽费用档，再在该费用棋子中随机（GDD 5.3）
	var offers: Array[Dictionary] = []
	var pool := DataRegistry.characters
	if pool.is_empty():
		return offers
	var slots := int(DataRegistry.balance.get("shop", {}).get("slots", 5))
	for i in slots:
		offers.append(pool[randi() % pool.size()])
	return offers

func buy_offer(index: int) -> bool:
	if index < 0 or index >= shop_offers.size():
		return false
	var offer: Dictionary = shop_offers[index]
	var cost := int(offer.get("cost", 1))
	if gold < cost or bench.is_full():
		return false
	gold -= cost
	bench.add(UnitInstance.from_data(offer))
	shop_offers.remove_at(index)
	gold_changed.emit(gold)
	shop_refreshed.emit(shop_offers)
	return true

func start_battle() -> void:
	if not fsm.transition(MatchStateMachine.State.BATTLE):
		return
	active_synergies = SynergyResolver.resolve(board, DataRegistry.synergies)
	# TODO: 组装敌方阵容 → CombatSimulator 跑战斗 → 收 battle_finished → 结算
	var result := { "win": false, "placeholder": true }
	battle_finished.emit(result)
	_settle(result)

func _settle(result: Dictionary) -> void:
	fsm.transition(MatchStateMachine.State.SETTLE)
	# TODO: 按 balance.score_weights 计算得分（剩余血量/回合效率/羁绊档位/平均星级）
	var score := int(DataRegistry.balance.get("score_weights", {}).get("fail_floor_score", 10))
	score_settled.emit(score)

func next_round() -> void:
	round_num += 1
	var income := int(DataRegistry.balance.get("economy", {}).get("base_income_per_round", 5))
	gold += income
	gold_changed.emit(gold)
	fsm.transition(MatchStateMachine.State.SHOP)
	if not shop_locked:
		refresh_shop(true)
	round_advanced.emit(round_num)
