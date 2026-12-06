extends Control
## 对局主界面（战斗 UI 闭环）：商店购棋 → 板凳 → 棋盘布阵 → 开战 → 回合结算 → 下一回合。
##
## 契约消费（docs/tasks/README.md §信号/接口契约，逐字对齐）：
##   MatchController.round_started(round: int)
##   MatchController.shop_refreshed(cards: Array)
##   MatchController.battle_started(snapshot: Dictionary)
##   MatchController.battle_finished(result: Dictionary)
##   MatchController.match_finished(score: Dictionary)
##   MatchController.player_hp_changed(hp: int, loss: int, round: int)   # T13b additive
##
## 状态读取：金币 / 回合 / 上场数 / 阵容 / 羁绊 一律取自 MatchController 公开字段；
## 已废弃的 round_advanced / gold_changed / score_settled 一律**不连接**，
## 主会话 D2 收紧移除后本文件仍可正常运行。
##
## 交互（触屏优先，长按 0.45s，鼠标同效）：
##   点板凳羊 = 选中 → 点棋盘格 = 布阵；长按棋盘格 = 撤回上阵；长按板凳羊 = 取消选中。
##   选中后点「卖出」= 出售（返还金币）。
##
## 取图纪律（GDD 7.4 / A2-1）：只经 AssetResolver.resolve(id) + modulate = tint_for(id)，
## 禁直连资源路径；正式资产缺失时自动回退占位 + 阵营 tint。

const ShopCardScene := preload("res://ui/shop_card.tscn")
const SettlementScene := preload("res://ui/settlement.tscn")
# T13a A2-1：战斗回放舞台（独立 CanvasLayer 覆盖，不参与 VBox 布局预算）。
const BattleStageScene := preload("res://ui/battle_stage.tscn")

# --- 玄学赛博暗场色板（GDD 6.2）---
const COLOR_BG := Color("#0A0A12")
const COLOR_PANEL := Color("#141B2E")
const COLOR_GRID := Color("#1E3A4A")
const COLOR_ACCENT := Color("#00E08A")
const COLOR_TEXT := Color("#D6E8FF")
const COLOR_DIM := Color("#7FA89E")
const COLOR_PIP_OFF := Color("#2A3440")
const COLOR_ENEMY := Color("#FF4D6D")
const COLOR_ENEMY_DIM := Color("#FF8A9E")
const COLOR_HP_OK := Color("#00E08A")       # 血量充裕
const COLOR_HP_WARN := Color("#FFC24D")     # 血量偏低
const COLOR_HP_LOW := Color("#FF4D6D")      # 血量危险
const PREVIEW_CELL := 40          # 战前对手迷你棋盘的单格尺寸（每方 rows × cols，A5 起 4 行 × 7 列）

const LONG_PRESS_SEC := 0.45
const SMOKE_ARG := "--t5-smoke"

var controller: MatchController
## 持有（选中）状态：一次只持有一个单位，用于布阵 / 换位 / 卖出。
## HELD_BENCH = 持有板凳单位（点棋盘格放置）；HELD_CELL = 持有棋盘单位（点另一格换位）。
const HELD_NONE := 0
const HELD_BENCH := 1
const HELD_CELL := 2
var held_kind: int = HELD_NONE
var held_bench_index: int = -1
var held_cell: Vector2i = Vector2i(-1, -1)
var cell_buttons: Dictionary = {}      # Vector2i -> Button
var bench_buttons: Array[Button] = []
var last_result: Dictionary = {}       # 最近一次 battle_finished.result
var last_snapshot: Dictionary = {}     # 最近一次 battle_started.snapshot
var battle_stage: Node = null         # T13a A2-1：战斗回放舞台（BattleStage 场景实例）
var _opponent_cells: Array[Panel] = [] # 战前预览迷你棋盘的 rows × cols 个格子
var _preview_rows: int = 4           # 预览迷你棋盘行数（= 每方逻辑行数）
var _preview_cols: int = 7           # 预览迷你棋盘列数（= 每方逻辑列数）
var _replay_active: bool = false       # 回放期间禁用商店 / 板凳 / 布阵 / 开战
var _replay_states: Array = []         # 最近一次回放结束时的单位状态（对账用）
var _stage_size: Vector2 = Vector2.ZERO
var settlement: Control = null
var help_panel: Control = null      # 说明面板（玩法 / 羁绊 / 角色一览）
var game_menu: Control = null       # 对局内菜单（返回主菜单 / 退出）
var _signal_counts: Dictionary = {"round_started": 0, "shop_refreshed": 0, "battle_started": 0, "battle_finished": 0, "match_finished": 0, "opponent_ready": 0}
var _flash_timer: Timer = null
var _hp_fill_style: StyleBoxFlat = null   # T13b 血条填充色块（按血量档位换色）

@onready var gold_label: Label = $Margin/VBox/HUD/GoldLabel
@onready var round_label: Label = $Margin/VBox/HUD/RoundLabel
@onready var limit_label: Label = $Margin/VBox/HUD/LimitLabel
@onready var hp_bar: ProgressBar = $Margin/VBox/HUD/HpBar
@onready var hp_label: Label = $Margin/VBox/HUD/HpLabel
@onready var level_label: Label = $Margin/VBox/LevelLabel
@onready var synergy_label: Label = $Margin/VBox/SynergyRow/SynergyLabel
@onready var synergy_info_button: Button = $Margin/VBox/SynergyRow/SynergyInfoButton
@onready var bench_title_label: Label = $Margin/VBox/BenchTitle
@onready var shop_title_label: Label = $Margin/VBox/ShopTitle
@onready var board_grid: GridContainer = $Margin/VBox/BoardGrid
@onready var bench_row: HBoxContainer = $Margin/VBox/BenchRow
@onready var shop_row: HBoxContainer = $Margin/VBox/ShopRow
@onready var hint_label: Label = $Margin/VBox/HintLabel
@onready var footer_label: Label = $Margin/VBox/FooterLabel
@onready var refresh_button: Button = $Margin/VBox/Controls/RefreshButton
@onready var lock_button: Button = $Margin/VBox/Controls/LockButton
@onready var sell_button: Button = $Margin/VBox/Controls/SellButton
@onready var start_button: Button = $Margin/VBox/StartButton
@onready var info_button: Button = $Margin/VBox/HUD/InfoButton
@onready var menu_button: Button = $Margin/VBox/HUD/MenuButton
@onready var xp_button: Button = $Margin/VBox/Controls/XpButton
@onready var opponent_preview: VBoxContainer = $Margin/VBox/OpponentPreview
@onready var opponent_grid: GridContainer = $Margin/VBox/OpponentPreview/Grid
@onready var opponent_synergy_label: Label = $Margin/VBox/OpponentPreview/Head/SynergyLabel


