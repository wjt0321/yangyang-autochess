class_name AssetResolver
extends RefCounted
## 资产解析层：清单编号 → 纹理资源（GDD v0.2 §10 纪律：配置只写素材 ID，禁硬编码路径）。
##
## 编号形态（真相源：assets/ASSET_INVENTORY.md §1）：
##   角色资产：<角色ID>/<A类别>/<变体>，如 "YZ-QL-CHG-001/A4/sheet01"
##   通用资产：COM-<类别>-<三位序号>，如 "COM-SPR-001"
##
## 类别 → 目录（assets/README.md 目录约定）：
##   A2 codex/ 图鉴立绘｜A3 cards/ 商店卡面｜A4 sprites/ 棋盘精灵
##   A5 sprites/<ID>/frames/ 动态帧｜A6 fx/ 特效｜A8 icons/ 图标
##   A7 音频、A9 收集记录非纹理，不走本解析器。
##
## 回退链：正式文件 → COM-SPR-001 占位 svg + 阵营 tint（引擎 modulate 用 camp_color）→ 报错日志不崩。
## 缓存纪律：编号 → 纹理只 load 一次，禁每帧 load（同 AudioLibrary 纪律）。
##
## 用法（T5/T6 只经此 API 取图）：
##   var tex := AssetResolver.resolve(id)                 # 纹理，缺失回退占位
##   sprite.texture = tex
##   sprite.modulate = AssetResolver.tint_for(id)         # 阵营 tint（正式资产为白）
##   var e := AssetResolver.resolve_entry(id)             # {texture, tint, fallback, source}

const PLACEHOLDER_ID := "COM-SPR-001"
const PLACEHOLDER_PATH := "res://assets/sprites/common/placeholder_sheep.svg"

## A 类别 → 路径模板（%s = 角色 ID）
const CATEGORY_TEMPLATES := {
	"A2": "res://assets/codex/%s/",
	"A3": "res://assets/cards/%s/",
	"A4": "res://assets/sprites/%s/",
	"A5": "res://assets/sprites/%s/frames/",
	"A6": "res://assets/fx/%s/",
	"A8": "res://assets/icons/%s/",
}

## 通用资产编号 → 路径（清单 §3 中已入库的通用资产）
const COMMON_PATHS := {
	"COM-SPR-001": "res://assets/sprites/common/placeholder_sheep.svg",
}

const TEXTURE_EXTENSIONS := [".png", ".svg", ".webp"]

static var _cache: Dictionary = {}
static var _registered: Dictionary = {}
static var _placeholder_texture: Texture2D = null


## 取纹理（契约入口）。缺失回退 COM-SPR-001 占位；占位资源也缺失时返回 null 并报错，不崩。
static func resolve(asset_id: String) -> Texture2D:
	var entry := resolve_entry(asset_id)
	var tex: Texture2D = entry.get("texture")
	return tex


## 取完整解析结果：{ texture: Texture2D, tint: Color, fallback: bool, source: String }。
static func resolve_entry(asset_id: String) -> Dictionary:
	var id := asset_id.strip_edges()
	if id.is_empty():
		push_error("[AssetResolver] 空资产 ID")
		return _make_entry(null, Color.WHITE, true, "")
	var cached: Variant = _cache.get(id)
	if cached is Dictionary:
		return cached
	var path := _registered_path(id)
	var fallback := false
	if path.is_empty():
		path = _find_existing_path(id)
		fallback = path.is_empty()
	var texture: Texture2D = null
	if not path.is_empty():
		texture = load(path) as Texture2D
		if texture == null:
			push_warning("[AssetResolver] 资源加载失败: " + path)
	if texture == null:
		fallback = true
		path = PLACEHOLDER_PATH
		texture = _placeholder()
		push_warning("[AssetResolver] 资产缺失，回退占位 %s: %s" % [PLACEHOLDER_ID, id])
	var tint := Color.WHITE
	if fallback:
		tint = _camp_tint(id)
	var entry := _make_entry(texture, tint, fallback, path)
	_cache[id] = entry
	return entry


## 阵营 tint：占位回退时取角色 art_direction.camp_color（引擎 modulate 施加）；正式资产返回白。
static func tint_for(asset_id: String) -> Color:
	var entry := resolve_entry(asset_id)
	var tint: Color = entry.get("tint", Color.WHITE)
	return tint


## 登记正式资产路径（供 S4 入库脚本调用）。登记后 resolve 立即命中新路径。
static func register(asset_id: String, path: String) -> void:
	var id := asset_id.strip_edges()
	if id.is_empty():
		push_error("[AssetResolver] register 空资产 ID")
		return
	var normalized := path.strip_edges()
	if normalized.is_empty():
		push_error("[AssetResolver] register 空路径: " + id)
		return
	if not normalized.begins_with("res://"):
		normalized = "res://" + normalized
	_registered[id] = normalized
	_cache.erase(id)  # 失效旧缓存，让下次 resolve 走新路径


## 是否存在正式资产文件（不含占位回退）；入库脚本可据此判断是否还缺图。
static func has_formal_asset(asset_id: String) -> bool:
	var id := asset_id.strip_edges()
	if id.is_empty():
		return false
	if not _registered_path(id).is_empty():
		return true
	return not _find_existing_path(id).is_empty()


## 清缓存（批量登记后可用；常规流程不需要）。
static func clear_cache() -> void:
	_cache.clear()


static func _make_entry(texture: Texture2D, tint: Color, fallback: bool, source: String) -> Dictionary:
	return { "texture": texture, "tint": tint, "fallback": fallback, "source": source }


static func _registered_path(id: String) -> String:
	return str(_registered.get(id, ""))


## 编号 → 资源路径：按类别模板 + 变体名候选 + 扩展名候选逐个探测，命中即返回。
static func _find_existing_path(id: String) -> String:
	var parts := id.split("/", false)
	if parts.size() >= 3:
		var template := str(CATEGORY_TEMPLATES.get(str(parts[1]).to_upper(), ""))
		if template.is_empty():
			return ""
		var char_id := str(parts[0])
		var variant := str(parts[2])
		var base := variant.rstrip("0123456789")
		var names: Array[String] = [variant]
		if not base.is_empty() and base != variant:
			names.append(base)
		for file_name in names:
			for ext in TEXTURE_EXTENSIONS:
				var candidate := (template % char_id) + file_name + str(ext)
				if ResourceLoader.exists(candidate):
					return candidate
		return ""
	return str(COMMON_PATHS.get(id, ""))


## 占位纹理（全局单例，缺失时 null + 报错）。
static func _placeholder() -> Texture2D:
	if _placeholder_texture == null:
		_placeholder_texture = load(PLACEHOLDER_PATH) as Texture2D
		if _placeholder_texture == null:
			push_error("[AssetResolver] 占位资源缺失: " + PLACEHOLDER_PATH)
	return _placeholder_texture


## 角色阵营 tint：取 art_direction.camp_color（锚暂定但色值已定，不改 art_direction 字段）。
static func _camp_tint(id: String) -> Color:
	var char_id := str(id.split("/", false)[0])
	var character: Dictionary = DataRegistry.get_character(char_id)
	if character.is_empty():
		return Color.WHITE
	var art: Dictionary = character.get("art_direction", {})
	var hex := str(art.get("camp_color", ""))
	if hex.is_empty():
		return Color.WHITE
	return Color.html(hex)
