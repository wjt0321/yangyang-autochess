extends Button
## 商店候选卡（128×192，GDD A3 卡面规格）。
##
## 纪律（A3 独立叠加层 + A2-1 纹理/tint 分离）：
## - 卡面图**只放角色形象**，取图只经 AssetResolver.resolve(assets.shop_card)，
##   着色只经 AssetResolver.tint_for(id) 施加到 modulate（禁直连 svg 路径）。
## - 费用框 / 星级槽 / 名称 / 阵营 全部是引擎叠加层（独立子节点），**不 baked 进卡面图**。
## - 正式卡面资产缺失时，AssetResolver 自动回退占位图 + 阵营 tint。

signal card_clicked(index: int)

const CAMP_NAMES := {"QL": "青龙", "QH": "朱雀", "BH": "白虎", "XW": "玄武", "MT": "牧土"}
const PROF_NAMES := {"GRD": "护卫", "CHG": "冲锋", "ARC": "射手", "HRD": "牧者", "SCT": "斥候", "MGE": "谋士", "ASA": "突击"}

var data: Dictionary = {}
var index: int = -1

@onready var art: TextureRect = $Art
@onready var cost_label: Label = $CostFrame/CostLabel
@onready var name_label: Label = $NameLabel
@onready var camp_label: Label = $CampLabel
@onready var stars: HBoxContainer = $Stars
@onready var owned_label: Label = $OwnedLabel


func _ready() -> void:
	pressed.connect(_on_pressed)


func setup(d: Dictionary, card_index: int, owned: int = 0) -> void:
	data = d
	index = card_index
	var camp := str(d.get("camp", ""))
	var prof := str(d.get("profession", ""))
	camp_label.text = "%s·%s" % [CAMP_NAMES.get(camp, "?"), PROF_NAMES.get(prof, "?")]
	name_label.text = str(d.get("name", "?"))
	cost_label.text = str(int(d.get("cost", 1)))
	var asset_id := _card_asset_id(d)
	art.texture = AssetResolver.resolve(asset_id)
	art.modulate = AssetResolver.tint_for(asset_id)
	_set_pips(1)
	# 已持有份数提示：让玩家一眼看出「买这张能不能三合一」（主人 2026-12-06 诉求 5）。
	if owned > 0:
		owned_label.visible = true
		owned_label.text = "已有%d" % owned
	else:
		owned_label.visible = false


## 卡面素材编号：配置只写素材 ID（characters.json → assets.shop_card）。
func _card_asset_id(d: Dictionary) -> String:
	var assets: Dictionary = d.get("assets", {})
	var asset_id := str(assets.get("shop_card", ""))
	if asset_id.is_empty():
		asset_id = str(d.get("id", ""))
	return asset_id


## 星级槽：3 格叠加层，亮格数 = 当前星级。
func _set_pips(count: int) -> void:
	var idx := 0
	for pip in stars.get_children():
		var cr := pip as ColorRect
		if cr == null:
			continue
		cr.color = art.modulate if idx < count else Color("#2A3440")
		idx += 1


func _on_pressed() -> void:
	card_clicked.emit(index)
