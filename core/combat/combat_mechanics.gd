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
## - `charge_on_battle_start`（冲锋 tier2，value=冲刺格数）：开战瞬间向最近敌人冲刺，
##   并对冲刺目标造成**冲撞伤害**（裁决 T10-④；数值走 balance.combat_mechanics.charge）。
## - `jump_to_backline`（斥候 tier2）：开战瞬间跳到**敌方后排**（裁决 T10-⑤，GDD「位移绕后突袭」）。
##   原口径 value=目标行号（跳己方后排）已废止 —— 实测该口径下敌方斥候 5 seed 只释放 3 次（近乎无目标）。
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
const EventLog = preload("res://core/combat/combat_event_log.gd")

## 战斗 tick 步长（阶段 4a · A1-14：读 balance.combat.tick_sec，缺省 0.1）。
## 此处不反向 preload combat_simulator 以免环依赖，改用同源配置读取。
const TICK_SECONDS := 0.1


static func tick_seconds() -> float:
	var root := Engine.get_main_loop()
	if root == null:
		return TICK_SECONDS
	var registry: Node = root.root.get_node_or_null("DataRegistry")
	if registry == null:
		return TICK_SECONDS
	var balance: Variant = registry.get("balance")
	if balance is Dictionary:
		return float((balance as Dictionary).get("combat", {}).get("tick_sec", TICK_SECONDS))
	return TICK_SECONDS

const EFFECT_BURN := "attack_apply_burn"
const EFFECT_SPREAD := "burn_spread_on_tick"
const EFFECT_ATK_BUFF := "atk_buff_short"
const EFFECT_HEAL := "heal_over_time"
const EFFECT_CHARGE := "charge_on_battle_start"
const EFFECT_JUMP := "jump_to_backline"

const GROUP_BURN := "#burn"
const GROUP_SPREAD := "#spread"
## T13d A2：角色被动灼烧的独立 group（与羁绊灼烧分开计数——否则抢同一个 group 的层数上限）。
const GROUP_BURN_PASSIVE := "#burn_passive"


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
			_apply_charge(effect, units, camp_elements, board, log)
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


## T13d A1：技能附灼烧（朱雀谋士主动「aoe_magic_burn」）——
## 事件口径**复用 _apply_burn**（burn_applied：source / source_index / stacks / dps），
## 数值口径由调用方按技能口径给出（有效攻击 × burn_dps_ratio），每次施放叠 1 层
## （上限取 balance.json combat_mechanics.burn.max_stacks）。
static func apply_skill_burn(attacker: Dictionary, target: Dictionary, dps_per_stack: float,
		duration: float, max_stacks: int, log: Array, tick: int, elapsed: float) -> void:
	apply_burn_stack(attacker, target, dps_per_stack, duration, max_stacks,
		str(attacker.get("id", "")) + GROUP_BURN, true, log, tick, elapsed)


## T13d A2：角色被动灼烧（apply_burn_stack）——group 与羁绊灼烧**分开**计数。
## 数值口径由调用方给出（有效攻击 × dps_ratio_per_stack），每次命中叠 1 层。
static func apply_passive_burn(attacker: Dictionary, target: Dictionary, dps_per_stack: float,
		duration: float, max_stacks: int, log: Array, tick: int, elapsed: float) -> void:
	apply_burn_stack(attacker, target, dps_per_stack, duration, max_stacks,
		str(attacker.get("id", "")) + GROUP_BURN_PASSIVE, true, log, tick, elapsed)


