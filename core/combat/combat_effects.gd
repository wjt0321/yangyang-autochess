class_name CombatEffects
extends RefCounted
## 战斗层效果接入（T1b · D6）：羁绊 aura 光环 + 五行生克修正；T10 补 mechanic/event 载体。
##
## 职责边界：只做「数值接入」，不改数值来源（synergies.json / balance.json 只读）。
## - **aura 光环**：战斗开始时一次性施加到 side 0 单位属性；确定性顺序 = synergies 数组序
##   → effects 数组序 → 单位数组序（禁 Dictionary 迭代序依赖）。
## - **五行生克**：伤害/治疗结算时的乘区修正，按**攻击方/受疗方所属侧**的 element_mods 判定。
## - **mechanic/event**（T10）：档位累加语义（已达档位及以下全部生效），
##   由 combat_simulator 消费（灼烧 DoT 与传播、击杀攻击增益、回合开始持续治疗、
##   战斗开始跳后排 / 冲锋先手）。
##
## 档位语义（T10 拆成两条口径，避免动到 T1b 已审基线）：
## - **aura**：沿用 T1b 口径 = 只取「已达档位」的效果（resolver 的 active_effects）。
##   例：白虎 tier4 只有击杀事件，没有 tier2 的破甲光环。**是否改为累加口径列入裁决清单**
##   （GDD 4A.5 读作累加：白虎 4 档 = 破甲 15% + 击杀攻击 20%）。
## - **mechanic/event**：累加口径 = 已达档位及以下的效果全部生效，同名同触发取最高档。
##   例：朱雀 tier4 = tier2 攻击附灼烧 + tier4 灼烧扩散（否则扩散无从谈起）。
##
## 数值约定（T1b 起步规则，balance pass 可改，须在 PR 注明）：
## - aura `value < 1.0` → 百分比（stat × (1+value)）；`value ≥ 1.0` → 固定加值（如 armor +20）。
## - 例外（本身即比例/速率的 stat，一律按比例语义处理，不套上面的阈值规则）：
##   `atk_speed`（攻速：atk_interval ÷ (1+value)）、`armor_pen`（无视护甲比例，累加）、
##   `hp_regen`（每秒回复 max_hp×value）、`heal_received`（受疗加成比例，累加）、
##   `skill_power`（技能威力比例，累加）。
## - `hp` 与 `max_hp` 同步加（当前血量按同比例缩放，保持血量占比）。

const EFFECT_AURA := "aura"
const EFFECT_MECHANIC := "mechanic"
const EFFECT_EVENT := "event"
const EFFECT_COMBO := "combo"

const STAT_HP := "hp"
const STAT_MAX_HP := "max_hp"
const STAT_ATK := "atk"
const STAT_ATK_SPEED := "atk_speed"
const STAT_ARMOR := "armor"
const STAT_ARMOR_PEN := "armor_pen"
const STAT_HP_REGEN := "hp_regen"
const STAT_HEAL_RECEIVED := "heal_received"
const STAT_SKILL_POWER := "skill_power"

const TARGET_TEAM := "team"
const TARGET_CAMP := "camp"
const TARGET_PROFESSION := "profession"

const BALANCE_PATH := "res://core/data/balance.json"
const EventLog = preload("res://core/combat/combat_event_log.gd")

## 已实装的 mechanic/event 效果名（未知效果名才提示，避免刷屏）。
const KNOWN_MECHANIC_EFFECTS := [
	"attack_apply_burn", "burn_spread_on_tick", "atk_buff_short",
	"charge_on_battle_start", "jump_to_backline", "heal_over_time",
]

static var _mechanics_cache: Dictionary = {}
static var _warned: Dictionary = {}


## aura 效果列表：沿用 T1b 口径 = 只取已达档位（active_effects）。
## 返回条目：{syn_id, tag, kind, type, target, stat, value, tier, side}。
## T13a A1-4：side 标记这一组羁绊属于哪一方（我方 0 / 敌方 1）——敌方也吃羁绊，
## 但绝不能把我方的羁绊效果套到敌方身上。
static func resolve_auras(synergies: Array, side: int = 0) -> Array:
	var out: Array = []
	for syn: Dictionary in synergies:
		for effect: Dictionary in syn.get("active_effects", []):
			if str(effect.get("type", "")) != EFFECT_AURA:
				continue
			out.append({
				"syn_id": str(syn.get("id", "")),
				"tag": str(syn.get("tag", "")),
				"kind": str(syn.get("kind", "")),
				"type": EFFECT_AURA,
				"target": str(effect.get("target", TARGET_TEAM)),
				"stat": str(effect.get("stat", "")),
				"value": float(effect.get("value", 0.0)),
				"tier": int(effect.get("tier", 0)),
				"side": side,
			})
	return out


