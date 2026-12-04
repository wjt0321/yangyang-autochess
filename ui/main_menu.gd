extends Control
## 主菜单：继续 / 新对局 / 图鉴 / 设置（音量占位）/ 退出。
## 视觉基调（玄学赛博暗场）：墨蓝底 #0A0A12 + 面板 #141B2E + dim 青蓝格线 #1E3A4A + 阵营 neon 强调。

const COLOR_BG := Color("#0A0A12")
const COLOR_GRID := Color("#1E3A4A")
const COLOR_ACCENT := Color("#00E08A")
const COLOR_DIM := Color("#7FA89E")
const GRID_STEP := 64.0

@onready var continue_button: Button = $Center/VBox/ContinueButton
@onready var best_label: Label = $Center/VBox/BestLabel
@onready var settings_center: CenterContainer = $SettingsCenter
@onready var volume_slider: HSlider = $SettingsCenter/SettingsPanel/VBox/VolumeSlider
@onready var volume_label: Label = $SettingsCenter/SettingsPanel/VBox/VolumeLabel

var _syncing_volume := false

func _ready() -> void:
	resized.connect(queue_redraw)
	$Center/VBox/StartButton.pressed.connect(func(): get_tree().change_scene_to_file("res://ui/game.tscn"))
	continue_button.pressed.connect(func(): get_tree().change_scene_to_file("res://ui/game.tscn"))
	$Center/VBox/CodexButton.pressed.connect(func(): get_tree().change_scene_to_file("res://ui/codex.tscn"))
	$Center/VBox/SettingsButton.pressed.connect(func(): _open_settings())
	$Center/VBox/QuitButton.pressed.connect(func(): get_tree().quit())
	$SettingsCenter/SettingsPanel/VBox/CloseButton.pressed.connect(func(): settings_center.visible = false)
	_sync_volume_slider()
	volume_slider.value_changed.connect(_on_volume_changed)
	_refresh()
	_update_volume_label()

func _refresh() -> void:
	var best := int(SaveManager.data.get("best_score", 0))
	best_label.text = "本地最高分：%d" % best
	# MVP 无中途续局：继续入口仅表示「带着本地存档开新局」，无存档时置灰
	continue_button.disabled = not SaveManager.has_save()

func _open_settings() -> void:
	settings_center.visible = true
	_sync_volume_slider()
	_update_volume_label()

## 程序化回填滑条：静默（不触发写盘）。
func _sync_volume_slider() -> void:
	_syncing_volume = true
	volume_slider.value = roundi(SaveManager.get_volume() * 100.0)
	_syncing_volume = false

func _on_volume_changed(value: float) -> void:
	if _syncing_volume:
		return
	SaveManager.set_volume(value / 100.0)
	_update_volume_label()

func _update_volume_label() -> void:
	volume_label.text = "音量：%d%%" % roundi(SaveManager.get_volume() * 100.0)

## 暗场底 + dim 青蓝格线（GDD 6.4：墨蓝底 + dim 格线 + 阵营 neon 强调）
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BG)
	var cols := int(size.x / GRID_STEP) + 1
	var rows := int(size.y / GRID_STEP) + 1
	for i in range(cols + 1):
		var x := float(i) * GRID_STEP
		draw_line(Vector2(x, 0.0), Vector2(x, size.y), COLOR_GRID, 2.0)
	for j in range(rows + 1):
		var y := float(j) * GRID_STEP
		draw_line(Vector2(0.0, y), Vector2(size.x, y), COLOR_GRID, 2.0)