func _ready() -> void:
	controller = MatchController.new()
	_connect_contract_signals()
	_build_board()
	_build_bench()
	_build_opponent_preview()
	_init_hp_bar()
	_create_battle_stage()
	_create_overlays()
	_connect_controls()
	if SMOKE_ARG in OS.get_cmdline_user_args():
		# 无头自检：回放立即播完（演出节奏不参与断言），但仍走完整事件流。
		battle_stage.set_turbo(true)
		_run_self_check()
		return
	controller.start_match()
	_refresh_all()


# --- 契约信号接线（只用总纲契约信号；deprecated 信号一律不接）---

func _connect_contract_signals() -> void:
	controller.round_started.connect(_on_round_started)
	controller.shop_refreshed.connect(_on_shop_refreshed)
	controller.battle_started.connect(_on_battle_started)
	controller.opponent_ready.connect(_on_opponent_ready)
	controller.battle_finished.connect(_on_battle_finished)
	controller.match_finished.connect(_on_match_finished)
	# T13b additive 信号（非既有契约信号，不改既有接线）。
	controller.player_hp_changed.connect(_on_player_hp_changed)
	# 阶段 2：等级 / 经验变化通知（additive 信号）。
	controller.population_changed.connect(_on_population_changed)


func _on_round_started(_round: int) -> void:
	_signal_counts["round_started"] += 1
	_refresh_all()


func _on_shop_refreshed(cards: Array) -> void:
	_signal_counts["shop_refreshed"] += 1
	_rebuild_shop(cards)
	_refresh_hud()


func _on_battle_started(snapshot: Dictionary) -> void:
	_signal_counts["battle_started"] += 1
	last_snapshot = snapshot
	_update_footer()


## 底栏：上一轮对手阵容（取自 battle_started.snapshot.units_b），顺带填掉底部留白。
func _update_footer() -> void:
	var units_b: Array = last_snapshot.get("units_b", [])
	if units_b.is_empty():
		footer_label.text = ""
		return
	var counts: Dictionary = {}
	for u in units_b:
		var key := str(u.get("name", "?"))
		counts[key] = int(counts.get(key, 0)) + 1
	var parts: Array[String] = []
	for key in counts.keys():
		parts.append("%s×%d" % [str(key), int(counts[key])])
	footer_label.text = "上轮对手：" + "、".join(parts)


func _on_battle_finished(result: Dictionary) -> void:
	_signal_counts["battle_finished"] += 1
	last_result = result
	# T13a A2-3：battle_finished 之后先播战斗回放，播完（或被跳过）才进结算。
	# battle_finished 早于 MatchController._settle，此刻 controller.last_score 还是上一回合的分解；
	# 结算面板改到回放结束后再 call_deferred（沿用既有约定读本回合分数分解）。
	_start_replay(result)


## T13a A2-3 / A2-4：进入战斗回放——回放期间禁用商店 / 板凳 / 布阵 / 开战。
func _start_replay(result: Dictionary) -> void:
	if battle_stage == null:
		call_deferred("_present_round_settlement", result)
		return
	_replay_active = true
	_replay_states = []
	_set_prep_interactive(false)
	_refresh_controls()
	battle_stage.setup(last_snapshot, result)
	var on_done := Callable(self, "_on_replay_finished")
	if battle_stage.is_connected("replay_finished", on_done):
		battle_stage.disconnect("replay_finished", on_done)
	battle_stage.connect("replay_finished", on_done, CONNECT_ONE_SHOT)
	battle_stage.start_replay()


## 回放播完 / 被跳过：恢复交互并进回合结算（分数分解延到本帧末读）。
func _on_replay_finished() -> void:
	_replay_active = false
	if battle_stage != null:
		_replay_states = battle_stage.get_unit_states()
	_set_prep_interactive(true)
	_refresh_controls()
	call_deferred("_present_round_settlement", last_result)


func _on_match_finished(score: Dictionary) -> void:
	_signal_counts["match_finished"] += 1
	call_deferred("_present_final_summary", score)


## T13b：玩家血量变化（战斗结算扣血后触发）——刷新血条并提示本回合扣血。
func _on_player_hp_changed(hp: int, loss: int, _round: int) -> void:
	_refresh_hp_display()
	if loss > 0:
		_flash("本回合 -%d 血 ｜ 剩余 %d" % [loss, hp])


## 阶段 2：等级 / 经验变化 → 刷新等级行与按钮禁用态。
func _on_population_changed(_level: int, _xp: int, _unit_cap: int) -> void:
	_refresh_hud()


# --- 界面构建 ---

func _connect_controls() -> void:
	refresh_button.pressed.connect(_on_refresh_pressed)
	lock_button.pressed.connect(_on_lock_pressed)
	sell_button.pressed.connect(_on_sell_pressed)
	start_button.pressed.connect(_on_start_pressed)
	xp_button.pressed.connect(_on_buy_xp_pressed)
	info_button.pressed.connect(_on_info_pressed)
	menu_button.pressed.connect(_on_menu_pressed)
	synergy_info_button.pressed.connect(_on_synergy_info_pressed)


func _build_board() -> void:
	for y in controller.board.rows:
		for x in controller.board.cols:
			var cell := Vector2i(x, y)
			var btn := _make_cell_slot()
			btn.set_meta("kind", "cell")
			btn.set_meta("cell", cell)
			board_grid.add_child(btn)
			cell_buttons[cell] = btn
			_attach_press(btn)


func _build_bench() -> void:
	for i in controller.bench.slots:
		var btn := _make_bench_slot()
		btn.set_meta("kind", "bench")
		btn.set_meta("bench_index", i)
		bench_row.add_child(btn)
		bench_buttons.append(btn)
		_attach_press(btn)


## T13a A2-2：战前对手预览——敌方 rows×cols 迷你棋盘（准备阶段显示在棋盘上方）。
## 迷你棋盘只是 VBox 里的一个普通容器，占位尺寸计入布局预算（实测值见 _check_layout 打印）。
func _build_opponent_preview() -> void:
	for child in opponent_grid.get_children():
		opponent_grid.remove_child(child)
		child.queue_free()
	_opponent_cells.clear()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(COLOR_ENEMY_DIM, 0.12)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(COLOR_ENEMY, 0.55)
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_right = 6
	sb.corner_radius_bottom_left = 6
	_preview_rows = maxi(1, controller.board.rows)
	_preview_cols = maxi(1, controller.board.cols)
	for i in _preview_rows * _preview_cols:
		var cell := Panel.new()
		cell.name = "PreviewCell%d" % i
		cell.custom_minimum_size = Vector2(PREVIEW_CELL, PREVIEW_CELL)
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_theme_stylebox_override("panel", sb)
		var art := TextureRect.new()
		art.name = "Art"
		art.position = Vector2(4, 4)
		art.size = Vector2(PREVIEW_CELL - 8, PREVIEW_CELL - 8)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cell.add_child(art)
		opponent_grid.add_child(cell)
		_opponent_cells.append(cell)