## 施加灼烧并记 burn_applied 事件（group 由调用方指定——技能 / 被动 / 传播各用各的 group）。
## allow_stack=true：同 group 同 source 叠层（上限 max_stacks）；false：一次性施加（传播用）。
static func apply_burn_stack(attacker: Dictionary, target: Dictionary, dps_per_stack: float,
		duration: float, max_stacks: int, group: String, allow_stack: bool,
		log: Array, tick: int, elapsed: float) -> void:
	if not bool(target.get("is_alive", false)):
		return
	var source := str(attacker.get("id", ""))
	var source_index := int(attacker.get("index", -1))
	Status.add_burn(target, source, group, dps_per_stack, duration, max_stacks, false, allow_stack, source_index)
	var stacks := 0
	var dps := 0.0
	for st in Status.statuses(target):
		var sd: Dictionary = st
		if str(sd.get("type", "")) == Status.TYPE_BURN and str(sd.get("group", "")) == group:
			stacks = int(sd.get("stacks", 0))
			dps = float(sd.get("dps", 0.0))
	var applied_fields := {}
	applied_fields.merge(EventLog.actor_fields(attacker))
	applied_fields.merge(EventLog.target_fields(target))
	applied_fields["source"] = source
	applied_fields["source_index"] = source_index
	applied_fields["stacks"] = stacks
	applied_fields["dps"] = dps
	_record(log, tick, elapsed, "burn_applied", applied_fields)


## T13d A2：减伤乘区（1 − Σ 生效减伤）——**所有伤害入口统一乘**（普攻 / 技能 / 灼烧 DoT）。
## 阈值在调用时判定（不落状态条目）；首次满足阈值时发一条 status_applied
## （status: "damage_reduction"，actor = 护卫，target = 被保护的友方），此后不再重复发。
## 无被动来源时恒返回 1.0（减伤默认 0 → 既有灼烧数值断言不受影响）。
static func damage_reduction_multiplier(unit: Dictionary, log: Array, tick: int, elapsed: float) -> float:
	var sources := Status.damage_reduction_sources(unit)
	if sources.is_empty():
		return 1.0
	var ratio := Status.hp_ratio(unit)
	var notified: Array = unit.get("damage_reduction_notified", [])
	for src in sources:
		var sd: Dictionary = src
		if ratio >= float(sd.get("threshold", 0.0)):
			continue
		var protector: Dictionary = sd.get("unit", {})
		if protector.is_empty():
			continue
		var source_index := int(sd.get("source_index", -1))
		if not notified.has(source_index):
			notified.append(source_index)
			var fields := {}
			fields.merge(EventLog.actor_fields(protector))
			fields.merge(EventLog.target_fields(unit))
			fields["status"] = "damage_reduction"
			fields["value"] = float(sd.get("reduction", 0.0))
			_record(log, tick, elapsed, "status_applied", fields)
	unit["damage_reduction_notified"] = notified
	return 1.0 - Status.damage_reduction(unit)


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
		var fields := {}
		fields.merge(EventLog.actor_fields(killer))
		fields["value"] = value
		fields["duration"] = duration
		_record(log, tick, elapsed, "atk_buff_applied", fields)


## 每 tick 的灼烧传播（朱雀·火 4 档）——确定性：按单位序遍历，传播目标按曼哈顿距离 + 数组序。
## 不消耗 RNG（同来源对同目标只传播一次，传播出的灼烧不再二次传播）。
static func tick_spread(units: Array, effects: Array, camp_elements: Dictionary, log: Array, tick: int, elapsed: float) -> void:
	# T13a A1-4：扩散目标数按 side 分开取（我方与敌方各用自己的档位值，不互相取大）。
	var per_side := {}
	for effect: Dictionary in effects:
		if str(effect.get("effect", "")) == EFFECT_SPREAD:
			var effect_side := int(effect.get("side", 0))
			per_side[effect_side] = maxi(int(per_side.get(effect_side, 0)), int(effect.get("value", 1)))
	if per_side.is_empty():
		return
	var cfg: Dictionary = Effects.mechanics().get("burn_spread", {})
	var radius := int(cfg.get("radius", 1))
	var dps_ratio := float(cfg.get("dps_ratio", 0.5))
	var duration := float(Effects.mechanics().get("burn", {}).get("duration", 3.0))
	for carrier: Dictionary in units:
		if not bool(carrier.get("is_alive", false)):
			continue
		# 扩散档位取**来源方**（施加灼烧的那一方）的值——灼烧永远是跨阵营施加的，
		# 来源方 = 携带者阵营的对面。
		var max_targets := int(per_side.get(1 - int(carrier.get("side", 0)), 0))
		if max_targets <= 0:
			continue
		for st in Status.statuses(carrier):
			var sd: Dictionary = st
			if str(sd.get("type", "")) != Status.TYPE_BURN:
				continue
			if not bool(sd.get("spreadable", false)):
				continue
			var source := str(sd.get("source", ""))
			# T13a A1b：传播出去的灼烧 source 仍是原施加者，实例序号一并带过去。
			var source_index := int(sd.get("source_index", -1))
			var spread_group := source + GROUP_SPREAD
			for target: Dictionary in _spread_targets(carrier, units, source, radius, max_targets):
				var dps := float(sd.get("dps", 0.0)) * dps_ratio
				Status.add_burn(target, source, spread_group, dps, duration, 1, false, false, source_index)
				# 「同一来源对同一目标只传播一次」是整场战斗口径：标记独立于灼烧状态到期。
				Status.mark_spread_source(target, source)
				var spread_fields := {}
				spread_fields.merge(EventLog.actor_fields(carrier))
				spread_fields.merge(EventLog.target_fields(target))
				spread_fields["source"] = source
				spread_fields["source_index"] = source_index
				spread_fields["dps"] = dps
				_record(log, tick, elapsed, "burn_spread", spread_fields)


