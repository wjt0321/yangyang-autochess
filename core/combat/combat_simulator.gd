class_name CombatSimulator
extends RefCounted
## 确定性纯数据战斗：固定 0.1 秒 tick，不依赖 Node、AutoLoad 或平台 SDK。
##
## T10 接入：① 升星技能倍率 `skill_mult`（snapshot 顶层键）乘进技能伤害；
## ② 羁绊 mechanic/event 效果（灼烧 DoT / 传播 / 击杀攻击增益 / 开战治疗 / 冲锋 / 跳后排）；
## ③ 战斗内状态（灼烧 DoT、持续治疗、攻击增益）按固定顺序逐 tick 结算。
## 机制数值一律来自 balance.json `combat_mechanics`（占位起步值见 PR 数值提案表）。

const Damage = preload("res://core/combat/damage_formula.gd")
const Targets = preload("res://core/combat/target_selector.gd")
const Effects = preload("res://core/combat/combat_effects.gd")
const Mechanics = preload("res://core/combat/combat_mechanics.gd")
const Status = preload("res://core/combat/combat_status.gd")
const EventLog = preload("res://core/combat/combat_event_log.gd")
const TICK_SECONDS := 0.1
const MAX_TICKS := 400
const OVERTIME_START := 25.0
const OVERTIME_WINDOW := 15.0
const OVERTIME_CC_IMMUNE_AT := 33.0
const EPSILON := 0.000001


