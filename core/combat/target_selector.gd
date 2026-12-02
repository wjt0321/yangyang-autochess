class_name TargetSelector
extends RefCounted
## 确定性目标选择：Manhattan 格距最近者，同距保留数组序。

static func grid_distance(a: Vector2i, b: Vector2i) -> int:
	return absi(a.x - b.x) + absi(a.y - b.y)


static func nearest_enemy(attacker: Dictionary, enemies: Array, max_range: float = INF) -> Variant:
	var origin: Vector2i = attacker.get("cell", Vector2i.ZERO)
	var best: Variant = null
	var best_dist := 0x7fffffff
	for enemy: Dictionary in enemies:
		if not bool(enemy.get("is_alive", false)):
			continue
		var distance := grid_distance(origin, enemy.get("cell", Vector2i.ZERO))
		if float(distance) > max_range:
			continue
		if distance < best_dist:
			best_dist = distance
			best = enemy
	return best
