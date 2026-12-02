extends Control
## 主菜单（占位）：开始挑战 / 图鉴 / 退出。
## 正式版本按 C01 像素基准 + 国风 UI 规范重绘（见 research/R04）。

func _ready() -> void:
	$Center/VBox/StartButton.pressed.connect(func(): get_tree().change_scene_to_file("res://ui/game.tscn"))
	$Center/VBox/CodexButton.pressed.connect(func(): get_tree().change_scene_to_file("res://ui/codex.tscn"))
	$Center/VBox/QuitButton.pressed.connect(func(): get_tree().quit())