## T13b 血条样式（占位阶段只用色块，不引入新美术资源）：背景深色，填充色按血量档位换色。
func _init_hp_bar() -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = COLOR_GRID
	hp_bar.add_theme_stylebox_override("background", bg)
	_hp_fill_style = StyleBoxFlat.new()
	_hp_fill_style.bg_color = COLOR_HP_OK
	hp_bar.add_theme_stylebox_override("fill", _hp_fill_style)


## 创建说明面板与对局内菜单（独立 Control 覆盖层，不参与 VBox 布局预算）。
func _create_overlays() -> void:
	help_panel = load("res://ui/help_panel.gd").new()
	add_child(help_panel)
	help_panel.closed.connect(func() -> void: help_panel.visible = false)
	game_menu = load("res://ui/game_menu.gd").new()
	add_child(game_menu)
	game_menu.closed.connect(func() -> void: game_menu.visible = false)
	game_menu.to_main_menu.connect(_on_to_main_menu)
	game_menu.quit_game.connect(_on_quit_game)
	# 菜单后建 → 绘制在上层，保证盖住说明面板（两者同时打开时菜单优先）。
	game_menu.move_to_front()


## T13a A2-1：创建战斗回放舞台（独立 CanvasLayer 覆盖，不参与 VBox 布局预算）。
func _create_battle_stage() -> void:
	if battle_stage != null:
		return
	battle_stage = BattleStageScene.instantiate()
	add_child(battle_stage)
	_stage_size = battle_stage.get_stage_size()


## T13a A2-2：对手预生成信号（MatchController.opponent_ready）——准备阶段展示敌方阵容与站位。
func _on_opponent_ready(snapshot: Dictionary) -> void:
	_signal_counts["opponent_ready"] += 1
	_fill_opponent_preview(snapshot.get("units_b", []), snapshot.get("synergies_b", []))


## 填充敌方迷你棋盘：显示行 0 = 敌方后排（逻辑 y=1），显示行 1 = 敌方前排（逻辑 y=0）。
func _fill_opponent_preview(units_b: Array, synergies_b: Array) -> void:
	for cell in _opponent_cells:
		var art: TextureRect = cell.get_node("Art")
		art.texture = null
	for u in units_b:
		var raw: Dictionary = u
		var cell_data: Array = raw.get("cell", [0, 0])
		if cell_data.size() < 2:
			continue
		var x := int(cell_data[0])
		var y := int(cell_data[1])
		var display_row := _preview_rows - 1 - y
		var index := display_row * _preview_cols + x
		if index < 0 or index >= _opponent_cells.size():
			continue
		var cell: Panel = _opponent_cells[index]
		var art: TextureRect = cell.get_node("Art")
		var asset_id := _asset_id_for_char(str(raw.get("id", "")))
		if not asset_id.is_empty():
			art.texture = AssetResolver.resolve(asset_id)
			art.modulate = AssetResolver.tint_for(asset_id)
	var names: Array[String] = []
	for s in synergies_b:
		var syn: Dictionary = s
		names.append("%s×%d" % [str(syn.get("name", "")), int(syn.get("count", 0))])
	var shown: Array[String] = []
	var extra := 0
	for i in names.size():
		if i < 3:
			shown.append(names[i])
		else:
			extra += 1
	if extra > 0:
		shown.append("等%d个" % extra)
	opponent_synergy_label.text = ("敌方羁绊 " + "、".join(shown)) if shown.size() > 0 else ""


## T13a A2-3：回放期间禁用商店 / 板凳 / 布阵（棋盘格 + 板凳位 + 商店卡）。
func _set_prep_interactive(enabled: bool) -> void:
	for btn in bench_buttons:
		btn.disabled = not enabled
	for cell in cell_buttons:
		var btn: Button = cell_buttons[cell]
		btn.disabled = not enabled
	for child in shop_row.get_children():
		var card := child as Button
		if card != null:
			card.disabled = not enabled


## 棋盘精灵资产编号（战前预览用；只经 AssetResolver.resolve / tint_for，禁直连资源路径）。
func _asset_id_for_char(char_id: String) -> String:
	if char_id.is_empty():
		return ""
	var chara: Dictionary = DataRegistry.get_character(char_id)
	var assets: Dictionary = chara.get("assets", {})
	var asset_id := str(assets.get("sprite_sheet", ""))
	if asset_id.is_empty():
		asset_id = char_id
	return asset_id


## 棋盘格（128×128）：卡面/精灵图 + 名称 + 星级槽，全部为引擎叠加层。
func _make_cell_slot() -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(128, 128)
	btn.focus_mode = Control.FOCUS_NONE
	_apply_slot_styles(btn, false)
	btn.add_child(_make_art(Rect2(16, 4, 96, 68)))
	btn.add_child(_make_name_label(Rect2(0, 74, 128, 28), 18))
	btn.add_child(_make_stars(Rect2(46, 106, 34, 10)))
	return btn


## 板凳位（96×96）。
func _make_bench_slot() -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(96, 96)
	btn.focus_mode = Control.FOCUS_NONE
	_apply_slot_styles(btn, false)
	btn.add_child(_make_art(Rect2(12, 2, 72, 52)))
	btn.add_child(_make_name_label(Rect2(0, 56, 96, 24), 16))
	btn.add_child(_make_stars(Rect2(30, 82, 34, 10)))
	return btn


func _make_art(rect: Rect2) -> TextureRect:
	var art := TextureRect.new()
	art.name = "Art"
	art.position = rect.position
	art.size = rect.size
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return art


func _make_name_label(rect: Rect2, font_size: int) -> Label:
	var lbl := Label.new()
	lbl.name = "Name"
	lbl.position = rect.position
	lbl.size = rect.size
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.clip_text = true
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var settings := LabelSettings.new()
	settings.font_size = font_size
	settings.font_color = COLOR_TEXT
	lbl.label_settings = settings
	return lbl


## 星级槽（3 格叠加层；亮格数 = 当前星级）。
func _make_stars(rect: Rect2) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = "Stars"
	row.position = rect.position
	row.size = rect.size
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 2)
	for i in 3:
		var pip := ColorRect.new()
		pip.name = "Pip%d" % i
		pip.custom_minimum_size = Vector2(10, 10)
		pip.color = COLOR_PIP_OFF
		pip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(pip)
	return row


func _apply_slot_styles(btn: Button, selected: bool) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = COLOR_PANEL if not selected else Color("#1E1430")
	normal.border_width_left = 2
	normal.border_width_top = 2
	normal.border_width_right = 2
	normal.border_width_bottom = 2
	normal.border_color = COLOR_ACCENT if selected else COLOR_GRID
	normal.corner_radius_top_left = 8
	normal.corner_radius_top_right = 8
	normal.corner_radius_bottom_right = 8
	normal.corner_radius_bottom_left = 8
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", normal)
	btn.add_theme_stylebox_override("pressed", normal)
	btn.add_theme_stylebox_override("focus", normal)
	# 回放期间禁用棋盘 / 板凳格：禁用态沿用同一外观，避免视觉跳变。
	btn.add_theme_stylebox_override("disabled", normal)


# --- 刷新 ---

