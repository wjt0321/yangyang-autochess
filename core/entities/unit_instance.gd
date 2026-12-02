class_name UnitInstance
extends RefCounted
## 棋子运行时实例：静态数据（JSON）+ 星级 + 战斗内状态。
## 升星倍率在此层应用（balance.star_growth_default 兜底，逐角色 star_growth 覆盖）：
## 血/攻/技能分离倍率；护甲/魔抗/攻速未配置倍率，天然不随星变（R02 §5.4）。

var data: Dictionary = {}
var star: int = 1
var owner_side: int = 0          # 0=我方 1=敌方
var cell: Vector2i = Vector2i(-1, -1)  # 棋盘格坐标；板凳上为 (-1,-1)
var invested_cards: int = 1      # 累计投入的同名卡张数（3 张 1★ = 1 张 2★，出售返还与卡池回池依据）

# --- 战斗内状态 ---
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

func get_cost() -> int:
	return int(data.get("cost", 1))

## 出售返还（balance.economy.sell_refund）：1★ 全额；2/3★ 返还投入 -1 金。
func get_sell_refund() -> int:
	if star <= 1:
		return get_cost()
	return maxi(0, invested_cards * get_cost() - 1)

## 逐角色 star_growth 优先，缺项回退 balance.star_growth_default，再缺用 fallback。
func _growth_value(stage: String, key: String, fallback: float) -> float:
	var growth: Dictionary = data.get("star_growth", {})
	var stage_table: Dictionary = growth.get(stage, {})
	if stage_table.has(key):
		return float(stage_table[key])
	var default_table: Dictionary = DataRegistry.balance.get("star_growth_default", {}).get(stage, {})
	if default_table.has(key):
		return float(default_table[key])
	return fallback

func get_stat(key: String) -> float:
	var base: float = float(data.get("stats", {}).get(key, 0.0))
	var mult := 1.0
	if star >= 2:
		mult = _growth_value("star2", key + "_mult", 1.0)
	if star >= 3:
		mult = _growth_value("star3", key + "_mult", mult)
	return base * mult

## 技能数值星级倍率，由 snapshot 传给战斗层（T1 不再乘升星倍率，技能数值乘此值）。
func get_skill_mult() -> float:
	var mult := 1.0
	if star >= 2:
		mult = _growth_value("star2", "skill_mult", 1.0)
	if star >= 3:
		mult = _growth_value("star3", "skill_mult", mult)
	return mult

func has_tag(tag: String) -> bool:
	return tag in data.get("tags", [])

## 每场战斗开始前重置运行时状态（准备阶段合成/上阵后同样满血）。
func reset_for_battle() -> void:
	current_hp = get_stat("hp")
	shield = 0.0
	attack_timer = 0.0
	skill_timer = 0.0
	status_effects.clear()
	is_alive = true

## battle_started snapshot 的单位全状态：升星后数值已乘好，坐标为 2×5 棋盘 [x,y]。
func to_snapshot() -> Dictionary:
	return {
		"id": get_id(),
		"name": str(data.get("name", "")),
		"side": owner_side,
		"star": star,
		"cell": [cell.x, cell.y],
		"hp": get_stat("hp"),
		"max_hp": get_stat("hp"),
		"atk": get_stat("atk"),
		"armor": get_stat("armor"),
		"magic_resist": get_stat("magic_resist"),
		"atk_interval": get_stat("atk_interval"),
		"range": get_stat("range"),
		"skill_mult": get_skill_mult(),
		"skill_active": data.get("skill_active", {}),
		"skill_passive": data.get("skill_passive", {}),
		"tags": data.get("tags", []),
		"camp": str(data.get("camp", "")),
		"element": str(data.get("element", "")),
	}
