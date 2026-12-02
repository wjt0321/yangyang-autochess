class_name BenchModel
extends RefCounted
## 板凳区：未上阵棋子存放，不参与战斗与羁绊计数（GDD 4.2）。

var slots: int = 6
var units: Array[UnitInstance] = []

func _init(p_slots: int = 6) -> void:
	slots = p_slots

func is_full() -> bool:
	return units.size() >= slots

func add(unit: UnitInstance) -> bool:
	if is_full():
		return false
	units.append(unit)
	return true

func remove_at(index: int) -> UnitInstance:
	if index < 0 or index >= units.size():
		return null
	return units.pop_at(index)

## 查找可合成的同名同星棋子（3 合 1，GDD 4.6）；返回索引列表，占位待接入拖拽合成。
func find_merge_candidates(id: String, star: int) -> Array[int]:
	var result: Array[int] = []
	for i in units.size():
		if units[i].get_id() == id and units[i].star == star:
			result.append(i)
	return result
