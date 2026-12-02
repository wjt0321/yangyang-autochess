extends Node
## DataRegistry（AutoLoad）：启动时加载全部配置表，供全局只读访问。
## 换数值/加棋子只改 JSON，不改代码（GDD 7.4 数据驱动纪律）。

var characters: Array[Dictionary] = []
var characters_by_id: Dictionary = {}
var synergies: Dictionary = {}
var balance: Dictionary = {}

func _ready() -> void:
	characters = DataLoader.load_all_characters()
	for c in characters:
		characters_by_id[str(c.get("id", ""))] = c
	synergies = DataLoader.load_json("res://core/data/synergies.json")
	balance = DataLoader.load_json("res://core/data/balance.json")
	print("[DataRegistry] 已加载角色 %d 只，羁绊表/数值表就绪" % characters.size())

func get_character(id: String) -> Dictionary:
	return characters_by_id.get(id, {})

func get_balance(section: String) -> Dictionary:
	return balance.get(section, {})