static func simulate(snapshot: Dictionary, seed: int) -> Dictionary:
	var units_a := _normalize_team(snapshot.get("units_a", []), 0)
	var units_b := _normalize_team(snapshot.get("units_b", []), 1)
	var teams: Array = [units_a, units_b]
	var units: Array = []
	units.append_array(units_a)
	units.append_array(units_b)
	var synergies: Array = snapshot.get("synergies", [])
	# T13a A1-4：敌方也有自己的羁绊表（synergies_b）——我方键名 synergies 保持不变。
	var synergies_b: Array = snapshot.get("synergies_b", [])
	var element_mods: Dictionary = snapshot.get("element_mods", {})
	var camp_elements: Dictionary = snapshot.get("camp_elements", {})
	var board: Dictionary = snapshot.get("board", {})
	var log: Array = []
	_record(log, 0, 0.0, "battle_start")

	# T13a A1-8：零战斗短路（一侧无单位）——先于光环施加，log 只留 battle_start / battle_end。
	var winner := _winner_without_combat(units_a, units_b)
	if winner != -2:
		return _finish(winner, units_a, units_b, log, 0, 0.0)

	# T13a A1-4：光环 / 机制按 side 分别解析（我方 synergies / 敌方 synergies_b），效果条目带 side 标记。
	# T10：aura 沿用 T1b「已达档位」口径；mechanic/event 走累加口径（见 combat_effects.gd 头注）。
	var aura_effects := Effects.resolve_auras(synergies, 0)
	var aura_effects_b := Effects.resolve_auras(synergies_b, 1)
	var mechanic_effects := Effects.resolve_effects(synergies, 0)
	var mechanic_effects_b := Effects.resolve_effects(synergies_b, 1)
	var all_mechanics: Array = []
	all_mechanics.append_array(mechanic_effects)
	all_mechanics.append_array(mechanic_effects_b)
	Effects.warn_unknown(all_mechanics)
	# T13a A1-1.6：光环施加逐单位记 aura_applied（tick 0，含 stat / value / max_hp_after）。
	for rec: Dictionary in Effects.apply_auras(units_a, aura_effects, camp_elements, 0):
		_record(log, 0, 0.0, "aura_applied", rec)
	for rec: Dictionary in Effects.apply_auras(units_b, aura_effects_b, camp_elements, 1):
		_record(log, 0, 0.0, "aura_applied", rec)
	for unit: Dictionary in units:
		var stats: Dictionary = unit.get("stats", {})
		unit["attack_remaining"] = maxf(0.05, float(stats.get("atk_interval", 1.0)))
		unit["move_remaining"] = 0.0

	# T10：开战瞬间的 mechanic / event（牧者回合开始治疗、冲锋突进、斥候跳后排）。
	Mechanics.apply_battle_start(units, all_mechanics, camp_elements, board, log)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var final_tick := 0
	var elapsed := 0.0
	var overtime_logged := false
	for tick in range(1, MAX_TICKS + 1):
		final_tick = tick
		elapsed = float(tick) * TICK_SECONDS
		var modifiers := overtime_modifiers(elapsed)
		# T13a A1-1.7：加时开始记一条 overtime_start（回放器不靠时间推算档位）。
		if not overtime_logged and int(modifiers.get("level", 0)) > 0:
			overtime_logged = true
			_record(log, tick, elapsed, "overtime_start", {"level": int(modifiers.get("level", 0))})
		for unit: Dictionary in units:
			_tick_status(unit, tick, elapsed, log)
			_tick_regen(unit, tick, elapsed, log, element_mods, modifiers)
			# T10：状态结算（灼烧 DoT → 持续治疗 → 计时到期）——顺序固定。
			var status_result: Dictionary = Mechanics.tick_statuses(unit, element_mods, modifiers, log, tick, elapsed)
			# T10：灼烧致死也要记 death 事件并把击杀归属给灼烧来源（否则日志与胜负判定失真）。
			# T13a：灼烧来源一定在敌方阵营 → 按 (side, index) 定位（A1b），避免敌我同 id / 同侧同名归错。
			if bool(status_result.get("died", false)):
				# T13a A1b：灼烧致死按 (side, index) 定位施加者——同侧同名多实例时，
				# 裸 id 只能取首个匹配，会把击杀归属给同名另一实例。
				_record_death(unit, _unit_by_side_id(units, 1 - int(unit.side),
						str(status_result.get("killer_id", "")),
						int(status_result.get("killer_index", -1))),
					tick, elapsed, log, all_mechanics, camp_elements, "burn")
		# T10：灼烧扩散（朱雀 4 档）——每 tick 一次，扩散目标按单位序固定（不消耗 RNG）。
		Mechanics.tick_spread(units, all_mechanics, camp_elements, log, tick, elapsed)
		for unit: Dictionary in units:
			if not bool(unit.is_alive):
				continue
			var enemies: Array = teams[1 - int(unit.side)]
			# T13a A1-3：够不到任何敌人时向最近敌人移动 1 格（近战不再整场零输出挂机）。
			_tick_move(unit, enemies, units, board, tick, elapsed, log)
			_tick_attack(unit, enemies, tick, elapsed, log, rng, modifiers, element_mods, all_mechanics, camp_elements)
			if _has_living(enemies):
				_tick_skill(unit, enemies, tick, elapsed, log, modifiers, element_mods, all_mechanics, camp_elements)
			if not _has_living(enemies):
				break
		if not _has_living(units_a) or not _has_living(units_b):
			winner = 0 if _has_living(units_a) else 1
			break

	if winner == -2:
		winner = _judge_by_remaining_hp_ratio(units_a, units_b)
	return _finish(winner, units_a, units_b, log, final_tick, elapsed)


static func _normalize_team(raw_team: Array, side: int) -> Array:
	var result: Array = []
	for index in range(raw_team.size()):
		result.append(_normalize_unit(raw_team[index], side, index))
	return result


