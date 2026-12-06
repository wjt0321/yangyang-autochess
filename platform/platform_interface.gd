class_name PlatformInterface
extends RefCounted
## 平台适配统一接口（总纲 docs/tasks/README.md §信号/接口契约）。
## core 层只依赖本接口，不引用任何平台 SDK。
##
## 契约（与总纲逐字一致）：
##   login()
##   submit_score(score: Dictionary, replay: Dictionary)
##   fetch_leaderboard()
##   save_local(key, value)
##   load_local(key)
##
## 兼容说明：
##   - share(payload) 沿用 GDD v0.2 §7.2（分享占位，ui/settlement.gd 在用）。
##   - get_leaderboard() 是 GDD v0.2 §7.2 的旧名，转发到总纲契约入口 fetch_leaderboard()；
##     platform/douyin stub 覆写的正是该旧名（禁触文件，保持原样）。
##   - save_local / load_local 的默认实现落 user:// 文件（native 平台）；
##     网页实现覆写为 localStorage 桥接（见 platform/web/web_storage.gd）。

signal login_finished(profile: Dictionary)
signal score_submitted(ok: bool)
signal leaderboard_received(entries: Array)

## 登录（stub）：占位返回本地游客身份，各平台实现覆写。
func login() -> void:
	login_finished.emit({ "nickname": "牧羊人", "id": "local_guest", "placeholder": true })

## 成绩提交（总纲契约）：
##   score  = { "score": int, "level": int, "comp": Dictionary, "rank": int }
##           （成绩 + 阵容快照 + 终局名次；`rank` 为阶段 4b 只增键，1 = 第一名，0 = 未记录）
##   replay = 回放数据（阵容快照 + 种子 + 回放哈希，GDD 5.4 验分用）
## 兼容性：`rank` 是**只增不改**的新键；`level` 仍写回合数、语义未变，
##           既有平台实现读不到 `rank` 也不受影响。
## 结果异步走 score_submitted 信号。
func submit_score(score: Dictionary, replay: Dictionary) -> void:
	# 基类占位：具体平台实现应覆写本方法。
	push_warning("[Platform] submit_score 未接入实现（score=%s, replay_keys=%d）" % [score, replay.size()])
	score_submitted.emit(false)

## 排行榜拉取（总纲契约）：异步，结果走 leaderboard_received 信号。
func fetch_leaderboard() -> void:
	leaderboard_received.emit([])

## GDD v0.2 §7.2 旧名别名，转发到总纲契约入口。
func get_leaderboard() -> void:
	fetch_leaderboard()

## 分享（占位）：各平台实现覆写。
func share(_payload: Dictionary) -> void:
	push_warning("[Platform] share 未接入实现")

## 本地存档写入（默认实现：user:// 文件，native 平台用）。
func save_local(key: String, value: Variant) -> void:
	var f := FileAccess.open("user://" + key + ".json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(value))

## 本地存档读取（默认实现：user:// 文件）；不存在返回 null。
func load_local(key: String) -> Variant:
	var path := "user://" + key + ".json"
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())
