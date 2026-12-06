class_name BoardModel
extends RefCounted
## 棋盘模型：每方 rows 行 × cols 列（A5 阶段 3 起每方 4 行 × 7 列；GDD 4.2），前排承伤/后排输出。
## 格占用与上场上限校验在此层；遍历一律 row-major，禁 Dictionary 迭代序依赖。

var rows: int = 4
var cols: int = 7
var max_units: int = 3
var cells: Dictionary = {}   # Vector2i -> UnitInstance

func _init(p_rows: int = 4, p_cols: int = 7, p_max: int = 3) -> void:
	rows = p_rows
	cols = p_cols
	max_units = p_max

func is_valid_cell(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.x < cols and cell.y >= 0 and cell.y < rows

func unit_count() -> int:
	return cells.size()

## 上场人数上限随回合推进（balance.match_structure.unit_cap_by_round，只升不降）。
func set_max_units(value: int) -> void:
	max_units = maxi(0, value)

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

## 确定性遍历：row-major（y 升序、x 升序），供合成/snapshot/战斗取序。
func all_units() -> Array[UnitInstance]:
	var result: Array[UnitInstance] = []
	for y in rows:
		for x in cols:
			var cell := Vector2i(x, y)
			if cells.has(cell):
				result.append(cells[cell])
	return result

func find_units(id: String, star: int) -> Array[UnitInstance]:
	var result: Array[UnitInstance] = []
	for u in all_units():
		if u.get_id() == id and u.star == star:
			result.append(u)
	return result

func tag_counts() -> Dictionary:
	var counts := {}
	for u in all_units():
		for tag in u.data.get("tags", []):
			counts[tag] = int(counts.get(tag, 0)) + 1
	return counts
