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

## T13d A1：已实装的主动技能 effect_type 清单（10 种 = 7 个新实装 + 3 个语义补全）。
const SKILL_EFFECTS := [
	"dash_damage", "blink_strike", "piercing_shot", "multi_shot",
	"single_burst_armor_break", "aoe_magic_burn", "shield_and_cleanse",
	"taunt_shield", "cleanse_allies_weaken_enemies", "heal_over_time",
]

## T13d A1：target_rule 清单（8 种）——并列一律按单位数组序取第一个。
const RULE_NEAREST := "nearest_enemy"
const RULE_BACKLINE_LOW_HP := "enemy_backline_lowest_hp"
const RULE_HIGHEST_ATK := "enemy_highest_atk"
const RULE_CLUSTER := "enemy_cluster_aoe"
const RULE_ALL_ALLIES := "all_allies"
const RULE_ALL_BOTH := "all_allies_and_enemies"
const RULE_ALLY_LOW_HP := "ally_lowest_hp"
const RULE_SELF_AROUND := "self_around_enemies"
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
		# 部署格 = 玩家摆位（任何开战位移之前的逻辑 cell）；只读快照，供 require_row 判定用。
		unit["deploy_cell"] = unit.get("cell", Vector2i.ZERO)

	# T10：开战瞬间的 mechanic / event（牧者回合开始治疗、冲锋突进、斥候跳后排）。
	Mechanics.apply_battle_start(units, all_mechanics, camp_elements, board, log)
	# T13d A2：角色被动开战瞬间生效（移速光环 / 受疗光环 / 意图侦察 / 减伤来源登记）。
	_apply_passive_battle_start(units, log)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var final_tick := 0
	var elapsed := 0.0
	var overtime_logged := false
	# 阶段 4a（A1-14）：tick 步长与上限改读 balance.combat（缺省回退原常量）。
	var step_sec := tick_seconds()
	var tick_limit := max_ticks()
	for tick in range(1, tick_limit + 1):
		final_tick = tick
		elapsed = float(tick) * step_sec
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
			_tick_attack(unit, enemies, board, tick, elapsed, log, rng, modifiers, element_mods, all_mechanics, camp_elements)
			if _has_living(enemies):
				# T13d A1：技能需要「全体单位」（群体目标）与战场尺寸（位移落点），一并传入。
				_tick_skill(unit, enemies, units, board, tick, elapsed, log, rng, modifiers, element_mods, all_mechanics, camp_elements)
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
	unit["buff_remaining"] = float(unit.buff_remaining) - tick_seconds()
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
	var interval := move_interval(unit)
	var step_cells := maxi(1, int(cfg.get("cells_per_step", 1)))
	# T13d A2b：移动计时改「累积余数」——计数不再钳到 0，负值 = 本 tick 的超出量（欠账）。
	#   - 本 tick 开头计数已 ≤ EPS（本来就该动）→ 视为「准时」，不欠账；
	#   - 越过零点才动（计数 > EPS）→ 把超出量并进下一轮间隔（+= interval），余数不丢；
	#   - 本 tick 没移动（够得着 / 无敌可打 / 被挡）→ 计数归零，下 tick 立刻重试（不累积欠账）。
	# 不变量：间隔恰为 tick 整数倍时（如 balance 的 0.5s ÷ 0.1s），逐 tick 行为与改动前完全一致；
	# 间隔非整数倍时（如移速被动 0.5 ÷ 1.2 = 0.4167s），超出量带入下一轮 → 移速真正生效。
	var remaining := float(unit.get("move_remaining", 0.0))
	var ready_now := remaining <= EPSILON
	remaining -= tick_seconds()
	unit["move_remaining"] = remaining
	if remaining > EPSILON:
		return
	if not _has_living(enemies):
		unit["move_remaining"] = 0.0
		return
	# 够得着就不动（射程口径含技能位移格数，与 _tick_skill 一致）。
	# T13d A1：尊重嘲讽——嘲讽者在射程外时也算「够不着」，照常向嘲讽者靠近。
	var rows := maxi(1, int(board.get("rows", 4)))
	var cols := maxi(1, int(board.get("cols", 7)))
	if Targets.nearest_enemy(unit, enemies, _effective_reach(unit), true, rows) != null:
		unit["move_remaining"] = 0.0
		return
	var target: Variant = Targets.nearest_enemy(unit, enemies, INF, true, rows)
	if target == null:
		unit["move_remaining"] = 0.0
		return
	# 所在侧（board_side）：跨到敌方棋盘的单位按其实际所在侧算移动边界。
	var side := Targets.board_side_of(unit)
	var occupied := Targets.occupied_cells(units, rows)
	var from_cell: Vector2i = unit.get("cell", Vector2i.ZERO)
	var to_cell := from_cell
	var target_side := Targets.board_side_of(target)
	for i in step_cells:
		var next_cell := Targets.step_towards(side, to_cell, target_side, target.get("cell", Vector2i.ZERO), rows, cols, occupied)
		if next_cell == to_cell:
			break
		to_cell = next_cell
	if to_cell == from_cell:
		unit["move_remaining"] = 0.0
		return
	unit["cell"] = to_cell
	# 累积余数：超出量（欠账）带进下一轮；准时触发不欠账（与改动前逐 tick 一致）。
	unit["move_remaining"] = interval if ready_now else remaining + interval
	var fields := {}
	fields.merge(EventLog.actor_fields(unit))
	fields.merge(EventLog.move_fields(from_cell, to_cell))
	_record(log, tick, elapsed, "move", fields)


## T13d A2：有效移动间隔（秒）= balance move.interval_sec ÷ 移速被动倍率。
## 移速被动（move_speed_buff）语义：移动间隔 × 1/(1+value)。
## 无移速被动时与改动前完全一致（倍率恒为 1）。
static func move_interval(unit: Dictionary) -> float:
	var cfg: Dictionary = Effects.mechanics().get("move", {})
	var interval := maxf(0.05, float(cfg.get("interval_sec", 0.5)))
	return maxf(0.05, interval / Status.move_speed_multiplier(unit))


## 有效射程：普攻射程 + 技能位移格数（口径同 _tick_skill 的 dash_damage）。
static func _effective_reach(unit: Dictionary) -> float:
	var stats: Dictionary = unit.get("stats", {})
	var reach := float(stats.get("range", 1.0))
	var active: Dictionary = unit.get("skill_active", {})
	if str(active.get("effect_type", "")) == "dash_damage":
		reach += maxf(0.0, float(active.get("params", {}).get("dash_cells", 0.0)))
	return reach


