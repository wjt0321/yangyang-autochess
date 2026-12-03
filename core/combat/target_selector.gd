class_name TargetSelector
extends RefCounted
## 确定性目标选择：战场坐标下的曼哈顿格距最近者，同距保留数组序。
##
## 坐标模型（T13a · A1-2）：**存储不变**（双方各 2×5 逻辑棋盘），但**距离在战场坐标下算**——
## 战场 4 行 × 5 列：row0 = 敌方后排 / row1 = 敌方前排 / row2 = 我方前排 / row3 = 我方后排。
## - 我方逻辑 y=0 是前排 → 战场 row2；敌方逻辑 y=0 也是前排 → 战场 row1。
## - 效果：我方前排与敌方前排格距 = 1，`range=1` 的近战可直接打到对面；后排需移动或射程 ≥ 2。
##
## 纪律：`grid_distance` 保持纯格距函数，只接收已换算的坐标；
## 灼烧扩散是**同侧**传播，用逻辑 cell 的距离（与战场坐标下的同侧距离等价），不做跨侧换算。

## 逻辑 cell → 战场 cell（纯函数；side 0 占战场 row2~row3，side 1 占 row0~row1）。
static func battle_cell(side: int, cell: Vector2i) -> Vector2i:
	if side == 1:
		return Vector2i(cell.x, 1 - cell.y)
	return Vector2i(cell.x, cell.y + 2)


## 战场 cell → 逻辑 cell（`battle_cell` 的逆映射；越界时返回值不在本方棋盘内，调用方需自行校验）。
static func logical_cell(side: int, battle: Vector2i) -> Vector2i:
	if side == 1:
		return Vector2i(battle.x, 1 - battle.y)
	return Vector2i(battle.x, battle.y - 2)


## 纯格距（曼哈顿），只接收已换算的坐标。
static func grid_distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


## 战场坐标占用表（存活单位；敌我用战场坐标区分，同一战场格即冲突）。
static func occupied_cells(units: Array) -> Array:
	var out: Array = []
	for unit: Dictionary in units:
		if not bool(unit.get("is_alive", false)):
			continue
		out.append(battle_cell(int(unit.get("side", 0)), unit.get("cell", Vector2i.ZERO)))
	return out


## 朝目标走一格（战场坐标）：优先缩短行距（朝对方），目标格被占或越界则试缩短列距；
## 都不行则返回原格（原地不动）。
## 落点合法性 = 在本方 rows × cols 棋盘内，且战场坐标未被占用。
static func step_towards(side: int, cell: Vector2i, target_side: int, target_cell: Vector2i,
		rows: int, cols: int, occupied: Array) -> Vector2i:
	var my_battle := battle_cell(side, cell)
	var target_battle := battle_cell(target_side, target_cell)
	if target_battle.y != my_battle.y:
		var row := my_battle.y + signi(target_battle.y - my_battle.y)
		var candidate := logical_cell(side, Vector2i(my_battle.x, row))
		if _cell_free(candidate, side, rows, cols, occupied):
			return candidate
	if target_battle.x != my_battle.x:
		var col := my_battle.x + signi(target_battle.x - my_battle.x)
		var candidate := logical_cell(side, Vector2i(col, my_battle.y))
		if _cell_free(candidate, side, rows, cols, occupied):
			return candidate
	return cell


## 目标格是否合法且未被占用。
static func _cell_free(cell: Vector2i, side: int, rows: int, cols: int, occupied: Array) -> bool:
	if cell.x < 0 or cell.x >= cols or cell.y < 0 or cell.y >= rows:
		return false
	return not occupied.has(battle_cell(side, cell))


## 最近敌人（曼哈顿最近 + 数组序 tie-break；**无前排优先**）。
## 距离在战场坐标下计算：attacker 与 enemy 各按自身 side 换算。
static func nearest_enemy(attacker: Dictionary, enemies: Array, max_range: float = INF) -> Variant:
	var origin := battle_cell(int(attacker.get("side", 0)), attacker.get("cell", Vector2i.ZERO))
	var best: Variant = null
	var best_dist := 0x7fffffff
	for enemy: Dictionary in enemies:
		if not bool(enemy.get("is_alive", false)):
			continue
		var ecell := battle_cell(int(enemy.get("side", 0)), enemy.get("cell", Vector2i.ZERO))
		var distance := grid_distance(origin, ecell)
		if float(distance) > max_range:
			continue
		if distance < best_dist:
			best_dist = distance
			best = enemy
	return best