func _refresh_all() -> void:
	_refresh_hud()
	_refresh_board()
	_refresh_bench()


func _refresh_hud() -> void:
	gold_label.text = "金币 %d" % controller.gold
	round_label.text = "回合 %d/%d" % [controller.round_num, controller.total_rounds()]
	limit_label.text = "上场 %d/%d" % [controller.board.unit_count(), controller.board.max_units]
	_refresh_level_label()
	_refresh_shop_title()
	_refresh_hp_display()
	_refresh_synergy_label()
	_refresh_controls()
	# 持有态可能因购买 / 合成 / 卖出而失效
	if held_kind == HELD_BENCH and held_bench_index >= controller.bench.units.size():
		_clear_held()
	elif held_kind == HELD_CELL and controller.board.get_unit(held_cell) == null:
		_clear_held()


## 阶段 2：等级 / 经验 / 上阵上限显示（独立一行，不挤 HUD 横排）。
## 经验分母 = 满级所需累计 XP（population.xp_to_next 末位），分子 = 当前累计 XP（满级后封顶显示）。
func _refresh_level_label() -> void:
	var cfg: Dictionary = controller.population_config()
	var level := int(controller.player_level)
	var xp := int(controller.player_xp)
	var thresholds: Array = cfg.get("xp_to_next", [])
	var total_xp := int(thresholds[thresholds.size() - 1]) if thresholds.size() > 0 else 0
	level_label.text = "等级 %d · 经验 %d/%d · 上阵上限 %d" % [
		level, mini(xp, total_xp), total_xp, controller.player_unit_cap(),
	]


## T30 利息 / 商店费用档概率显示。
## 落点选 ShopTitle（原文本「商店」，约 44px，横向余量约 644px）而非 HUD / 新增节点：
##   - 新增 VBox 子节点 = 1.5×字号 + 16 separation ≥ 28px > 27px 余量（vbox_min 1253/1280），必破断言；
##   - HUD 横向仅剩约 96px，追加文案会撑破 ≤720（视觉上限 688）；
##   - SynergyLabel / FooterLabel 是 autowrap_mode=3，文本变长会换行加高，同样吃光余量。
## 全部为纯读展示：interest_for / odds_for_round 均不消耗 rng、不改状态（smoke 基线不受影响）。
func _refresh_shop_title() -> void:
	var interest := controller.interest_for(controller.gold)
	var odds: Array = ShopModel.odds_for_round(controller.round_num)
	var parts: Array[String] = ["商店"]
	parts.append("利息 +%d" % interest)
	if odds.size() >= 3:
		parts.append("概率 %d/%d/%d" % [int(odds[0]), int(odds[1]), int(odds[2])])
	shop_title_label.text = " · ".join(parts)


## T13b 玩家血量显示：血条 + 文字；血量档位用色块区分（绿 / 黄 / 红）。
func _refresh_hp_display() -> void:
	var hp_max := _player_hp_max()
	var hp := int(controller.player_hp)
	hp_label.text = "血量 %d" % hp
	hp_bar.max_value = float(maxi(1, hp_max))
	hp_bar.value = float(hp)
	if _hp_fill_style != null:
		var ratio := float(hp) / float(maxi(1, hp_max))
		_hp_fill_style.bg_color = COLOR_HP_OK if ratio > 0.5 else (COLOR_HP_WARN if ratio > 0.2 else COLOR_HP_LOW)


## 血条上限（balance.player_hp.initial）。
func _player_hp_max() -> int:
	return int(DataRegistry.balance.get("player_hp", {}).get("initial", 100))


## 羁绊展示走总纲契约形态 SynergyResolver.resolve(units) -> {active, element_mods}。
## 只显示已激活羁绊；档位与效果说明走「说明」面板（help_panel.gd，数据同源 synapses.json）。
## 只传上场棋子数组（板凳不计入），不依赖已废弃的 BoardModel 兼容形态。
func _refresh_synergy_label() -> void:
	var resolved: Variant = SynergyResolver.resolve(controller.board.all_units())
	var active: Array = []
	if resolved is Dictionary:
		active = resolved.get("active", [])
	var names: Array[String] = []
	for s in active:
		names.append("%s×%d%s" % [
			str(s.get("name", "")), int(s.get("count", 0)),
			_next_tier_hint(str(s.get("id", "")), int(s.get("count", 0)))])
	synergy_label.text = "羁绊 " + ("、".join(names) if names.size() > 0 else "无")


## 下一档门槛提示（"（还差1只到4档）"）；已满档则不再提示。
func _next_tier_hint(syn_id: String, count: int) -> String:
	var table: Dictionary = DataRegistry.synergies
	for group_key in ["camp_synergies", "profession_synergies"]:
		for s in table.get(group_key, []):
			var syn: Dictionary = s
			if str(syn.get("id", "")) != syn_id:
				continue
			var tiers: Array = syn.get("tiers", [])
			for t in tiers:
				var threshold := int(t)
				if count < threshold:
					return "（还差%d只到%d档）" % [threshold - count, threshold]
	return ""


func _refresh_controls() -> void:
	if _replay_active:
		# T13a A2-3：回放期间商店 / 锁店 / 卖出 / 开战全部禁用。
		refresh_button.disabled = true
		lock_button.disabled = true
		sell_button.disabled = true
		start_button.disabled = true
		xp_button.disabled = true
		return
	var preparing: bool = controller.fsm.current == MatchStateMachine.State.SHOP \
		or controller.fsm.current == MatchStateMachine.State.PREP
	var refresh_cost := int(DataRegistry.balance.get("economy", {}).get("refresh_cost", 2))
	refresh_button.disabled = not preparing or controller.gold < refresh_cost
	lock_button.disabled = not preparing
	lock_button.text = "已锁店" if controller.shop_locked else "锁店"
	sell_button.disabled = held_kind == HELD_NONE
	start_button.disabled = not preparing
	start_button.text = "开始战斗"
	# 阶段 2：买经验按钮（非准备阶段 / 金币不足 / 已满级 → 禁用）。
	var pop: Dictionary = controller.population_config()
	var xp_cost := int(pop.get("xp_buy_cost", 0))
	xp_button.text = "买经验 %d金" % xp_cost
	xp_button.disabled = not preparing or controller.gold < xp_cost or int(controller.player_level) >= int(pop.get("max_level", 1))

func _refresh_board() -> void:
	for cell in cell_buttons:
		var btn: Button = cell_buttons[cell]
		var unit: UnitInstance = controller.board.get_unit(cell)
		var art: TextureRect = btn.get_node("Art")
		var name_lbl: Label = btn.get_node("Name")
		var stars: HBoxContainer = btn.get_node("Stars")
		if unit == null:
			art.texture = null
			art.visible = false
			name_lbl.text = ""
			_set_pips(stars, 0, COLOR_PIP_OFF)
		else:
			art.visible = true
			var asset_id := _sprite_asset_id(unit)
			art.texture = AssetResolver.resolve(asset_id)
			art.modulate = AssetResolver.tint_for(asset_id)
			name_lbl.text = str(unit.data.get("name", ""))
			_set_pips(stars, unit.star, AssetResolver.tint_for(asset_id))
		_apply_slot_styles(btn, held_kind == HELD_CELL and held_cell == cell)