static func _tick_attack(unit: Dictionary, enemies: Array, board: Dictionary, tick: int, elapsed: float, log: Array, rng: RandomNumberGenerator, modifiers: Dictionary, element_mods: Dictionary, mechanic_effects: Array, camp_elements: Dictionary) -> void:
	var speed := (1.0 + float(unit.attack_speed_value) * int(unit.attack_speed_stacks)) * float(modifiers.attack_speed)
	unit["attack_remaining"] = float(unit.attack_remaining) - tick_seconds() * speed
	if float(unit.attack_remaining) > EPSILON:
		return
	var stats: Dictionary = unit.stats
	var interval := maxf(0.05, float(stats.get("atk_interval", 1.0)))
	var rows := maxi(1, int(board.get("rows", 4)))
	while float(unit.attack_remaining) <= EPSILON:
		# T13d A1：普攻目标选择尊重嘲讽（技能目标不受影响）。
		var target: Variant = Targets.nearest_enemy(unit, enemies, float(stats.get("range", 1.0)), true, rows)
		if target == null:
			unit["attack_remaining"] = 0.0
			return
		unit["attack_remaining"] = float(unit.attack_remaining) + interval
		if _roll_dodge(target, rows, tick, elapsed, log, rng):
			continue
		# T1b 乘区顺序固定：基础攻击 × 加时伤害 × (1+相生) × (1+相克) → 护甲减免（破甲计入有效护甲）。
		# T10：攻击增益（击杀强化）计入攻击力项；灼烧附加在命中后结算。
		var gen_bonus := Effects.generating_bonus(unit, element_mods)
		var ov_bonus := Effects.overcoming_bonus(unit, target, element_mods)
		var raw_damage := _effective_atk(unit) * float(modifiers.damage) * (1.0 + gen_bonus) * (1.0 + ov_bonus)
		# T13d A2：减伤乘区（目标身上生效的减伤；无被动来源时乘子恒为 1 → 既有数值不变）。
		raw_damage *= Mechanics.damage_reduction_multiplier(target, log, tick, elapsed)
		# T13d A1：有效破甲 = 攻击方 armor_pen + 目标破甲合计（clamp 0~0.9）。
		var hit := Damage.apply_detailed(target, raw_damage, false, _effective_pen(unit, target))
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
		_apply_on_hit(unit, target, tick, elapsed, log)
		# T10：攻击附灼烧（朱雀 2 档）——命中后施加，敌方受灼烧 DoT。
		Mechanics.on_attack_hit(unit, target, mechanic_effects, camp_elements, log, tick, elapsed)
		_record_death(target, unit, tick, elapsed, log, mechanic_effects, camp_elements, "attack")

## T10：攻击力有效值 = 基础攻击 × (1 + 攻击增益)（击杀强化 buff，combat_status 汇总）。
## T13d A1：同乘区再减攻击削弱 → 基础攻击 × max(0.1, 1 + Σatk_buff − Σatk_debuff)。
static func _effective_atk(unit: Dictionary) -> float:
	var stats: Dictionary = unit.get("stats", {})
	return float(stats.get("atk", 0.0)) * Status.atk_multiplier(unit)


## T1b：hp_regen 光环（玄武·水 tier4）——每秒回复 max_hp×value；
## 受疗加成（heal_received 光环）与五行相生（generating）按受疗方自身元素/阵营判定；
## 加时衰减（modifiers.healing）照旧在其后。
static func _tick_regen(unit: Dictionary, tick: int, elapsed: float, log: Array, element_mods: Dictionary, modifiers: Dictionary) -> void:
	var rate := float(unit.get("hp_regen", 0.0))
	if rate <= 0.0 or not bool(unit.get("is_alive", false)):
		return
	var heal := float(unit.max_hp) * rate * tick_seconds()
	# T13d A2：受疗乘区 = 1 + (羁绊受疗加成 + 被动受疗光环 aura_heal_received)。
	var heal_received := 1.0 + Status.heal_bonus(unit)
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


## A5 阶段 3：`require_row == "back"` 由「逻辑 y == 1」改走 `Targets.is_back_row`（y == rows-1）。
## ⚠️ 本判定在 `rng.randf()` **之前** return → 改判定会改变 rng 消耗次数（属契约变更，随基线重出一并处理）。
static func _roll_dodge(target: Dictionary, rows: int, tick: int, elapsed: float, log: Array, rng: RandomNumberGenerator) -> bool:
	var passive: Dictionary = target.get("skill_passive", {})
	if passive.get("condition", "") != "always" or passive.get("effect", "") != "dodge_when_backline":
		return false
	var params: Dictionary = passive.get("params", {})
	# 【A5 阶段 3】require_row 读**部署时的逻辑 cell**（玩家摆位），不读当前位置：
	# 8 行战场下后排离敌方前排 4 格 > 射程 3，射手开战就前压一格，位置恒离开后排，
	# 读当前位置会让被动 100% 失效（实测 93 个实例被攻击 463 次、dodge_check 触发 0 次）。
	# 2×5 时后排离敌方前排只有 2 格、射手原地不动，两种读法不可区分。
	var deploy_cell: Vector2i = target.get("deploy_cell", target.get("cell", Vector2i.ZERO))
	if params.get("require_row", "") == "back" and not Targets.is_back_row(deploy_cell, rows):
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


## T13d A2：普攻命中后的被动分派（condition = on_hit）。
## - self_atk_speed_buff：既有口径（攻击者自身攻速增益）——字段与事件一字未改。
## - apply_burn_stack：给命中目标叠一层灼烧（group 与羁绊灼烧分开）。
static func _apply_on_hit(unit: Dictionary, target: Dictionary, tick: int, elapsed: float, log: Array) -> void:
	var passive: Dictionary = unit.get("skill_passive", {})
	if passive.is_empty():
		return
	if str(passive.get("condition", "")) != "on_hit":
		return
	var params: Dictionary = passive.get("params", {})
	match str(passive.get("effect", "")):
		"self_atk_speed_buff":
			_apply_self_atk_speed_buff(unit, params, tick, elapsed, log)
		"apply_burn_stack":
			_apply_passive_burn_stack(unit, target, params, tick, elapsed, log)


## 既有口径：攻击者自身攻速增益（单位字段 + status_applied 事件，语义与改动前一致）。
static func _apply_self_atk_speed_buff(unit: Dictionary, params: Dictionary, tick: int, elapsed: float, log: Array) -> void:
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


## T13d A2：apply_burn_stack（赤尾羊）——普攻命中后给目标叠一层灼烧。
## dps_per_stack = 有效攻击 × params.dps_ratio_per_stack；持续时间取 balance 灼烧口径；
## group 与羁绊灼烧**分开**（Mechanics.GROUP_BURN_PASSIVE），事件走既有 burn_applied。
static func _apply_passive_burn_stack(unit: Dictionary, target: Dictionary, params: Dictionary, tick: int, elapsed: float, log: Array) -> void:
	if target.is_empty() or not bool(target.get("is_alive", false)):
		return
	var ratio := float(params.get("dps_ratio_per_stack", 0.0))
	if ratio <= 0.0:
		return
	var cfg: Dictionary = Effects.mechanics().get("burn", {})
	var duration := float(cfg.get("duration", 3.0))
	if duration <= 0.0:
		return
	var max_stacks := maxi(1, int(params.get("max_stacks", 1)))
	var dps_per_stack := _effective_atk(unit) * ratio
	Mechanics.apply_passive_burn(unit, target, dps_per_stack, duration, max_stacks, log, tick, elapsed)


# ---------------------------------------------------------------- T13d A2 角色被动
#
# 8 个 `skill_passive` 的实装入口（每个单位只有一个被动，按 effect 分派）。
# - 事件契约：**不新增事件 type**——新语义挂在既有 type 上
#   （`status_applied` 的新 status 值：move_speed_buff / aura_heal_received /
#   damage_reduction / intent_reveal；既有 burn_applied / burn_spread / atk_buff_applied）。
# - 确定性：无 time / os 熵；RNG 只用于 burn_spread 的概率判定（消耗顺序按技能目标数组序）；
#   遍历一律按数组序；并列取数组序第一个。

