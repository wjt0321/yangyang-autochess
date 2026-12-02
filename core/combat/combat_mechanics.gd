class_name CombatMechanics
extends RefCounted
## 战斗机制实装（T10 · 战斗机制补全）：把 synergies.json 的 mechanic/event 条目落到战斗层。
##
## effects 字段语义 → 战斗层语义（本任务口径，PR「语义解读表」逐条列出）：
## - `attack_apply_burn`（朱雀 tier2，value=每次命中的灼烧层数）：普攻命中给目标附加灼烧 DoT
##   （魔法伤害：吃魔抗不吃护甲；层数上限 / 持续时间 / 每层 dps 走 balance.json combat_mechanics.burn）。
## - `burn_spread_on_tick`（朱雀 tier4，value=每次传播的目标数）：每 tick 把灼烧传播给同侧邻近单位
##   （同来源对同目标只传播一次；传播出的灼烧不再二次传播；不产生新 RNG）。
## - `atk_buff_short`（白虎 tier4，trigger=on_kill，value=攻击力加成比例）：**击杀者**获得短时攻击增益
##   （作用于普攻与技能伤害；持续时间走 balance.json combat_mechanics.atk_buff_short）。
## - `heal_over_time`（牧者 tier2，trigger=round_start，value=每秒回复最大生命比例）：开战瞬间全队挂
##   持续治疗（战斗层无回合概念，round_start 视作开战瞬间）。
## - `charge_on_battle_start`（冲锋 tier2，value=冲刺格数）：开战瞬间向最近敌人冲刺（纯位移，不带伤害）。
## - `jump_to_backline`（斥候 tier2，value=目标行号）：开战瞬间跳到该行（纯位移，不带伤害）。
##
## 数值来源：balance.json → `combat_mechanics`（占位起步值，PR「数值提案表」逐条列出）。
## 确定性纪律：遍历按数组序（单位序 / effects 序）；**本层不引入任何随机源**
## （灼烧传播目标按曼哈顿距离 + 数组序固定选取）；状态结算顺序固定（灼烧伤害 → 持续治疗 → 计时到期）。
## 档位语义：mechanic/event 走**累加口径**（已达档位及以下全部生效，同名同触发取最高档）；
## aura 沿用 T1b「已达档位」口径——两条口径分开（见 core/combat/combat_effects.gd 头注，
## aura 是否改累加口径列入 PR 裁决清单）。

const Status = preload("res://core/combat/combat_status.gd")
const Effects = preload("res://core/combat/combat_effects.gd")
const Damage = preload("res://core/combat/damage_formula.gd")
const Targets = preload("res://core/combat/target_selector.gd")

## 战斗 tick 步长（与 combat_simulator.TICK_SECONDS 一致；此处不反向引用以免 preload 环）。
const TICK_SECONDS := 0.1

const EFFECT_BURN := "attack_apply_burn"
const EFFECT_SPREAD := "burn_spread_on_tick"
const EFFECT_ATK_BUFF := "atk_buff_short"
const EFFECT_HEAL := "heal_over_time"
const EFFECT_CHARGE := "charge_on_battle_start"
const EFFECT_JUMP := "jump_to_backline"

const GROUP_BURN := "#burn"
const GROUP_SPREAD := "#spread"


## 开战瞬间的一次性 mechanic / event（`round_start` 在战斗层视作开战瞬间——战斗层无回合概念）。
## units = 全部单位（我方 + 敌方）；作用范围只作用于我方（side 0），敌方没有自己的羁绊表。
static func apply_battle_start(units: Array, effects: Array, camp_elements: Dictionary, board: Dictionary, log: Array) -> void:
	for effect: Dictionary in effects:
		var name := str(effect.get("effect", ""))
		if name == EFFECT_HEAL:
			if str(effect.get("trigger", "")) != "round_start":
				continue
			_apply_heal_over_time(effect, units, camp_elements, log)
		elif name == EFFECT_CHARGE:
			_apply_charge(effect, units, camp_elements, log)
		elif name == EFFECT_JUMP:
			_apply_jump(effect, units, camp_elements, board, log)


