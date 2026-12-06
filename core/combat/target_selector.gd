class_name TargetSelector
extends RefCounted
## 确定性目标选择：战场坐标下的曼哈顿格距最近者，同距保留数组序。
##
## 坐标模型（T13a · A1-2 / A5 阶段 3）：**存储不变**（双方各 rows × cols 逻辑棋盘），
## 但**距离在战场坐标下算**——战场 2×rows 行 × cols 列：
## 上半 rows 行归敌方（战场 row 0 = 敌方后排 … row rows-1 = 敌方前排），
## 下半 rows 行归我方（战场 row rows = 我方前排 … row 2×rows-1 = 我方后排）。
## - 我方逻辑 y=0 是前排 → 战场 row rows；敌方逻辑 y=0 也是前排 → 战场 row rows-1。
## - 效果：我方前排与敌方前排格距 = 1，`range=1` 的近战可直接打到对面；后排需移动或射程 ≥ 2。
##
## **A5 阶段 3**：`battle_cell` / `logical_cell` / `occupied_cells` / `nearest_enemy` 全部按 `rows` 参数化
## （此前把「我方 +2、敌方 1-y」写死，只对 rows == 2 成立）。`rows` 是**必填参数**而非缺省值 ——
## 漏传会在 GDScript 层直接报「参数不足」，不会静默按 2 行算错。
##
## 纪律：`grid_distance` 保持纯格距函数，只接收已换算的坐标；
## 灼烧扩散是**同侧**传播，用逻辑 cell 的距离（与战场坐标下的同侧距离等价），不做跨侧换算。

## 逻辑 cell → 战场 cell（纯函数；side 1 占战场上半 rows 行，side 0 占下半 rows 行）。
static func battle_cell(side: int, cell: Vector2i, rows: int) -> Vector2i:
	if side == 1:
		return Vector2i(cell.x, rows - 1 - cell.y)
	return Vector2i(cell.x, cell.y + rows)


## 战场 cell → 逻辑 cell（`battle_cell` 的逆映射；越界时返回值不在本方棋盘内，调用方需自行校验）。
static func logical_cell(side: int, battle: Vector2i, rows: int) -> Vector2i:
	if side == 1:
		return Vector2i(battle.x, rows - 1 - battle.y)
	return Vector2i(battle.x, battle.y - rows)


## 前排 = 逻辑 y == 0（贴敌）。行语义的**唯一真源**，UI 不得复刻（沿用 battle_stage 的现行禁令）。
static func is_front_row(cell: Vector2i, _rows: int) -> bool:
	return cell.y == 0


## 后排 = 逻辑 y == rows - 1（最远）。
static func is_back_row(cell: Vector2i, rows: int) -> bool:
	return cell.y == rows - 1


## 中排 = 既非前排也非后排（rows == 2 时恒为空集）。
static func is_mid_row(cell: Vector2i, rows: int) -> bool:
	return cell.y > 0 and cell.y < rows - 1


## 单位**当前所在棋盘侧**（裁决 T10-⑤：斥候可跨到敌方后排）。
## `side` 是**阵营**（决定敌我），`board_side` 是**站在谁的棋盘上**（决定坐标换算）。
## 未跨棋盘的单位没有 `board_side` 键 → 回退 `side`（既有行为逐位不变）。
static func board_side_of(unit: Dictionary) -> int:
	if unit.has("board_side"):
		return int(unit.get("board_side", 0))
	return int(unit.get("side", 0))


## 纯格距（曼哈顿），只接收已换算的坐标。
static func grid_distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## 战场坐标占用表（存活单位；敌我用战场坐标区分，同一战场格即冲突）。
## 坐标换算用**所在侧**（board_side_of）：跨到敌方棋盘的单位按其实际所在侧换算。
static func occupied_cells(units: Array, rows: int) -> Array:
	var out: Array = []
	for unit: Dictionary in units:
		if not bool(unit.get("is_alive", false)):
			continue
		out.append(battle_cell(board_side_of(unit), unit.get("cell", Vector2i.ZERO), rows))
	return out


