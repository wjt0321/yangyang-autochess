extends Node
## PlatformManager（AutoLoad）：按运行环境选择平台实现。
## 占位：当前一律走 web 本地实现；抖音 ttsdk 接入条件以 research/R01 核查结论为准。

var impl: PlatformInterface

func _ready() -> void:
	if _is_douyin_runtime():
		impl = load("res://platform/douyin/douyin_platform.gd").new()
	else:
		impl = load("res://platform/web/web_platform.gd").new()
	print("[PlatformManager] 平台实现: ", impl.get_script().resource_path)

func _is_douyin_runtime() -> bool:
	# TODO: 抖音小游戏运行时特征检测（tt 全局对象 / 导出 feature tag）
	return OS.has_feature("douyin")
