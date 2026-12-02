extends Control
## 图鉴页（占位）：列出全部角色数据，点击查看称号来历/性格/技能方向。
## 正式版按 GDD 10.3 A2 接入立绘与收录状态（未解锁灰显）。

const CAMP_NAMES := { "QL": "青龙·木", "QH": "朱雀·火", "BH": "白虎·金", "XW": "玄武·水", "MT": "中央牧土" }
const PROF_NAMES := { "GRD": "护卫", "CHG": "冲锋", "ARC": "射手", "HRD": "牧者", "SCT": "斥候", "MGE": "谋士", "ASA": "突击" }

@onready var item_list: ItemList = $Margin/VBox/ItemList
@onready var detail: RichTextLabel = $Margin/VBox/Detail

func _ready() -> void:
	for c in DataRegistry.characters:
		item_list.add_item("%s · %s · %d费" % [str(c.get("name", "")), str(c.get("title", "")), int(c.get("cost", 1))])
	item_list.item_selected.connect(_on_selected)
	$Margin/VBox/BackButton.pressed.connect(func(): get_tree().change_scene_to_file("res://ui/main_menu.tscn"))

func _on_selected(index: int) -> void:
	var c: Dictionary = DataRegistry.characters[index]
	var lines: Array[String] = []
	lines.append("[b]%s[/b]　称号：%s" % [str(c.get("name", "")), str(c.get("title", ""))])
	lines.append("来历：%s" % str(c.get("title_source", "")))
	lines.append("阵营：%s　职业：%s　费用：%d" % [CAMP_NAMES.get(str(c.get("camp", "")), "?"), PROF_NAMES.get(str(c.get("profession", "")), "?"), int(c.get("cost", 1))])
	lines.append("性格：%s" % str(c.get("personality", "")))
	lines.append("台词：「%s」" % str(c.get("quote", "")))
	lines.append("主动：%s — %s" % [str(c.get("skill_active", {}).get("name", "")), str(c.get("skill_active", {}).get("comment", ""))])
	lines.append("被动：%s" % str(c.get("skill_passive", {}).get("name", "")))
	detail.text = "\n".join(lines)