## 朝目标走一格（战场坐标）：优先缩短行距（朝对方），目标格被占或越界则试缩短列距；
## 都不行则返回原格（原地不动）。
## 落点合法性 = 在**所在侧** rows × cols 棋盘内，且战场坐标未被占用。
## `side` 参数是**所在侧**（board_side）：跨到敌方棋盘的单位按其实际所在侧算边界。
static func step_towards(side: int, cell: Vector2i, target_side: int, target_cell: Vector2i,
		rows: int, cols: int, occupied: Array) -> Vector2i:
	var my_battle := battle_cell(side, cell, rows)
	var target_battle := battle_cell(target_side, target_cell, rows)
	if target_battle.y != my_battle.y:
		var row := my_battle.y + signi(target_battle.y - my_battle.y)
		var candidate := logical_cell(side, Vector2i(my_battle.x, row), rows)
		if _cell_free(candidate, side, rows, cols, occupied):
			return candidate
	if target_battle.x != my_battle.x:
		var col := my_battle.x + signi(target_battle.x - my_battle.x)
		var candidate := logical_cell(side, Vector2i(col, my_battle.y), rows)
		if _cell_free(candidate, side, rows, cols, occupied):
			return candidate
	return cell


## 目标格是否合法且未被占用。
static func _cell_free(cell: Vector2i, side: int, rows: int, cols: int, occupied: Array) -> bool:
	if cell.x < 0 or cell.x >= cols or cell.y < 0 or cell.y >= rows:
		return false
	return not occupied.has(battle_cell(side, cell, rows))


## 最近敌人（曼哈顿最近 + 数组序 tie-break；**无前排优先**）。
## 距离在战场坐标下计算：attacker 与 enemy 各按自身 side 换算。
##
## T13d A1（respect_taunt）：攻击者身上有未到期的嘲讽、且嘲讽者仍存活 → 只把嘲讽者当候选。
## - 嘲讽者在 max_range 内 → 直接返回嘲讽者。
## - 嘲讽者超射程 → 返回 null（够不到嘲讽者就不打别人；_tick_move 会照常向嘲讽者靠近）。
## - 嘲讽者已死 / 嘲讽已到期 → 回落普通最近敌人。
## 嘲讽只影响**普攻目标选择与移动方向**，技能目标仍按 target_rule 走（技能不传 respect_taunt）。
static func nearest_enemy(attacker: Dictionary, enemies: Array, max_range: float, respect_taunt: bool, rows: int) -> Variant:
	var origin := battle_cell(board_side_of(attacker), attacker.get("cell", Vector2i.ZERO), rows)
	if respect_taunt:
		var taunter: Variant = _taunt_candidate(attacker, enemies)
		if taunter != null:
			var tdict: Dictionary = taunter
			var tcell: Vector2i = tdict.get("cell", Vector2i.ZERO)
			var tside := board_side_of(tdict)
			if float(grid_distance(origin, battle_cell(tside, tcell, rows))) > max_range:
				return null
			return taunter
	var best: Variant = null
	var best_dist := 0x7fffffff
	for enemy: Dictionary in enemies:
		if not bool(enemy.get("is_alive", false)):
			continue
		var ecell := battle_cell(board_side_of(enemy), enemy.get("cell", Vector2i.ZERO), rows)
		var distance := grid_distance(origin, ecell)
		if float(distance) > max_range:
			continue
		if distance < best_dist:
			best_dist = distance
			best = enemy
	return best


## 嘲讽者候选：攻击者身上未到期的 taunt 条目 → 对应单位（仍在敌人数组里且存活）。
## 找不到（嘲讽者已死 / 不在数组里 / 状态已到期移除）返回 null。
## T13d A1：状态条目读 attacker's status_effects（type = "taunt"），字段 source / source_index。
static func _taunt_candidate(attacker: Dictionary, enemies: Array) -> Variant:
	var source_id := ""
	var source_index := -1
	for st in attacker.get("status_effects", []):
		var sd: Dictionary = st
		if str(sd.get("type", "")) != "taunt":
			continue
		source_id = str(sd.get("source", ""))
		source_index = int(sd.get("source_index", -1))
		break
	if source_id.is_empty():
		return null
	for enemy: Dictionary in enemies:
		if not bool(enemy.get("is_alive", false)):
			continue
		if str(enemy.get("id", "")) != source_id:
			continue
		if source_index >= 0 and int(enemy.get("index", -1)) != source_index:
			continue
		return enemy
	return null
