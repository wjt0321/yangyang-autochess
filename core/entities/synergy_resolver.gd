class_name SynergyResolver
extends RefCounted
## 羁绊与五行生克解析（GDD 4.4 / 4.4.3；R03 两层五行）。
##
## 主契约（docs/tasks/README.md）：
##     resolve(units: Array) -> { "active": Array, "element_mods": Dictionary }
## 强类型实现见 resolve_snapshot()；resolve() 另留一条**过渡兼容分支**，让尚未迁移的
## 旧调用点 resolve(board, synergy_table) 继续可用（T2/T5 迁移后即可收紧为 Dictionary）。
##
## 规则要点：
## - 计数口径（T13a A1-5）：按「不同角色」计数——同一标签下按**角色 id 去重**，
##   同一角色的多个上场实例只计 1（堆同名卡不再是最优解）；
##   板凳单位不计入（调用方只传上场棋子）。
##   注：五行 element_mods 仍按实例计数（R03 两层五行，见 resolve_element_mods）。
## - 档位：取 synergies.json tiers 中已满足的最大阈值；tier_index 为 1 基档位序号
##   （结算分档 synergy_tier1 / synergy_tier2 用）。
## - 五行判定层：只用阵营五行（character.element 优先，缺省按 camp_elements 回退），
##   七曜风味层只作文案/视觉标签，不参与数值（R03 两层五行）。
## - 相生：同阵营内「生者」在场时，被生者伤害/治疗 +generating_bonus/层，
##   最多 generating_max_stacks 层。
## - 相克：克制方攻击被克方时伤害 +overcoming_bonus（不叠层）。
## - 上限：balance.synergy_caps（atk_total_bonus_cap / hp_total_bonus_cap）只读遵守。
##
## 确定性：不使用随机数、不依赖 Dictionary 迭代序；输出顺序固定
## （羁绊按 synergies.json 配置序，元素按键名排序）→ 同输入同输出。

const SYNERGIES_PATH := "res://core/data/synergies.json"
const BALANCE_PATH := "res://core/data/balance.json"

## 契约入口：units 传上场棋子数组（UnitInstance 数组或原始角色字典数组皆可）。
## 返回 { "active": Array, "element_mods": Dictionary }。
## D2 收紧（2026-12-02）：BoardModel 兼容分派已移除，调用方一律传 all_units() 数组。
static func resolve(units: Array = [], synergy_table: Dictionary = {}) -> Dictionary:
	return resolve_snapshot(units, synergy_table)

## 强类型主实现：{ "active": Array, "element_mods": Dictionary }。
static func resolve_snapshot(units: Array, synergy_table: Dictionary = {}, balance_table: Dictionary = {}) -> Dictionary:
	var syn_table := synergy_table
	if syn_table.is_empty():
		syn_table = _synergy_table()
	var bal := balance_table
	if bal.is_empty():
		bal = _balance_table()
	return {
		"active": resolve_active(units, syn_table),
		"element_mods": resolve_element_mods(units, syn_table, bal),
	}

## 只要激活的羁绊列表（UI 展示 / 结算计分用）。
static func resolve_active(units: Array, synergy_table: Dictionary = {}) -> Array[Dictionary]:
	var syn_table := synergy_table
	if syn_table.is_empty():
		syn_table = _synergy_table()
	return _resolve_active(units, syn_table)

## 五行生克修正（GDD 4.4.3）：
##   { "<阵营侧>": { "generating": { "<被生元素>": { "stacks": int, "bonus": float } },
##                   "overcoming": { "<克制方元素>": { "<被克元素>": float } } } }
## 阵营侧取 UnitInstance.owner_side（0=我方 1=敌方）。
static func resolve_element_mods(units: Array, synergy_table: Dictionary = {}, balance_table: Dictionary = {}) -> Dictionary:
	var syn_table := synergy_table
	if syn_table.is_empty():
		syn_table = _synergy_table()
	var bal := balance_table
	if bal.is_empty():
		bal = _balance_table()

	var element_synergy: Dictionary = syn_table.get("element_synergy", {})
	var out := {}
	if not bool(element_synergy.get("enabled", true)):
		return out

	var matrix: Dictionary = bal.get("element_matrix", {})
	var generating: Dictionary = matrix.get("generating", {})     # 生者 -> 被生者
	var overcoming: Dictionary = matrix.get("overcoming", {})   # 克制方 -> 被克方
	var gen_bonus := float(matrix.get("generating_bonus", 0.05))
	var gen_max_stacks := int(matrix.get("generating_max_stacks", 2))
	var ov_bonus := float(matrix.get("overcoming_bonus", 0.10))
	var caps: Dictionary = bal.get("synergy_caps", {})
	var atk_cap := float(caps.get("atk_total_bonus_cap", 0.60))
	var hp_cap := float(caps.get("hp_total_bonus_cap", 0.80))
	var camp_elements: Dictionary = element_synergy.get("camp_elements", {})

	# 1) 按阵营统计在场元素（实例计数）
	var side_counts := {}
	for u in units:
		var el := _unit_element(u, camp_elements)
		if el == "":
			continue
		var side := _unit_side(u)
		var m: Dictionary = side_counts.get(side, {})
		m[el] = int(m.get(el, 0)) + 1
		side_counts[side] = m

	# 2) 逐阵营算相生/相克（元素名排序 → 固定序）
	for side in _sorted_keys(side_counts):
		var counts: Dictionary = side_counts[side]
		var gen_mods := {}
		for el in _sorted_keys(counts):
			var stacks := 0
			for src in _sorted_keys(counts):
				if str(generating.get(src, "")) == el:
					stacks += int(counts[src])
			if stacks <= 0:
				continue
			stacks = mini(stacks, gen_max_stacks)
			# 相生同时作用于伤害与治疗 → 取攻/血两侧较严的封顶
			var bonus := minf(gen_bonus * float(stacks), minf(atk_cap, hp_cap))
			gen_mods[el] = { "stacks": stacks, "bonus": bonus }
		var ov_mods := {}
		for el in _sorted_keys(counts):
			var target := str(overcoming.get(el, ""))
			if target == "":
				continue
			var gen_bonus_for_el := 0.0
			if gen_mods.has(el):
				var gd: Dictionary = gen_mods[el]
				gen_bonus_for_el = float(gd.get("bonus", 0.0))
			# 单棋子攻击侧总加成封顶（光环 + 生克）
			var ov := minf(ov_bonus, maxf(0.0, atk_cap - gen_bonus_for_el))
			ov_mods[el] = { target: ov }
		out[str(side)] = { "generating": gen_mods, "overcoming": ov_mods }
	return out