## mechanic/event 效果列表：累加口径 = 已达档位及以下全部生效；同名同触发取最高档。
## 返回条目：{syn_id, tag, kind, type, target, effect, trigger, value, tier, side}。
## T13a A1-4：side 标记这一组羁绊属于哪一方（我方 0 / 敌方 1）。
static func resolve_effects(synergies: Array, side: int = 0) -> Array:
	var out: Array = []
	for syn: Dictionary in synergies:
		var reached := int(syn.get("tier", 0))
		var best: Dictionary = {}
		var order: Array = []
		for effect: Dictionary in syn.get("effects", []):
			var kind := str(effect.get("type", ""))
			if kind != EFFECT_MECHANIC and kind != EFFECT_EVENT:
				continue
			var tier := int(effect.get("tier", 0))
			if reached > 0 and tier > reached:
				continue
			var key := "|".join([
				str(syn.get("id", "")),
				kind,
				str(effect.get("effect", "")),
				str(effect.get("target", TARGET_TEAM)),
				str(effect.get("trigger", "")),
			])
			if best.has(key):
				var prev: Dictionary = best[key]
				if tier > int(prev.get("tier", 0)):
					best[key] = _effect_entry(syn, effect, side)
			else:
				best[key] = _effect_entry(syn, effect, side)
				order.append(key)
		for key in order:
			out.append(best[key])
	return out


## aura 光环一次性施加（就地修改单位 stats 与 aura 状态字段）。
## 单位需为 combat_simulator 的归一化形态：含 side / element / tags / stats。
## 只作用于 side 指定的单位（T13a A1-4：双方各自吃自己的羁绊）。
## 返回逐条 aura_applied 记录（回放器按记录更新血量上限——aura 会改写 max_hp）。
static func apply_auras(units: Array, effects: Array, camp_elements: Dictionary, side: int = 0) -> Array:
	var records: Array = []
	for effect: Dictionary in effects:
		var stat := str(effect.get("stat", ""))
		var value := float(effect.get("value", 0.0))
		var target := str(effect.get("target", TARGET_TEAM))
		var tag := str(effect.get("tag", ""))
		for unit: Dictionary in units:
			if int(unit.get("side", 0)) != side:
				continue
			if not matches_scope(unit, tag, target, camp_elements):
				continue
			_apply_stat(unit, stat, value)
			records.append({
				"actor": str(unit.get("id", "")),
				"actor_side": int(unit.get("side", 0)),
				# T13a A1b：aura_applied 也带 actor（事件契约要求有 actor 必有 actor_index）。
				"actor_index": int(unit.get("index", -1)),
				"actor_cell": EventLog.cell_array(unit.get("cell", Vector2i.ZERO)),
				"stat": stat,
				"value": value,
				"max_hp_after": EventLog.round4(float(unit.get("max_hp", 0.0))),
			})
	return records


## 作用范围判定：team=全部 side 0；camp=阵营五行元素匹配；profession=标签匹配。
static func matches_scope(unit: Dictionary, tag: String, target: String, camp_elements: Dictionary) -> bool:
	match target:
		TARGET_TEAM:
			return true
		TARGET_CAMP:
			# 五阵营元素唯一（青龙→wood / 朱雀→fire / 白虎→metal / 玄武→water / 牧土→earth），
			# 元素匹配等价于阵营匹配。
			var element := str(camp_elements.get(tag, ""))
			return not element.is_empty() and str(unit.get("element", "")) == element
		TARGET_PROFESSION:
			var tags: Array = unit.get("tags", [])
			return tag in tags
		_:
			return false


## 取出落在该效果作用范围内的单位（顺序 = 传入数组序）。
## T13a A1-4：side_filter = -1 表示不限阵营；否则只取该阵营单位。
static func scope_units(units: Array, effect: Dictionary, camp_elements: Dictionary, side_filter: int = -1) -> Array:
	var out: Array = []
	var tag := str(effect.get("tag", ""))
	var target := str(effect.get("target", TARGET_TEAM))
	for unit: Dictionary in units:
		if side_filter >= 0 and int(unit.get("side", 0)) != side_filter:
			continue
		if not matches_scope(unit, tag, target, camp_elements):
			continue
		out.append(unit)
	return out


