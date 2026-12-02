extends PlatformInterface
## 网页/本地备份实现：本地存档走 localStorage（JavaScriptBridge 单线程 eval），
## 登录/排行榜为本地 stub（服务端不在 MVP），远期可替换为 BaaS 云排行、接口不变。
##
## 契约方法与总纲一致：login() / submit_score(score, replay) / fetch_leaderboard() /
## save_local(key, value) / load_local(key)。

var storage := WebStorage.new()

## 登录（stub）：本地游客身份 + 本地回显，不接远端账号。
func login() -> void:
	var profile := { "nickname": "网页玩家", "id": "web_local_guest", "placeholder": true }
	print("[Web] 登录（stub，本地身份）: ", profile.get("nickname"))
	login_finished.emit(profile)

## 成绩提交（总纲契约）：本地记分 + 维护本地最高分，结果走 score_submitted 信号。
func submit_score(score: Dictionary, replay: Dictionary) -> void:
	var record := {
		"score": int(score.get("score", 0)),
		"level": int(score.get("level", 1)),
		"comp": score.get("comp", {}),
		"replay": replay,
		"time": Time.get_unix_time_from_system(),
	}
	var history := _load_history()
	history.append(record)
	save_local("score_history", history)
	var best := _load_best()
	if int(record["score"]) > best:
		save_local("best_score", int(record["score"]))
	print("[Web] 成绩已本地提交（stub）: score=%d level=%d" % [int(record["score"]), int(record["level"])])
	score_submitted.emit(true)

## 排行榜（stub）：本地历史分降序取前 10，结果走 leaderboard_received 信号。
func fetch_leaderboard() -> void:
	var history := _load_history()
	history.sort_custom(func(a, b): return int(a.get("score", 0)) > int(b.get("score", 0)))
	leaderboard_received.emit(history.slice(0, mini(10, history.size())))

## 分享：复制序列化阵容到剪贴板（占位分享接力）。
func share(payload: Dictionary) -> void:
	DisplayServer.clipboard_set(JSON.stringify(payload))
	print("[Web] 阵容已复制到剪贴板（占位分享）")

## 本地存档写入：localStorage（Web）→ 内存字典回退。
func save_local(key: String, value: Variant) -> void:
	storage.save(key, value)

## 本地存档读取：localStorage（Web）→ 内存字典回退。
func load_local(key: String) -> Variant:
	return storage.load(key)

func _load_history() -> Array:
	var raw: Variant = load_local("score_history")
	return raw if raw is Array else []

func _load_best() -> int:
	var raw: Variant = load_local("best_score")
	return int(raw) if raw != null else 0
