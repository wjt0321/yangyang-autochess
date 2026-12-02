class_name DamageFormula
extends RefCounted
## 伤害结算：物理受护甲减免、魔法受魔抗减免（GDD 4.7）。
## 公式占位采用通用百分比减免模型，系数在 balance.json 可调。

static func physical(raw: float, armor: float) -> float:
	return raw * 100.0 / (100.0 + maxf(armor, 0.0))

static func magical(raw: float, magic_resist: float) -> float:
	return raw * 100.0 / (100.0 + maxf(magic_resist, 0.0))

static func apply(unit: UnitInstance, amount: float, is_magic: bool = false) -> float:
	var mitigated := magical(amount, unit.get_stat("magic_resist")) if is_magic else physical(amount, unit.get_stat("armor"))
	if unit.shield > 0.0:
		var absorbed := minf(unit.shield, mitigated)
		unit.shield -= absorbed
		mitigated -= absorbed
	unit.current_hp -= mitigated
	if unit.current_hp <= 0.0:
		unit.current_hp = 0.0
		unit.is_alive = false
	return mitigated
