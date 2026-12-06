class_name OpponentBuilder
extends RefCounted
## 脚本兜底对手（R02 §5.8：无历史快照时的兜底队）。
## 成长配置面（T13c-1）：星级权重 / 费用档权重 / 敌方属性乘数 / Boss 覆盖全部读 balance.opponent，
## 本文件不硬编码任何成长数值；默认配置逐位复现改动前的行为（R1–R9 全 1★、R10 全 2★、
## 费用档沿用玩家商店当回合概率、属性乘数 1.0）。数值标定归 T11。
## 随机仅走注入的 seeded RandomNumberGenerator：权重表只有一项权重 > 0 时为确定性取值、不消耗随机数，
## 这是「默认配置下 rng 调用次数与顺序与改动前逐次一致」的保证。
## 异步历史快照对手在平台层接入后替换。

## 配置缺失时的中性星级（无成长 = 1★）；其余成长数值全部来自 balance.opponent。
const NEUTRAL_STAR := 1

static func build(round_num: int, unit_cap: int, rng: RandomNumberGenerator) -> Array[UnitInstance]:
	var result: Array[UnitInstance] = []
	var pool: Array = DataRegistry.characters
	if pool.is_empty():
		return result
	var cfg := _round_config(round_num)
	var shop_odds: Array = ShopModel.odds_for_round(round_num)
	for i in unit_cap:
		var star := _pick_star(cfg, rng)
		var cost := _pick_cost(cfg, shop_odds, rng)
		var candidates: Array = []
		for char_data in pool:
			if int(char_data.get("cost", 1)) == cost:
				candidates.append(char_data)
		if candidates.is_empty():
			candidates = pool.duplicate()
		var picked: Dictionary = candidates[rng.randi() % candidates.size()]
		var u := UnitInstance.from_data(_scaled_data(picked, cfg), star)
		u.owner_side = 1
		result.append(u)
	return result

## 当回合生效的对手成长配置：Boss 覆盖优先 → 进度档（P1–P5）→ 兜底中性配置。
##
## Boss 口径（阶段 4c · A3-6 统一）：与 `MatchController.is_boss_round()` 一致用**严格等号**。
## 改前是 `round_num >= boss_round` —— 只要 `total_rounds` 拉到 20 而 `opponent.boss.round`
## 仍是 10，第 11 回合起会把普通回合全当 Boss。三处配置（total_rounds / boss_round /
## opponent.boss.round）今天恰好都填 10，是**配置巧合、不是代码保证**。
static func _round_config(round_num: int) -> Dictionary:
	var opp: Dictionary = DataRegistry.balance.get("opponent", {})
	var boss: Dictionary = opp.get("boss", {})
	var boss_round := int(boss.get("round", int(DataRegistry.balance.get("match_structure", {}).get("boss_round", 10))))
	if round_num == boss_round:
		return _normalize(boss)
	for stage in opp.get("stages_by_progress", []):
		var st: Dictionary = stage
		var rounds: Array = st.get("rounds", [])
		if rounds.size() < 2:
			continue
		if round_num >= int(rounds[0]) and round_num <= int(rounds[1]):
			return _normalize(st)
	return _normalize({})

## 归一化配置段：缺字段时取中性值（星级权重空 → 中性 1★、费用沿用商店概率、属性乘数 1.0）。
static func _normalize(cfg: Dictionary) -> Dictionary:
	return {
		"star_weights": cfg.get("star_weights", {}),
		"cost_odds": cfg.get("cost_odds", null),
		"hp_mult": float(cfg.get("hp_mult", 1.0)),
		"atk_mult": float(cfg.get("atk_mult", 1.0)),
	}

## 星级：按权重表抽（权重表只有一项非零 → 确定性取值，不消耗随机数）。
static func _pick_star(cfg: Dictionary, rng: RandomNumberGenerator) -> int:
	return _pick_weighted(cfg.get("star_weights", {}), rng, NEUTRAL_STAR)

## 权重表 {星级: 权重}：只有一项权重 > 0 时确定性取值（不消耗随机数 → 默认配置 rng 序列与改动前一致）；
## 否则按累计权重抽，键按数值升序遍历（顺序固定，不依赖 Dictionary 迭代序 → 可复现）。
static func _pick_weighted(weights: Dictionary, rng: RandomNumberGenerator, fallback: int) -> int:
	var keys := _positive_weight_keys(weights)
	if keys.is_empty():
		return fallback
	if keys.size() == 1:
		return int(keys[0])
	var total := 0.0
	for k in keys:
		total += float(weights[k])
	var roll := rng.randf() * total
	var acc := 0.0
	for k in keys:
		acc += float(weights[k])
		if roll < acc:
			return int(k)
	return int(keys[keys.size() - 1])

## 取权重 > 0 的键，按键的数值升序（固定顺序）。
static func _positive_weight_keys(weights: Dictionary) -> Array:
	var pairs: Array = []
	for k in weights.keys():
		if float(weights[k]) <= 0.0:
			continue
		pairs.append([int(str(k)), k])
	pairs.sort_custom(func(a, b): return int(a[0]) < int(b[0]))
	var out: Array = []
	for p in pairs:
		out.append(p[1])
	return out

## 费用档：cost_odds 为 null → 沿用玩家商店当回合概率（与改动前完全相同的取法与随机数消耗）；
## 否则按权重抽 1/2/3 费（只有一项权重 > 0 时确定性取值，不消耗随机数）。
static func _pick_cost(cfg: Dictionary, shop_odds: Array, rng: RandomNumberGenerator) -> int:
	var odds: Variant = cfg.get("cost_odds", null)
	if odds == null:
		return ShopModel.pick_cost(shop_odds, rng)
	var arr: Array = odds
	var idxs: Array = []
	var total := 0.0
	for i in arr.size():
		var w := float(arr[i])
		if w <= 0.0:
			continue
		total += w
		idxs.append(i)
	if idxs.is_empty():
		return 1
	if idxs.size() == 1:
		return int(idxs[0]) + 1
	var roll := rng.randf() * total
	var acc := 0.0
	for i in idxs:
		acc += float(arr[i])
		if roll < acc:
			return int(i) + 1
	return int(idxs[idxs.size() - 1]) + 1

## 敌方属性乘数：hp_mult / atk_mult 作用于基础 stats（星级成长倍率由 UnitInstance.get_stat 再叠）。
## 两个乘数均为 1.0 时严格 no-op——直接沿用 DataRegistry 里的原对象，不复制、不改写，
## 不引入任何浮点运算差异（默认配置逐位等价的前提之一）。
static func _scaled_data(char_data: Dictionary, cfg: Dictionary) -> Dictionary:
	var hp_mult := float(cfg.get("hp_mult", 1.0))
	var atk_mult := float(cfg.get("atk_mult", 1.0))
	if hp_mult == 1.0 and atk_mult == 1.0:
		return char_data
	var out := char_data.duplicate(true)
	var stats: Dictionary = out.get("stats", {})
	if hp_mult != 1.0:
		stats["hp"] = float(stats.get("hp", 0.0)) * hp_mult
	if atk_mult != 1.0:
		stats["atk"] = float(stats.get("atk", 0.0)) * atk_mult
	out["stats"] = stats
	return out