## 普攻命中后的机制结算（目前只有「攻击附灼烧」）。
static func on_attack_hit(attacker: Dictionary, target: Dictionary, effects: Array, camp_elements: Dictionary, log: Array, tick: int, elapsed: float) -> void:
	for effect: Dictionary in effects:
		if str(effect.get("effect", "")) != EFFECT_BURN:
			continue
		if not in_scope(attacker, effect, camp_elements):
			continue
		_apply_burn(attacker, target, effect, effects, camp_elements, log, tick, elapsed)


## 击杀后的机制结算（`on_kill` 事件：白虎·金 4 档攻击增益）。
static func on_kill(killer: Dictionary, effects: Array, camp_elements: Dictionary, log: Array, tick: int, elapsed: float) -> void:
	for effect: Dictionary in effects:
		if str(effect.get("effect", "")) != EFFECT_ATK_BUFF:
			continue
		if str(effect.get("trigger", "")) != "on_kill":
			continue
		if not in_scope(killer, effect, camp_elements):
			continue
		var cfg: Dictionary = Effects.mechanics().get("atk_buff_short", {})
		var duration := float(cfg.get("duration", 3.0))
		var value := float(effect.get("value", 0.0))
		Status.add_atk_buff(killer, value, duration)
		_record(log, tick, elapsed, "atk_buff_applied", {
			"actor": str(killer.get("id", "")),
			"value": value,
			"duration": duration,
		})


## 每 tick 的灼烧传播（朱雀·火 4 档）——确定性：按单位序遍历，传播目标按曼哈顿距离 + 数组序。
## 不消耗 RNG（同来源对同目标只传播一次，传播出的灼烧不再二次传播）。
static func tick_spread(units: Array, effects: Array, camp_elements: Dictionary, log: Array, tick: int, elapsed: float) -> void:
	var max_targets := 0
	for effect: Dictionary in effects:
		if str(effect.get("effect", "")) == EFFECT_SPREAD:
			max_targets = maxi(max_targets, int(effect.get("value", 1)))
	if max_targets <= 0:
		return
	var cfg: Dictionary = Effects.mechanics().get("burn_spread", {})
	var radius := int(cfg.get("radius", 1))
	var dps_ratio := float(cfg.get("dps_ratio", 0.5))
	var duration := float(Effects.mechanics().get("burn", {}).get("duration", 3.0))
	for carrier: Dictionary in units:
		if not bool(carrier.get("is_alive", false)):
			continue
		for st in Status.statuses(carrier):
			var sd: Dictionary = st
			if str(sd.get("type", "")) != Status.TYPE_BURN:
				continue
			if not bool(sd.get("spreadable", false)):
				continue
			var source := str(sd.get("source", ""))
			var spread_group := source + GROUP_SPREAD
			for target: Dictionary in _spread_targets(carrier, units, source, radius, max_targets):
				var dps := float(sd.get("dps", 0.0)) * dps_ratio
				Status.add_burn(target, source, spread_group, dps, duration, 1, false, false)
				# 「同一来源对同一目标只传播一次」是整场战斗口径：标记独立于灼烧状态到期。
				Status.mark_spread_source(target, source)
				_record(log, tick, elapsed, "burn_spread", {
					"actor": str(carrier.get("id", "")),
					"target": str(target.get("id", "")),
					"source": source,
					"dps": dps,
				})