## 开战瞬间的一次性被动（condition = always / battle_start）。
## - move_speed_buff：自身移动间隔 ÷ (1+value)（同一条只施加一次）。
## - aura_heal_received：全队受疗加成 +value（与牧土羁绊受疗加成相加）。
## - aura_protect_low_hp_ally：登记减伤来源（友方血量低于阈值时吃减伤）。
## - damage_reduction_when_low：登记自身减伤来源（血量低于阈值时吃减伤）。
## - reveal_enemy_intent：产出「敌方主攻单位」预测数据（显示留给 A3）。
static func _apply_passive_battle_start(units: Array, log: Array) -> void:
	for unit: Dictionary in units:
		var passive: Dictionary = unit.get("skill_passive", {})
		if passive.is_empty():
			continue
		var condition := str(passive.get("condition", ""))
		var effect := str(passive.get("effect", ""))
		var params: Dictionary = passive.get("params", {})
		if effect == "move_speed_buff" and condition == "always":
			_apply_move_speed_buff(unit, params, log)
		elif effect == "aura_heal_received" and condition == "always":
			_apply_aura_heal_received(unit, units, params, log)
		elif effect == "aura_protect_low_hp_ally" and condition == "always":
			_setup_protect_low_hp_ally(unit, units, params)
		elif effect == "damage_reduction_when_low" and condition == "on_hurt":
			_setup_self_damage_reduction(unit, params)
		elif effect == "reveal_enemy_intent" and condition == "battle_start":
			_apply_reveal_enemy_intent(unit, units, log)


## 移速被动（斥候）：移动间隔 × 1/(1+value)。同一单位只一条，不叠多次。
static func _apply_move_speed_buff(unit: Dictionary, params: Dictionary, log: Array) -> void:
	var value := float(params.get("value", 0.0))
	if value <= 0.0:
		return
	if not Status.add_move_speed_buff(unit, value):
		return
	var fields := {}
	fields.merge(EventLog.actor_fields(unit))
	fields["status"] = "move_speed_buff"
	fields["value"] = value
	_record(log, 0, 0.0, "status_applied", fields)


## 受疗光环被动（牧者）：全队受疗加成 +value（与牧土羁绊受疗加成相加）。
static func _apply_aura_heal_received(unit: Dictionary, units: Array, params: Dictionary, log: Array) -> void:
	var value := float(params.get("value", 0.0))
	if value <= 0.0:
		return
	var radius := str(params.get("radius", "team"))
	var side := int(unit.get("side", 0))
	for other: Dictionary in units:
		if int(other.get("side", 0)) != side:
			continue
		if radius != "team" and int(other.get("index", -1)) != int(unit.get("index", -1)):
			continue
		Status.add_aura_heal_received(other, value)
		var fields := {}
		fields.merge(EventLog.actor_fields(unit))
		fields.merge(EventLog.target_fields(other))
		fields["status"] = "aura_heal_received"
		fields["value"] = value
		_record(log, 0, 0.0, "status_applied", fields)


## 减伤光环被动（牧土护卫）：登记「友方血量低于阈值时吃减伤」的来源条目。
## 阈值在每次伤害结算时判定（不落状态条目）。
static func _setup_protect_low_hp_ally(unit: Dictionary, units: Array, params: Dictionary) -> void:
	var threshold := clampf(float(params.get("hp_threshold", 0.0)), 0.0, 1.0)
	var reduction := clampf(float(params.get("damage_reduction", 0.0)), 0.0, 0.9)
	if reduction <= 0.0:
		return
	var side := int(unit.get("side", 0))
	for other: Dictionary in units:
		if int(other.get("side", 0)) != side:
			continue
		_add_damage_reduction_source(other, unit, threshold, reduction)


## 自身低血减伤被动（玄武护卫）：登记自身减伤来源（血量低于阈值时吃减伤）。
static func _setup_self_damage_reduction(unit: Dictionary, params: Dictionary) -> void:
	var threshold := clampf(float(params.get("hp_threshold", 0.0)), 0.0, 1.0)
	var reduction := clampf(float(params.get("reduction", 0.0)), 0.0, 0.9)
	if reduction <= 0.0:
		return
	_add_damage_reduction_source(unit, unit, threshold, reduction)


## 登记一条减伤来源（护卫 → 被保护单位）。
static func _add_damage_reduction_source(target: Dictionary, protector: Dictionary, threshold: float, reduction: float) -> void:
	var sources: Array = target.get("damage_reduction_sources", [])
	sources.append({
		"unit": protector,
		"source_index": int(protector.get("index", -1)),
		"threshold": threshold,
		"reduction": reduction,
	})
	target["damage_reduction_sources"] = sources


## 意图侦察被动（玄武谋士）：开战瞬间产出「敌方主攻单位」预测（战斗层只出数据，显示留给 A3）。
## 目标 = 敌方 stats.atk 最高者（并列取单位数组序第一个）；无敌方则不发。
static func _apply_reveal_enemy_intent(unit: Dictionary, units: Array, log: Array) -> void:
	var side := int(unit.get("side", 0))
	var best: Dictionary = {}
	var best_atk := -INF
	for other: Dictionary in units:
		if int(other.get("side", 0)) == side:
			continue
		if not bool(other.get("is_alive", false)):
			continue
		var ostats: Dictionary = other.get("stats", {})
		var oatk := float(ostats.get("atk", 0.0))
		if oatk > best_atk:
			best_atk = oatk
			best = other
	if best.is_empty():
		return
	var fields := {}
	fields.merge(EventLog.actor_fields(unit))
	fields.merge(EventLog.target_fields(best))
	fields["status"] = "intent_reveal"
	_record(log, 0, 0.0, "status_applied", fields)


## 击杀被动（白虎突击）：击杀者自身获得短时攻击增益。
## 与白虎 4 档羁绊**同名但独立**——羁绊走 Mechanics.on_kill，本条读 killer.skill_passive，
## 两者各施加一次（叠加）。
static func _apply_passive_on_kill(killer: Dictionary, log: Array, tick: int, elapsed: float) -> void:
	var passive: Dictionary = killer.get("skill_passive", {})
	if passive.is_empty():
		return
	if str(passive.get("condition", "")) != "on_kill":
		return
	if str(passive.get("effect", "")) != "atk_buff_short":
		return
	var params: Dictionary = passive.get("params", {})
	var value := float(params.get("value", 0.0))
	var duration := float(params.get("duration", 0.0))
	if value <= 0.0 or duration <= 0.0:
		return
	Status.add_atk_buff(killer, value, duration)
	var fields := {}
	fields.merge(EventLog.actor_fields(killer))
	fields["value"] = value
	fields["duration"] = duration
	_record(log, tick, elapsed, "atk_buff_applied", fields)


