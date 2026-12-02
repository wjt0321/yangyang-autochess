class_name DamageFormula
extends RefCounted
## 纯数据伤害结算：物理受护甲减免、魔法受魔抗减免。

static func physical(raw: float, armor: float) -> float:
	return raw * 100.0 / (100.0 + maxf(armor, 0.0))


static func magical(raw: float, magic_resist: float) -> float:
	return raw * 100.0 / (100.0 + maxf(magic_resist, 0.0))


static func apply(unit: Dictionary, amount: float, is_magic: bool = false) -> float:
	var stats: Dictionary = unit.get("stats", {})
	var mitigated := magical(amount, float(stats.get("magic_resist", 0.0))) if is_magic else physical(amount, float(stats.get("armor", 0.0)))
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
