class_name UnitInstance
extends RefCounted
## 棋子运行时实例：静态数据（JSON）+ 星级 + 战斗内状态。
## 占位框架：战斗状态字段先立住，具体逻辑在 combat 层实现。

var data: Dictionary = {}
var star: int = 1
var owner_side: int = 0          # 0=我方 1=敌方
var cell: Vector2i = Vector2i(-1, -1)  # 棋盘格坐标；板凳上为 (-1,-1)

# --- 战斗内状态（占位） ---
var current_hp: float = 0.0
var shield: float = 0.0
var attack_timer: float = 0.0
var skill_timer: float = 0.0
var status_effects: Array[Dictionary] = []  # 灼烧/减速/破甲等
var is_alive: bool = true

static func from_data(char_data: Dictionary, p_star: int = 1) -> UnitInstance:
	var u := UnitInstance.new()
	u.data = char_data
	u.star = p_star
	u.current_hp = u.get_stat("hp")
	return u

func get_id() -> String:
	return str(data.get("id", ""))

func get_stat(key: String) -> float:
	var base: float = float(data.get("stats", {}).get(key, 0.0))
	var growth: Dictionary = data.get("star_growth", {})
	var mult := 1.0
	if star >= 2:
		mult = float(growth.get("star2", {}).get(key + "_mult", 1.0))
	if star >= 3:
		mult = float(growth.get("star3", {}).get(key + "_mult", mult))
	return base * mult

func has_tag(tag: String) -> bool:
	return tag in data.get("tags", [])