## 技能命中被动（朱雀谋士 burn_spread）：技能命中后按 spread_chance 概率，
## 把该目标身上的灼烧传播给邻近敌方（max_targets = 1）。
## 与朱雀 4 档羁绊的 burn_spread_on_tick（每 tick 触发）是**两条独立路径**，不合并。
## RNG 消耗顺序固定：按技能目标数组序（每个敌方目标消耗一次）。
static func _passive_on_skill_hit(unit: Dictionary, targets: Array, units: Array, log: Array, tick: int, elapsed: float, rng: RandomNumberGenerator) -> void:
	var passive: Dictionary = unit.get("skill_passive", {})
	if passive.is_empty():
		return
	if str(passive.get("condition", "")) != "on_skill_hit":
		return
	if str(passive.get("effect", "")) != "burn_spread":
		return
	var params: Dictionary = passive.get("params", {})
	var chance := clampf(float(params.get("spread_chance", 0.0)), 0.0, 1.0)
	if chance <= 0.0:
		return
	var side := int(unit.get("side", 0))
	var cfg: Dictionary = Effects.mechanics().get("burn_spread", {})
	# T13d A2b：被动路径专用半径 = 技能 AoE 半径 + 1（技能 AoE 圈内的目标都已被同来源灼烧，
	# 半径等于 AoE 半径时几乎不存在合法传播目标）；radius_cells 缺省 → burn_spread.radius + 1。
	# 羁绊路径（Mechanics.tick_spread）仍用 balance 的 burn_spread.radius，不受影响。
	var radius := int(cfg.get("radius", 1)) + 1
	var active: Dictionary = unit.get("skill_active", {})
	var skill_params: Dictionary = active.get("params", {})
	if skill_params.has("radius_cells"):
		radius = int(skill_params.get("radius_cells", 0)) + 1
	var ratio := float(cfg.get("dps_ratio", 0.5))
	var duration := float(Effects.mechanics().get("burn", {}).get("duration", 3.0))
	for t in targets:
		var target: Dictionary = t
		if int(target.get("side", 0)) == side:
			continue
		# RNG 消耗顺序固定（按技能目标数组序）：无论后续是否传播都先消耗一次。
		var roll := rng.randf()
		if roll >= chance:
			continue
		if not bool(target.get("is_alive", false)):
			continue
		var burn := _first_burn(target)
		if burn.is_empty():
			continue
		var source := str(burn.get("source", ""))
		var source_index := int(burn.get("source_index", -1))
		for spread_target: Dictionary in Mechanics._spread_targets(target, units, source, radius, 1):
			var spread_dps := float(burn.get("dps", 0.0)) * ratio
			Status.add_burn(spread_target, source, source + Mechanics.GROUP_SPREAD,
				spread_dps, duration, 1, false, false, source_index)
			Status.mark_spread_source(spread_target, source)
			var fields := {}
			fields.merge(EventLog.actor_fields(unit))
			fields.merge(EventLog.target_fields(spread_target))
			fields["source"] = source
			fields["source_index"] = source_index
			fields["dps"] = spread_dps
			_record(log, tick, elapsed, "burn_spread", fields)


## 目标身上第一条灼烧条目（数组序；没有则返回空字典）。
static func _first_burn(target: Dictionary) -> Dictionary:
	for st in Status.statuses(target):
		var sd: Dictionary = st
		if str(sd.get("type", "")) == Status.TYPE_BURN:
			return sd
	return {}


## T13d A1：主动技能实装。
## - `target_rule` 真正分派（8 种规则见 _skill_targets）——不再一律打最近敌人。
## - 10 种 `effect_type` 全部实装（7 个新实装 + 3 个语义补全）。
## - 事件契约：**不新增事件 type**，新语义一律挂在既有 type 上（skill / status_applied /
##   status_expired / move / burn_applied），只加字段（shot / pierce / aoe / status /
##   ratio / value / duration / amount / reason / blink）。
## - 确定性：无 time / os 熵；遍历按数组序；并列取数组序第一个；多发按 shot 序消耗 RNG。
static func _tick_skill(unit: Dictionary, enemies: Array, units: Array, board: Dictionary, tick: int, elapsed: float, log: Array, rng: RandomNumberGenerator, modifiers: Dictionary, element_mods: Dictionary, mechanic_effects: Array, camp_elements: Dictionary) -> void:
	var active: Dictionary = unit.skill_active
	if active.is_empty() or active.get("trigger", "") != "cooldown":
		return
	unit["skill_remaining"] = float(unit.skill_remaining) - tick_seconds()
	if float(unit.skill_remaining) > EPSILON:
		return
	var effect := str(active.get("effect_type", ""))
	if effect not in SKILL_EFFECTS:
		return
	var params: Dictionary = active.get("params", {})
	var rule := str(active.get("target_rule", RULE_NEAREST))
	var stats: Dictionary = unit.stats
	var skill_range := float(stats.get("range", 1.0))
	if effect == "dash_damage":
		skill_range += maxf(0.0, float(params.get("dash_cells", 0.0)))
	var rows := maxi(1, int(board.get("rows", 4)))
	var targets := _skill_targets(unit, enemies, units, rule, params, board, skill_range)
	if targets.is_empty():
		# 没有合法目标（不在射程内 / 规则无候选）→ 不消耗冷却，下一 tick 再试（沿用改动前行为）。
		unit["skill_remaining"] = 0.0
		return
	# 冷却在效果结算前锁定（多发 / 穿透的 RNG 与事件顺序因此固定）。
	unit["skill_remaining"] = float(unit.skill_remaining) + maxf(0.0, float(active.get("cooldown", 0.0)))
	match effect:
		"dash_damage":
			_skill_dash(unit, targets[0], units, board, params, tick, elapsed, log, modifiers, element_mods, mechanic_effects, camp_elements)
		"blink_strike":
			_skill_blink(unit, targets[0], units, board, params, tick, elapsed, log, modifiers, element_mods, mechanic_effects, camp_elements)
		"piercing_shot":
			_skill_pierce(unit, targets[0], enemies, board, params, tick, elapsed, log, modifiers, element_mods, mechanic_effects, camp_elements)
		"multi_shot":
			_skill_multi_shot(unit, targets[0], params, rows, tick, elapsed, log, rng, modifiers, element_mods, mechanic_effects, camp_elements)
		"single_burst_armor_break":
			_skill_burst_break(unit, targets[0], params, tick, elapsed, log, modifiers, element_mods, mechanic_effects, camp_elements)
		"aoe_magic_burn":
			_skill_aoe_burn(unit, targets, params, tick, elapsed, log, modifiers, element_mods, mechanic_effects, camp_elements)
		"shield_and_cleanse":
			_skill_shield_cleanse(unit, targets[0], params, tick, elapsed, log)
		"taunt_shield":
			_skill_taunt_shield(unit, targets, params, tick, elapsed, log)
		"cleanse_allies_weaken_enemies":
			_skill_cleanse_weaken(unit, targets, params, tick, elapsed, log)
		"heal_over_time":
			_skill_heal_over_time(unit, targets, params, tick, elapsed, log)
	# T13d A2：技能命中后的被动（burn_spread，condition = on_skill_hit）——
	# RNG 消耗顺序按技能目标数组序（固定，不依赖 Dictionary 迭代序）。
	_passive_on_skill_hit(unit, targets, units, log, tick, elapsed, rng)


## 技能目标选取（8 种 target_rule；并列一律取单位数组序第一个）。
## - nearest_enemy：沿用 Targets.nearest_enemy（受 skill_range 约束）。
## - enemy_backline_lowest_hp：敌方**当前最远存活那一行**里 current_hp 最低者（裁决 P-1a）。
##   T13d A1 裁决：闪现是位移技能（位移不受 dash_cells 限制），**不设射程门槛**——
##   4 行战场上我方最近只能到战场 row2，敌方后排恒在 row0（曼哈顿 ≥2），
##   若按 melee 射程门槛该技能将永不释放（与 G14-1「10 只羊各释放一次」冲突）。
##   【A5 阶段 3】8 行下「不设门槛」这条**保持不变**（裁决 P-2）：门槛是限制条件，
##   而实测瓶颈是零目标（见 `_backline_lowest_hp` 头注），加门槛只会让 0 更 0。
## - enemy_highest_atk：射程内 stats.atk 最高者（射程门槛与 nearest_enemy 同口径）。
## - enemy_cluster_aoe：敌方最密集格（半径 params.radius_cells）内的全部敌方。
## - all_allies：全体存活友方（含施法者自身）。
## - all_allies_and_enemies：全体存活单位（友方在前、敌方在后，各自数组序）。
## - ally_lowest_hp：友方 current_hp 最低者（含自身）。
## - self_around_enemies：以自身为中心、战场曼哈顿 ≤1 的存活敌方。
static func _skill_targets(unit: Dictionary, enemies: Array, units: Array, rule: String, params: Dictionary, board: Dictionary, skill_range: float) -> Array:
	var rows := maxi(1, int(board.get("rows", 4)))
	match rule:
		RULE_BACKLINE_LOW_HP:
			return _backline_lowest_hp(enemies, rows)
		RULE_HIGHEST_ATK:
			return _highest_atk_in_range(unit, enemies, skill_range, rows)
		RULE_CLUSTER:
			return _cluster_targets(enemies, params, rows)
		RULE_ALL_ALLIES:
			return _living_side(units, int(unit.get("side", 0)))
		RULE_ALL_BOTH:
			var out: Array = []
			out.append_array(_living_side(units, int(unit.get("side", 0))))
			out.append_array(_living_side(units, 1 - int(unit.get("side", 0))))
			return out
		RULE_ALLY_LOW_HP:
			return _ally_lowest_hp(units, int(unit.get("side", 0)))
		RULE_SELF_AROUND:
			return _around_enemies(unit, enemies, rows)
		_:
			# nearest_enemy 与未知规则都走最近敌人（未知规则保守回落）。
			var t: Variant = Targets.nearest_enemy(unit, enemies, skill_range, false, rows)
			return [] if t == null else [t]