## 归一化单位：兼容两种 snapshot 形态——
## ① 扁平（T2 UnitInstance.to_snapshot 的实装形态：hp/atk/armor/… 平铺在顶层）；
## ② 嵌套（`{"stats": {...}}`，T1 任务书未规定形状时的原始设想，保留兼容）。
## 两种形态都归一到内部统一的 `stats` 子字典，下游只认这一种。
static func _normalize_unit(raw: Dictionary, side: int, index: int) -> Dictionary:
	var stats := _extract_stats(raw)
	var hp := maxf(0.0, float(stats.get("hp", 0.0)))
	var max_hp := maxf(0.0, float(stats.get("max_hp", hp)))
	var current_hp := clampf(float(raw.get("current_hp", hp)), 0.0, max_hp)
	var cell_data: Array = raw.get("cell", [0, 0])
	var active: Dictionary = raw.get("skill_active", {}).duplicate(true)
	var tags: Array = []
	if raw.has("tags") and raw["tags"] is Array:
		tags = (raw["tags"] as Array).duplicate()
	return {
		"id": str(raw.get("id", "%d:%d" % [side, index])),
		"side": side,
		"index": index,
		"cell": Vector2i(int(cell_data[0]), int(cell_data[1])),
		"stats": stats,
		"max_hp": max_hp,
		"current_hp": current_hp,
		"shield": maxf(0.0, float(raw.get("shield", 0.0))),
		"is_alive": current_hp > 0.0,
		"skill_remaining": maxf(0.0, float(active.get("cooldown", 0.0))),
		"skill_active": active,
		"skill_passive": raw.get("skill_passive", {}).duplicate(true),
		# T10：升星技能倍率（snapshot 顶层键，缺省 1.0）——技能伤害乘此值。
		"skill_mult": maxf(0.0, float(raw.get("skill_mult", 1.0))),
		# T10：战斗内状态容器（灼烧 / 持续治疗 / 攻击增益），由 combat_status.gd 管理。
		"status_effects": [],
		# T10：灼烧传播来源记录（「同一来源对同目标只传播一次」整场口径，不随状态到期重置）。
		"spread_sources": [],
		# T13a A1-3：移动冷却（读 balance.json combat_mechanics.move.interval_sec）。
		"move_remaining": 0.0,
		"attack_speed_stacks": 0,
		"attack_speed_value": 0.0,
		"buff_remaining": 0.0,
		"element": str(raw.get("element", "")),
		"camp": str(raw.get("camp", "")),
		"tags": tags,
		"armor_pen": 0.0,
		"hp_regen": 0.0,
		"heal_received": 0.0,
		"skill_power": 0.0,
	}


## 取单位属性：嵌套 `stats` 优先（显式给出时），否则按扁平键拼装。
static func _extract_stats(raw: Dictionary) -> Dictionary:
	if raw.has("stats") and raw["stats"] is Dictionary:
		var nested: Dictionary = (raw["stats"] as Dictionary).duplicate(true)
		if not nested.is_empty():
			return nested
	var hp := float(raw.get("hp", 0.0))
	return {
		"hp": hp,
		"max_hp": float(raw.get("max_hp", hp)),
		"atk": float(raw.get("atk", 0.0)),
		"armor": float(raw.get("armor", 0.0)),
		"magic_resist": float(raw.get("magic_resist", 0.0)),
		"atk_interval": float(raw.get("atk_interval", 1.0)),
		"range": float(raw.get("range", 1.0)),
	}


static func _winner_without_combat(units_a: Array, units_b: Array) -> int:
	var alive_a := _has_living(units_a)
	var alive_b := _has_living(units_b)
	if alive_a and alive_b:
		return -2
	if alive_a:
		return 0
	if alive_b:
		return 1
	return -1


static func _has_living(units: Array) -> bool:
	for unit: Dictionary in units:
		if bool(unit.is_alive):
			return true
	return false


static func _tick_status(unit: Dictionary, tick: int, elapsed: float, log: Array) -> void:
	if int(unit.attack_speed_stacks) <= 0:
		return
	unit["buff_remaining"] = float(unit.buff_remaining) - TICK_SECONDS
	if float(unit.buff_remaining) <= EPSILON:
		unit["buff_remaining"] = 0.0
		unit["attack_speed_stacks"] = 0
		unit["attack_speed_value"] = 0.0
		var fields := {}
		fields.merge(EventLog.actor_fields(unit))
		fields["status"] = "self_atk_speed_buff"
		_record(log, tick, elapsed, "status_expired", fields)


