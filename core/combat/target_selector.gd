class_name TargetSelector
extends RefCounted
## 目标选择：MVP 优先最近敌方前排（GDD 4.7），不做复杂仇恨 AI。

static func nearest_enemy(attacker: UnitInstance, enemies: Array[UnitInstance]) -> UnitInstance:
	var best: UnitInstance = null
	var best_dist := INF
	for e in enemies:
		if not e.is_alive:
			continue
		var d := Vector2(attacker.cell).distance_to(Vector2(e.cell))
		# 前排（y=0）优先：距离加权，占位系数待调
		if e.cell.y == 0:
			d -= 0.5
		if d < best_dist:
			best_dist = d
			best = e
	return best

static func lowest_hp(units: Array[UnitInstance]) -> UnitInstance:
	var best: UnitInstance = null
	for u in units:
		if u.is_alive and (best == null or u.current_hp < best.current_hp):
			best = u
	return best