## 敌方**当前最远存活那一行**里当前血量最低者；并列取数组序第一个。
## 【A5 阶段 3 · 裁决 P-1a】原口径「逻辑 y == rows-1（敌方后排）」在 8 行战场下**恒无目标**：
## 敌方远程（range 3）与我方前排格距 4 > 射程 3，开战首个移动 tick 就前压，后排在 0.10s 内被清空，
## 斥候闪现 50/50 场零释放（A5-1 实测）。
## 改为「存活敌方里战场 row 最小（最靠后）的那一行，行内取最低血」——
## 语义仍是「切后排」，但不依赖「逻辑后排一定有人」。
static func _backline_lowest_hp(enemies: Array, rows: int) -> Array:
	var best: Dictionary = {}
	var best_row := 0
	var found := false
	for enemy: Dictionary in enemies:
		if not bool(enemy.get("is_alive", false)):
			continue
		var battle := Targets.battle_cell(Targets.board_side_of(enemy), enemy.get("cell", Vector2i.ZERO), rows)
		if not found or battle.y < best_row:
			found = true
			best_row = battle.y
			best = enemy
		elif battle.y == best_row and float(enemy.get("current_hp", 0.0)) < float(best.get("current_hp", 0.0)):
			best = enemy
	return [] if best.is_empty() else [best]


## 射程内攻击力最高的敌方；并列取数组序第一个。
static func _highest_atk_in_range(unit: Dictionary, enemies: Array, skill_range: float, rows: int) -> Array:
	var origin := Targets.battle_cell(Targets.board_side_of(unit), unit.get("cell", Vector2i.ZERO), rows)
	var best: Dictionary = {}
	var best_atk := -INF
	for enemy: Dictionary in enemies:
		if not bool(enemy.get("is_alive", false)):
			continue
		var ecell := Targets.battle_cell(Targets.board_side_of(enemy), enemy.get("cell", Vector2i.ZERO), rows)
		if float(Targets.grid_distance(origin, ecell)) > skill_range:
			continue
		var estats: Dictionary = enemy.get("stats", {})
		var eatk := float(estats.get("atk", 0.0))
		if eatk > best_atk:
			best_atk = eatk
			best = enemy
	return [] if best.is_empty() else [best]


## 敌方最密集格：以每个存活敌方为中心，半径 params.radius_cells 内敌方数最多者；
## 并列取数组序第一个；该中心格半径内的全部存活敌方为受影响目标。
static func _cluster_targets(enemies: Array, params: Dictionary, rows: int) -> Array:
	var radius := maxi(0, int(params.get("radius_cells", 0)))
	var center: Dictionary = {}
	var best_count := -1
	for enemy: Dictionary in enemies:
		if not bool(enemy.get("is_alive", false)):
			continue
		var ecell := Targets.battle_cell(Targets.board_side_of(enemy), enemy.get("cell", Vector2i.ZERO), rows)
		var count := 0
		for other: Dictionary in enemies:
			if not bool(other.get("is_alive", false)):
				continue
			var ocell := Targets.battle_cell(Targets.board_side_of(other), other.get("cell", Vector2i.ZERO), rows)
			if Targets.grid_distance(ecell, ocell) <= radius:
				count += 1
		if count > best_count:
			best_count = count
			center = enemy
	if center.is_empty():
		return []
	var ccell := Targets.battle_cell(Targets.board_side_of(center), center.get("cell", Vector2i.ZERO), rows)
	var out: Array = []
	for other: Dictionary in enemies:
		if not bool(other.get("is_alive", false)):
			continue
		var ocell := Targets.battle_cell(Targets.board_side_of(other), other.get("cell", Vector2i.ZERO), rows)
		if Targets.grid_distance(ccell, ocell) <= radius:
			out.append(other)
	return out


## 某阵营全部存活单位（数组序）。
static func _living_side(units: Array, side: int) -> Array:
	var out: Array = []
	for unit: Dictionary in units:
		if int(unit.get("side", 0)) != side:
			continue
		if not bool(unit.get("is_alive", false)):
			continue
		out.append(unit)
	return out


## 友方当前血量最低者（含自身）；并列取数组序第一个。
static func _ally_lowest_hp(units: Array, side: int) -> Array:
	var best: Dictionary = {}
	for unit: Dictionary in units:
		if int(unit.get("side", 0)) != side:
			continue
		if not bool(unit.get("is_alive", false)):
			continue
		if best.is_empty() or float(unit.get("current_hp", 0.0)) < float(best.get("current_hp", 0.0)):
			best = unit
	return [] if best.is_empty() else [best]


## 以自身为中心、战场曼哈顿距离 ≤1 的全部存活敌方。
static func _around_enemies(unit: Dictionary, enemies: Array, rows: int) -> Array:
	var origin := Targets.battle_cell(Targets.board_side_of(unit), unit.get("cell", Vector2i.ZERO), rows)
	var out: Array = []
	for enemy: Dictionary in enemies:
		if not bool(enemy.get("is_alive", false)):
			continue
		var ecell := Targets.battle_cell(Targets.board_side_of(enemy), enemy.get("cell", Vector2i.ZERO), rows)
		if Targets.grid_distance(origin, ecell) <= 1:
			out.append(enemy)
	return out


## 技能伤害原始值（沿用改动前的乘区顺序：有效攻击 × 技能倍率 × 升星倍率 × 加时伤害 ×
## 技能威力光环 × (1+相生) × (1+相克)）。
static func _skill_raw_damage(unit: Dictionary, target: Dictionary, params: Dictionary, modifiers: Dictionary, element_mods: Dictionary, mult_key: String = "damage_mult") -> float:
	var gen_bonus := Effects.generating_bonus(unit, element_mods)
	var ov_bonus := Effects.overcoming_bonus(unit, target, element_mods)
	var skill_power := 1.0 + float(unit.get("skill_power", 0.0))
	var skill_mult := float(unit.get("skill_mult", 1.0))
	return _effective_atk(unit) * float(params.get(mult_key, 1.0)) * skill_mult * float(modifiers.damage) * skill_power * (1.0 + gen_bonus) * (1.0 + ov_bonus)