## 机制数值（balance.json 的 combat_mechanics 段；读不到时返回空字典 → 机制无附加数值）。
static func mechanics() -> Dictionary:
	if _mechanics_cache.is_empty():
		var bal := DataLoader.load_json(BALANCE_PATH)
		_mechanics_cache = bal.get("combat_mechanics", {})
	return _mechanics_cache


## 未知机制/事件效果名提示（只提示一次，避免刷屏；已实装的效果不打印）。
static func warn_unknown(effects: Array) -> void:
	for effect: Dictionary in effects:
		var kind := str(effect.get("type", ""))
		if kind != EFFECT_MECHANIC and kind != EFFECT_EVENT:
			continue
		var name := str(effect.get("effect", ""))
		if name.is_empty() or name in KNOWN_MECHANIC_EFFECTS:
			continue
		if _warned.has(name):
			continue
		_warned[name] = true
		print("[Combat] 未实装的羁绊机制效果: " + name)


## 五行相生：受疗/施伤单位自身元素在 generating 表里的加成（受疗方/攻击方取自己这一侧）。
static func generating_bonus(unit: Dictionary, element_mods: Dictionary) -> float:
	var mods: Dictionary = element_mods.get(str(int(unit.get("side", 0))), {})
	var generating: Dictionary = mods.get("generating", {})
	var entry: Dictionary = generating.get(str(unit.get("element", "")), {})
	return float(entry.get("bonus", 0.0))


## 五行相克：攻击方元素克制目标元素时的伤害加成（取攻击方这一侧的 overcoming 表）。
static func overcoming_bonus(attacker: Dictionary, target: Dictionary, element_mods: Dictionary) -> float:
	var mods: Dictionary = element_mods.get(str(int(attacker.get("side", 0))), {})
	var overcoming: Dictionary = mods.get("overcoming", {})
	var by_target: Dictionary = overcoming.get(str(attacker.get("element", "")), {})
	return float(by_target.get(str(target.get("element", "")), 0.0))


static func _effect_entry(syn: Dictionary, effect: Dictionary, side: int = 0) -> Dictionary:
	return {
		"syn_id": str(syn.get("id", "")),
		"tag": str(syn.get("tag", "")),
		"kind": str(syn.get("kind", "")),
		"type": str(effect.get("type", "")),
		"target": str(effect.get("target", TARGET_TEAM)),
		"effect": str(effect.get("effect", "")),
		"trigger": str(effect.get("trigger", "")),
		"value": float(effect.get("value", 0.0)),
		"tier": int(effect.get("tier", 0)),
		"side": side,
	}


static func _apply_stat(unit: Dictionary, stat: String, value: float) -> void:
	var stats: Dictionary = unit.get("stats", {})
	match stat:
		STAT_HP, STAT_MAX_HP:
			# 血量与上限同步加：百分比按比例缩放，固定值按绝对值加（当前血量同步缩放）。
			var hp := float(stats.get("hp", 0.0))
			var max_hp := float(stats.get("max_hp", hp))
			var current := float(unit.get("current_hp", max_hp))
			if value < 1.0:
				var factor := 1.0 + value
				hp *= factor
				max_hp *= factor
				current *= factor
			else:
				hp += value
				max_hp += value
			stats["hp"] = hp
			stats["max_hp"] = max_hp
			unit["max_hp"] = max_hp
			unit["current_hp"] = clampf(current, 0.0, max_hp)
		STAT_ATK:
			var atk := float(stats.get("atk", 0.0))
			stats["atk"] = atk * (1.0 + value) if value < 1.0 else atk + value
		STAT_ATK_SPEED:
			# 攻速：攻击间隔 ÷ (1+value)（value 恒作比例语义）
			var interval := float(stats.get("atk_interval", 1.0))
			stats["atk_interval"] = maxf(0.05, interval / (1.0 + value))
		STAT_ARMOR:
			var armor := float(stats.get("armor", 0.0))
			stats["armor"] = armor * (1.0 + value) if value < 1.0 else armor + value
		STAT_ARMOR_PEN:
			unit["armor_pen"] = float(unit.get("armor_pen", 0.0)) + value
		STAT_HP_REGEN:
			unit["hp_regen"] = float(unit.get("hp_regen", 0.0)) + value
		STAT_HEAL_RECEIVED:
			unit["heal_received"] = float(unit.get("heal_received", 0.0)) + value
		STAT_SKILL_POWER:
			unit["skill_power"] = float(unit.get("skill_power", 0.0)) + value
		_:
			pass
