extends PlatformInterface
## 网页/本地备份实现：本地存储走 user://，排行榜为本地最高分占位。
## 远期可替换为 BaaS 云排行，接口不变。

func submit_score(score: int, level: int, comp: Dictionary) -> void:
	var best := int(load_local("best_score") if load_local("best_score") != null else 0)
	if score > best:
		save_local("best_score", score)
	var history: Array = load_local("score_history") if load_local("score_history") != null else []
	history.append({ "score": score, "level": level, "comp": comp, "time": Time.get_unix_time_from_system() })
	save_local("score_history", history)
	score_submitted.emit(true)

func get_leaderboard() -> void:
	var history: Array = load_local("score_history") if load_local("score_history") != null else []
	history.sort_custom(func(a, b): return int(a.get("score", 0)) > int(b.get("score", 0)))
	leaderboard_received.emit(history.slice(0, mini(10, history.size())))

func share(payload: Dictionary) -> void:
	# 网页备份：复制序列化阵容到剪贴板，占位分享接力
	DisplayServer.clipboard_set(JSON.stringify(payload))
	print("[Web] 阵容已复制到剪贴板（占位分享）")