## T13a A1-3：移动——存活单位若存在存活敌人但**全部超出自身射程**
## （技能射程按 _tick_skill 口径，含 dash_cells），则向最近敌人移动。
## 目的：消除「近战被摆在够不到敌人的位置 → 整场零输出挂机」。
## 冷却与步长读 balance.json `combat_mechanics.move`（数值不在代码里写死）。
## 确定性：遍历按单位数组序；移动不改单位数组顺序；落点占用按战场坐标判定。
static func _tick_move(unit: Dictionary, enemies: Array, units: Array, board: Dictionary, tick: int, elapsed: float, log: Array) -> void:
	if not bool(unit.get("is_alive", false)):
		return
	var cfg: Dictionary = Effects.mechanics().get("move", {})
	var interval := maxf(0.05, float(cfg.get("interval_sec", 0.5)))
	var step_cells := maxi(1, int(cfg.get("cells_per_step", 1)))
	unit["move_remaining"] = maxf(0.0, float(unit.get("move_remaining", 0.0)) - TICK_SECONDS)
	if float(unit.get("move_remaining", 0.0)) > EPSILON:
		return
	if not _has_living(enemies):
		return
	# 够得着就不动（射程口径含技能位移格数，与 _tick_skill 一致）。
	if Targets.nearest_enemy(unit, enemies, _effective_reach(unit)) != null:
		return
	var target: Variant = Targets.nearest_enemy(unit, enemies)
	if target == null:
		return
	var side := int(unit.get("side", 0))
	var rows := maxi(1, int(board.get("rows", 2)))
	var cols := maxi(1, int(board.get("cols", 5)))
	var occupied := Targets.occupied_cells(units)
	var from_cell: Vector2i = unit.get("cell", Vector2i.ZERO)
	var to_cell := from_cell
	var target_side := int(target.get("side", 1 - side))
	for i in step_cells:
		var next_cell := Targets.step_towards(side, to_cell, target_side, target.get("cell", Vector2i.ZERO), rows, cols, occupied)
		if next_cell == to_cell:
			break
		to_cell = next_cell
	if to_cell == from_cell:
		return
	unit["cell"] = to_cell
	unit["move_remaining"] = interval
	var fields := {}
	fields.merge(EventLog.actor_fields(unit))
	fields.merge(EventLog.move_fields(from_cell, to_cell))
	_record(log, tick, elapsed, "move", fields)


## 有效射程：普攻射程 + 技能位移格数（口径同 _tick_skill 的 dash_damage）。
static func _effective_reach(unit: Dictionary) -> float:
	var stats: Dictionary = unit.get("stats", {})
	var reach := float(stats.get("range", 1.0))
	var active: Dictionary = unit.get("skill_active", {})
	if str(active.get("effect_type", "")) == "dash_damage":
		reach += maxf(0.0, float(active.get("params", {}).get("dash_cells", 0.0)))
	return reach