## 战斗内的状态结算：灼烧 DoT → 持续治疗 → 计时到期（顺序固定，逐单位调用）。
## 返回 {"died": bool, "killer_id": String, "killer_index": int}——灼烧致死时把来源单位 id 与
## 实例序号交回给模拟器做击杀归属（灼烧伤害由 Damage.apply 结算，会把目标 hp 打到 0）。
## T13a A1b：killer_index 让模拟器按 (side, index) 定位真正的施加者（同侧同名多实例不串号）。
static func tick_statuses(unit: Dictionary, element_mods: Dictionary, modifiers: Dictionary, log: Array, tick: int, elapsed: float) -> Dictionary:
	var result := {"died": false, "killer_id": "", "killer_index": -1}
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
		# T13d A2：减伤乘区（灼烧 DoT 同样吃减伤；无被动来源时乘子恒为 1）。
		var amount := dps * tick_seconds()
		amount *= damage_reduction_multiplier(unit, log, tick, elapsed)
		var hit := Damage.apply_detailed(unit, amount, true, 0.0)
		var fields := {}
		fields.merge(EventLog.actor_fields(unit))
		fields.merge(EventLog.target_fields(unit))  # 灼烧伤害落在自身身上
		fields["source"] = str(sd.get("source", ""))
		fields["source_index"] = int(sd.get("source_index", -1))
		fields["amount"] = float(hit.get("hp_damage", 0.0))
		fields["absorbed"] = float(hit.get("absorbed", 0.0))
		fields["target_hp_after"] = float(unit.get("current_hp", 0.0))
		fields["target_max_hp"] = float(unit.get("max_hp", 0.0))
		_record(log, tick, elapsed, "burn_tick", fields)
		if not bool(unit.get("is_alive", false)):
			result["died"] = true
			result["killer_id"] = str(sd.get("source", ""))
			result["killer_index"] = int(sd.get("source_index", -1))
			return result
	# 持续治疗（受疗加成 / 五行相生 / 加时衰减照常生效）
	var hot_ratio := Status.hot_ratio(unit)
	if hot_ratio > 0.0:
		var heal := float(unit.get("max_hp", 0.0)) * hot_ratio * tick_seconds()
		# T13d A2：受疗乘区 = 1 + (羁绊受疗加成 + 被动受疗光环 aura_heal_received)。
		var heal_received := 1.0 + Status.heal_bonus(unit)
		var gen_bonus := Effects.generating_bonus(unit, element_mods)
		var final_heal := heal * heal_received * (1.0 + gen_bonus) * float(modifiers.get("healing", 1.0))
		if final_heal > 0.0:
			var before := float(unit.get("current_hp", 0.0))
			unit["current_hp"] = minf(float(unit.get("max_hp", 0.0)), before + final_heal)
			var fields := {}
			fields.merge(EventLog.actor_fields(unit))
			fields.merge(EventLog.target_fields(unit))  # 持续治疗落在自身身上
			fields["amount"] = unit["current_hp"] - before
			fields["target_hp_after"] = float(unit.get("current_hp", 0.0))
			fields["target_max_hp"] = float(unit.get("max_hp", 0.0))
			_record(log, tick, elapsed, "hot_tick", fields)
	# 计时到期
	for expired in Status.advance(unit, tick_seconds()):
		var ed: Dictionary = expired
		var fields := {}
		fields.merge(EventLog.actor_fields(unit))
		fields["status"] = str(ed.get("type", ""))
		_record(log, tick, elapsed, "status_expired", fields)
	return result


