class_name PlatformInterface
extends RefCounted
## 平台适配统一接口（GDD 7.2）：core 层只依赖本接口，不引用任何平台 SDK。
## 所有方法默认返回占位结果；抖音/网页实现各自继承覆写。

signal login_finished(profile: Dictionary)
signal score_submitted(ok: bool)
signal leaderboard_received(entries: Array)

func login() -> void:
	# 占位：本地游客身份
	login_finished.emit({ "nickname": "牧羊人", "id": "local_guest", "placeholder": true })

func submit_score(_score: int, _level: int, _comp: Dictionary) -> void:
	push_warning("[Platform] submit_score 未接入实现")
	score_submitted.emit(false)

func get_leaderboard() -> void:
	leaderboard_received.emit([])

func share(_payload: Dictionary) -> void:
	push_warning("[Platform] share 未接入实现")

func save_local(key: String, value: Variant) -> void:
	var f := FileAccess.open("user://" + key + ".json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(value))

func load_local(key: String) -> Variant:
	var path := "user://" + key + ".json"
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())
