class_name ShopModel
extends RefCounted
## 商店抽卡：先按回合进度档（P1–P5）抽费用档，再在该费用棋子中均匀随机（R02 §5.2）。
## 卡池：委托 CardPool（core/entities/card_pool.gd）。balance.card_pool.mode 决定口径——
##   "unlimited" 不限；"soft_cap" 单局持有软上限（旧口径，保留兼容）；"shared" 共享卡池
##   （每个角色一份总配额，买走即扣减、卖出回池；阶段 1 单玩家版，阶段 4 多玩家共用同一池对象）。
## 随机仅走注入的 seeded RandomNumberGenerator，候选列表按 DataRegistry 排序数组遍历。

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var pool: CardPool = CardPool.new()   # 共享卡池（阶段 4：8 个玩家共用同一实例）
## 本持有者已满星（3★）的角色 id 集合：满星角色不再进入商店候选。
## 由 MatchController 在每次刷新前写入（只读消费，不参与随机）。
var excluded_ids: Array[String] = []

func reset_pool() -> void:
	pool.reset()

## 回合所属的进度档概率表（odds 下标 0/1/2 = 1/2/3 费）。
static func odds_for_round(round_num: int) -> Array:
	var stages: Array = DataRegistry.balance.get("shop", {}).get("odds_by_progress", [])
	for stage in stages:
		var rounds: Array = stage.get("rounds", [1, 2])
		if round_num >= int(rounds[0]) and round_num <= int(rounds[1]):
			return stage.get("odds", [100, 0, 0])
	return [100, 0, 0]

static func pick_cost(odds: Array, p_rng: RandomNumberGenerator) -> int:
	var roll := p_rng.randf() * 100.0
	var acc := 0.0
	for i in odds.size():
		acc += float(odds[i])
		if roll < acc:
			return i + 1
	return 1

func is_exhausted(id: String) -> bool:
	return pool.is_exhausted(id)

## 买走即从池中扣减（共享卡池口径）。
func record_purchase(id: String) -> void:
	pool.take(CardPool.DEFAULT_HOLDER, id, 1)

## 出售回池：1★=1 张、2★=3 张、3★=9 张（invested_cards）。
func record_sell(id: String, cards: int) -> void:
	pool.return_cards(CardPool.DEFAULT_HOLDER, id, cards)

func _candidates(cost: int) -> Array:
	var result: Array = []
	for char_data in DataRegistry.characters:
		if int(char_data.get("cost", 1)) != cost:
			continue
		if is_exhausted(str(char_data.get("id", ""))):
			continue
		# 已满星（3★）的角色不再出现在卡池（主人 2026-12-06 诉求 2）。
		if excluded_ids.has(str(char_data.get("id", ""))):
			continue
		result.append(char_data)
	return result

func roll_offers(round_num: int) -> Array[Dictionary]:
	var offers: Array[Dictionary] = []
	var slots := int(DataRegistry.balance.get("shop", {}).get("slots", 5))
	var odds: Array = odds_for_round(round_num)
	for i in slots:
		var candidates: Array = _candidates(pick_cost(odds, rng))
		if candidates.is_empty():
			# 软上限下该费用档整体耗尽：降级到任意有剩余的费用档
			for cost in [1, 2, 3]:
				candidates = _candidates(cost)
				if not candidates.is_empty():
					break
		if candidates.is_empty():
			continue
		offers.append(candidates[rng.randi() % candidates.size()])
	return offers