## 有效破甲比例 = clamp(攻击方 armor_pen + 目标破甲合计, 0, 0.9)（魔法不吃破甲）。
static func _effective_pen(attacker: Dictionary, target: Dictionary) -> float:
	return clampf(float(attacker.get("armor_pen", 0.0)) + Status.armor_break_total(target), 0.0, 0.9)


## 技能伤害结算（物理吃破甲 / 魔法吃魔抗）。
static func _skill_apply_damage(unit: Dictionary, target: Dictionary, raw: float, is_magic: bool,
		log: Array, tick: int, elapsed: float) -> Dictionary:
	# T13d A2：减伤乘区（先减伤、再护甲/魔抗/护盾；无被动来源时乘子恒为 1 → 既有数值不变）。
	raw *= Mechanics.damage_reduction_multiplier(target, log, tick, elapsed)
	if is_magic:
		return Damage.apply_detailed(target, raw, true, 0.0)
	return Damage.apply_detailed(target, raw, false, _effective_pen(unit, target))


## 技能伤害事件（既有 type「skill」+ additive 字段 shot / pierce / aoe）。
static func _record_skill_hit(unit: Dictionary, target: Dictionary, effect: String, hit: Dictionary,
		log: Array, tick: int, elapsed: float, shot: int = 0, pierce: bool = false, aoe: bool = false) -> void:
	var fields := {}
	fields.merge(EventLog.actor_fields(unit))
	fields.merge(EventLog.target_fields(target))
	fields["effect"] = effect
	fields["amount"] = _round4(float(hit.get("hp_damage", 0.0)))
	fields["absorbed"] = _round4(float(hit.get("absorbed", 0.0)))
	fields["target_hp_after"] = _round4(float(target.get("current_hp", 0.0)))
	fields["target_max_hp"] = _round4(float(target.get("max_hp", 0.0)))
	if shot > 0:
		fields["shot"] = shot
	if pierce:
		fields["pierce"] = true
	if aoe:
		fields["aoe"] = true
	_record(log, tick, elapsed, "skill", fields)


## dash_damage（冲锋）：先向目标冲刺最多 dash_cells 格（发既有 move 事件），再结算物理伤害。
static func _skill_dash(unit: Dictionary, target: Dictionary, units: Array, board: Dictionary, params: Dictionary,
		tick: int, elapsed: float, log: Array, modifiers: Dictionary, element_mods: Dictionary,
		mechanic_effects: Array, camp_elements: Dictionary) -> void:
	_dash_towards(unit, target, maxi(0, int(params.get("dash_cells", 0.0))), units, board, tick, elapsed, log)
	var raw := _skill_raw_damage(unit, target, params, modifiers, element_mods)
	var hit := _skill_apply_damage(unit, target, raw, false, log, tick, elapsed)
	_record_skill_hit(unit, target, "dash_damage", hit, log, tick, elapsed)
	_record_death(target, unit, tick, elapsed, log, mechanic_effects, camp_elements, "skill")


## 向目标冲刺最多 cells 格（复用 step_towards + occupied 口径；落点非法则原地不动）。
static func _dash_towards(unit: Dictionary, target: Dictionary, cells: int, units: Array, board: Dictionary,
		tick: int, elapsed: float, log: Array) -> void:
	if cells <= 0:
		return
	var rows := maxi(1, int(board.get("rows", 4)))
	var cols := maxi(1, int(board.get("cols", 7)))
	var occupied := Targets.occupied_cells(units, rows)
	var from_cell: Vector2i = unit.get("cell", Vector2i.ZERO)
	var to_cell := from_cell
	var side := Targets.board_side_of(unit)
	var target_side := Targets.board_side_of(target)
	for i in cells:
		var next_cell := Targets.step_towards(side, to_cell, target_side, target.get("cell", Vector2i.ZERO), rows, cols, occupied)
		if next_cell == to_cell:
			break
		to_cell = next_cell
	if to_cell == from_cell:
		return
	unit["cell"] = to_cell
	var fields := {}
	fields.merge(EventLog.actor_fields(unit))
	fields.merge(EventLog.move_fields(from_cell, to_cell))
	_record(log, tick, elapsed, "move", fields)


## blink_strike（斥候）：闪现到与目标相邻的空格（move 事件带 blink: true），再结算伤害。
## 无合法落点 → 原地不动、照常伤害。
static func _skill_blink(unit: Dictionary, target: Dictionary, units: Array, board: Dictionary, params: Dictionary,
		tick: int, elapsed: float, log: Array, modifiers: Dictionary, element_mods: Dictionary,
		mechanic_effects: Array, camp_elements: Dictionary) -> void:
	var landing := _blink_landing(unit, target, units, board)
	if not landing.is_empty():
		var from_cell: Vector2i = unit.get("cell", Vector2i.ZERO)
		var to_cell: Vector2i = landing.get("cell", from_cell)
		unit["cell"] = to_cell
		var fields := {}
		fields.merge(EventLog.actor_fields(unit))
		fields.merge(EventLog.move_fields(from_cell, to_cell))
		fields["blink"] = true
		_record(log, tick, elapsed, "move", fields)
	var raw := _skill_raw_damage(unit, target, params, modifiers, element_mods)
	var hit := _skill_apply_damage(unit, target, raw, false, log, tick, elapsed)
	_record_skill_hit(unit, target, "blink_strike", hit, log, tick, elapsed)
	_record_death(target, unit, tick, elapsed, log, mechanic_effects, camp_elements, "skill")


## 闪现落点：本方棋盘内**战场曼哈顿距目标最近的空格**（并列取 x 小者，再并列取 y 小者）。
## T13c-2 方案 C：候选集 = 本方 rows × cols 内所有「战场坐标未被占用」的格
## （occupied 含闪现者自身 → 自身原格天然不在候选内；落点恒为本方逻辑 cell，不越出本方棋盘）。
## 已删除 T13d A1 的「与目标**逻辑格**曼哈顿距离 = 1」过滤——跨 side 比逻辑格距在语义上无意义。
## 返回空字典 = 无合法落点（调用方跳过位移、照常结算伤害）。
static func _blink_landing(unit: Dictionary, target: Dictionary, units: Array, board: Dictionary) -> Dictionary:
	var rows := maxi(1, int(board.get("rows", 4)))
	var cols := maxi(1, int(board.get("cols", 7)))
	# 落点所在侧（board_side）：已跨到敌方棋盘的单位继续在敌方棋盘内找落点。
	var side := Targets.board_side_of(unit)
	var tcell: Vector2i = target.get("cell", Vector2i.ZERO)
	var tbattle := Targets.battle_cell(Targets.board_side_of(target), tcell, rows)
	var occupied := Targets.occupied_cells(units, rows)
	var candidates: Array = []
	for x in cols:
		for y in rows:
			var lcell := Vector2i(x, y)
			var lbattle := Targets.battle_cell(side, lcell, rows)
			if occupied.has(lbattle):
				continue
			candidates.append([Targets.grid_distance(lbattle, tbattle), x, y])
	candidates.sort_custom(func(a, b):
		var ad: Array = a
		var bd: Array = b
		if int(ad[0]) != int(bd[0]):
			return int(ad[0]) < int(bd[0])
		if int(ad[1]) != int(bd[1]):
			return int(ad[1]) < int(bd[1])
		return int(ad[2]) < int(bd[2]))
	if candidates.is_empty():
		return {}
	var c: Array = candidates[0]
	return {"cell": Vector2i(int(c[1]), int(c[2]))}


