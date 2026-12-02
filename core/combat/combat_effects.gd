class_name CombatEffects
extends RefCounted
## 战斗层效果接入（T1b · D6 缺口补全）：羁绊 aura 光环 + 五行生克修正。
##
## 职责边界：只做「数值接入」，不改数值来源（synergies.json / balance.json 只读）。
## - **aura 光环**：战斗开始时一次性施加到 side 0 单位属性；确定性顺序 = synergies 数组序
##   → effects 数组序 → 单位数组序（禁 Dictionary 迭代序依赖）。
## - **五行生克**：伤害/治疗结算时的乘区修正，按**攻击方/受疗方所属侧**的 element_mods 判定。
## - **mechanic/event/combo**：本轮不实现（synergies.json 数值占位，留 balance pass），
##   战斗开始时打印一次提示，禁每 tick 刷屏。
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


## aura 光环一次性施加（就地修改单位 stats 与 aura 状态字段）。
## 单位需为 combat_simulator 的归一化形态：含 side / element / tags / stats。
static func apply_auras(units: Array, synergies: Array, camp_elements: Dictionary) -> void:
	for syn: Dictionary in synergies:
		var tag := str(syn.get("tag", ""))
		var effects: Array = syn.get("active_effects", [])
		for effect: Dictionary in effects:
			if str(effect.get("type", "")) != EFFECT_AURA:
				continue
			var stat := str(effect.get("stat", ""))
			var value := float(effect.get("value", 0.0))
			var target := str(effect.get("target", TARGET_TEAM))
			for unit: Dictionary in units:
				if int(unit.get("side", 0)) != 0:
					continue
				if not _target_matches(unit, tag, target, camp_elements):
					continue
				_apply_stat(unit, stat, value)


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


## mechanic/event/combo 本轮未接入：战斗开始提示一次（仅当快照里确实有这类效果，避免无谓刷屏）。
static func warn_unimplemented(synergies: Array) -> void:
	for syn: Dictionary in synergies:
		for effect: Dictionary in syn.get("active_effects", []):
			var kind := str(effect.get("type", ""))
			if kind == EFFECT_MECHANIC or kind == EFFECT_EVENT or kind == EFFECT_COMBO:
				print("[Combat] mechanic/event 效果本轮未接入（T1b 范围外）")
				return


static func _target_matches(unit: Dictionary, tag: String, target: String, camp_elements: Dictionary) -> bool:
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