# --- 内部实现 ---

static func _resolve_active(units: Array, syn_table: Dictionary) -> Array[Dictionary]:
	var counts := _tag_counts(units)
	var active: Array[Dictionary] = []
	for group_key in ["camp_synergies", "profession_synergies"]:
		var kind := "camp"
		if group_key == "profession_synergies":
			kind = "profession"
		for syn in syn_table.get(group_key, []):
			if not (syn is Dictionary):
				continue
			var s: Dictionary = syn
			var tag := str(s.get("tag", ""))
			var n := int(counts.get(tag, 0))
			var tiers: Array = s.get("tiers", [])
			var reached := 0
			var tier_index := 0
			for i in tiers.size():
				var threshold := int(tiers[i])
				if n >= threshold:
					reached = threshold
					tier_index = i + 1
			if tier_index <= 0:
				continue
			var effects: Array = s.get("effects", [])
			active.append({
				"id": str(s.get("id", "")),
				"name": str(s.get("name", "")),
				"tag": tag,
				"kind": kind,
				"tier": reached,
				"tier_index": tier_index,
				"count": n,
				"effects": effects,
				"active_effects": _effects_at_tier(effects, reached),
			})
	return active

## 标签计数（T13a A1-5）：同一标签下按**角色 id 去重**后计数——
## 同一角色的多个实例只计 1，不同角色各计 1（单位自身重复标签仍只算一次）。
static func _tag_counts(units: Array) -> Dictionary:
	var ids_by_tag := {}
	for u in units:
		var data := _unit_data(u)
		var unit_id := str(data.get("id", ""))
		var seen := {}
		for tag in data.get("tags", []):
			var t := str(tag)
			if seen.has(t):
				continue
			seen[t] = true
			var ids: Dictionary = ids_by_tag.get(t, {})
			ids[unit_id] = true
			ids_by_tag[t] = ids
	var counts := {}
	for tag: Variant in ids_by_tag.keys():
		counts[tag] = (ids_by_tag[tag] as Dictionary).size()
	return counts

static func _effects_at_tier(effects: Array, tier: int) -> Array:
	var out := []
	for e in effects:
		if e is Dictionary and int((e as Dictionary).get("tier", 0)) == tier:
			out.append(e)
	return out

static func _unit_data(u: Variant) -> Dictionary:
	if u is Dictionary:
		return u
	if u is UnitInstance:
		return u.data
	if u is Object:
		var d = u.get("data")
		if d is Dictionary:
			return d
	return {}

static func _unit_side(u: Variant) -> int:
	if u is UnitInstance:
		return u.owner_side
	if u is Dictionary:
		return int((u as Dictionary).get("owner_side", 0))
	if u is Object:
		var v = u.get("owner_side")
		if v == null:
			return 0
		return int(v)
	return 0

## 阵营五行：character.element 优先；缺省时按 camp_elements 由阵营标签回退。
static func _unit_element(u: Variant, camp_elements: Dictionary) -> String:
	var data := _unit_data(u)
	var el := str(data.get("element", ""))
	if el != "":
		return el
	for tag in data.get("tags", []):
		var t := str(tag)
		if camp_elements.has(t):
			return str(camp_elements[t])
	return ""

static func _sorted_keys(d: Dictionary) -> Array:
	var keys := d.keys()
	keys.sort_custom(func(a, b): return str(a) < str(b))
	return keys

static func _synergy_table() -> Dictionary:
	var reg := _registry()
	if reg != null:
		var t = reg.get("synergies")
		if t is Dictionary and not (t as Dictionary).is_empty():
			return t
	return DataLoader.load_json(SYNERGIES_PATH)

static func _balance_table() -> Dictionary:
	var reg := _registry()
	if reg != null:
		var t = reg.get("balance")
		if t is Dictionary and not (t as Dictionary).is_empty():
			return t
	return DataLoader.load_json(BALANCE_PATH)

## 取 AutoLoad DataRegistry（避免在静态函数里直接依赖 autoload 标识符）。
static func _registry() -> Object:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		var root := (loop as SceneTree).root
		if root != null and root.has_node("DataRegistry"):
			return root.get_node("DataRegistry")
	return null