static func _tick_attack(unit: Dictionary, enemies: Array, tick: int, elapsed: float, log: Array, rng: RandomNumberGenerator, modifiers: Dictionary, element_mods: Dictionary, mechanic_effects: Array, camp_elements: Dictionary) -> void:
	var speed := (1.0 + float(unit.attack_speed_value) * int(unit.attack_speed_stacks)) * float(modifiers.attack_speed)
	unit["attack_remaining"] = float(unit.attack_remaining) - TICK_SECONDS * speed
	if float(unit.attack_remaining) > EPSILON:
		return
	var stats: Dictionary = unit.stats
	var interval := maxf(0.05, float(stats.get("atk_interval", 1.0)))
	while float(unit.attack_remaining) <= EPSILON:
		var target: Variant = Targets.nearest_enemy(unit, enemies, float(stats.get("range", 1.0)))
		if target == null:
			unit["attack_remaining"] = 0.0
			return
		unit["attack_remaining"] = float(unit.attack_remaining) + interval
		if _roll_dodge(target, tick, elapsed, log, rng):
			continue
		# T1b 乘区顺序固定：基础攻击 × 加时伤害 × (1+相生) × (1+相克) → 护甲减免（破甲计入有效护甲）。
		# T10：攻击增益（击杀强化）计入攻击力项；灼烧附加在命中后结算。
		var gen_bonus := Effects.generating_bonus(unit, element_mods)
		var ov_bonus := Effects.overcoming_bonus(unit, target, element_mods)
		var raw_damage := _effective_atk(unit) * float(modifiers.damage) * (1.0 + gen_bonus) * (1.0 + ov_bonus)
		var hit := Damage.apply_detailed(target, raw_damage, false, float(unit.get("armor_pen", 0.0)))
		var hp_damage := float(hit.get("hp_damage", 0.0))
		# T13a A1-1：伤害事件带 actor/target 引用 + 伤害后血量 + 护盾吸收量。
		var fields := {}
		fields.merge(EventLog.actor_fields(unit))
		fields.merge(EventLog.target_fields(target))
		fields["amount"] = _round4(hp_damage)
		fields["absorbed"] = _round4(float(hit.get("absorbed", 0.0)))
		fields["target_hp_after"] = _round4(float(target.get("current_hp", 0.0)))
		fields["target_max_hp"] = _round4(float(target.get("max_hp", 0.0)))
		_record(log, tick, elapsed, "attack", fields)
		_apply_on_hit(unit, tick, elapsed, log)
		# T10：攻击附灼烧（朱雀 2 档）——命中后施加，敌方受灼烧 DoT。
		Mechanics.on_attack_hit(unit, target, mechanic_effects, camp_elements, log, tick, elapsed)
		_record_death(target, unit, tick, elapsed, log, mechanic_effects, camp_elements, "attack")

## T10：攻击力有效值 = 基础攻击 × (1 + 攻击增益)（击杀强化 buff，combat_status 汇总）。
static func _effective_atk(unit: Dictionary) -> float:
	var stats: Dictionary = unit.get("stats", {})
	return float(stats.get("atk", 0.0)) * (1.0 + Status.atk_bonus(unit))


## T1b：hp_regen 光环（玄武·水 tier4）——每秒回复 max_hp×value；
## 受疗加成（heal_received 光环）与五行相生（generating）按受疗方自身元素/阵营判定；
## 加时衰减（modifiers.healing）照旧在其后。
static func _tick_regen(unit: Dictionary, tick: int, elapsed: float, log: Array, element_mods: Dictionary, modifiers: Dictionary) -> void:
	var rate := float(unit.get("hp_regen", 0.0))
	if rate <= 0.0 or not bool(unit.get("is_alive", false)):
		return
	var heal := float(unit.max_hp) * rate * TICK_SECONDS
	var heal_received := 1.0 + float(unit.get("heal_received", 0.0))
	var gen_bonus := Effects.generating_bonus(unit, element_mods)
	var final_heal := heal * heal_received * (1.0 + gen_bonus) * float(modifiers.healing)
	if final_heal <= 0.0:
		return
	unit["current_hp"] = minf(float(unit.max_hp), float(unit.current_hp) + final_heal)
	# T13a A1-1：治疗事件带伤害后血量（自愈 → 目标即自身）。
	var fields := {}
	fields.merge(EventLog.actor_fields(unit))
	fields.merge(EventLog.target_fields(unit))
	fields["amount"] = _round4(final_heal)
	fields["target_hp_after"] = _round4(float(unit.get("current_hp", 0.0)))
	fields["target_max_hp"] = _round4(float(unit.get("max_hp", 0.0)))
	_record(log, tick, elapsed, "regen", fields)