## 战斗内的状态结算：灼烧 DoT → 持续治疗 → 计时到期（顺序固定，逐单位调用）。
## 返回 {"died": bool, "killer_id": String}——灼烧致死时把来源单位 id 交回给模拟器做击杀归属
## （灼烧伤害由 Damage.apply 结算，会把目标 hp 打到 0）。
static func tick_statuses(unit: Dictionary, element_mods: Dictionary, modifiers: Dictionary, log: Array, tick: int, elapsed: float) -> Dictionary:
	var result := {"died": false, "killer_id": ""}
	if not bool(unit.get("is_alive", false)):
		return result
	# 灼烧 DoT（魔法伤害：吃魔抗不吃护甲）
	for st in Status.statuses(unit):
		var sd: Dictionary = st
		if str(sd.get("type", "")) != Status.TYPE_BURN:
			continue
		var dps := float(sd.get("dps", 0.0))
		if dps <= 0.0:
			continue
		var amount := Damage.apply(unit, dps * TICK_SECONDS, true, 0.0)
		_record(log, tick, elapsed, "burn_tick", {
			"actor": str(unit.get("id", "")),
			"source": str(sd.get("source", "")),
			"amount": amount,
		})
		if not bool(unit.get("is_alive", false)):
			result["died"] = true
			result["killer_id"] = str(sd.get("source", ""))
			return result
	# 持续治疗（受疗加成 / 五行相生 / 加时衰减照常生效）
	var hot_ratio := Status.hot_ratio(unit)
	if hot_ratio > 0.0:
		var heal := float(unit.get("max_hp", 0.0)) * hot_ratio * TICK_SECONDS
		var heal_received := 1.0 + float(unit.get("heal_received", 0.0))
		var gen_bonus := Effects.generating_bonus(unit, element_mods)
		var final_heal := heal * heal_received * (1.0 + gen_bonus) * float(modifiers.get("healing", 1.0))
		if final_heal > 0.0:
			var before := float(unit.get("current_hp", 0.0))
			unit["current_hp"] = minf(float(unit.get("max_hp", 0.0)), before + final_heal)
			_record(log, tick, elapsed, "hot_tick", {
				"actor": str(unit.get("id", "")),
				"amount": unit["current_hp"] - before,
			})
	# 计时到期
	for expired in Status.advance(unit, TICK_SECONDS):
		var ed: Dictionary = expired
		_record(log, tick, elapsed, "status_expired", {
			"actor": str(unit.get("id", "")),
			"status": str(ed.get("type", "")),
		})
	return result


## 作用范围判定（我方 side 0）：team=全队；camp=阵营五行元素匹配；profession=职业标签匹配。
static func in_scope(unit: Dictionary, effect: Dictionary, camp_elements: Dictionary) -> bool:
	if int(unit.get("side", 0)) != 0:
		return false
	return Effects.matches_scope(unit, str(effect.get("tag", "")), str(effect.get("target", "team")), camp_elements)


# --- 内部实现 ---

static func _apply_burn(attacker: Dictionary, target: Dictionary, effect: Dictionary, effects: Array, camp_elements: Dictionary, log: Array, tick: int, elapsed: float) -> void:
	if not bool(target.get("is_alive", false)):
		return
	var cfg: Dictionary = Effects.mechanics().get("burn", {})
	var ratio := float(cfg.get("dps_ratio_per_stack", 0.04))
	var max_stacks := int(cfg.get("max_stacks", 3))
	var duration := float(cfg.get("duration", 3.0))
	var stacks_per_hit := maxi(1, int(effect.get("value", 1)))
	var stats: Dictionary = attacker.get("stats", {})
	var per_stack := float(stats.get("atk", 0.0)) * ratio
	var source := str(attacker.get("id", ""))
	var group := source + GROUP_BURN
	# 4 档灼烧扩散：只有「攻击附灼烧 + 灼烧扩散」同时在范围内的单位，其灼烧才可传播。
	var spreadable := false
	for other: Dictionary in effects:
		if str(other.get("effect", "")) == EFFECT_SPREAD and in_scope(attacker, other, camp_elements):
			spreadable = true
	for i in stacks_per_hit:
		Status.add_burn(target, source, group, per_stack, duration, max_stacks, spreadable, true)
	var stacks := 0
	var dps := 0.0
	for st in Status.statuses(target):
		var sd: Dictionary = st
		if str(sd.get("type", "")) == Status.TYPE_BURN and str(sd.get("group", "")) == group:
			stacks = int(sd.get("stacks", 0))
			dps = float(sd.get("dps", 0.0))
	_record(log, tick, elapsed, "burn_applied", {
		"actor": source,
		"target": str(target.get("id", "")),
		"stacks": stacks,
		"dps": dps,
	})


static func _apply_heal_over_time(effect: Dictionary, units: Array, camp_elements: Dictionary, log: Array) -> void:
	var cfg: Dictionary = Effects.mechanics().get("heal_over_time", {})
	var duration := float(cfg.get("duration", 4.0))
	var ratio := float(effect.get("value", 0.0))
	for unit: Dictionary in units:
		if not in_scope(unit, effect, camp_elements):
			continue
		Status.add_hot(unit, ratio, duration)
		_record(log, 0, 0.0, "heal_over_time", {
			"actor": str(unit.get("id", "")),
			"ratio": ratio,
			"duration": duration,
		})


