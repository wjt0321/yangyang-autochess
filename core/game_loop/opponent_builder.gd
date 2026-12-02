class_name OpponentBuilder
extends RefCounted
## 脚本兜底对手（R02 §5.8：无历史快照时的兜底队）。
## 占位强度曲线：数量=当回合上场 cap；费用按当回合 P 档抽取；R1–R9 全 1★，Boss 回合全 2★。
## 数值待对局验证后按调参回路微调；异步历史快照对手在平台层接入后替换。

static func build(round_num: int, unit_cap: int, rng: RandomNumberGenerator) -> Array[UnitInstance]:
	var result: Array[UnitInstance] = []
	var pool: Array = DataRegistry.characters
	if pool.is_empty():
		return result
	var boss_round := int(DataRegistry.balance.get("match_structure", {}).get("boss_round", 10))
	var star := 2 if round_num >= boss_round else 1
	var odds: Array = ShopModel.odds_for_round(round_num)
	for i in unit_cap:
		var cost := ShopModel.pick_cost(odds, rng)
		var candidates: Array = []
		for char_data in pool:
			if int(char_data.get("cost", 1)) == cost:
				candidates.append(char_data)
		if candidates.is_empty():
			candidates = pool.duplicate()
		var u := UnitInstance.from_data(candidates[rng.randi() % candidates.size()], star)
		u.owner_side = 1
		result.append(u)
	return result
