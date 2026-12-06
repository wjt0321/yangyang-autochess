extends Control
## 对局内菜单（主人 2026-12-06 诉求 7：没有游戏菜单，无法退出）。
## 触屏优先：点右上角「菜单」打开；可继续对局 / 返回主菜单 / 退出游戏。

signal closed()
signal to_main_menu()
signal quit_game()

const COLOR_PANEL := Color("#141B2E")
const COLOR_LINE := Color("#1E3A4A")
const COLOR_ACCENT := Color("#00E08A")
const COLOR_TEXT := Color("#D6E8FF")

var _title: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	visible = false


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.05, 0.92)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720, 720)
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_PANEL
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.border_color = COLOR_LINE
	sb.corner_radius_top_left = 16
	sb.corner_radius_top_right = 16
	sb.corner_radius_bottom_right = 16
	sb.corner_radius_bottom_left = 16
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	panel.add_child(vbox)

	_title = Label.new()
	var ls := LabelSettings.new()
	ls.font_size = 36
	ls.font_color = COLOR_ACCENT
	_title.label_settings = ls
	_title.text = "菜单"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_title)

	var resume := _make_button("继续对局", COLOR_TEXT)
	resume.pressed.connect(func() -> void: closed.emit())
	vbox.add_child(resume)

	var to_menu := _make_button("返回主菜单", COLOR_TEXT)
	to_menu.pressed.connect(func() -> void: to_main_menu.emit())
	vbox.add_child(to_menu)

	var quit := _make_button("退出游戏", Color("#FF4D6D"))
	quit.pressed.connect(func() -> void: quit_game.emit())
	vbox.add_child(quit)

	var close_btn := _make_button("关闭", COLOR_TEXT)
	close_btn.pressed.connect(func() -> void: closed.emit())
	vbox.add_child(close_btn)


func _make_button(text: String, color: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 96)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("#0A0A12")
	normal.border_width_left = 2
	normal.border_width_top = 2
	normal.border_width_right = 2
	normal.border_width_bottom = 2
	normal.border_color = COLOR_LINE
	normal.corner_radius_top_left = 10
	normal.corner_radius_top_right = 10
	normal.corner_radius_bottom_right = 10
	normal.corner_radius_bottom_left = 10
	b.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.border_color = COLOR_ACCENT
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.add_theme_color_override("font_color", color)
	b.add_theme_font_size_override("font_size", 28)
	return b


func open() -> void:
	visible = true


func close() -> void:
	visible = false