static func _apply_charge(effect: Dictionary, units: Array, camp_elements: Dictionary, log: Array) -> void:
	var cells := int(effect.get("value", 1))
	var max_cells := int(Effects.mechanics().get("charge", {}).get("max_cells", 3))
	cells = clampi(cells, 0, max_cells)
	if cells <= 0:
		return
	for unit: Dictionary in units:
		if not in_scope(unit, effect, camp_elements):
			continue
		var enemies: Array = []
		for other: Dictionary in units:
			if int(other.get("side", 0)) != int(unit.get("side", 0)):
				enemies.append(other)
		var target: Variant = Targets.nearest_enemy(unit, enemies)
		if target == null:
			continue
		var cell: Vector2i = unit.get("cell", Vector2i.ZERO)
		var goal: Vector2i = target.get("cell", Vector2i.ZERO)
		for i in cells:
			cell = _step_towards(cell, goal)
		unit["cell"] = cell
		_record(log, 0, 0.0, "charge", {
			"actor": str(unit.get("id", "")),
			"target": str(target.get("id", "")),
			"cell": [cell.x, cell.y],
		})


static func _apply_jump(effect: Dictionary, units: Array, camp_elements: Dictionary, board: Dictionary, log: Array) -> void:
	var rows := int(board.get("rows", 2))
	var row := clampi(int(effect.get("value", 1)), 0, maxi(0, rows - 1))
	for unit: Dictionary in units:
		if not in_scope(unit, effect, camp_elements):
			continue
		var cell: Vector2i = unit.get("cell", Vector2i.ZERO)
		unit["cell"] = Vector2i(cell.x, row)
		_record(log, 0, 0.0, "jump_to_backline", {
			"actor": str(unit.get("id", "")),
			"cell": [cell.x, row],
		})


## 灼烧扩散目标：同侧、存活、曼哈顿距离 ≤ radius、且该来源尚未灼烧过（同一来源对同一目标只中一次）。
static func _spread_targets(carrier: Dictionary, units: Array, source: String, radius: int, max_targets: int) -> Array:
	var side := int(carrier.get("side", 0))
	var origin: Vector2i = carrier.get("cell", Vector2i.ZERO)
	var candidates: Array = []
	for other: Dictionary in units:
		if int(other.get("side", 0)) != side:
			continue
		if not bool(other.get("is_alive", false)):
			continue
		if str(other.get("id", "")) == str(carrier.get("id", "")):
			continue
		var distance := Targets.grid_distance(origin, other.get("cell", Vector2i.ZERO))
		if distance > radius:
			continue
		if _has_burn_from(other, source):
			continue
		if Status.has_spread_source(other, source):
			continue
		candidates.append({"unit": other, "distance": distance})
	candidates.sort_custom(func(a, b): return int((a as Dictionary).get("distance", 0)) < int((b as Dictionary).get("distance", 0)))
	var out: Array = []
	for c in candidates:
		out.append((c as Dictionary)["unit"])
		if out.size() >= max_targets:
			break
	return out


static func _has_burn_from(unit: Dictionary, source: String) -> bool:
	for st in Status.statuses(unit):
		var sd: Dictionary = st
		if str(sd.get("type", "")) == Status.TYPE_BURN and str(sd.get("source", "")) == source:
			return true
	return false


## 朝目标走一格（先走曼哈顿距离较大的轴；同距先走 x 轴——固定序）。
static func _step_towards(from_cell: Vector2i, to_cell: Vector2i) -> Vector2i:
	var dx := to_cell.x - from_cell.x
	var dy := to_cell.y - from_cell.y
	if absi(dx) >= absi(dy):
		if dx != 0:
			return Vector2i(from_cell.x + signi(dx), from_cell.y)
	elif dy != 0:
		return Vector2i(from_cell.x, from_cell.y + signi(dy))
	return from_cell


static func _record(log: Array, tick: int, elapsed: float, event_type: String, fields: Dictionary) -> void:
	var event := {
		"tick": tick,
		"time": roundf(elapsed * 10000.0) / 10000.0,
		"type": event_type,
	}
	event.merge(fields, true)
	log.append(event)