func _refresh_bench() -> void:
	bench_title_label.text = "板凳 %d/%d" % [controller.bench.units.size(), controller.bench.slots]
	for i in bench_buttons.size():
		var btn: Button = bench_buttons[i]
		var art: TextureRect = btn.get_node("Art")
		var name_lbl: Label = btn.get_node("Name")
		var stars: HBoxContainer = btn.get_node("Stars")
		if i < controller.bench.units.size():
			var unit: UnitInstance = controller.bench.units[i]
			art.visible = true
			var asset_id := _sprite_asset_id(unit)
			art.texture = AssetResolver.resolve(asset_id)
			art.modulate = AssetResolver.tint_for(asset_id)
			name_lbl.text = str(unit.data.get("name", ""))
			_set_pips(stars, unit.star, AssetResolver.tint_for(asset_id))
		else:
			art.texture = null
			art.visible = false
			name_lbl.text = ""
			_set_pips(stars, 0, COLOR_PIP_OFF)
		_apply_slot_styles(btn, held_kind == HELD_BENCH and held_bench_index == i)


func _set_pips(stars: HBoxContainer, count: int, tint: Color) -> void:
	var idx := 0
	for pip in stars.get_children():
		var cr := pip as ColorRect
		if cr == null:
			continue
		cr.color = tint if idx < count else COLOR_PIP_OFF
		idx += 1


func _rebuild_shop(cards: Array) -> void:
	for child in shop_row.get_children():
		shop_row.remove_child(child)
		child.queue_free()
	for i in cards.size():
		var card := ShopCardScene.instantiate()
		shop_row.add_child(card)
		card.setup(cards[i], i, _owned_count_of(str((cards[i] as Dictionary).get("id", ""))))
		card.card_clicked.connect(_on_card_clicked)


## 玩家已持有的同名角色份数（棋盘 + 板凳合计），用于商店卡提示。
func _owned_count_of(char_id: String) -> int:
	if char_id.is_empty():
		return 0
	var n := 0
	for u in controller.board.all_units():
		if str(u.get_id()) == char_id:
			n += 1
	for u in controller.bench.units:
		if str(u.get_id()) == char_id:
			n += 1
	return n


## 棋盘精灵资产编号（配置只写素材 ID，禁硬编码路径）。
func _sprite_asset_id(unit: UnitInstance) -> String:
	var assets: Dictionary = unit.data.get("assets", {})
	var asset_id := str(assets.get("sprite_sheet", ""))
	if asset_id.is_empty():
		asset_id = str(unit.get_id())
	return asset_id


# --- 交互（点击 / 长按）---

## 长按判定：button_down 起表，超时视为长按；button_up 未超时视为短按。
## 走 gui_input 而不是 pressed，这样能区分「点一下」与「按住不放」。
func _attach_press(btn: Button) -> void:
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = LONG_PRESS_SEC
	btn.add_child(timer)
	var state: Dictionary = {"long": false}
	timer.timeout.connect(func() -> void: state["long"] = true)
	btn.gui_input.connect(func(event: InputEvent) -> void: _on_slot_gui_input(btn, event, timer, state))


func _on_slot_gui_input(btn: Button, event: InputEvent, timer: Timer, state: Dictionary) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if mb.pressed:
		state["long"] = false
		timer.start()
	else:
		timer.stop()
		if state["long"]:
			state["long"] = false
			_dispatch_long(btn)
		else:
			_dispatch_short(btn)


func _dispatch_short(btn: Button) -> void:
	var kind := str(btn.get_meta("kind", ""))
	if kind == "cell":
		_tap_cell(btn.get_meta("cell", Vector2i(-1, -1)))
	else:
		_tap_bench(int(btn.get_meta("bench_index", -1)))


func _dispatch_long(btn: Button) -> void:
	var kind := str(btn.get_meta("kind", ""))
	if kind == "cell":
		_long_press_cell(btn.get_meta("cell", Vector2i(-1, -1)))
	else:
		_long_press_bench(int(btn.get_meta("bench_index", -1)))


## 点击棋盘格：
##   持有板凳羊 → 放到该格（格内有羊 → 两者换位）。
##   持有场上羊 → 与该格换位（该格为空 → 移过去）。
##   什么都没持有 → 拿起该格的羊（再点另一格即换位）。
func _tap_cell(cell: Vector2i) -> void:
	if not controller.board.is_valid_cell(cell):
		return
	if held_kind == HELD_BENCH:
		_place_bench_unit(cell)
		return
	if held_kind == HELD_CELL:
		_move_held_cell(cell)
		return
	var unit := controller.board.get_unit(cell)
	if unit != null:
		held_kind = HELD_CELL
		held_cell = cell
	_refresh_all()


## 点击板凳位：拿起 / 再点取消；若手上持有场上羊 → 两者换位。
func _tap_bench(index: int) -> void:
	if index < 0 or index >= controller.bench.units.size():
		return
	if held_kind == HELD_CELL:
		# 场上单位与板凳单位换位（板凳位数不变 → 板凳满时也能换）。
		if controller.swap_board_and_bench(held_cell, index):
			_flash("已与场上单位换位")
			_clear_held()
		else:
			_flash("换位失败")
		_refresh_all()
		return
	if held_kind == HELD_BENCH and held_bench_index == index:
		_clear_held()
	else:
		held_kind = HELD_BENCH
		held_bench_index = index
	_refresh_all()


## 清除持有状态。
func _clear_held() -> void:
	held_kind = HELD_NONE
	held_bench_index = -1
	held_cell = Vector2i(-1, -1)


## 长按棋盘格：撤回上阵（棋子回板凳）。
func _long_press_cell(cell: Vector2i) -> void:
	if not controller.board.is_valid_cell(cell):
		return
	if controller.board.get_unit(cell) == null:
		if held_kind == HELD_CELL and held_cell == cell:
			_clear_held()
		_refresh_all()
		return
	if controller.board_to_bench(cell):
		_flash("已撤回上阵")
	else:
		_flash("板凳已满，无法撤回")
	if held_kind == HELD_CELL and held_cell == cell:
		_clear_held()
	_refresh_all()


## 长按板凳位：取消持有。
func _long_press_bench(index: int) -> void:
	if index < 0:
		return
	if held_kind == HELD_BENCH and held_bench_index == index:
		_clear_held()
	_refresh_all()


## 把持有的板凳羊放到指定格；目标格有羊时两者换位（板凳↔棋盘，人数守恒）。
func _place_bench_unit(cell: Vector2i) -> void:
	if held_bench_index < 0 or held_bench_index >= controller.bench.units.size():
		return
	if controller.board.get_unit(cell) != null:
		# 目标格有羊 → 板凳与棋盘换位（原占位者回板凳，板凳位数不变）。
		if controller.swap_board_and_bench(cell, held_bench_index):
			_flash("已与场上单位换位")
			_clear_held()
			_refresh_all()
			return
		_flash("换位失败")
		return
	if controller.place_from_bench(held_bench_index, cell):
		_clear_held()
		_refresh_all()
	else:
		_flash("上场人数已满")