static func _roll_dodge(target: Dictionary, tick: int, elapsed: float, log: Array, rng: RandomNumberGenerator) -> bool:
	var passive: Dictionary = target.get("skill_passive", {})
	if passive.get("condition", "") != "always" or passive.get("effect", "") != "dodge_when_backline":
		return false
	var params: Dictionary = passive.get("params", {})
	if params.get("require_row", "") == "back" and int(target.cell.y) != 1:
		return false
	var chance := clampf(float(params.get("dodge_chance", 0.0)), 0.0, 1.0)
	if chance <= 0.0:
		return false
	var roll := rng.randf()
	var dodged := roll < chance
	var fields := {}
	fields.merge(EventLog.actor_fields(target))
	fields["roll"] = _round4(roll)
	fields["dodged"] = dodged
	_record(log, tick, elapsed, "dodge_check", fields)
	return dodged


static func _apply_on_hit(unit: Dictionary, tick: int, elapsed: float, log: Array) -> void:
	var passive: Dictionary = unit.get("skill_passive", {})
	if passive.get("condition", "") != "on_hit" or passive.get("effect", "") != "self_atk_speed_buff":
		return
	var params: Dictionary = passive.get("params", {})
	var max_stacks := maxi(0, int(params.get("max_stacks", 0)))
	if max_stacks <= 0:
		return
	var stacks := mini(max_stacks, int(unit.attack_speed_stacks) + 1)
	unit["attack_speed_stacks"] = stacks
	unit["attack_speed_value"] = float(params.get("value", 0.0))
	unit["buff_remaining"] = maxf(0.0, float(params.get("duration", 0.0)))
	var fields := {}
	fields.merge(EventLog.actor_fields(unit))
	fields["status"] = "self_atk_speed_buff"
	fields["stacks"] = stacks
	fields["duration"] = _round4(float(unit.buff_remaining))
	_record(log, tick, elapsed, "status_applied", fields)


static func _tick_skill(unit: Dictionary, enemies: Array, tick: int, elapsed: float, log: Array, modifiers: Dictionary, element_mods: Dictionary, mechanic_effects: Array, camp_elements: Dictionary) -> void:
	var active: Dictionary = unit.skill_active
	if active.is_empty() or active.get("trigger", "") != "cooldown":
		return
	unit["skill_remaining"] = float(unit.skill_remaining) - TICK_SECONDS
	if float(unit.skill_remaining) > EPSILON:
		return
	var effect := str(active.get("effect_type", ""))
	if effect not in ["dash_damage", "blink_strike", "piercing_shot"]:
		return
	var params: Dictionary = active.get("params", {})
	var stats: Dictionary = unit.stats
	var skill_range := float(stats.get("range", 1.0))
	if effect == "dash_damage":
		skill_range += maxf(0.0, float(params.get("dash_cells", 0.0)))
	var target: Variant = Targets.nearest_enemy(unit, enemies, skill_range)
	if target == null:
		unit["skill_remaining"] = 0.0
		return
	# T1b 乘区顺序固定：技能伤害 × 加时伤害 × 技能威力光环 × (1+相生) × (1+相克) → 护甲减免。
	# T10：升星技能倍率 skill_mult 乘在技能倍率位（快照顶层键，缺省 1.0）；攻击增益同普攻计入攻击力项。
	var gen_bonus := Effects.generating_bonus(unit, element_mods)
	var ov_bonus := Effects.overcoming_bonus(unit, target, element_mods)
	var skill_power := 1.0 + float(unit.get("skill_power", 0.0))
	var skill_mult := float(unit.get("skill_mult", 1.0))
	var raw_damage := _effective_atk(unit) * float(params.get("damage_mult", 1.0)) * skill_mult * float(modifiers.damage) * skill_power * (1.0 + gen_bonus) * (1.0 + ov_bonus)
	var hit := Damage.apply_detailed(target, raw_damage, false, float(unit.get("armor_pen", 0.0)))
	var hp_damage := float(hit.get("hp_damage", 0.0))
	unit["skill_remaining"] = float(unit.skill_remaining) + maxf(0.0, float(active.get("cooldown", 0.0)))
	var fields := {}
	fields.merge(EventLog.actor_fields(unit))
	fields.merge(EventLog.target_fields(target))
	fields["effect"] = effect
	fields["amount"] = _round4(hp_damage)
	fields["absorbed"] = _round4(float(hit.get("absorbed", 0.0)))
	fields["target_hp_after"] = _round4(float(target.get("current_hp", 0.0)))
	fields["target_max_hp"] = _round4(float(target.get("max_hp", 0.0)))
	_record(log, tick, elapsed, "skill", fields)
	_record_death(target, unit, tick, elapsed, log, mechanic_effects, camp_elements, "skill")