## 作用范围判定：先判阵营归属（T13a A1-4：效果条目带 side 标记，只能作用于本方单位），
## 再判范围——team=全队；camp=阵营五行元素匹配；profession=职业标签匹配。
static func in_scope(unit: Dictionary, effect: Dictionary, camp_elements: Dictionary) -> bool:
	if int(unit.get("side", 0)) != int(effect.get("side", 0)):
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
	# T13a A1b：施加者的实例序号——同侧同名多实例时靠它定位真正的施加者。
	var source_index := int(attacker.get("index", -1))
	var group := source + GROUP_BURN
	# 4 档灼烧扩散：只有「攻击附灼烧 + 灼烧扩散」同时在范围内的单位，其灼烧才可传播。
	var spreadable := false
	for other: Dictionary in effects:
		if str(other.get("effect", "")) == EFFECT_SPREAD and in_scope(attacker, other, camp_elements):
			spreadable = true
	for i in stacks_per_hit:
		Status.add_burn(target, source, group, per_stack, duration, max_stacks, spreadable, true, source_index)
	var stacks := 0
	var dps := 0.0
	for st in Status.statuses(target):
		var sd: Dictionary = st
		if str(sd.get("type", "")) == Status.TYPE_BURN and str(sd.get("group", "")) == group:
			stacks = int(sd.get("stacks", 0))
			dps = float(sd.get("dps", 0.0))
	var applied_fields := {}
	applied_fields.merge(EventLog.actor_fields(attacker))
	applied_fields.merge(EventLog.target_fields(target))
	# T13a A1b：灼烧来源 id + 来源实例序号（灼烧链路统一可解析）。
	applied_fields["source"] = source
	applied_fields["source_index"] = source_index
	applied_fields["stacks"] = stacks
	applied_fields["dps"] = dps
	_record(log, tick, elapsed, "burn_applied", applied_fields)


static func _apply_heal_over_time(effect: Dictionary, units: Array, camp_elements: Dictionary, log: Array) -> void:
	var cfg: Dictionary = Effects.mechanics().get("heal_over_time", {})
	var duration := float(cfg.get("duration", 4.0))
	var ratio := float(effect.get("value", 0.0))
	for unit: Dictionary in units:
		if not in_scope(unit, effect, camp_elements):
			continue
		Status.add_hot(unit, ratio, duration)
		var fields := {}
		fields.merge(EventLog.actor_fields(unit))
		fields["ratio"] = ratio
		fields["duration"] = duration
		_record(log, 0, 0.0, "heal_over_time", fields)