## 把持有的场上羊移到目标格（目标格有羊 → 两者互换）。
func _move_held_cell(cell: Vector2i) -> void:
	if held_kind != HELD_CELL:
		return
	if held_cell == cell:
		_clear_held()
		_refresh_all()
		return
	if controller.swap_board_units(held_cell, cell):
		held_cell = cell
		_flash("已换位")
	else:
		_flash("换位失败")
	_refresh_all()


# --- 按钮回调 ---

func _on_card_clicked(index: int) -> void:
	if _replay_active:
		return
	if controller.buy_offer(index):
		_refresh_all()
	else:
		# 失败原因由控制器给出（金币不足 / 板凳已满 / 不能三合一…），
		# 不再一律报「金币不足」（主人 2026-12-06 诉求 5）。
		_flash(controller.last_buy_error if not controller.last_buy_error.is_empty() else "买不了这张卡")


func _on_refresh_pressed() -> void:
	controller.refresh_shop()
	_refresh_hud()


func _on_lock_pressed() -> void:
	controller.shop_locked = not controller.shop_locked
	_refresh_controls()


func _on_sell_pressed() -> void:
	if held_kind == HELD_BENCH:
		controller.sell_bench(held_bench_index)
		_clear_held()
	elif held_kind == HELD_CELL:
		controller.sell_board_unit(held_cell)
		_clear_held()
	_refresh_all()


## 主按钮（独立醒目大按钮）：一次点击 = 布阵 + 开战。
## 内部仍走状态机合法路径 SHOP→PREP→BATTLE（状态机守卫不被绕过）。
func _on_start_pressed() -> void:
	if _replay_active:
		return
	if controller.fsm.current == MatchStateMachine.State.SHOP:
		if not controller.enter_prep():
			return
	if controller.fsm.current == MatchStateMachine.State.PREP:
		controller.start_battle()
	_refresh_controls()


## 说明面板：玩法 / 羁绊 / 角色一览。
func _on_info_pressed() -> void:
	if help_panel != null:
		# 打开说明时收起菜单（说明面板内容更全，且层级在菜单之下）。
		if game_menu != null:
			game_menu.visible = false
		help_panel.open("overview", controller)


## 羁绊说明：点击羁绊行旁的「?」查看全部羁绊档位与效果。
func _on_synergy_info_pressed() -> void:
	if help_panel != null:
		help_panel.open("synergy", controller)


## 对局内菜单：继续 / 返回主菜单 / 退出游戏。
func _on_menu_pressed() -> void:
	if game_menu != null:
		# 打开菜单时收起说明面板，避免两个遮罩叠加（菜单应盖在说明之上）。
		if help_panel != null:
			help_panel.visible = false
		game_menu.open()


func _on_to_main_menu() -> void:
	game_menu.visible = false
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")


func _on_quit_game() -> void:
	game_menu.visible = false
	get_tree().quit()


## 阶段 2：买经验（准备阶段专用）——金币不足 / 已满级时给出提示，状态不变。
func _on_buy_xp_pressed() -> void:
	var cfg: Dictionary = controller.population_config()
	if int(controller.player_level) >= int(cfg.get("max_level", 1)):
		_flash("已达最高等级")
		return
	if controller.gold < int(cfg.get("xp_buy_cost", 0)):
		_flash("金币不足")
		return
	if controller.buy_experience():
		_refresh_all()
	else:
		_flash("买经验失败")


func _flash(msg: String) -> void:
	hint_label.text = msg
	if _flash_timer == null:
		_flash_timer = Timer.new()
		_flash_timer.one_shot = true
		_flash_timer.wait_time = 1.6
		_flash_timer.timeout.connect(func() -> void: hint_label.text = _default_hint())
		add_child(_flash_timer)
	_flash_timer.start()


func _default_hint() -> String:
	return "点板凳羊 → 点格布阵 ｜ 点场上羊 → 点另一格换位 ｜ 长按格撤回 ｜ 选好后点卖出"


# --- 结算展示 ---

## 回合结算：本回合胜负 + 分数分解（胜/血量/效率/羁绊/星级）。
func _present_round_settlement(result: Dictionary) -> void:
	var breakdown: Dictionary = controller.last_score
	if breakdown.is_empty():
		breakdown = {}
	_show_settlement({
		"mode": "round",
		"round": int(result.get("round", controller.round_num)),
		"result": result,
		"breakdown": breakdown,
		"total": controller.total_score,
		"total_rounds": controller.total_rounds(),
		"final_win": bool(result.get("win", false)),
		"seed": controller.match_seed,
		"comp": _roster_snapshot(),
		# T13b：玩家血量（本回合扣血 + 剩余）与淘汰标记。
		"player_hp": int(controller.player_hp),
		"hp_loss": int(controller.last_hp_loss),
		"eliminated": bool(controller.eliminated),
	})


## 终局总结：总分 + 逐回合分解（取自 match_finished.score.rounds）。
func _present_final_summary(score: Dictionary) -> void:
	_show_settlement({
		"mode": "final",
		"round": controller.round_num,
		"result": last_result,
		"breakdown": controller.last_score,
		"rounds": score.get("rounds", []),
		"total": int(score.get("total", controller.total_score)),
		"total_rounds": controller.total_rounds(),
		"final_win": bool(score.get("final_win", false)),
		"seed": int(score.get("seed", controller.match_seed)),
		"comp": _roster_snapshot(),
		# T13b：终局玩家血量与淘汰标记（match_finished 载荷 R5）。
		"player_hp": int(score.get("player_hp", controller.player_hp)),
		"hp_loss": int(controller.last_hp_loss),
		"eliminated": bool(score.get("eliminated", false)),
		"rounds_played": int(score.get("rounds_played", controller.round_num)),
		# 阶段 2：最终等级与上场上限（只增不改的载荷键，供结算页展示）。
		"player_level": int(score.get("player_level", controller.player_level)),
		"final_unit_cap": int(score.get("final_unit_cap", controller.player_unit_cap())),
		# 阶段 4b（裁决 S4-6，只增不改）：终局名次 / 存活人数 / 已淘汰名单，供结算页展示。
		"rank": int(score.get("rank", 0)),
		"alive_count": int(score.get("alive_count", 0)),
		"eliminated_players": score.get("eliminated_players", []),
		"player_count": (score.get("players", []) as Array).size(),
	})


func _show_settlement(payload: Dictionary) -> void:
	_hide_settlement()
	var panel := SettlementScene.instantiate()
	add_child(panel)
	settlement = panel
	panel.next_round_pressed.connect(_on_settlement_next_round)
	panel.again_pressed.connect(_on_settlement_again)
	panel.menu_pressed.connect(_on_settlement_menu)
	panel.setup(payload)


