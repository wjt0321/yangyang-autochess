class_name CardPool
extends RefCounted
## 共享卡池（阶段 1 单玩家版；阶段 4 接 8 人局时同一池对象被 8 个玩家共用）。
##
## 语义（balance.card_pool.mode = "shared"）：
##   每个角色在池中有一份「总配额」（按费用档取值）。买走即从池中扣减，卖出回池。
##   阶段 1 只有 1 个持有者（玩家本人），故「池中剩余 = 总配额 − 玩家持有」。
##
## 多玩家预留（阶段 4）：
##   taken 是**全局**已取走张数（所有持有者合计）；holdings 记录每个持有者名下的持卡。
##   玩家出局时把该持有者的持卡整体 return 即「洗回池」（wash back），无需改数据结构。
##
## 确定性：配额与持有数全部走显式键查询，候选遍历沿用 DataRegistry.characters 的数组序，
## 不依赖 Dictionary 迭代序 → 同 seed + 同动作序列 → 同池状态。

const DEFAULT_HOLDER := "player"

var taken: Dictionary = {}        # character_id -> 全局已取走张数
var holdings: Dictionary = {}     # holder_id -> {character_id: 张数}


func reset() -> void:
	taken.clear()
	holdings.clear()


## 池中某角色的总配额（balance.card_pool 按费用档取值）；0 = 不限。
func total_for(char_id: String) -> int:
	var pool_cfg: Dictionary = DataRegistry.balance.get("card_pool", {})
	var caps: Dictionary = {}
	match str(pool_cfg.get("mode", "unlimited")):
		"shared":
			caps = pool_cfg.get("shared", {})
		"soft_cap":
			caps = pool_cfg.get("soft_cap_optional", {})
		_:
			return 0
	if caps.is_empty():
		return 0
	var char_data: Dictionary = DataRegistry.get_character(char_id)
	var cost := int(char_data.get("cost", 1))
	return int(caps.get("cost%d" % cost, 0))


## 全局已取走张数（所有持有者合计）。
func taken_count(char_id: String) -> int:
	return int(taken.get(char_id, 0))


## 某持有者名下持有的张数。
func holding_count(holder_id: String, char_id: String) -> int:
	var h: Dictionary = holdings.get(holder_id, {})
	return int(h.get(char_id, 0))


## 池中该角色是否已耗尽（总配额被取满）。
func is_exhausted(char_id: String) -> bool:
	var total := total_for(char_id)
	if total <= 0:
		return false
	return taken_count(char_id) >= total


## 买走：从池中扣减，并记到持有者名下。
func take(holder_id: String, char_id: String, cards: int = 1) -> void:
	if cards <= 0:
		return
	taken[char_id] = taken_count(char_id) + cards
	var h: Dictionary = holdings.get(holder_id, {})
	h[char_id] = int(h.get(char_id, 0)) + cards
	holdings[holder_id] = h


## 卖出回池：全局已取走张数与持有者名下同时扣回（阶段 4 洗回池走同一条路径）。
func return_cards(holder_id: String, char_id: String, cards: int) -> void:
	if cards <= 0:
		return
	taken[char_id] = taken_count(char_id) - mini(cards, taken_count(char_id))
	var h: Dictionary = holdings.get(holder_id, {})
	var rest := maxi(0, int(h.get(char_id, 0)) - cards)
	if rest > 0:
		h[char_id] = rest
	else:
		h.erase(char_id)
	holdings[holder_id] = h
