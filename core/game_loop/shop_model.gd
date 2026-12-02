class_name ShopModel
extends RefCounted
## 商店抽卡：先按回合进度档（P1–P5）抽费用档，再在该费用棋子中均匀随机（R02 §5.2）。
## 卡池：默认 unlimited；card_pool.mode="soft_cap" 时启用单局购买计数软上限，出售回池（R02 §5.3）。
## 随机仅走注入的 seeded RandomNumberGenerator，候选列表按 DataRegistry 排序数组遍历。

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var pool_counts: Dictionary = {}   # character_id -> 已购入未出售的卡张数

func reset_pool() -> void:
	pool_counts.clear()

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
	var pool_cfg: Dictionary = DataRegistry.balance.get("card_pool", {})
	if str(pool_cfg.get("mode", "unlimited")) != "soft_cap":
		return false
	var char_data: Dictionary = DataRegistry.get_character(id)
	var cost := int(char_data.get("cost", 1))
	var caps: Dictionary = pool_cfg.get("soft_cap_optional", {})
	var cap := int(caps.get("cost%d" % cost, 0))
	return cap > 0 and int(pool_counts.get(id, 0)) >= cap

func record_purchase(id: String) -> void:
	pool_counts[id] = int(pool_counts.get(id, 0)) + 1

## 出售回池：1★=1 张、2★=3 张、3★=9 张（invested_cards）。
func record_sell(id: String, cards: int) -> void:
	pool_counts[id] = maxi(0, int(pool_counts.get(id, 0)) - cards)

func _candidates(cost: int) -> Array:
	var result: Array = []
	for char_data in DataRegistry.characters:
		if int(char_data.get("cost", 1)) != cost:
			continue
		if is_exhausted(str(char_data.get("id", ""))):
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