func _hide_settlement() -> void:
	if settlement != null:
		remove_child(settlement)
		settlement.queue_free()
		settlement = null


func _on_settlement_next_round() -> void:
	_hide_settlement()
	controller.next_round()
	_refresh_all()


func _on_settlement_again() -> void:
	_hide_settlement()
	get_tree().reload_current_scene()


func _on_settlement_menu() -> void:
	_hide_settlement()
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")


## 阵容快照（成绩提交用）：上场棋子的 id / 名称 / 星级 / 站位 + 已激活羁绊。
func _roster_snapshot() -> Dictionary:
	var units: Array = []
	for u in controller.board.all_units():
		units.append({
			"id": u.get_id(),
			"name": str(u.data.get("name", "")),
			"star": u.star,
			"cell": [u.cell.x, u.cell.y],
		})
	return {
		"units": units,
		"synergies": controller.active_synergies.duplicate(true),
	}


# --- 无头自检（--t5-smoke）：实例化 game.tscn 并跑通整局状态迁移 ---

func _run_self_check() -> void:
	var failures: Array[String] = []
	controller.start_match(20261202)
	await get_tree().process_frame
	_check(failures, controller.round_num == 1, "初始回合 = 1")
	_check(failures, controller.shop_offers.size() > 0, "初始商店有候选（%d）" % controller.shop_offers.size())
	_check(failures, cell_buttons.size() == controller.board.rows * controller.board.cols, "棋盘格数 = %d" % cell_buttons.size())
	_check(failures, bench_buttons.size() == controller.bench.slots, "板凳位数 = %d" % bench_buttons.size())
	_check(failures, shop_row.get_child_count() == controller.shop_offers.size(), "商店卡数 = %d" % shop_row.get_child_count())
	await _check_layout(failures)
	# 阶段 2：等级行与买经验按钮（UI 必须能显示当前等级 / 经验 / 上阵上限）。
	_check(failures, level_label.text.contains("等级") and level_label.text.contains("上阵上限"),
		"等级行显示等级与上阵上限（实际 %s）" % level_label.text)
	_check(failures, xp_button.text.contains("买经验"),
		"买经验按钮文案（实际 %s）" % xp_button.text)

	for r in range(1, controller.total_rounds() + 1):
		# 购棋：买得起就买（买满板凳位为止）。
		# T13b：加入玩家血量与淘汰后，原「只买 3 只 / 只上架 3 只」的弱策略会在第 8 回合被淘汰，
		# 夹具改为买满板凳位、上架到棋盘人数上限——自检仍要跑满 10 回合的 UI 全流程。
		var guard := 0
		while controller.bench.units.size() < controller.bench.slots and guard < 20:
			guard += 1
			for i in controller.shop_offers.size():
				if controller.gold >= int(controller.shop_offers[i].get("cost", 1)):
					controller.buy_offer(i)
					break
		var owned := controller.board.unit_count() + controller.bench.units.size()
		_check(failures, owned >= 1, "R%d 在手棋子 %d 只" % [r, owned])
		# 布阵：点选板凳羊 → 点棋盘格（走真实 UI 路径）。
		# 按射程分前后排（与 tests/smoke.gd 的 _place_bench_by_range 同口径）：远程放后排、近战放前排。
		# 「全塞第一排」在 4×7 下比 2×5 更吃亏，会让自检 bot 提前淘汰、跑不满 10 回合的 UI 全流程。
		var placed := 0
		var guard_place := 0
		while controller.bench.units.size() > 0 and placed < controller.board.max_units and guard_place < 10:
			guard_place += 1
			var pick := _bench_max_range_index()
			if pick < 0:
				break
			var target := _first_free_cell_ranged(_bench_range(pick) >= 2.0)
			if target.x < 0:
				break
			_clear_held()
			_tap_bench(pick)
			if held_kind != HELD_BENCH or held_bench_index != pick:
				break
			_tap_cell(target)
			if controller.board.get_unit(target) != null:
				placed += 1
		_check(failures, controller.board.unit_count() >= 1, "R%d 上阵 %d 只" % [r, controller.board.unit_count()])
		# 开战
		controller.enter_prep()
		controller.start_battle()
		await _await_until(func() -> bool: return settlement != null, 60)
		_check(failures, controller.fsm.current == MatchStateMachine.State.SETTLE, "R%d 战斗后进入 SETTLE" % r)
		_check(failures, settlement != null, "R%d 回合结算面板弹出" % r)
		# T13a A2-6：回放播完后的单位 HP / 存活 / 坐标必须与 result.units 一致。
		var units_table: Array = controller.last_result.get("units", [])
		_check(failures, _replay_states.size() == units_table.size(),
			"R%d 回放单位数 == 终态表单位数（%d / %d）" % [r, _replay_states.size(), units_table.size()])
		var mismatches := _replay_mismatches(_replay_states, units_table)
		_check(failures, mismatches.is_empty(),
			"R%d 回放终态与 result.units 一致%s" % [r, ("｜" + "；".join(mismatches)) if mismatches.size() > 0 else ""])
		if settlement != null:
			var breakdown: Dictionary = controller.last_score
			_check(failures, breakdown.has("hp_term") and breakdown.has("synergy_term") and breakdown.has("star_term"),
				"R%d 分数分解字段齐备" % r)
		# 下一回合
		_on_settlement_next_round()
		await _await_until(func() -> bool: return settlement != null, 30)

	_check(failures, _signal_counts["round_started"] == 10, "round_started ×10（实际 %d）" % _signal_counts["round_started"])
	_check(failures, _signal_counts["battle_started"] == 10, "battle_started ×10（实际 %d）" % _signal_counts["battle_started"])
	_check(failures, _signal_counts["battle_finished"] == 10, "battle_finished ×10（实际 %d）" % _signal_counts["battle_finished"])
	_check(failures, _signal_counts["match_finished"] == 1, "match_finished ×1（实际 %d）" % _signal_counts["match_finished"])
	_check(failures, controller.fsm.current == MatchStateMachine.State.FINISHED, "终态 FINISHED")
	_check(failures, settlement != null, "终局总结面板弹出")
	_check(failures, controller.total_score > 0, "总分为正（%d）" % controller.total_score)
	_check(failures, controller.round_scores.size() == 10, "逐回合分解 10 条（实际 %d）" % controller.round_scores.size())
	# 阶段 2：自然经验路径下 10 回合结束应到 3 级 / 上阵上限 5（等级派生）。
	_check(failures, controller.player_level == 3, "终局玩家等级 = 3（实际 %d）" % controller.player_level)
	_check(failures, controller.player_unit_cap() == 5, "终局上场上限 = 5（实际 %d）" % controller.player_unit_cap())
	# 契约信号齐备 + deprecated 信号零消费（D2 收紧后本文件仍可运行）
	var contract_ok := true
	for sig in ["round_started", "shop_refreshed", "battle_started", "battle_finished", "match_finished"]:
		contract_ok = contract_ok and controller.has_signal(sig)
	_check(failures, contract_ok, "五条契约信号齐备")
	var deprecated_consumers := 0
	for sig in ["round_advanced", "gold_changed", "score_settled"]:
		if controller.has_signal(sig):  # D2 收紧后信号已不存在，has_signal 守卫避免报错
			deprecated_consumers += controller.get_signal_connection_list(sig).size()
	_check(failures, deprecated_consumers == 0, "UI 未连接 deprecated 信号（%d 个连接）" % deprecated_consumers)

	# T13b：结算页终局文案区分「通关」与「淘汰出局」（R9）。
	var elim_panel := SettlementScene.instantiate()
	add_child(elim_panel)
	elim_panel.setup({
		"mode": "final",
		"round": 7,
		"result": {},
		"breakdown": {},
		"rounds": [],
		"total": 0,
		"total_rounds": controller.total_rounds(),
		"final_win": false,
		"seed": controller.match_seed,
		"comp": {"units": [], "synergies": []},
		"player_hp": 0,
		"hp_loss": 22,
		"eliminated": true,
		"rounds_played": 7,
	})
	var elim_title: Label = elim_panel.get_node("Center/Panel/Margin/VBox/TitleLabel")
	var elim_result: Label = elim_panel.get_node("Center/Panel/Margin/VBox/ResultLabel")
	var elim_hp: Label = elim_panel.get_node("Center/Panel/Margin/VBox/HpLabel")
	_check(failures, elim_title.text == "淘汰出局", "结算页终局标题 = 淘汰出局（实际 %s）" % elim_title.text)
	_check(failures, elim_result.text == "血尽退场", "结算页终局文案 = 血尽退场（实际 %s）" % elim_result.text)
	_check(failures, elim_hp.text.contains("玩家血量 0"), "结算页玩家血量行 = 玩家血量 0（实际 %s）" % elim_hp.text)
	elim_panel.queue_free()

	if failures.is_empty():
		print("=== T5 UI SMOKE ALL GREEN ===")
		get_tree().quit(0)
	else:
		print("=== T5 UI SMOKE FAILED (%d) ===" % failures.size())
		for f in failures:
			print("  FAILED -> " + f)
		get_tree().quit(1)


