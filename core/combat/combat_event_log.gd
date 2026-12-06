class_name CombatEventLog
extends RefCounted
## 战斗事件流契约（T13a · A1-1）：事件字段的统一构造与取整口径。
##
## 职责边界：
## - `record()` 是**唯一**的事件落盘点：基础键 tick / time / type 先写入，业务字段再逐键写入；
##   业务字段里的浮点一律按 4 位取整——模拟器侧与机制层共用这一套口径（原先两套不一致）。
## - `actor_fields()` / `target_fields()` 生成「单位引用」字段（id / side / 逻辑 cell），
##   供事件带上敌我归属与坐标——敌我可能抽到同一个角色 id，回放器必须按 (side, id) 定位。
## - T13a A1b：单位引用追加**实例序号** `actor_index` / `target_index`（单位在 units_a /
##   units_b 数组中的下标）——同侧可以同时上两张同名卡，(side, id) 仍不唯一，
##   (side, index) 才是唯一键。纯新增字段：既有字段名与语义一律不动（A2 回放器按字段名读）。
## - 位移事件一律带 `from_cell` / `to_cell`（逻辑 cell，不做战场映射）。
## - 字段名不得与基础键 tick / time / type 冲突（写入会覆盖基础键），冲突时跳过并告警。
##
## 坐标约定：`cell` 字段一律是**逻辑 cell**（双方各 rows × cols 棋盘内的 [x, y]，A5 阶段 3 起每方 4×7）；
## 战场坐标换算见 TargetSelector.battle_cell（战场 2×rows 行 × cols 列）。

const EPSILON := 0.000001
const BASE_KEYS := ["tick", "time", "type"]


## 4 位取整（负零归零）。
static func round4(value: float) -> float:
	var rounded := roundf(value * 10000.0) / 10000.0
	return 0.0 if absf(rounded) <= EPSILON else rounded


## 逻辑 cell → [x, y]。
static func cell_array(cell: Vector2i) -> Array:
	return [cell.x, cell.y]


## 单位引用字段（事件里的 actor）：id + side + 实例序号 + 当前逻辑格。
## T13a A1b：`actor_index` = 单位在 units_a / units_b 数组中的下标（归一化时的 index），
## 同侧同名多实例时靠它区分；缺字段时为 -1（未知）。
static func actor_fields(unit: Dictionary) -> Dictionary:
	return {
		"actor": str(unit.get("id", "")),
		"actor_side": int(unit.get("side", 0)),
		"actor_index": int(unit.get("index", -1)),
		"actor_cell": cell_array(unit.get("cell", Vector2i.ZERO)),
	}


## 目标引用字段（事件里的 target）：id + side + 实例序号 + 当前逻辑格。
## T13a A1b：`target_index` 语义同 `actor_index`。
static func target_fields(unit: Dictionary) -> Dictionary:
	return {
		"target": str(unit.get("id", "")),
		"target_side": int(unit.get("side", 0)),
		"target_index": int(unit.get("index", -1)),
		"target_cell": cell_array(unit.get("cell", Vector2i.ZERO)),
	}


## 位移事件字段：起点 + 落点（逻辑 cell）。
static func move_fields(from_cell: Vector2i, to_cell: Vector2i) -> Dictionary:
	return {
		"from_cell": cell_array(from_cell),
		"to_cell": cell_array(to_cell),
	}


## 事件落盘：基础键 + 业务字段（浮点 4 位取整）。
static func record(log: Array, tick: int, elapsed: float, event_type: String, fields: Dictionary = {}) -> void:
	var event := {
		"tick": tick,
		"time": round4(elapsed),
		"type": event_type,
	}
	for key: Variant in fields.keys():
		var name := str(key)
		if BASE_KEYS.has(name):
			push_warning("[CombatEventLog] 事件字段名与基础键冲突，已跳过：" + name)
			continue
		event[name] = _round_value(fields[key])
	log.append(event)


## 浮点按 4 位取整（数组递归；其余类型原样）。
static func _round_value(value: Variant) -> Variant:
	if value is float:
		return round4(value)
	if value is Array:
		var out: Array = []
		for item: Variant in value:
			out.append(_round_value(item))
		return out
	return value
