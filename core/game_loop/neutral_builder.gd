class_name NeutralBuilder
extends RefCounted
## 打野（PvE）野怪队生成器 —— 阶段 4c（裁决 S4-4 / 提案「叉 D」）。
##
## 与 OpponentBuilder 的边界（**刻意不复用**）：
##   - OpponentBuilder 读 `balance.opponent` 的 P1–P5 **进度档** + Boss 覆盖，
##     描述的是「八人对手随回合成长」这条曲线；
##   - NeutralBuilder 读 `balance.neutral.waves` 的**独立波次表**，按回合匹配，
##     野怪强度由波次自己描述，**不读 `balance.opponent`、不套进度档语义**。
##     理由：打野回合与玩家对手回合是两种不同性质的回合，强度曲线不该共用一张表；
##     进度档是「对手越来越强」，野怪波次则可能第 1 回合弱、第 10 回合（与 Boss 并存）强，
##     中间甚至可以缺席。
##
## 角色来源：波次可给 `ids`（角色 id 白名单，优先，用于后续接入真正的野怪角色数据）；
## 未给则从 `DataRegistry.characters` 全池按 `cost_odds` 抽（与玩家对手同源的角色数据，
## 只是强度由波次乘数决定）。**本文件不新建任何角色数据**（角色补充归 B 档）。
##
## 确定性：随机仅走注入的 seeded RandomNumberGenerator（由 RngDerive.for_neutral 派生）；
## 权重表只有一项权重 > 0 时为确定性取值、**不消耗随机数**（与 OpponentBuilder 同一约定）。
## 同一 match_seed + 同一回合 → 恒等野怪队（全场所有玩家打同一波，符合 Dota Auto Chess 口径）。

## 配置缺失时的中性星级（无成长 = 1★）。
const NEUTRAL_STAR := 1


## 野怪配置段（balance.neutral）。
static func config() -> Dictionary:
	return DataRegistry.balance.get("neutral", {})


## 打野是否启用（balance.neutral.enabled）。关闭时 is_pve_round() 恒 false，行为回到阶段 4b。
static func enabled() -> bool:
	return bool(config().get("enabled", false))


## 匹配 round_num 的波次：waves 按 rounds 匹配（单值或 [起, 止] 闭区间）；
## 无匹配回退 `fallback`；再无则回退空字典（由 _normalize 补中性值）。
static func wave_for(round_num: int) -> Dictionary:
	var cfg := config()
	for w in cfg.get("waves", []):
		var wd: Dictionary = w
		if _wave_matches(wd, round_num):
			return wd
	var fb: Variant = cfg.get("fallback", null)
	if fb is Dictionary:
		return fb
	return {}


static func _wave_matches(w: Dictionary, round_num: int) -> bool:
	var rounds: Array = w.get("rounds", [])
	# JSON 数字读进来是 float，**不能**用 `rounds.has(round_num)`（int 与 float 的 has 判定不成立，
	# 实测会导致整张波次表匹配不上、全部回退 fallback）。逐项 int() 后比较。
	for raw in rounds:
		if int(raw) == round_num:
			return true
	if rounds.size() == 2 and round_num >= int(rounds[0]) and round_num <= int(rounds[1]):
		return true
	return false


## 本回合野怪只数（0 = 空波次，本回合打野但场上无野怪）。
static func count_for(round_num: int) -> int:
	return maxi(0, int(wave_for(round_num).get("count", 1)))


## 本回合掉落（只金币 + 可选经验；**不含装备**，裁决 S4-4）。
## 波次自带 `loot` 优先，否则取 `neutral.loot_default`。
## 返回 {gold:int, xp:int} —— 只在**打赢**时发放（由 MatchController 决定给不给）。
static func loot_for(round_num: int) -> Dictionary:
	var w := wave_for(round_num)
	var loot: Variant = w.get("loot", null)
	if not (loot is Dictionary):
		loot = config().get("loot_default", {})
	var ld: Dictionary = loot if loot is Dictionary else {}
	return {
		"gold": maxi(0, int(ld.get("gold", 0))),
		"xp": maxi(0, int(ld.get("xp", 0))),
	}