## piercing_shot（射手）：主目标伤害后，沿「攻击者 → 主目标」的格向量方向逐格向后扫
## （最多 2 格），第一个存活的敌方单位作为次级目标（skill 事件带 pierce: true）。
static func _skill_pierce(unit: Dictionary, target: Dictionary, enemies: Array, board: Dictionary, params: Dictionary,
		tick: int, elapsed: float, log: Array, modifiers: Dictionary, element_mods: Dictionary,
		mechanic_effects: Array, camp_elements: Dictionary) -> void:
	var rows := maxi(1, int(board.get("rows", 4)))
	var raw := _skill_raw_damage(unit, target, params, modifiers, element_mods)
	var hit := _skill_apply_damage(unit, target, raw, false, log, tick, elapsed)
	_record_skill_hit(unit, target, "piercing_shot", hit, log, tick, elapsed)
	_record_death(target, unit, tick, elapsed, log, mechanic_effects, camp_elements, "skill")
	var secondary: Variant = _pierce_secondary(unit, target, enemies, rows)
	if secondary == null:
		return
	var sec: Dictionary = secondary
	var raw2 := _skill_raw_damage(unit, sec, params, modifiers, element_mods)
	var hit2 := _skill_apply_damage(unit, sec, raw2, false, log, tick, elapsed)
	_record_skill_hit(unit, sec, "piercing_shot", hit2, log, tick, elapsed, 0, true)
	_record_death(sec, unit, tick, elapsed, log, mechanic_effects, camp_elements, "skill")


## 穿透次级目标：从主目标格起沿格向量方向逐格向后扫（最多 2 格），取第一个存活的敌方单位。
## 格向量为 0（攻击者与主目标同格）→ 无次级目标。
static func _pierce_secondary(unit: Dictionary, target: Dictionary, enemies: Array, rows: int) -> Variant:
	var from_cell := Targets.battle_cell(Targets.board_side_of(unit), unit.get("cell", Vector2i.ZERO), rows)
	var to_cell := Targets.battle_cell(Targets.board_side_of(target), target.get("cell", Vector2i.ZERO), rows)
	var dx := to_cell.x - from_cell.x
	var dy := to_cell.y - from_cell.y
	if dx == 0 and dy == 0:
		return null
	var step := Vector2i(signi(dx), signi(dy))
	var probe := to_cell
	for i in 2:
		probe += step
		for enemy: Dictionary in enemies:
			if not bool(enemy.get("is_alive", false)):
				continue
			var ecell := Targets.battle_cell(Targets.board_side_of(enemy), enemy.get("cell", Vector2i.ZERO), rows)
			if ecell == probe:
				return enemy
	return null


## multi_shot（射手）：对同一目标按 shot 序连续结算 shots 次物理伤害，每次一条 skill 事件
## （带 shot 序号）。每次独立闪避判定（RNG 消耗按 shot 序固定）；目标中途死亡则后续不再结算。
static func _skill_multi_shot(unit: Dictionary, target: Dictionary, params: Dictionary, rows: int,
		tick: int, elapsed: float, log: Array, rng: RandomNumberGenerator, modifiers: Dictionary,
		element_mods: Dictionary, mechanic_effects: Array, camp_elements: Dictionary) -> void:
	var shots := maxi(1, int(params.get("shots", 1)))
	for shot in range(1, shots + 1):
		if not bool(target.get("is_alive", false)):
			break
		if _roll_dodge(target, rows, tick, elapsed, log, rng):
			continue
		var raw := _skill_raw_damage(unit, target, params, modifiers, element_mods, "damage_mult_per_shot")
		var hit := _skill_apply_damage(unit, target, raw, false, log, tick, elapsed)
		_record_skill_hit(unit, target, "multi_shot", hit, log, tick, elapsed, shot)
		_record_death(target, unit, tick, elapsed, log, mechanic_effects, camp_elements, "skill")


## single_burst_armor_break（突击）：单体物理爆发 + 破甲状态。
static func _skill_burst_break(unit: Dictionary, target: Dictionary, params: Dictionary,
		tick: int, elapsed: float, log: Array, modifiers: Dictionary, element_mods: Dictionary,
		mechanic_effects: Array, camp_elements: Dictionary) -> void:
	var raw := _skill_raw_damage(unit, target, params, modifiers, element_mods)
	var hit := _skill_apply_damage(unit, target, raw, false, log, tick, elapsed)
	_record_skill_hit(unit, target, "single_burst_armor_break", hit, log, tick, elapsed)
	_record_death(target, unit, tick, elapsed, log, mechanic_effects, camp_elements, "skill")
	if not bool(target.get("is_alive", false)):
		return
	var ratio := clampf(float(params.get("armor_break_ratio", 0.0)), 0.0, 0.9)
	var duration := maxf(0.0, float(params.get("armor_break_duration", 0.0)))
	if ratio <= 0.0 or duration <= 0.0:
		return
	Status.add_armor_break(target, ratio, duration)
	var fields := {}
	fields.merge(EventLog.actor_fields(unit))
	fields.merge(EventLog.target_fields(target))
	fields["status"] = "armor_break"
	fields["ratio"] = ratio
	fields["duration"] = duration
	_record(log, tick, elapsed, "status_applied", fields)


## aoe_magic_burn（谋士）：对选出的全部敌方各结算一次魔法伤害，并各附一层灼烧。
static func _skill_aoe_burn(unit: Dictionary, targets: Array, params: Dictionary,
		tick: int, elapsed: float, log: Array, modifiers: Dictionary, element_mods: Dictionary,
		mechanic_effects: Array, camp_elements: Dictionary) -> void:
	var burn_ratio := float(params.get("burn_dps_ratio", 0.0))
	var burn_duration := maxf(0.0, float(params.get("burn_duration", 0.0)))
	var max_stacks := int(Effects.mechanics().get("burn", {}).get("max_stacks", 3))
	for t in targets:
		var target: Dictionary = t
		if not bool(target.get("is_alive", false)):
			continue
		var raw := _skill_raw_damage(unit, target, params, modifiers, element_mods)
		var hit := _skill_apply_damage(unit, target, raw, true, log, tick, elapsed)
		_record_skill_hit(unit, target, "aoe_magic_burn", hit, log, tick, elapsed, 0, false, true)
		_record_death(target, unit, tick, elapsed, log, mechanic_effects, camp_elements, "skill")
		if not bool(target.get("is_alive", false)):
			continue
		if burn_ratio <= 0.0 or burn_duration <= 0.0:
			continue
		Mechanics.apply_skill_burn(unit, target, _effective_atk(unit) * burn_ratio, burn_duration, max_stacks, log, tick, elapsed)


## shield_and_cleanse（护卫）：给血量最低友方加护盾（累加进 unit["shield"]），并驱散其 debuff。
static func _skill_shield_cleanse(unit: Dictionary, target: Dictionary, params: Dictionary,
		tick: int, elapsed: float, log: Array) -> void:
	_apply_shield(unit, target, clampf(float(params.get("shield_ratio_max_hp", 0.0)), 0.0, 1.0), tick, elapsed, log)
	if bool(params.get("cleanse_debuffs", false)):
		_cleanse_unit(target, tick, elapsed, log)


## 护盾：累加进既有 unit["shield"] 字段（DamageFormula 已按 shield 吸收并回传 absorbed）。
## 事件走既有 type「status_applied」+ 新字段 status:"shield" / amount。护盾无时长。
static func _apply_shield(caster: Dictionary, target: Dictionary, ratio: float, tick: int, elapsed: float, log: Array) -> void:
	if ratio <= 0.0:
		return
	var amount := float(target.get("max_hp", 0.0)) * ratio
	if amount <= 0.0:
		return
	target["shield"] = maxf(0.0, float(target.get("shield", 0.0))) + amount
	var fields := {}
	fields.merge(EventLog.actor_fields(caster))
	fields.merge(EventLog.target_fields(target))
	fields["status"] = "shield"
	fields["amount"] = _round4(amount)
	_record(log, tick, elapsed, "status_applied", fields)


