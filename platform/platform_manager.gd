extends Node
## PlatformManager（AutoLoad）：按运行环境 feature tag 选平台实现。
## web → 网页实现；douyin → 抖音 stub（注册门未过，保持占位）；其余一律回退网页实现。
##
## 选型逻辑拆成静态函数，便于无头 smoke 直接断言选型结果。

const WEB_IMPL := "res://platform/web/web_platform.gd"
const DOUYIN_IMPL := "res://platform/douyin/douyin_platform.gd"

const FEATURE_WEB := "web"
const FEATURE_DOUYIN := "douyin"

var impl: PlatformInterface

func _ready() -> void:
	impl = select_impl(current_feature_tags())
	print("[PlatformManager] 平台实现: ", impl.get_script().resource_path, "（feature: ", current_feature_tags(), "）")

## 当前运行环境的平台 feature tag 集合（Godot 4 无 OS.get_features，逐个探测）。
static func current_feature_tags() -> PackedStringArray:
	var tags := PackedStringArray()
	for tag in [FEATURE_WEB, FEATURE_DOUYIN]:
		if OS.has_feature(tag):
			tags.append(tag)
	return tags

## 按 feature tag 选平台实现：douyin → 抖音 stub；其余（含 web）→ 网页实现。
static func select_impl(features: PackedStringArray) -> PlatformInterface:
	if features.has(FEATURE_DOUYIN):
		var douyin_impl: PlatformInterface = load(DOUYIN_IMPL).new()
		return douyin_impl
	var web_impl: PlatformInterface = load(WEB_IMPL).new()
	return web_impl