## 生成野怪队（已按波次缩放属性，未落位；落位由调用方走 _plan_enemy_cells）。
static func build(round_num: int, rng: RandomNumberGenerator) -> Array[UnitInstance]:
	var result: Array[UnitInstance] = []
	var wave := _normalize(wave_for(round_num))
	var count := int(wave.get("count", 1))
	var pool: Array = _candidate_pool(wave)
	if pool.is_empty() or count <= 0:
		return result
	var shop_odds: Array = ShopModel.odds_for_round(round_num)
	for i in count:
		var star := _pick_star(wave, rng)
		var picked: Dictionary = _pick_unit(wave, pool, shop_odds, rng)
		var u := UnitInstance.from_data(_scaled_data(picked, wave), star)
		u.owner_side = 1
		result.append(u)
	return result


## 归一化波次配置：缺字段时取中性值（星级权重空 → 1★、费用沿用商店概率、属性乘数 1.0）。
static func _normalize(w: Dictionary) -> Dictionary:
	return {
		"count": int(w.get("count", 1)),
		"star_weights": w.get("star_weights", {}),
		"cost_odds": w.get("cost_odds", null),
		"hp_mult": float(w.get("hp_mult", 1.0)),
		"atk_mult": float(w.get("atk_mult", 1.0)),
		"ids": w.get("ids", []),
	}


## 候选角色池：波次给了 `ids` 白名单 → 只取这些角色（按 DataRegistry.characters 数组序，固定顺序）；
## 白名单里一个都不存在于数据里 → 回退全池（避免配置写错导致空波次）。
static func _candidate_pool(wave: Dictionary) -> Array:
	var all_chars: Array = DataRegistry.characters
	var ids: Array = wave.get("ids", [])
	if ids.is_empty():
		return all_chars
	var wanted := {}
	for raw_id in ids:
		wanted[str(raw_id)] = true
	var out: Array = []
	for char_data in all_chars:
		var cd: Dictionary = char_data
		if wanted.has(str(cd.get("id", ""))):
			out.append(cd)
	return out if not out.is_empty() else all_chars


## 取一只角色：
##   - 白名单模式（ids 非空）：直接在候选池里按数组序随机取（不抽费用档）；
##   - 否则：先按 cost_odds 抽费用档（同费用档无候选时回退全池），再在档内随机取。
## 两条路径都固定消耗 1 次 rng.randi()，同种子恒等输出。
static func _pick_unit(wave: Dictionary, pool: Array, shop_odds: Array, rng: RandomNumberGenerator) -> Dictionary:
	if not (wave.get("ids", []) as Array).is_empty():
		return pool[rng.randi() % pool.size()]
	var cost := _pick_cost(wave, shop_odds, rng)
	var candidates: Array = []
	for char_data in pool:
		if int((char_data as Dictionary).get("cost", 1)) == cost:
			candidates.append(char_data)
	if candidates.is_empty():
		candidates = pool
	return candidates[rng.randi() % candidates.size()]


## 星级：按权重表抽（权重表只有一项非零 → 确定性取值，不消耗随机数）。
static func _pick_star(wave: Dictionary, rng: RandomNumberGenerator) -> int:
	return _pick_weighted(wave.get("star_weights", {}), rng, NEUTRAL_STAR)


## 权重表 {星级: 权重}：只有一项权重 > 0 时确定性取值（不消耗随机数）；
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


## 费用档：cost_odds 为 null → 沿用玩家商店当回合概率；否则按权重抽 1/2/3 费
## （只有一项权重 > 0 时确定性取值，不消耗随机数）。
static func _pick_cost(wave: Dictionary, shop_odds: Array, rng: RandomNumberGenerator) -> int:
	var odds: Variant = wave.get("cost_odds", null)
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


## 属性乘数：hp_mult / atk_mult 作用于基础 stats（星级成长倍率由 UnitInstance.get_stat 再叠）。
## 两个乘数均为 1.0 时严格 no-op —— 直接沿用 DataRegistry 里的原对象，不复制、不改写。
static func _scaled_data(char_data: Dictionary, wave: Dictionary) -> Dictionary:
	var hp_mult := float(wave.get("hp_mult", 1.0))
	var atk_mult := float(wave.get("atk_mult", 1.0))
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