static func _apply_charge(effect: Dictionary, units: Array, camp_elements: Dictionary, board: Dictionary, log: Array) -> void:
	var cells := int(effect.get("value", 1))
	var charge_cfg: Dictionary = Effects.mechanics().get("charge", {})
	var max_cells := int(charge_cfg.get("max_cells", 3))
	cells = clampi(cells, 0, max_cells)
	if cells <= 0:
		return
	var rows := maxi(1, int(board.get("rows", 4)))
	var cols := maxi(1, int(board.get("cols", 7)))
	# 裁决 T10-④：冲锋带**冲撞伤害**（GDD 4A.6「冲向敌方造成冲撞伤害」）。
	# 伤害 = 攻击力 × charge.damage_ratio（balance.combat_mechanics.charge）；
	# 缺字段或 ratio <= 0 时退化为纯位移（不发明数值）。
	var dmg_ratio := float(charge_cfg.get("damage_ratio", 0.0))
	for unit: Dictionary in units:
		if not in_scope(unit, effect, camp_elements):
			continue
		var enemies: Array = []
		for other: Dictionary in units:
			if int(other.get("side", 0)) != int(unit.get("side", 0)):
				enemies.append(other)
		var target: Variant = Targets.nearest_enemy(unit, enemies, INF, false, rows)
		if target == null:
			continue
		# T13a A1-2：位移在**战场坐标**下算（两军对垒），落点必须仍在本方棋盘内且未被占用。
		var occupied := Targets.occupied_cells(units, rows)
		var from_cell: Vector2i = unit.get("cell", Vector2i.ZERO)
		var cell := from_cell
		var unit_side := Targets.board_side_of(unit)
		var tdict: Dictionary = target
		var target_side := Targets.board_side_of(tdict)
		for i in cells:
			var next_cell := Targets.step_towards(unit_side, cell, target_side,
				tdict.get("cell", Vector2i.ZERO), rows, cols, occupied)
			if next_cell == cell:
				break
			cell = next_cell
		var moved := cell != from_cell
		if moved:
			unit["cell"] = cell
		var fields := {}
		fields.merge(EventLog.actor_fields(unit))
		fields.merge(EventLog.target_fields(tdict))
		if moved:
			fields.merge(EventLog.move_fields(from_cell, cell))
		# 冲撞伤害：裁决 T10-④ —— 伤害**不依赖位移成功**（已贴脸时位移为 0 仍要结算伤害，
		# 否则「冲撞伤害」在近战对撞场景恒不触发）。仅当配置了 damage_ratio 且目标存活时结算
		# （物理伤害，走护甲与护盾）。
		if dmg_ratio > 0.0 and bool(tdict.get("is_alive", false)):
			# 攻击力取 stats.atk（与 _apply_burn / 战斗层同源；单位顶层无 atk 键）。
			var usats: Dictionary = unit.get("stats", {})
			var raw := float(usats.get("atk", 0.0)) * dmg_ratio
			var dealt := Damage.apply(tdict, raw, false)
			fields["charge_damage"] = dealt
		if moved or fields.has("charge_damage"):
			_record(log, 0, 0.0, "charge", fields)


static func _apply_jump(effect: Dictionary, units: Array, camp_elements: Dictionary, board: Dictionary, log: Array) -> void:
	var rows := maxi(1, int(board.get("rows", 4)))
	var cols := maxi(1, int(board.get("cols", 7)))
	# 裁决 T10-⑤：跳**敌方后排**（GDD「位移绕后突袭」）。
	# 敌方逻辑 y = rows-1 是敌方后排（战场最远行）；保留原列。
	# 原口径「value = 目标行号（跳己方后排）」已废止 —— 实测敌方斥候 5 seed 只释放 3 次。
	var enemy_back_row := rows - 1
	for unit: Dictionary in units:
		if not in_scope(unit, effect, camp_elements):
			continue
		var side := int(unit.get("side", 0))
		var cell: Vector2i = unit.get("cell", Vector2i.ZERO)
		# 落点：敌方棋盘的后排行、保留原列。
		# 落点合法性：列在本方 cols 内、敌方后排行在敌方棋盘内、且战场格未被占用。
		var to_cell := Vector2i(cell.x, enemy_back_row)
		if to_cell.x < 0 or to_cell.x >= cols or to_cell.y < 0 or to_cell.y >= rows:
			continue
		var occupied := Targets.occupied_cells(units, rows)
		var to_battle := Targets.battle_cell(1 - side, to_cell, rows)
		if occupied.has(to_battle):
			continue
		if to_cell == cell and side == 1:
			continue
		# 单位跨到敌方棋盘：`side`（阵营）不变，新增 `board_side`（站在谁的棋盘上）→ 坐标换算按所在侧。
		unit["cell"] = to_cell
		unit["board_side"] = 1 - side
		var fields := {}
		fields.merge(EventLog.actor_fields(unit))
		fields.merge(EventLog.move_fields(cell, to_cell))
		_record(log, 0, 0.0, "jump_to_backline", fields)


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


## 事件落盘统一走 CombatEventLog（T13a A1-1.8：两套 _record 的取整口径统一为 4 位）。
static func _record(log: Array, tick: int, elapsed: float, event_type: String, fields: Dictionary) -> void:
	EventLog.record(log, tick, elapsed, event_type, fields)
