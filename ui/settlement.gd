extends Control
## 结算页（占位）：得分 / 本地最高 / 再来一局 / 分享 / 返回。
## 正式版按 GDD 5.4 得分构成展开明细，并接入成绩卡片分享演出（9.5.2）。

@onready var result_label: Label = $Center/Panel/Margin/VBox/ResultLabel
@onready var score_label: Label = $Center/Panel/Margin/VBox/ScoreLabel
@onready var best_label: Label = $Center/Panel/Margin/VBox/BestLabel

func setup(score: int, result: Dictionary) -> void:
	result_label.text = "旗开得胜" if result.get("win", false) else "再整旗鼓"
	score_label.text = "得分: %d" % score
	PlatformManager.impl.submit_score({ "score": score, "level": 1 }, {})
	PlatformManager.impl.score_submitted.connect(func(_ok): _refresh_best())
	_refresh_best()
	$Center/Panel/Margin/VBox/AgainButton.pressed.connect(func(): get_tree().reload_current_scene())
	$Center/Panel/Margin/VBox/MenuButton.pressed.connect(func(): get_tree().change_scene_to_file("res://ui/main_menu.tscn"))
	$Center/Panel/Margin/VBox/ShareButton.pressed.connect(func(): PlatformManager.impl.share({ "score": score, "placeholder": true }))

func _refresh_best() -> void:
	var best = PlatformManager.impl.load_local("best_score")
	best_label.text = "本地最高: %d" % int(best if best != null else 0)
