class_name CombatStatus
extends RefCounted
## 战斗层状态基础设施（T10 · 战斗机制补全）。
##
## 状态挂在战斗归一化单位的 `status_effects` 数组上（每条一个 Dictionary，字段固定）：
##   burn      {"type":"burn","source":String,"group":String,"dps":float,"stacks":int,
##              "remaining":float,"spreadable":bool,"spread_done":bool,"source_index":int}
##   hot       {"type":"hot","remaining":float,"ratio":float}
##   atk_buff  {"type":"atk_buff","remaining":float,"value":float}
##
## 语义约定：
## - `source` = 施加者单位 id（灼烧传播产生的条目 source 仍是原施加者，便于击杀归属追溯）。
## - `source_index` = 施加者的实例序号（T13a A1b，单位在 units_a / units_b 数组中的下标）——
##   同侧同名多实例时靠它定位真正的施加者；同 group 同 source 合并时保留首次施加者的序号。
## - `group`  = 施加来源组（直接施加 = 施加者 id；传播 = "<施加者 id>#spread"，
##   与直接施加分开计数，传播不叠加直接施加的层数）。
## - `dps`    = 每秒伤害（**已含层数**）；灼烧按魔法伤害结算（吃魔抗，不吃护甲）。
## - `hot`    = 每秒回复 max_hp×ratio（受疗加成/相生/加时衰减照常生效）。
## - `atk_buff` = 攻击力加成比例（可叠加，各自独立计时；到期自动移除）。
##
## 确定性纪律：遍历按数组序（施加序），结算→到期顺序固定；全程无 RNG。
## 数值来源：balance.json 的 `combat_mechanics` 段（占位起步值见 PR 数值提案表）。

const TYPE_BURN := "burn"
const TYPE_HOT := "hot"
const TYPE_ATK_BUFF := "atk_buff"
## T13d A1：新增 3 种状态（破甲 / 攻击削弱 / 嘲讽）——字段固定、到期自动移除、结算顺序不变。
const TYPE_ARMOR_BREAK := "armor_break"
const TYPE_ATK_DEBUFF := "atk_debuff"
const TYPE_TAUNT := "taunt"

## 可被驱散（cleanse）清除的 debuff 类型——hot / atk_buff / 护盾**不动**。
const DEBUFF_TYPES := [TYPE_BURN, TYPE_ATK_DEBUFF, TYPE_ARMOR_BREAK, TYPE_TAUNT]

## T13d A2：被动状态（移速光环 / 受疗光环）——开战瞬间施加、整场有效。
const TYPE_MOVE_SPEED_BUFF := "move_speed_buff"
const TYPE_AURA_HEAL_RECEIVED := "aura_heal_received"
## 永久状态条目的 remaining（被动光环不计时，整场不失效）。
const REMAINING_PERMANENT := 1000000000.0


## 取单位状态数组（引用，可就地修改）。
static func statuses(unit: Dictionary) -> Array:
	return unit.get("status_effects", [])


## 施加灼烧。
## - allow_stack=true：同 group 同 source 叠层（上限 max_stacks，dps 随层数累加，持续时间取较长）。
## - allow_stack=false：一次性施加（同 group 已存在只刷新持续时间，不叠层）——传播用。
## dps_per_stack = 单层每秒伤害（= 施加者攻击力 × burn.dps_ratio_per_stack）。
static func add_burn(unit: Dictionary, source_id: String, group: String, dps_per_stack: float,
		duration: float, max_stacks: int, spreadable: bool, allow_stack: bool = true,
		source_index: int = -1) -> bool:
	var list := statuses(unit)
	for st in list:
		var sd: Dictionary = st
		if str(sd.get("type", "")) != TYPE_BURN:
			continue
		if str(sd.get("group", "")) != group or str(sd.get("source", "")) != source_id:
			continue
		if allow_stack:
			var stacks := mini(maxi(1, max_stacks), int(sd.get("stacks", 1)) + 1)
			sd["stacks"] = stacks
			sd["dps"] = dps_per_stack * float(stacks)
		sd["remaining"] = maxf(float(sd.get("remaining", 0.0)), duration)
		sd["spreadable"] = bool(sd.get("spreadable", false)) or spreadable
		# T13a A1b：同 group 同 source 合并时保留首次施加者的实例序号（确定性优先）。
		unit["status_effects"] = list
		return true
	list.append({
		"type": TYPE_BURN,
		"source": source_id,
		"source_index": source_index,
		"group": group,
		"dps": dps_per_stack,
		"stacks": 1,
		"remaining": duration,
		"spreadable": spreadable,
		"spread_done": false,
	})
	unit["status_effects"] = list
	return true