## T10：死亡结算——记录 death 事件（每单位只记一次），并把击杀归属给攻击者（on_kill 触发点）。
## T13a A1-1.5：death 事件补 killer / killer_side / cause（attack / skill / burn）。
## T13a A1b：补 killer_index（击杀者实例序号，未知时 -1）。
## T13a A1-4：击杀事件（白虎 4 档）改为按**击杀者自身 side** 判定——敌方也吃羁绊。
static func _record_death(target: Dictionary, killer: Dictionary, tick: int, elapsed: float, log: Array, mechanic_effects: Array, camp_elements: Dictionary, cause: String = "attack") -> void:
	if bool(target.get("is_alive", false)):
		return
	if bool(target.get("death_logged", false)):
		return
	target["death_logged"] = true
	var fields := {}
	fields.merge(EventLog.actor_fields(target))
	fields["killer"] = str(killer.get("id", "")) if not killer.is_empty() else ""
	fields["killer_side"] = int(killer.get("side", -1)) if not killer.is_empty() else -1
	# T13a A1b：击杀者的实例序号——同侧同名多实例时用它区分真正的击杀者。
	fields["killer_index"] = int(killer.get("index", -1)) if not killer.is_empty() else -1
	fields["cause"] = cause
	_record(log, tick, elapsed, "death", fields)
	if not killer.is_empty():
		Mechanics.on_kill(killer, mechanic_effects, camp_elements, log, tick, elapsed)


## 按 (side, index) 或 (side, id) 找单位（灼烧致死的击杀归属用）；找不到返回空字典。
## T13a：敌我可能抽到同一个角色 id → 必须带 side 一起定位，否则击杀归属会归错。
## T13a A1b：同侧可以同时上两张同名卡，(side, id) 仍不唯一 → 传 index 时按 (side, index) 精确匹配；
## 未传 index（-1）时回退 (side, id) 首个匹配（保持向后兼容）。
static func _unit_by_side_id(units: Array, side: int, unit_id: String, index: int = -1) -> Dictionary:
	if index >= 0:
		for unit: Dictionary in units:
			if int(unit.get("side", 0)) != side:
				continue
			if int(unit.get("index", -1)) == index:
				return unit
		return {}
	if unit_id.is_empty():
		return {}
	for unit: Dictionary in units:
		if int(unit.get("side", 0)) != side:
			continue
		if str(unit.get("id", "")) == unit_id:
			return unit
	return {}


static func _judge_by_remaining_hp_ratio(units_a: Array, units_b: Array) -> int:
	var max_a := _side_max_hp(units_a)
	var max_b := _side_max_hp(units_b)
	var ratio_a := _side_hp(units_a) / max_a if max_a > 0.0 else 0.0
	var ratio_b := _side_hp(units_b) / max_b if max_b > 0.0 else 0.0
	if absf(ratio_a - ratio_b) <= EPSILON:
		return -1
	return 0 if ratio_a > ratio_b else 1


