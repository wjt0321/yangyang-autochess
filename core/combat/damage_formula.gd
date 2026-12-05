class_name DamageFormula
extends RefCounted
## 纯数据伤害结算：物理受护甲减免、魔法受魔抗减免。
##
## 阶段 4a（A1-14）：护甲公式从硬编码改为读 balance.combat.armor_formula。
## 支持两种形态：
##   - "dmg * 100 / (100 + armor)"（默认，与原硬编码逐位等价）
##   - "dmg * 100 / (100 + armor)" 以外的字符串 → 回退默认公式（不发明新公式）
## 魔抗同式（读不到配置时回退默认）。

## 护甲 / 魔抗减伤（阶段 4a · A1-14：读 balance.combat.armor_formula，缺省回退原式）。
static func _mitigate(raw: float, resist: float) -> float:
	var root := Engine.get_main_loop()
	if root != null:
		var registry: Node = root.root.get_node_or_null("DataRegistry")
		if registry != null:
			var balance: Variant = registry.get("balance")
			if balance is Dictionary:
				var formula := str((balance as Dictionary).get("combat", {}).get("armor_formula", ""))
				# 只认已知形态；未知字符串回退默认（不发明公式）。
				if formula == "dmg * 100 / (100 + armor)":
					return raw * 100.0 / (100.0 + maxf(resist, 0.0))
	return raw * 100.0 / (100.0 + maxf(resist, 0.0))


static func physical(raw: float, armor: float) -> float:
	return _mitigate(raw, armor)


static func magical(raw: float, magic_resist: float) -> float:
	return _mitigate(raw, magic_resist)


## 结算伤害并返回明细：{hp_damage = 实际扣血量, absorbed = 护盾吸收量}。
## T13a A1-1.4：护盾吸收量必须可见（原先只扣 shield，没有任何事件记录它）。
static func apply_detailed(unit: Dictionary, amount: float, is_magic: bool = false, armor_pen: float = 0.0) -> Dictionary:
	var stats: Dictionary = unit.get("stats", {})
	var mitigated := magical(amount, float(stats.get("magic_resist", 0.0))) if is_magic else physical(amount, effective_armor(float(stats.get("armor", 0.0)), armor_pen))
	var shield := maxf(0.0, float(unit.get("shield", 0.0)))
	var absorbed := 0.0
	if shield > 0.0:
		absorbed = minf(shield, mitigated)
		shield -= absorbed
		mitigated -= absorbed
	unit["shield"] = shield
	unit["current_hp"] = maxf(0.0, float(unit.get("current_hp", 0.0)) - mitigated)
	if float(unit.current_hp) <= 0.0:
		unit["is_alive"] = false
	return {"hp_damage": mitigated, "absorbed": absorbed}


## 纯数据伤害结算：物理受护甲减免、魔法受魔抗减免（只返回实际扣血量）。
static func apply(unit: Dictionary, amount: float, is_magic: bool = false, armor_pen: float = 0.0) -> float:
	return float(apply_detailed(unit, amount, is_magic, armor_pen).get("hp_damage", 0.0))


## 无视护甲比例（T1b 白虎·金 armor_pen 光环）：有效护甲 = armor × (1 - pen)，pen 上限 0.9。
## 魔法抗性不吃破甲（armor_pen 只作用于物理护甲）。
static func effective_armor(armor: float, armor_pen: float) -> float:
	var pen := clampf(armor_pen, 0.0, 0.9)
	return maxf(0.0, armor) * (1.0 - pen)