## 施加持续治疗（受疗方回复 max_hp×ratio/秒）；重复施加取更长持续时间。
static func add_hot(unit: Dictionary, ratio: float, duration: float) -> void:
	var list := statuses(unit)
	for st in list:
		var sd: Dictionary = st
		if str(sd.get("type", "")) != TYPE_HOT:
			continue
		sd["ratio"] = ratio
		sd["remaining"] = maxf(float(sd.get("remaining", 0.0)), duration)
		unit["status_effects"] = list
		return
	list.append({"type": TYPE_HOT, "remaining": duration, "ratio": ratio})
	unit["status_effects"] = list


## 记录「该来源已向本单位传播过灼烧」——灼烧状态到期后条目会被移除，
## 但「同一来源对同一目标只传播一次」是整场战斗口径，故单独留一份不受到期影响的记录。
static func mark_spread_source(unit: Dictionary, source_id: String) -> void:
	var list: Array = unit.get("spread_sources", [])
	if not list.has(source_id):
		list.append(source_id)
	unit["spread_sources"] = list


## 本单位是否已被该来源传播过灼烧（整场战斗口径，不随灼烧到期重置）。
static func has_spread_source(unit: Dictionary, source_id: String) -> bool:
	for s in unit.get("spread_sources", []):
		if str(s) == source_id:
			return true
	return false


## 施加短时攻击增益（可叠加，各自独立计时）。
static func add_atk_buff(unit: Dictionary, value: float, duration: float) -> void:
	var list := statuses(unit)
	list.append({"type": TYPE_ATK_BUFF, "remaining": duration, "value": value})
	unit["status_effects"] = list


## 攻击力加成比例合计（atk_buff 未到期条目求和）。
## T13d A1：口径**不变**（仍是 Σ atk_buff.value）——削弱走 atk_debuff 单独汇总，
## 两者在 atk_multiplier() 里同乘区相减。
static func atk_bonus(unit: Dictionary) -> float:
	var total := 0.0
	for st in statuses(unit):
		var sd: Dictionary = st
		if str(sd.get("type", "")) == TYPE_ATK_BUFF:
			total += float(sd.get("value", 0.0))
	return total


## 施加破甲（可叠加，各自独立计时）。ratio = 破甲比例（0~0.9）。
static func add_armor_break(unit: Dictionary, ratio: float, duration: float) -> void:
	var list := statuses(unit)
	list.append({"type": TYPE_ARMOR_BREAK, "remaining": duration, "ratio": ratio})
	unit["status_effects"] = list


## 施加攻击削弱（可叠加，各自独立计时）。value = 攻击削弱比例。
static func add_atk_debuff(unit: Dictionary, value: float, duration: float) -> void:
	var list := statuses(unit)
	list.append({"type": TYPE_ATK_DEBUFF, "remaining": duration, "value": value})
	unit["status_effects"] = list


## 施加嘲讽（记被谁嘲讽）。到期自动移除；嘲讽者死亡后目标选择自动忽略（见 target_selector）。
static func add_taunt(unit: Dictionary, source: String, source_index: int, duration: float) -> void:
	var list := statuses(unit)
	list.append({"type": TYPE_TAUNT, "remaining": duration, "source": source, "source_index": source_index})
	unit["status_effects"] = list


## 破甲比例合计（armor_break 条目 ratio 之和）。
static func armor_break_total(unit: Dictionary) -> float:
	var total := 0.0
	for st in statuses(unit):
		var sd: Dictionary = st
		if str(sd.get("type", "")) == TYPE_ARMOR_BREAK:
			total += float(sd.get("ratio", 0.0))
	return total


## 攻击削弱比例合计（atk_debuff 条目 value 之和）。
static func atk_debuff_total(unit: Dictionary) -> float:
	var total := 0.0
	for st in statuses(unit):
		var sd: Dictionary = st
		if str(sd.get("type", "")) == TYPE_ATK_DEBUFF:
			total += float(sd.get("value", 0.0))
	return total


## 攻击有效倍率：max(0.1, 1 + Σ atk_buff − Σ atk_debuff)（同乘区相减，下限 0.1）。
static func atk_multiplier(unit: Dictionary) -> float:
	return maxf(0.1, 1.0 + atk_bonus(unit) - atk_debuff_total(unit))


## 嘲讽来源（未到期的 taunt 条目；没有则返回空字典）。
static func taunt_source(unit: Dictionary) -> Dictionary:
	for st in statuses(unit):
		var sd: Dictionary = st
		if str(sd.get("type", "")) == TYPE_TAUNT:
			return sd
	return {}


## 驱散全部 debuff（burn / atk_debuff / armor_break / taunt）。
## 不动 hot / atk_buff / 护盾（护盾是 unit["shield"] 字段，不在状态容器里）。
## 返回被移除的条目（施加序）——调用方负责记 status_expired 事件。
static func cleanse_debuffs(unit: Dictionary) -> Array:
	var list := statuses(unit)
	var kept: Array = []
	var removed: Array = []
	for st in list:
		var sd: Dictionary = st
		if DEBUFF_TYPES.has(str(sd.get("type", ""))):
			removed.append(sd)
		else:
			kept.append(sd)
	unit["status_effects"] = kept
	return removed


