extends PlatformInterface
## 抖音小游戏适配（占位）：ttsdk 登录/排行/分享/存储。
## 注意：Godot 能否导出抖音小游戏、需要什么版本，以 research/R01 核查结论为准；
## 若平台不支持 Godot，本文件保留为接口占位，实际适配层可能迁移到其他引擎。

func login() -> void:
	# TODO: tt.login → 换取用户标识
	login_finished.emit({ "nickname": "抖音用户", "id": "tt_placeholder", "placeholder": true })

func submit_score(score: Dictionary, replay: Dictionary) -> void:
	# 签名对齐总纲契约（PlatformInterface.submit_score）；行为仍为占位，未接 ttsdk。
	# TODO: 上报开放数据域 / 云开发排行榜
	print("[Douyin] 占位提交成绩: score=%d" % int(score.get("score", 0)))
	score_submitted.emit(false)

func get_leaderboard() -> void:
	# TODO: 开放数据域渲染好友排行（子域隔离，主域不能直接读好友数据）
	leaderboard_received.emit([])

func share(payload: Dictionary) -> void:
	# TODO: tt.shareAppMessage（成绩卡片 / 接力阵容序列化）
	print("[Douyin] 占位分享: ", payload)
