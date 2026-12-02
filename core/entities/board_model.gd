class_name BoardModel
extends RefCounted
## 棋盘模型：2 行 × N 格（GDD 4.2），前排承伤/后排输出。
## 占位框架：格位存取已实现，站位策略逻辑待战斗层接入。

var rows: int = 2
var cols: int = 3
var max_units: int = 3
var cells: Dictionary = {}   # Vector2i -> UnitInstance

func _init(p_rows: int = 2, p_cols: int = 5, p_max: int = 3) -> void:
	rows = p_rows
	cols = p_cols
	max_units = p_max

func is_valid_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < cols and cell.y >= 0 and cell.y < rows

func unit_count() -> int:
	return cells.size()

func can_place(cell: Vector2i) -> bool:
	return is_valid_cell(cell) and not cells.has(cell) and unit_count() < max_units

func place(unit: UnitInstance, cell: Vector2i) -> bool:
	if not can_place(cell):
		return false
	cells[cell] = unit
	unit.cell = cell
	return true

func remove(cell: Vector2i) -> UnitInstance:
	var u: UnitInstance = cells.get(cell)
	if u != null:
		cells.erase(cell)
		u.cell = Vector2i(-1, -1)
	return u

func get_unit(cell: Vector2i) -> UnitInstance:
	return cells.get(cell)

func all_units() -> Array[UnitInstance]:
	var result: Array[UnitInstance] = []
	for u in cells.values():
		result.append(u)
	return result

func tag_counts() -> Dictionary:
	var counts := {}
	for u in all_units():
		for tag in u.data.get("tags", []):
			counts[tag] = int(counts.get(tag, 0)) + 1
	return counts