## 灼烧每秒伤害合计（burn 条目 dps 之和；dps 已含层数）。
static func burn_total_dps(unit: Dictionary) -> float:
	var total := 0.0
	for st in statuses(unit):
		var sd: Dictionary = st
		if str(sd.get("type", "")) == TYPE_BURN:
			total += float(sd.get("dps", 0.0))
	return total


## 持续治疗比例合计（hot 条目 ratio 之和）。
static func hot_ratio(unit: Dictionary) -> float:
	var total := 0.0
	for st in statuses(unit):
		var sd: Dictionary = st
		if str(sd.get("type", "")) == TYPE_HOT:
			total += float(sd.get("ratio", 0.0))
	return total


## T13d A2：施加移动加速（移速被动）——同一单位只一条，不叠多次。
## 返回 false = 已有同一条（不再重复施加，也不重复发事件）。
static func add_move_speed_buff(unit: Dictionary, value: float) -> bool:
	var list := statuses(unit)
	for st in list:
		var sd: Dictionary = st
		if str(sd.get("type", "")) == TYPE_MOVE_SPEED_BUFF:
			return false
	list.append({"type": TYPE_MOVE_SPEED_BUFF, "remaining": REMAINING_PERMANENT, "value": value})
	unit["status_effects"] = list
	return true


## T13d A2：施加受疗光环加成（多个牧者各加一份——与羁绊受疗加成相加）。
static func add_aura_heal_received(unit: Dictionary, value: float) -> void:
	var list := statuses(unit)
	list.append({"type": TYPE_AURA_HEAL_RECEIVED, "remaining": REMAINING_PERMANENT, "value": value})
	unit["status_effects"] = list


## T13d A2：移动速度倍率 = 1 + Σ move_speed_buff.value（移速被动的移动间隔除数）。
static func move_speed_multiplier(unit: Dictionary) -> float:
	var total := 0.0
	for st in statuses(unit):
		var sd: Dictionary = st
		if str(sd.get("type", "")) == TYPE_MOVE_SPEED_BUFF:
			total += float(sd.get("value", 0.0))
	return maxf(1.0, 1.0 + total)


## T13d A2：受疗加成比例合计 = 羁绊光环（unit.heal_received）+ 被动受疗光环（aura_heal_received）。
## 既有口径 heal_received = 1 + Σ，这里给出「Σ」部分（相生 / 加时衰减照旧在其后）。
static func heal_bonus(unit: Dictionary) -> float:
	var total := float(unit.get("heal_received", 0.0))
	for st in statuses(unit):
		var sd: Dictionary = st
		if str(sd.get("type", "")) == TYPE_AURA_HEAL_RECEIVED:
			total += float(sd.get("value", 0.0))
	return total


## T13d A2：血量占比（current_hp / max_hp；max_hp ≤ 0 时返回 0）。
static func hp_ratio(unit: Dictionary) -> float:
	var max_hp := float(unit.get("max_hp", 0.0))
	if max_hp <= 0.0:
		return 0.0
	return clampf(float(unit.get("current_hp", 0.0)) / max_hp, 0.0, 1.0)


## T13d A2：减伤来源条目（由模拟器在开战瞬间登记）。
## 条目字段：{unit: 护卫单位（施加者）, source_index: int, threshold: float, reduction: float}
## - 减伤**不落状态条目**：阈值在每次伤害结算时判定（hp_ratio < threshold 才生效）。
static func damage_reduction_sources(unit: Dictionary) -> Array:
	var out: Array = unit.get("damage_reduction_sources", [])
	return out


## T13d A2：当前生效的减伤比例合计（Σ 各来源在阈值内的 reduction，clamp 0~0.9）。
## 无被动来源时恒为 0 —— 减伤乘区默认乘子为 1（既有灼烧数值断言不受影响）。
static func damage_reduction(unit: Dictionary) -> float:
	var ratio := hp_ratio(unit)
	var total := 0.0
	for src in damage_reduction_sources(unit):
		var sd: Dictionary = src
		if ratio >= float(sd.get("threshold", 0.0)):
			continue
		total += float(sd.get("reduction", 0.0))
	return clampf(total, 0.0, 0.9)


## 时间推进：递减剩余时间，移除到期条目，返回被移除的条目（调用方负责记日志）。
static func advance(unit: Dictionary, dt: float) -> Array:
	var list := statuses(unit)
	var kept: Array = []
	var expired: Array = []
	for st in list:
		var sd: Dictionary = st
		sd["remaining"] = float(sd.get("remaining", 0.0)) - dt
		if float(sd["remaining"]) <= 0.0:
			expired.append(sd)
		else:
			kept.append(sd)
	unit["status_effects"] = kept
	return expired
