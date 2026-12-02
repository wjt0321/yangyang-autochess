extends Control
## 图鉴页：10 角色条目（DataRegistry）+ A9 收集状态（SaveManager）+ 立绘（AssetResolver，缺失回退占位 + 阵营 tint）。
## 文案取角色 JSON（personality / quote / title_source），称号保留典籍专名、不作功效宣称（R03 合规）。

const CAMP_NAMES := { "QL": "青龙·木", "QH": "朱雀·火", "BH": "白虎·金", "XW": "玄武·水", "MT": "中央牧土" }
const PROF_NAMES := { "GRD": "护卫", "CHG": "冲锋", "ARC": "射手", "HRD": "牧者", "SCT": "斥候", "MGE": "谋士", "ASA": "突击" }

const ASSET_RESOLVER_PATH := "res://core/assets/asset_resolver.gd"
const PLACEHOLDER_PATH := "res://assets/sprites/common/placeholder_sheep.svg"
const COLOR_DIM := Color(0.498039, 0.658824, 0.619608, 1)
const COLOR_ACCENT := Color(0, 0.878431, 0.541176, 1)
const METHOD_FLAG_STATIC := 32

var _resolver: Script = null
var _resolver_checked := false
var _placeholder: Texture2D = null

@onready var item_list: ItemList = $Margin/VBox/ItemList
@onready var portrait: TextureRect = $Margin/VBox/DetailRow/Portrait
@onready var status_label: Label = $Margin/VBox/DetailRow/Info/StatusLabel
@onready var detail: RichTextLabel = $Margin/VBox/DetailRow/Info/Detail
@onready var title_label: Label = $Margin/VBox/Title

func _ready() -> void:
	for c in DataRegistry.characters:
		var id := str(c.get("id", ""))
		var rec := SaveManager.get_character_record(id)
		var mark := "已录" if bool(rec.get("unlocked", false)) else "未录"
		item_list.add_item("%s · %s · %d费 [%s]" % [
			str(c.get("name", "")), str(c.get("title", "")), int(c.get("cost", 1)), mark])
	item_list.item_selected.connect(_on_selected)
	$Margin/VBox/BackButton.pressed.connect(func(): get_tree().change_scene_to_file("res://ui/main_menu.tscn"))
	if item_list.item_count > 0:
		item_list.select(0)
		_on_selected(0)

func _on_selected(index: int) -> void:
	if index < 0 or index >= DataRegistry.characters.size():
		return
	var c: Dictionary = DataRegistry.characters[index]
	var id := str(c.get("id", ""))
	var rec := SaveManager.get_character_record(id)
	var unlocked := bool(rec.get("unlocked", false))

	var shot := _portrait_for(c)
	portrait.texture = shot.get("texture", null)
	var tint: Color = shot.get("tint", Color.WHITE)
	if unlocked:
		portrait.modulate = tint
	else:
		# 未收录：灰显（保留阵营色相）
		portrait.modulate = Color(tint.r * 0.55, tint.g * 0.6, tint.b * 0.65, 0.85)

	status_label.text = "收集：%s ｜ 最高星级：%d ｜ 最佳分数：%d" % [
		"已收录" if unlocked else "未收录",
		int(rec.get("max_star", 0)),
		int(rec.get("best_score", 0)),
	]

	var lines: Array[String] = []
	lines.append("[b]%s[/b]　称号：%s" % [str(c.get("name", "")), str(c.get("title", ""))])
	lines.append("来历：%s" % str(c.get("title_source", "")))
	lines.append("阵营：%s　职业：%s　费用：%d" % [
		CAMP_NAMES.get(str(c.get("camp", "")), "?"),
		PROF_NAMES.get(str(c.get("profession", "")), "?"),
		int(c.get("cost", 1))])
	lines.append("性格：%s" % str(c.get("personality", "")))
	lines.append("台词：「%s」" % str(c.get("quote", "")))
	lines.append("主动：%s — %s" % [
		str(c.get("skill_active", {}).get("name", "")),
		str(c.get("skill_active", {}).get("comment", ""))])
	lines.append("被动：%s" % str(c.get("skill_passive", {}).get("name", "")))
	detail.text = "\n".join(lines)

# --- 立绘：优先 AssetResolver（T7），缺失回退通用占位 + 阵营 tint ---

## 返回 { "texture": Texture2D, "tint": Color }。
func _portrait_for(c: Dictionary) -> Dictionary:
	var assets: Dictionary = c.get("assets", {})
	var asset_id := str(assets.get("codex_portrait", c.get("id", "")))
	var script := _resolver_script()
	if script != null:
		# T7 契约：resolve_entry(asset_id) -> { texture, tint, fallback, source }（带 tint 更好）
		var entry := _call_entry(script, asset_id)
		if not entry.is_empty():
			return { "texture": entry.get("texture", null), "tint": entry.get("tint", Color.WHITE) }
		var tex := _call_resolve(script, asset_id)
		if tex != null:
			return { "texture": tex, "tint": Color.WHITE }
	# 回退：通用占位羊 + 阵营 tint
	var ph := _placeholder_texture()
	if ph == null:
		return { "texture": null, "tint": Color.WHITE }
	return { "texture": ph, "tint": _camp_color(c) }

## 走 T7 的 AssetResolver.resolve_entry(asset_id)；T7 未合入或无此方法时返回空字典。
func _call_entry(script: Script, asset_id: String) -> Dictionary:
	if not _has_method(script, "resolve_entry"):
		return {}
	if _is_static(script, "resolve_entry"):
		return script.call("resolve_entry", asset_id) as Dictionary
	var inst = script.new()
	if inst != null and inst.has_method("resolve_entry"):
		return inst.call("resolve_entry", asset_id) as Dictionary
	return {}

## 走 T7 的 AssetResolver.resolve(asset_id)；T7 未合入时返回 null（静默回退占位）。
func _call_resolve(script: Script, asset_id: String) -> Texture2D:
	if not _has_method(script, "resolve"):
		return null
	if _is_static(script, "resolve"):
		return script.call("resolve", asset_id) as Texture2D
	var inst = script.new()
	if inst != null and inst.has_method("resolve"):
		return inst.call("resolve", asset_id) as Texture2D
	return null

func _has_method(script: Script, method_name: String) -> bool:
	for m in script.get_script_method_list():
		if str(m.get("name", "")) == method_name:
			return true
	return false

func _is_static(script: Script, method_name: String) -> bool:
	for m in script.get_script_method_list():
		if str(m.get("name", "")) == method_name:
			return (int(m.get("flags", 0)) & METHOD_FLAG_STATIC) != 0
	return false

func _resolver_script() -> Script:
	if _resolver_checked:
		return _resolver
	_resolver_checked = true
	if ResourceLoader.exists(ASSET_RESOLVER_PATH):
		_resolver = load(ASSET_RESOLVER_PATH) as Script
	return _resolver

func _placeholder_texture() -> Texture2D:
	if _placeholder != null:
		return _placeholder
	if ResourceLoader.exists(PLACEHOLDER_PATH):
		_placeholder = load(PLACEHOLDER_PATH) as Texture2D
	return _placeholder

func _camp_color(c: Dictionary) -> Color:
	var art: Dictionary = c.get("art_direction", {})
	var hex := str(art.get("camp_color", ""))
	if hex == "":
		return COLOR_ACCENT
	return Color.from_string(hex, COLOR_ACCENT)