## 驱散 debuff（burn / atk_debuff / armor_break / taunt）——不动 hot / atk_buff / 护盾。
## 事件走既有 type「status_expired」+ 新字段 reason:"cleanse" / status（被移除的类型）。
## actor = 状态拥有者（与既有 status_expired 口径一致：状态在谁身上过期）。
static func _cleanse_unit(target: Dictionary, tick: int, elapsed: float, log: Array) -> void:
	for removed in Status.cleanse_debuffs(target):
		var rd: Dictionary = removed
		var fields := {}
		fields.merge(EventLog.actor_fields(target))
		fields["status"] = str(rd.get("type", ""))
		fields["reason"] = "cleanse"
		_record(log, tick, elapsed, "status_expired", fields)


## taunt_shield（护卫）：对周围敌方施加嘲讽，自身获得护盾。
static func _skill_taunt_shield(unit: Dictionary, targets: Array, params: Dictionary,
		tick: int, elapsed: float, log: Array) -> void:
	var duration := maxf(0.0, float(params.get("taunt_duration", 0.0)))
	for t in targets:
		var enemy: Dictionary = t
		if not bool(enemy.get("is_alive", false)):
			continue
		if duration <= 0.0:
			continue
		Status.add_taunt(enemy, str(unit.get("id", "")), int(unit.get("index", -1)), duration)
		var fields := {}
		fields.merge(EventLog.actor_fields(unit))
		fields.merge(EventLog.target_fields(enemy))
		fields["status"] = "taunt"
		fields["duration"] = duration
		_record(log, tick, elapsed, "status_applied", fields)
	_apply_shield(unit, unit, clampf(float(params.get("shield_ratio_max_hp", 0.0)), 0.0, 1.0), tick, elapsed, log)


## cleanse_allies_weaken_enemies（谋士）：全体友方驱散 debuff，全体敌方施加攻击削弱。
static func _skill_cleanse_weaken(unit: Dictionary, targets: Array, params: Dictionary,
		tick: int, elapsed: float, log: Array) -> void:
	var side := int(unit.get("side", 0))
	var value := clampf(float(params.get("enemy_atk_reduction", 0.0)), 0.0, 0.9)
	var duration := maxf(0.0, float(params.get("duration", 0.0)))
	for t in targets:
		var other: Dictionary = t
		if int(other.get("side", 0)) == side:
			if bool(params.get("cleanse_debuffs", false)):
				_cleanse_unit(other, tick, elapsed, log)
			continue
		if value <= 0.0 or duration <= 0.0:
			continue
		Status.add_atk_debuff(other, value, duration)
		var fields := {}
		fields.merge(EventLog.actor_fields(unit))
		fields.merge(EventLog.target_fields(other))
		fields["status"] = "atk_debuff"
		fields["value"] = value
		fields["duration"] = duration
		_record(log, tick, elapsed, "status_applied", fields)


## heal_over_time（技能版·牧者）：全体友方挂持续治疗。
## 总量 = 施法者有效攻击 × heal_ratio_atk × skill_mult，在 duration 秒内均摊；
## 换算成既有 hot 状态的 ratio（每秒回复 max_hp × ratio）——受疗加成 / 相生 / 加时衰减照常生效。
## 与羁绊版 heal_over_time（Mechanics._apply_heal_over_time）是两条独立路径。
static func _skill_heal_over_time(unit: Dictionary, targets: Array, params: Dictionary,
		tick: int, elapsed: float, log: Array) -> void:
	var duration := maxf(0.0, float(params.get("duration", 0.0)))
	if duration <= 0.0:
		return
	var total := _effective_atk(unit) * float(params.get("heal_ratio_atk", 0.0)) * float(unit.get("skill_mult", 1.0))
	for t in targets:
		var ally: Dictionary = t
		var max_hp := float(ally.get("max_hp", 0.0))
		if max_hp <= 0.0:
			continue
		var ratio := total / (max_hp * duration)
		Status.add_hot(ally, ratio, duration)
		var fields := {}
		fields.merge(EventLog.actor_fields(unit))
		fields.merge(EventLog.target_fields(ally))
		fields["status"] = "hot"
		fields["ratio"] = ratio
		fields["duration"] = duration
		_record(log, tick, elapsed, "status_applied", fields)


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
		# T13d A2：角色自带的 on_kill 被动（与同名羁绊各施加一次 → 叠加）。
		_apply_passive_on_kill(killer, log, tick, elapsed)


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


## 加时赛修正（阶段 4a · A1-14：数值改读 balance.combat，原硬编码常量已废止）。
## 读不到配置时回退到原硬编码值（25.0 / 15.0 / 33.0 / 1.08），保证旧断言与旧行为不破。
## ⚠️ tests/smoke.gd 的 G11-1 硬断言 `overtime_start 的 time = 25.0` —— 改 balance.combat.overtime_start_sec 必须同步该断言。
static func overtime_modifiers(elapsed: float) -> Dictionary:
	var cfg: Dictionary = _combat_config()
	var start := float(cfg.get("overtime_start_sec", OVERTIME_START))
	var window := float(cfg.get("overtime_max_sec", OVERTIME_WINDOW))
	var cc_at := float(cfg.get("overtime_cc_immune_after_sec", OVERTIME_CC_IMMUNE_AT))
	var dmg_mult := float(cfg.get("overtime_dmg_mult_per_sec", 1.08))
	var heal_decay := float(cfg.get("overtime_heal_decay_per_sec", 0.10))
	var heal_cap := float(cfg.get("overtime_heal_decay_cap", 0.60))
	var level := 0
	if elapsed >= start:
		var overtime_elapsed := clampf(elapsed - start, 0.0, window)
		level = mini(15, int(floor(overtime_elapsed + EPSILON)) + 1)
	var damage := 1.0 if level == 0 else pow(dmg_mult, float(level))
	return {
		"level": level,
		"damage": damage,
		"attack_speed": damage,
		"healing": maxf(1.0 - heal_cap, 1.0 - heal_decay * float(level)),
		"cc_immune": elapsed >= cc_at,
	}


## balance.combat 配置段（阶段 4a · A1-14：让 12 个键从死配置变活配置）。
## DataRegistry 不可用时返回空字典 → 调用方回退硬编码默认值。
static func _combat_config() -> Dictionary:
	var root := Engine.get_main_loop()
	if root == null:
		return {}
	var registry: Node = root.root.get_node_or_null("DataRegistry")
	if registry == null:
		return {}
	var balance: Variant = registry.get("balance")
	if balance is Dictionary:
		return (balance as Dictionary).get("combat", {})
	return {}


## tick 步长（阶段 4a · A1-14：读 balance.combat.tick_sec，缺省 0.1）。
static func tick_seconds() -> float:
	return float(_combat_config().get("tick_sec", TICK_SECONDS))


## 最大 tick 数（阶段 4a · A1-14：读 balance.combat.time_limit_sec / tick_sec，缺省 400）。
static func max_ticks() -> int:
	var cfg := _combat_config()
	var limit := float(cfg.get("time_limit_sec", 40.0))
	var step := float(cfg.get("tick_sec", TICK_SECONDS))
	if step <= 0.0:
		return MAX_TICKS
	return maxi(1, int(roundf(limit / step)))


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