## 等待条件成立（最多 max_frames 帧）；用于等 call_deferred 里的结算面板落地。
func _await_until(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().process_frame
	return bool(cond.call())


## 回放终态与 result.units 的逐项对账（HP / 血量上限 / 存活 / 坐标）。
func _replay_mismatches(states: Array, table: Array) -> Array[String]:
	var out: Array[String] = []
	var count := mini(states.size(), table.size())
	for i in count:
		var a: Dictionary = states[i]
		var b: Dictionary = table[i]
		var uid := str(a.get("id", ""))
		if uid != str(b.get("id", "")):
			out.append("单位%d id %s≠%s" % [i, uid, str(b.get("id", ""))])
			continue
		if int(a.get("side", -1)) != int(b.get("side", -2)):
			out.append("单位%s side 不符" % uid)
			continue
		var ac: Array = a.get("cell", [0, 0])
		var bc: Array = b.get("cell", [0, 0])
		if ac.size() < 2 or bc.size() < 2 or int(ac[0]) != int(bc[0]) or int(ac[1]) != int(bc[1]):
			out.append("单位%s 坐标 %s≠%s" % [uid, str(ac), str(bc)])
			continue
		if absf(float(a.get("hp", 0.0)) - float(b.get("hp", 0.0))) > 0.01:
			out.append("单位%s 血量 %.4f≠%.4f" % [uid, float(a.get("hp", 0.0)), float(b.get("hp", 0.0))])
		if absf(float(a.get("max_hp", 0.0)) - float(b.get("max_hp", 0.0))) > 0.01:
			out.append("单位%s 血量上限 %.4f≠%.4f" % [uid, float(a.get("max_hp", 0.0)), float(b.get("max_hp", 0.0))])
		if bool(a.get("is_alive", false)) != bool(b.get("is_alive", false)):
			out.append("单位%s 存活不符" % uid)
	return out


## 板凳上 range 最大的单位下标（同 range 取数组序最前）；空板凳返回 -1。
func _bench_max_range_index() -> int:
	var pick := -1
	var pick_range := -1.0
	for i in controller.bench.units.size():
		var r := float(controller.bench.units[i].get_stat("range"))
		if r > pick_range:
			pick_range = r
			pick = i
	return pick


func _bench_range(index: int) -> float:
	return float(controller.bench.units[index].get_stat("range"))


## 第一个可布阵的空格；远程优先后排、近战优先前排，占满则溢出到另一排。
func _first_free_cell_ranged(ranged: bool) -> Vector2i:
	var y_order: Array = []
	if ranged:
		y_order = [controller.board.rows - 1, 0]
	else:
		y_order = [0, controller.board.rows - 1]
	for y in y_order:
		if y < 0 or y >= controller.board.rows:
			continue
		for x in controller.board.cols:
			if controller.board.can_place(Vector2i(x, y)):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _check_layout(failures: Array[String]) -> void:
	var vbox: VBoxContainer = $Margin/VBox
	var min_size := vbox.get_combined_minimum_size()
	# T13a A2-5：布局实测值常驻打印（便于 PR 附实测数据），断言本身不变。
	var preview_min := opponent_preview.get_combined_minimum_size()
	if battle_stage != null:
		_stage_size = battle_stage.get_stage_size()
	print("[LAYOUT] vbox_min=%.1fx%.1f board=%.1f bench=%.1f shop=%.1f preview=%.1fx%.1f stage=%.1fx%.1f" % [
		min_size.x, min_size.y,
		board_grid.size.x, bench_row.size.x, shop_row.size.x,
		preview_min.x, preview_min.y,
		_stage_size.x, _stage_size.y,
	])
	# A5 阶段 3（C2 / S3-3 / S3-4）：逻辑视口与窗口 override 一起抬到 1080×1920，
	# 横向预算随之从 688（=720−左右 margin 各 16）放宽到 1048（=1080−32）。
	_check(failures, min_size.x <= 1080.0, "纵向布局宽度 %.1f ≤ 1080" % min_size.x)
	_check(failures, min_size.y <= 1920.0, "纵向布局高度 %.1f ≤ 1920" % min_size.y)
	_check(failures, board_grid.size.x <= 1048.0, "棋盘宽度 %.1f ≤ 1048" % board_grid.size.x)
	_check(failures, bench_row.size.x <= 1048.0, "板凳宽度 %.1f ≤ 1048" % bench_row.size.x)
	_check(failures, shop_row.size.x <= 1048.0, "商店宽度 %.1f ≤ 1048" % shop_row.size.x)


func _check(failures: Array[String], cond: bool, msg: String) -> void:
	if cond:
		print("[PASS] %s" % msg)
	else:
		failures.append(msg)
		print("[FAIL] %s" % msg)