static func _side_max_hp(units: Array) -> float:
	var total := 0.0
	for unit: Dictionary in units:
		total += float(unit.max_hp)
	return total


static func _side_hp(units: Array) -> float:
	var total := 0.0
	for unit: Dictionary in units:
		total += float(unit.current_hp)
	return total


static func _finish(winner: int, units_a: Array, units_b: Array, log: Array, tick: int, elapsed: float) -> Dictionary:
	var hp_remaining: Array = [_round4(_side_hp(units_a)), _round4(_side_hp(units_b))]
	_record(log, tick, elapsed, "battle_end", {"winner": winner, "hp_remaining": hp_remaining})
	# T13a A1-7：终态表（含死者）——回放器对账与「跳过」直接跳终态。
	var unit_table: Array = []
	for unit: Dictionary in units_a:
		unit_table.append(_unit_state(unit))
	for unit: Dictionary in units_b:
		unit_table.append(_unit_state(unit))
	return {
		"winner": winner,
		"hp_remaining": hp_remaining,
		"log": log,
		"replay_hash": _sha256_hex(canonical_json(log)),
		"units": unit_table,
	}


## 终态表单项：{id, side, index, cell, hp, max_hp, is_alive}。
## T13a A1b：补 `index`（实例序号）——同侧同名多实例时 (side, index) 才是唯一键。
static func _unit_state(unit: Dictionary) -> Dictionary:
	var cell: Vector2i = unit.get("cell", Vector2i.ZERO)
	return {
		"id": str(unit.get("id", "")),
		"side": int(unit.get("side", 0)),
		"index": int(unit.get("index", -1)),
		"cell": EventLog.cell_array(cell),
		"hp": _round4(float(unit.get("current_hp", 0.0))),
		"max_hp": _round4(float(unit.get("max_hp", 0.0))),
		"is_alive": bool(unit.get("is_alive", false)),
	}


static func overtime_modifiers(elapsed: float) -> Dictionary:
	var level := 0
	if elapsed >= OVERTIME_START:
		var overtime_elapsed := clampf(elapsed - OVERTIME_START, 0.0, OVERTIME_WINDOW)
		level = mini(15, int(floor(overtime_elapsed + EPSILON)) + 1)
	var damage := 1.0 if level == 0 else pow(1.08, float(level))
	return {
		"level": level,
		"damage": damage,
		"attack_speed": damage,
		"healing": maxf(0.4, 1.0 - 0.1 * float(level)),
		"cc_immune": elapsed >= OVERTIME_CC_IMMUNE_AT,
	}


static func canonical_json(value: Variant) -> String:
	match typeof(value):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if value else "false"
		TYPE_INT:
			return str(value)
		TYPE_FLOAT:
			return "%.4f" % _round4(float(value))
		TYPE_STRING, TYPE_STRING_NAME:
			return JSON.stringify(str(value))
		TYPE_ARRAY:
			var parts := PackedStringArray()
			for item: Variant in value:
				parts.append(canonical_json(item))
			return "[" + ",".join(parts) + "]"
		TYPE_DICTIONARY:
			var keys: Array = value.keys()
			keys.sort()
			var parts := PackedStringArray()
			for key: Variant in keys:
				parts.append(JSON.stringify(str(key)) + ":" + canonical_json(value[key]))
			return "{" + ",".join(parts) + "}"
		_:
			push_error("canonical_json only supports JSON-compatible values")
			return ""


static func _sha256_hex(canonical: String) -> String:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return ""
	if context.update(canonical.to_utf8_buffer()) != OK:
		return ""
	return context.finish().hex_encode()


## 事件落盘统一走 CombatEventLog（T13a A1-1.8：两套 _record 的取整口径统一为 4 位）。
static func _record(log: Array, tick: int, elapsed: float, event_type: String, fields: Dictionary = {}) -> void:
	EventLog.record(log, tick, elapsed, event_type, fields)


static func _round4(value: float) -> float:
	return EventLog.round4(value)
