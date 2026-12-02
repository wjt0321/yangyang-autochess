class_name DamageFormula
extends RefCounted
## 纯数据伤害结算：物理受护甲减免、魔法受魔抗减免。

static func physical(raw: float, armor: float) -> float:
	return raw * 100.0 / (100.0 + maxf(armor, 0.0))


static func magical(raw: float, magic_resist: float) -> float:
	return raw * 100.0 / (100.0 + maxf(magic_resist, 0.0))


static func apply(unit: Dictionary, amount: float, is_magic: bool = false, armor_pen: float = 0.0) -> float:
	var stats: Dictionary = unit.get("stats", {})
	var mitigated := magical(amount, float(stats.get("magic_resist", 0.0))) if is_magic else physical(amount, effective_armor(float(stats.get("armor", 0.0)), armor_pen))
	var shield := maxf(0.0, float(unit.get("shield", 0.0)))
	if shield > 0.0:
		var absorbed := minf(shield, mitigated)
		shield -= absorbed
		mitigated -= absorbed
	unit["shield"] = shield
	unit["current_hp"] = maxf(0.0, float(unit.get("current_hp", 0.0)) - mitigated)
	if float(unit.current_hp) <= 0.0:
		unit["is_alive"] = false
	return mitigated


## 无视护甲比例（T1b 白虎·金 armor_pen 光环）：有效护甲 = armor × (1 - pen)，pen 上限 0.9。
## 魔法抗性不吃破甲（armor_pen 只作用于物理护甲）。
static func effective_armor(armor: float, armor_pen: float) -> float:
	var pen := clampf(armor_pen, 0.0, 0.9)
	return maxf(0.0, armor) * (1.0 - pen)
