extends CanvasLayer
## 战斗回放舞台（T13a · A2-1 / A2-4 / A2-6 / A2-7）。
##
## 消费 battle_finished.result.log + battle_started.snapshot，按事件**数组序**程序化演出战斗。
## 回放是纯表现：不改 log、不改 replay_hash、不参与结算；「跳过」直接跳终态（result.units）。
##
## 事件消费硬规则（任务书 A2-1 + 附录 R1–R15）：
## - 单位以 (side, id) 为键（敌我同池可能抽到同一角色 id）；同侧同 id 多实例时用坐标消歧。
## - 位置以事件里的 actor_cell / target_cell / from_cell / to_cell 为准；
##   位移后坐标一律取 to_cell——**不拿 snapshot 初始 cell 当作位移后坐标**（tick 0 已改写）。
## - 血条用 target_hp_after / target_max_hp，不自行累加；血量上限以 aura_applied 为准。
## - 事件按数组序播放，不按 tick 分组（tick 0 有多条事件）。
## - status_expired 按 status 值分流（self_atk_speed_buff vs burn / hot / atk_buff）。
## - 事件字段平铺、无 payload 子字典，按 type 分支读顶层键并容忍字段缺失。
## - 加时表现读 overtime_start 事件，不靠时间推算。
## - 不为未实装的技能 / 被动做表现；未知 type 静默忽略 + push_warning 一次，不报错。
## - 目标选择无前排优先（纯曼哈顿最近 + 数组序 tie-break），演出不做「必定先打前排」假设。
## - 事件里的 amount 一律是**正数幅值**（伤害与治疗都是），正负由事件类型判定，不看符号。
##
## 渲染纪律：运行时是抖音小游戏 WebGL2 / Compatibility 渲染器 + 无多线程，
## 故特效只用 CPUParticles2D / Tween / ColorRect 叠加层，**不依赖任何 shader 特性**。

signal replay_finished()
signal speed_changed(speed: int)

const COLOR_OURS := Color("#00E08A")
const COLOR_ENEMY := Color("#FF4D6D")
const COLOR_PANEL := Color("#141B2E")
const COLOR_TEXT := Color("#D6E8FF")
const COLOR_DIM := Color("#7FA89E")
const COLOR_GOLD := Color("#FFD166")

## A5 阶段 3：战场 = 每方 4 行 × 7 列 → 合计 8 行 × 7 列。
## 1080×1920 视口下横向 7×128+6×12 = 968 ≤ 1080、纵向 8×184+7×20+FIELD_TOP = 1728 ≤ 1920，
## 格子与立绘尺寸（CELL_W/CELL_H/ART_SIZE）**全部不缩**（裁决 S3-3）。
const FIELD_COLS := 7
const FIELD_ROWS := 8
const CELL_W := 128.0
const CELL_H := 184.0
const GAP_X := 12.0
const GAP_Y := 20.0
const FIELD_TOP := 116.0
const HP_BAR_W := 108.0
const ART_SIZE := 104.0

## 播放节奏：模拟时间（秒）→ 演出时间（秒）的折算 + 事件间隔上下限。
const TIME_SCALE := 0.45
const MIN_GAP := 0.07
const MAX_GAP := 0.55
const BANNER_HOLD := 0.9
const SKIP_HOLD := 0.4

## 已实装技能（T13d A1 共 10 种 effect_type）的中文名。
const SKILL_EFFECT_NAMES := {
	"dash_damage": "冲撞",
	"blink_strike": "瞬闪",
	"piercing_shot": "穿透",
	"multi_shot": "多重射击",
	"single_burst_armor_break": "破甲重击",
	"aoe_magic_burn": "范围灼烧",
	"shield_and_cleanse": "护盾驱散",
	"taunt_shield": "嘲讽护盾",
	"cleanse_allies_weaken_enemies": "驱散削弱",
	"heal_over_time": "持续治疗",
}

## status_applied 演出分派表（T13d A3-1）。
## landing = 效果落点：actor = 自身型（事件不带 target 字段），target = 目标型（其余 8 种）。
## label = 飘字文案；ticker = ticker 文案模板（%s = 落点单位名）；
## color = 飘字色；chip = 单位身上的状态小方块色。
const STATUS_VISUALS := {
	"self_atk_speed_buff": {
		"landing": "actor", "label": "攻速↑", "ticker": "%s 攻速提升",
		"color": "#7CFFB2", "chip": "#7CFFB2",
	},
	"move_speed_buff": {
		"landing": "actor", "label": "移速↑", "ticker": "%s 移速提升",
		"color": "#7FE3FF", "chip": "#7FE3FF",
	},
	"aura_heal_received": {
		"landing": "target", "label": "受疗↑", "ticker": "%s 受疗加成提升",
		"color": "#9CFF7C", "chip": "#9CFF7C",
	},
	"damage_reduction": {
		"landing": "target", "label": "减伤", "ticker": "%s 获得减伤",
		"color": "#8FB8FF", "chip": "#8FB8FF",
	},
	"intent_reveal": {
		"landing": "target", "label": "意图暴露", "ticker": "%s 的意图被看破",
		"color": "#C79BFF", "chip": "#C79BFF",
	},
	"armor_break": {
		"landing": "target", "label": "破甲", "ticker": "%s 被破甲",
		"color": "#FF8A5C", "chip": "#FF8A5C",
	},
	"shield": {
		"landing": "target", "label": "护盾", "ticker": "%s 获得护盾",
		"color": "#FFD166", "chip": "#FFD166",
	},
	"taunt": {
		"landing": "target", "label": "嘲讽", "ticker": "%s 被嘲讽",
		"color": "#FF9A3C", "chip": "#FF9A3C",
	},
	"atk_debuff": {
		"landing": "target", "label": "攻↓", "ticker": "%s 攻击被削弱",
		"color": "#FF6B6B", "chip": "#FF6B6B",
	},
	"hot": {
		"landing": "target", "label": "持续治疗", "ticker": "%s 获得持续治疗",
		"color": "#7CFFC4", "chip": "#7CFFC4",
	},
}

## 未知 status 的中性兜底文案（不得再出现「攻速↑」误报）。
const STATUS_FALLBACK_LABEL := "状态"
const STATUS_FALLBACK_TICKER := "%s 获得状态"

## 驱散文案（T13d A3-2）：core 侧 cleanse 的 status = 被移除的 debuff 类型。
const CLEANSE_LABELS := {
	"burn": "驱散·灼烧",
	"atk_debuff": "驱散·削弱",
	"armor_break": "驱散·破甲",
	"taunt": "驱散·嘲讽",
}

## 护盾条配色（与血条颜色区分）。
const COLOR_SHIELD := Color("#FFD166")

## 状态小方块（占位美术：只用色块 + 文字 + 粒子，不引入新纹理）。
const STATUS_CHIP_SIZE := 14.0
const STATUS_CHIP_GAP := 2.0
const STATUS_CHIP_MAX := 7

## 回放器认识的事件类型（core 契约的完整清单；未知类型静默忽略）。
const KNOWN_EVENT_TYPES := [
	"battle_start", "aura_applied", "heal_over_time", "charge", "jump_to_backline",
	"move", "overtime_start", "attack", "skill", "regen", "dodge_check",
	"status_applied", "burn_applied", "burn_tick", "hot_tick", "burn_spread",
	"atk_buff_applied", "status_expired", "death", "battle_end",
]

var _snapshot: Dictionary = {}
## 每方逻辑行数（战场映射用；由 setup() 从 snapshot.board.rows 写入）。
var _board_rows: int = 4
var _result: Dictionary = {}
var _log: Array = []
var _units: Array = []
var _by_key: Dictionary = {}
var _index: int = 0
var _speed: int = 1
var _turbo: bool = false
var _finished: bool = false
var _skipped: bool = false
var _last_time: float = -1.0
var _warned_types: Dictionary = {}
var _initial_hp: Dictionary = {"0": 0.0, "1": 0.0}
var _current_hp: Dictionary = {"0": 0.0, "1": 0.0}
## 演出侧账本（只记演出事实，不参与结算、不改 log / replay_hash）。
var _status_landings: Array = []      # 每条 status_applied / status_expired 的落点
var _ticker_history: Array = []       # ticker 文案序列（确定性对账用）
var _shield_ledger: Dictionary = {}    # (side,index) → 护盾终值（跳过路径回退用）

@onready var _root: Control = $Root
@onready var _field: Control = $Root/Field
@onready var _grid_layer: Control = $Root/Field/Grid
@onready var _units_layer: Control = $Root/Field/Units
@onready var _fx_layer: Control = $Root/Field/Fx
@onready var _round_label: Label = $Root/Header/RoundLabel
@onready var _overtime_label: Label = $Root/OvertimeLabel
@onready var _result_label: Label = $Root/ResultLabel
@onready var _ticker_label: Label = $Root/TickerLabel
@onready var _hint_label: Label = $Root/HintLabel
@onready var _ours_bar: ProgressBar = $Root/Summary/OursRow/OursBar
@onready var _ours_value: Label = $Root/Summary/OursRow/OursValue
@onready var _enemy_bar: ProgressBar = $Root/Summary/EnemyRow/EnemyBar
@onready var _enemy_value: Label = $Root/Summary/EnemyRow/EnemyValue
@onready var _speed1_button: Button = $Root/Controls/Speed1
@onready var _speed2_button: Button = $Root/Controls/Speed2
@onready var _speed4_button: Button = $Root/Controls/Speed4
@onready var _skip_button: Button = $Root/Controls/SkipButton
@onready var _player_timer: Timer = $Root/PlayerTimer
@onready var _banner_timer: Timer = $Root/BannerTimer


func _ready() -> void:
	_root.anchor_left = 0.0
	_root.anchor_top = 0.0
	_root.anchor_right = 1.0
	_root.anchor_bottom = 1.0
	_root.offset_left = 0.0
	_root.offset_top = 0.0
	_root.offset_right = 0.0
	_root.offset_bottom = 0.0
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
	# 尺寸由 Root 的全屏锚点决定（不手动设 size，避免锚点冲突警告）。
	_root.resized.connect(_on_layout_changed)
	_speed1_button.pressed.connect(_on_speed_pressed.bind(1))
	_speed2_button.pressed.connect(_on_speed_pressed.bind(2))
	_speed4_button.pressed.connect(_on_speed_pressed.bind(4))
	_skip_button.pressed.connect(skip)
	_player_timer.timeout.connect(_on_player_tick)
	_banner_timer.timeout.connect(_on_banner_timeout)
	_speed = 1
	_update_speed_buttons()
	_hint_label.text = "倍速只改演出速度，不影响战斗结果"
	visible = false
	_layout()


func _on_viewport_resized() -> void:
	_layout()


func _on_layout_changed() -> void:
	_layout()


## 舞台实际占用的屏幕尺寸（供布局实测上报）。
func get_stage_size() -> Vector2:
	if _root == null:
		return Vector2.ZERO
	return _root.size


## 战场布局：2×rows 行 × cols 列。上半 rows 行归敌方（row0=敌方后排 … row rows-1=敌方前排），
## 下半 rows 行归我方（row rows=我方前排 … row 2×rows-1=我方后排）。
func _layout() -> void:
	if _root == null or _root.size.x <= 0.0:
		return
	var fw := FIELD_COLS * CELL_W + (FIELD_COLS - 1) * GAP_X
	var fh := FIELD_ROWS * CELL_H + (FIELD_ROWS - 1) * GAP_Y
	_field.position = Vector2(round((_root.size.x - fw) * 0.5), FIELD_TOP)
	_field.size = Vector2(fw, fh)
	for entry: Dictionary in _units:
		var node: Control = entry["node"]
		var pos: Vector2 = entry["pos"]
		node.position = pos


## 逻辑 cell → 战场坐标（纯函数，委托 TargetSelector，禁在 UI 侧复刻映射规则）。
func battle_pos_for(side: int, cell: Vector2i) -> Vector2:
	var b := TargetSelector.battle_cell(side, cell, _board_rows)
	return Vector2(b.x * (CELL_W + GAP_X), b.y * (CELL_H + GAP_Y))


## 回放器是否认识该事件类型（供契约自检）。
func handles_event_type(event_type: String) -> bool:
	return event_type in KNOWN_EVENT_TYPES


## 装填一场战斗（snapshot 来自 battle_started，result 来自 battle_finished）。
func setup(snapshot: Dictionary, result: Dictionary) -> void:
	_snapshot = snapshot
	_board_rows = maxi(1, int(snapshot.get("board", {}).get("rows", 4)))
	_result = result
	_log = result.get("log", [])
	_index = 0
	_finished = false
	_skipped = false
	_last_time = -1.0
	_warned_types.clear()
	_status_landings.clear()
	_ticker_history.clear()
	_shield_ledger = _build_shield_ledger()
	_build_grid()
	_build_units()
	_update_summary()
	_overtime_label.visible = false
	_result_label.visible = false
	_set_ticker("")
	_round_label.text = "第 %d 回合" % int(_snapshot.get("round", _result.get("round", 0)))


## 立即播完（无头自检用）：不等待演出，逐条事件同步处理。
func set_turbo(enabled: bool) -> void:
	_turbo = enabled


## 开始回放。turbo 模式下同步播完全部事件（用于无头自检），否则按节拍播放。
func start_replay() -> void:
	if _finished:
		return
	visible = true
	_layout()
	if _turbo:
		while _index < _log.size():
			_apply_event(_log[_index])
			_index += 1
		_finish(true)
		return
	_play_next()


## 跳过：直接跳终态（用 result.units），**不改 log 与 replay_hash**。
func skip() -> void:
	if _finished:
		return
	_skipped = true
	_finished = true
	_player_timer.stop()
	_apply_final_state()
	_show_result_banner()
	_banner_timer.wait_time = SKIP_HOLD
	_banner_timer.start()


func is_playing() -> bool:
	return not _finished


func set_speed(speed: int) -> void:
	_speed = clampi(speed, 1, 4)
	_update_speed_buttons()
	speed_changed.emit(_speed)


func get_speed() -> int:
	return _speed


## 回放终态（与 result.units 逐项对账用）：[{id, side, cell, hp, max_hp, is_alive}]。
func get_unit_states() -> Array:
	var out: Array = []
	for entry: Dictionary in _units:
		var cell: Vector2i = entry["cell"]
		out.append({
			"id": str(entry["id"]),
			"side": int(entry["side"]),
			"cell": [cell.x, cell.y],
			"hp": float(entry["hp"]),
			"max_hp": float(entry["max_hp"]),
			"is_alive": bool(entry["alive"]),
		})
	return out


## 未知事件类型计数（契约自检：应恒为 0）。
func get_unknown_type_count() -> int:
	return _warned_types.size()


## 状态演出落点日志（无头自检 G17）：每条 status_applied / status_expired 的落点单位。
func get_status_landings() -> Array:
	return _status_landings.duplicate(true)


## 单位身上的状态标记与护盾值（无头自检 G17）。
func get_status_markers() -> Array:
	var out: Array = []
	for entry: Dictionary in _units:
		var statuses: Dictionary = entry.get("statuses", {})
		var cell: Vector2i = entry["cell"]
		out.append({
			"id": str(entry["id"]),
			"side": int(entry["side"]),
			"index": int(entry.get("index", -1)),
			"cell": [cell.x, cell.y],
			"statuses": statuses.keys(),
			"shield": float(entry.get("shield", 0.0)),
		})
	return out


## ticker 文案序列（无头自检 G17：同 seed 两次回放应完全一致）。
func get_ticker_history() -> Array:
	return _ticker_history.duplicate()


# --- 播放节拍 ---

func _on_player_tick() -> void:
	if _finished:
		return
	_play_next()


func _play_next() -> void:
	if _finished:
		return
	if _index >= _log.size():
		_finish(false)
		return
	var event: Dictionary = _log[_index]
	_index += 1
	_apply_event(event)
	if _finished:
		return
	var gap := _gap_for(event)
	if gap <= 0.0:
		_play_next()
		return
	_player_timer.wait_time = gap / float(_speed)
	_player_timer.start()


## 事件间隔：由模拟时间差折算（保持相对节奏），并夹在上下限之间。
func _gap_for(event: Dictionary) -> float:
	var t := float(event.get("time", 0.0))
	var gap := MIN_GAP
	if _last_time >= 0.0:
		gap = (t - _last_time) * TIME_SCALE
	_last_time = t
	return clampf(gap, MIN_GAP, MAX_GAP)


func _finish(instant: bool) -> void:
	if _finished:
		return
	_finished = true
	_player_timer.stop()
	if _skipped:
		_apply_final_state()
	_show_result_banner()
	if instant:
		_complete()
		return
	_banner_timer.wait_time = BANNER_HOLD
	_banner_timer.start()


func _on_banner_timeout() -> void:
	_complete()


func _complete() -> void:
	visible = false
	replay_finished.emit()


# --- 单位构建 ---

func _build_grid() -> void:
	for child in _grid_layer.get_children():
		_grid_layer.remove_child(child)
		child.queue_free()
	var ours_sb := StyleBoxFlat.new()
	ours_sb.bg_color = Color(0.043, 0.102, 0.078, 0.85)
	ours_sb.border_width_left = 2
	ours_sb.border_width_top = 2
	ours_sb.border_width_right = 2
	ours_sb.border_width_bottom = 2
	ours_sb.border_color = Color(COLOR_OURS, 0.35)
	ours_sb.corner_radius_top_left = 8
	ours_sb.corner_radius_top_right = 8
	ours_sb.corner_radius_bottom_right = 8
	ours_sb.corner_radius_bottom_left = 8
	var enemy_sb := StyleBoxFlat.new()
	enemy_sb.bg_color = Color(0.106, 0.043, 0.062, 0.85)
	enemy_sb.border_width_left = 2
	enemy_sb.border_width_top = 2
	enemy_sb.border_width_right = 2
	enemy_sb.border_width_bottom = 2
	enemy_sb.border_color = Color(COLOR_ENEMY, 0.35)
	enemy_sb.corner_radius_top_left = 8
	enemy_sb.corner_radius_top_right = 8
	enemy_sb.corner_radius_bottom_right = 8
	enemy_sb.corner_radius_bottom_left = 8
	for row in FIELD_ROWS:
		for col in FIELD_COLS:
			var cell := Panel.new()
			cell.name = "Cell%d_%d" % [col, row]
			cell.position = Vector2(col * (CELL_W + GAP_X), row * (CELL_H + GAP_Y))
			cell.size = Vector2(CELL_W, CELL_H)
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_theme_stylebox_override("panel", enemy_sb if row < FIELD_ROWS / 2 else ours_sb)
			_grid_layer.add_child(cell)
	var divider := ColorRect.new()
	divider.name = "Divider"
	divider.color = Color(COLOR_GOLD, 0.35)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.position = Vector2(0.0, (FIELD_ROWS / 2.0) * (CELL_H + GAP_Y) - GAP_Y * 0.5 - 2.0)
	divider.size = Vector2(FIELD_COLS * CELL_W + (FIELD_COLS - 1) * GAP_X, 4.0)
	_grid_layer.add_child(divider)


func _build_units() -> void:
	for child in _units_layer.get_children():
		_units_layer.remove_child(child)
		child.queue_free()
	for child in _fx_layer.get_children():
		_fx_layer.remove_child(child)
		child.queue_free()
	_units.clear()
	_by_key.clear()
	_initial_hp = {"0": 0.0, "1": 0.0}
	_current_hp = {"0": 0.0, "1": 0.0}
	# units_a → side 0，units_b → side 1（battle_started.snapshot 的 side 字段是死字段，按归属判定）。
	_add_team(_snapshot.get("units_a", []), 0)
	_add_team(_snapshot.get("units_b", []), 1)
	for entry: Dictionary in _units:
		var side_key := str(int(entry["side"]))
		_initial_hp[side_key] = float(_initial_hp.get(side_key, 0.0)) + float(entry["max_hp"])
		_current_hp[side_key] = float(_current_hp.get(side_key, 0.0)) + float(entry["hp"])


func _add_team(team: Array, side: int) -> void:
	for team_index in team.size():
		var raw: Dictionary = team[team_index]
		var unit_id := str(raw.get("id", ""))
		var cell_data: Array = raw.get("cell", [0, 0])
		var cell := Vector2i(0, 0)
		if cell_data.size() >= 2:
			cell = Vector2i(int(cell_data[0]), int(cell_data[1]))
		var hp := float(raw.get("hp", 0.0))
		var max_hp := float(raw.get("max_hp", hp))
		var entry := {
			"id": unit_id,
			"side": side,
			"cell": cell,
			"pos": battle_pos_for(side, cell),
			"hp": hp,
			"max_hp": max_hp,
			"alive": hp > 0.0,
			"name": str(raw.get("name", unit_id)),
			"star": int(raw.get("star", 1)),
			"node": null,
			"tween": null,
			"burning": false,
			"hot": false,
			"index": team_index,
			"shield": 0.0,
			"statuses": {},
			"chip_sig": "",
		}
		var node := _make_unit_node(entry)
		entry["node"] = node
		_units_layer.add_child(node)
		var pos: Vector2 = entry["pos"]
		node.position = pos
		_units.append(entry)
		var key := "%d:%s" % [side, unit_id]
		var list: Array = _by_key.get(key, [])
		list.append(_units.size() - 1)
		_by_key[key] = list


## 单位节点：底板 + 立绘（AssetResolver 占位图 + 阵营 tint）+ 名字 + 血条 + 闪白层。
func _make_unit_node(entry: Dictionary) -> Control:
	var side := int(entry["side"])
	var node := Control.new()
	node.name = "Unit_%d_%s" % [side, str(entry["id"])]
	node.size = Vector2(CELL_W, CELL_H)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.pivot_offset = Vector2(CELL_W * 0.5, CELL_H * 0.5)

	var bg := Panel.new()
	bg.name = "Bg"
	bg.size = Vector2(CELL_W, CELL_H)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(COLOR_PANEL, 0.92)
	sb.border_width_left = 4
	sb.border_width_top = 4
	sb.border_width_right = 4
	sb.border_width_bottom = 4
	sb.border_color = COLOR_OURS if side == 0 else COLOR_ENEMY
	sb.corner_radius_top_left = 10
	sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_right = 10
	sb.corner_radius_bottom_left = 10
	bg.add_theme_stylebox_override("panel", sb)
	node.add_child(bg)

	var art := TextureRect.new()
	art.name = "Art"
	art.position = Vector2((CELL_W - ART_SIZE) * 0.5, 8.0)
	art.size = Vector2(ART_SIZE, ART_SIZE)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var asset_id := _asset_id_for(str(entry["id"]))
	if not asset_id.is_empty():
		art.texture = AssetResolver.resolve(asset_id)
		art.modulate = AssetResolver.tint_for(asset_id)
	node.add_child(art)

	var flash := ColorRect.new()
	flash.name = "Flash"
	flash.position = art.position
	flash.size = art.size
	flash.color = Color(1, 1, 1, 0)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(flash)

	var name_label := Label.new()
	name_label.name = "Name"
	name_label.position = Vector2(0.0, 112.0)
	name_label.size = Vector2(CELL_W, 28.0)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_label.clip_text = true
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var ls := LabelSettings.new()
	ls.font_size = 18
	ls.font_color = COLOR_TEXT
	ls.outline_size = 6
	ls.outline_color = Color(0, 0, 0, 0.85)
	name_label.label_settings = ls
	name_label.text = str(entry["name"])
	node.add_child(name_label)

	var stars := Label.new()
	stars.name = "Stars"
	stars.position = Vector2(0.0, 136.0)
	stars.size = Vector2(CELL_W, 22.0)
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stars.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var sls := LabelSettings.new()
	sls.font_size = 16
	sls.font_color = COLOR_GOLD
	stars.label_settings = sls
	stars.text = "★".repeat(clampi(int(entry["star"]), 0, 3))
	node.add_child(stars)

	var hp_bg := ColorRect.new()
	hp_bg.name = "HpBg"
	hp_bg.position = Vector2((CELL_W - HP_BAR_W) * 0.5, 160.0)
	hp_bg.size = Vector2(HP_BAR_W, 12.0)
	hp_bg.color = Color(0.05, 0.07, 0.12, 0.9)
	hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(hp_bg)

	var hp_fill := ColorRect.new()
	hp_fill.name = "HpFill"
	hp_fill.position = hp_bg.position
	hp_fill.size = Vector2(HP_BAR_W, 12.0)
	hp_fill.color = COLOR_OURS
	hp_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(hp_fill)

	# 护盾条：贴在血条下方，无护盾时隐藏（与血条颜色区分）。
	var shield_bg := ColorRect.new()
	shield_bg.name = "ShieldBg"
	shield_bg.position = Vector2((CELL_W - HP_BAR_W) * 0.5, 174.0)
	shield_bg.size = Vector2(HP_BAR_W, 8.0)
	shield_bg.color = Color(0.05, 0.07, 0.12, 0.9)
	shield_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shield_bg.visible = false
	node.add_child(shield_bg)

	var shield_fill := ColorRect.new()
	shield_fill.name = "ShieldFill"
	shield_fill.position = shield_bg.position
	shield_fill.size = Vector2(HP_BAR_W, 8.0)
	shield_fill.color = COLOR_SHIELD
	shield_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shield_fill.visible = false
	node.add_child(shield_fill)

	# 状态小方块行：占位美术用色块表示身上挂的状态（在 _update_unit_view 里刷新）。
	var status_row := Control.new()
	status_row.name = "StatusRow"
	status_row.position = Vector2(4.0, 0.0)
	status_row.size = Vector2(CELL_W - 8.0, STATUS_CHIP_SIZE)
	status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(status_row)

	return node


## 棋盘精灵资产编号：只经 AssetResolver.resolve / tint_for，禁直连资源路径。
func _asset_id_for(char_id: String) -> String:
	if char_id.is_empty():
		return ""
	var chara: Dictionary = DataRegistry.get_character(char_id)
	var assets: Dictionary = chara.get("assets", {})
	var asset_id := str(assets.get("sprite_sheet", ""))
	if asset_id.is_empty():
		asset_id = char_id
	return asset_id


# --- 单位定位 ---

## (side, id) → 单位下标；同侧同 id 多实例时用事件坐标消歧。
##
## 消歧口径（重要）：同侧同 id 可能同时存在多个实例（同名卡可同时上场），
## 且 core **不回收死者坐标**——死者格位会被同 id 的存活者占用，
## 于是 (side, id, cell) 仍可能同时命中「已死实例」与「存活实例」。
## 规则：**同坐标优先取存活者**——伤害 / 治疗 / 技能事件的目标恒为存活单位；
## 而死亡事件到达时该单位在本回放器里仍标记为存活（死亡事件自身才置位），
## 故「先存活后死亡」的命中顺序对两类事件都唯一。
func _find_unit(side: int, unit_id: String, cell_hint: Vector2i = Vector2i(-999, -999)) -> int:
	var key := "%d:%s" % [side, unit_id]
	var list: Array = _by_key.get(key, [])
	if list.is_empty():
		return -1
	if cell_hint.x > -900:
		var alive_hit := -1
		var dead_hit := -1
		for raw_idx in list:
			var idx := int(raw_idx)
			var entry: Dictionary = _units[idx]
			if entry["cell"] != cell_hint:
				continue
			if bool(entry["alive"]):
				if alive_hit < 0:
					alive_hit = idx
			elif dead_hit < 0:
				dead_hit = idx
		if alive_hit >= 0:
			return alive_hit
		if dead_hit >= 0:
			return dead_hit
	for raw_idx in list:
		var idx := int(raw_idx)
		var entry: Dictionary = _units[idx]
		if bool(entry["alive"]):
			return idx
	return int(list[0])


func _cell_from(value: Variant) -> Vector2i:
	if value is Array:
		var arr: Array = value
		if arr.size() >= 2:
			return Vector2i(int(arr[0]), int(arr[1]))
	return Vector2i(-999, -999)


func _unit_name(side: int, unit_id: String) -> String:
	var idx := _find_unit(side, unit_id)
	if idx < 0:
		return unit_id
	var entry: Dictionary = _units[idx]
	return str(entry["name"])


func _side_color(side: int) -> Color:
	return COLOR_OURS if side == 0 else COLOR_ENEMY


# --- 事件处理 ---

func _apply_event(event: Dictionary) -> void:
	var event_type := str(event.get("type", ""))
	if not handles_event_type(event_type):
		_warn_unknown(event_type)
		return
	match event_type:
		"battle_start":
			_set_ticker("战斗开始")
		"aura_applied":
			_ev_aura(event)
		"heal_over_time":
			_ev_heal_over_time(event)
		"charge":
			_ev_displace(event, "charge")
		"jump_to_backline":
			_ev_displace(event, "jump")
		"move":
			_ev_displace(event, "move")
		"overtime_start":
			_ev_overtime(event)
		"attack":
			_ev_attack(event, false)
		"skill":
			_ev_attack(event, true)
		"regen":
			_ev_heal_tick(event, "回血", false)
		"burn_tick":
			_ev_heal_tick(event, "灼烧", true)
		"hot_tick":
			_ev_heal_tick(event, "持续治疗", false)
		"burn_applied":
			_ev_burn_applied(event)
		"burn_spread":
			_ev_burn_spread(event)
		"dodge_check":
			_ev_dodge(event)
		"status_applied":
			_ev_status_applied(event)
		"atk_buff_applied":
			_ev_atk_buff(event)
		"status_expired":
			_ev_status_expired(event)
		"death":
			_ev_death(event)
		"battle_end":
			_ev_battle_end(event)


func _warn_unknown(event_type: String) -> void:
	if event_type.is_empty() or _warned_types.has(event_type):
		return
	_warned_types[event_type] = true
	push_warning("[BattleStage] 未知战斗事件类型，已静默忽略: " + event_type)


## 光环施加：血量上限以 aura_applied 的 max_hp_after 为准（core 会改写 max_hp）。
## 当前血量按 core 的同一口径还原：比例型（value < 1.0）按比例缩放，固定加值型不动当前血量。
func _ev_aura(event: Dictionary) -> void:
	var side := int(event.get("actor_side", 0))
	var unit_id := str(event.get("actor", ""))
	var idx := _find_unit(side, unit_id, _cell_from(event.get("actor_cell", [])))
	if idx < 0:
		return
	var entry: Dictionary = _units[idx]
	var stat := str(event.get("stat", ""))
	var value := float(event.get("value", 0.0))
	if stat == "hp" or stat == "max_hp":
		if value < 1.0:
			entry["hp"] = float(entry["hp"]) * (1.0 + value)
	if event.has("max_hp_after"):
		entry["max_hp"] = float(event["max_hp_after"])
	entry["hp"] = clampf(float(entry["hp"]), 0.0, float(entry["max_hp"]))
	_update_unit_view(idx)
	_update_summary()
	_set_ticker("%s 获得 %s 光环" % [str(entry["name"]), stat])


func _ev_heal_over_time(event: Dictionary) -> void:
	var side := int(event.get("actor_side", 0))
	var unit_id := str(event.get("actor", ""))
	var idx := _find_unit(side, unit_id, _cell_from(event.get("actor_cell", [])))
	if idx < 0:
		return
	var entry: Dictionary = _units[idx]
	entry["hot"] = true
	_register_status(idx, "hot", 0.0, float(event.get("time", 0.0)))
	_update_unit_view(idx)
	_burst(idx, Color("#7CFF9E"), 6, 35.0)
	_set_ticker("%s 获得持续治疗" % str(entry["name"]))


## 位移：charge / jump_to_backline / move。落点一律取 to_cell（权威），起点取 from_cell。
## T13d A3-5：blink == true（闪现）时**不滑动**——原位置留一个淡出残影，
## 单位直接出现在落点并做一次缩放脉冲，ticker 文案用「瞬闪」。
func _ev_displace(event: Dictionary, kind: String) -> void:
	var side := int(event.get("actor_side", 0))
	var unit_id := str(event.get("actor", ""))
	var from_cell := _cell_from(event.get("from_cell", []))
	var to_cell := _cell_from(event.get("to_cell", []))
	if to_cell.x < -900:
		return
	var idx := _find_unit(side, unit_id, from_cell)
	if idx < 0:
		return
	var entry: Dictionary = _units[idx]
	var node: Control = entry["node"]
	var from_pos: Vector2 = entry["pos"]
	if bool(event.get("blink", false)):
		# 闪现：不滑动，原位置留残影，单位直接出现在落点并缩放脉冲。
		entry["cell"] = to_cell
		var blink_pos := battle_pos_for(side, to_cell)
		entry["pos"] = blink_pos
		node.position = blink_pos
		_blink_ghost(idx, from_pos)
		var blink_tw := _node_tween(idx)
		blink_tw.tween_property(node, "scale", Vector2(1.28, 1.28), 0.10).set_trans(Tween.TRANS_QUAD)
		blink_tw.tween_property(node, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_QUAD)
		_burst(idx, _side_color(side), 10, 70.0)
		_set_ticker("%s 瞬闪到 (%d,%d)" % [str(entry["name"]), to_cell.x, to_cell.y])
		return
	entry["cell"] = to_cell
	var pos := battle_pos_for(side, to_cell)
	entry["pos"] = pos
	var tw := _node_tween(idx)
	if kind == "jump":
		tw.tween_property(node, "position", pos, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(node, "scale", Vector2(1.12, 0.88), 0.12)
		tw.tween_property(node, "scale", Vector2.ONE, 0.14)
	elif kind == "charge":
		tw.tween_property(node, "position", pos, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		tw.tween_property(node, "position", pos, 0.20).set_trans(Tween.TRANS_SINE)
	_burst(idx, _side_color(side), 6, 45.0)
	var verb := "冲锋" if kind == "charge" else ("跳后排" if kind == "jump" else "移动")
	_set_ticker("%s %s到 (%d,%d)" % [str(entry["name"]), verb, to_cell.x, to_cell.y])


func _ev_overtime(event: Dictionary) -> void:
	var level := int(event.get("level", 1))
	_overtime_label.text = "加时 Lv.%d 伤害提升" % level
	_overtime_label.visible = true
	_overtime_label.modulate = Color(1, 1, 1, 0)
	var tw := create_tween()
	tw.tween_property(_overtime_label, "modulate:a", 1.0, 0.25)
	_set_ticker("进入加时！")


func _ev_attack(event: Dictionary, is_skill: bool) -> void:
	var actor_side := int(event.get("actor_side", 0))
	var actor_id := str(event.get("actor", ""))
	var actor_idx := _find_unit(actor_side, actor_id, _cell_from(event.get("actor_cell", [])))
	var target_side := int(event.get("target_side", 0))
	var target_id := str(event.get("target", ""))
	var target_idx := _find_unit(target_side, target_id, _cell_from(event.get("target_cell", [])))

	var amount := float(event.get("amount", 0.0))
	# T13d A3-4：skill 事件的新语义（shot = 发序号 / pierce = 贯穿 / aoe = 范围）。
	var shot := int(event.get("shot", 0))
	var pierce := bool(event.get("pierce", false))
	var aoe := bool(event.get("aoe", false))
	if target_idx >= 0:
		_apply_target_hp(event, target_idx)
		_flash(target_idx, Color(1, 1, 1, 0.85))
		_burst(target_idx, _side_color(actor_side), 10 if is_skill else 7, 70.0 if is_skill else 50.0)
		_float_text(target_idx, "-%d" % int(round(abs(amount))), Color("#FFE08A") if is_skill else Color("#FFFFFF"))
		if is_skill and shot > 0:
			# 多发：core 每发一条 skill 事件（shot = 第几发）→ 每发补一次粒子 + 一次回弹。
			_burst(target_idx, Color("#FFE08A"), 6, 55.0)
			if actor_idx >= 0:
				_pulse(actor_idx)
		if is_skill and aoe:
			# 范围：半径参数不可得，用固定视觉半径在 target 位置画范围圈。
			_draw_aoe_ring(target_idx)
	if actor_idx >= 0 and target_idx >= 0:
		var a_pos: Vector2 = _units[actor_idx]["pos"]
		var b_pos: Vector2 = _units[target_idx]["pos"]
		var dir := (b_pos - a_pos).normalized()
		if dir.length() < 0.01:
			dir = Vector2(0, -1)
		_lunge(actor_idx, dir, 12.0 if is_skill else 8.0)
		if is_skill and pierce:
			# 贯穿：从 actor 穿过 target 继续延伸的弹道。
			_draw_pierce_line(actor_idx, target_idx)
	var verb := "释放技能" if is_skill else "攻击"
	var detail := ""
	if is_skill:
		var effect_name := str(SKILL_EFFECT_NAMES.get(str(event.get("effect", "")), "技能"))
		detail = "（%s" % effect_name
		if shot > 0:
			detail += " 第%d发" % shot
		if pierce:
			detail += "·贯穿"
		if aoe:
			detail += "·范围"
		detail += "）"
	_set_ticker("%s %s%s %s，造成 %d 伤害" % [
		_unit_name(actor_side, actor_id), verb, detail,
		_unit_name(target_side, target_id), int(round(abs(amount))),
	])


func _ev_heal_tick(event: Dictionary, label: String, is_damage: bool) -> void:
	var idx := _apply_target_hp(event)
	if idx < 0:
		return
	var entry: Dictionary = _units[idx]
	var amount := float(event.get("amount", 0.0))
	var color := Color("#FF8A5C") if is_damage else Color("#7CFF9E")
	_burst(idx, color, 5, 30.0)
	var sign_text := "-" if is_damage else "+"
	_float_text(idx, "%s%d" % [sign_text, int(round(abs(amount)))], color)
	_set_ticker("%s %s %d" % [str(entry["name"]), label, int(round(abs(amount)))])


func _ev_burn_applied(event: Dictionary) -> void:
	var target_side := int(event.get("target_side", 0))
	var target_id := str(event.get("target", ""))
	var idx := _find_unit(target_side, target_id, _cell_from(event.get("target_cell", [])))
	if idx < 0:
		return
	var entry: Dictionary = _units[idx]
	entry["burning"] = true
	_register_status(idx, "burn", 0.0, float(event.get("time", 0.0)))
	_update_unit_view(idx)
	_burst(idx, Color("#FF7A3C"), 8, 40.0)
	_float_text(idx, "灼烧", Color("#FF7A3C"))
	_set_ticker("%s 被施加灼烧" % str(entry["name"]))


func _ev_burn_spread(event: Dictionary) -> void:
	var target_side := int(event.get("target_side", 0))
	var target_id := str(event.get("target", ""))
	var idx := _find_unit(target_side, target_id, _cell_from(event.get("target_cell", [])))
	if idx < 0:
		return
	var entry: Dictionary = _units[idx]
	entry["burning"] = true
	_register_status(idx, "burn", 0.0, float(event.get("time", 0.0)))
	_update_unit_view(idx)
	_burst(idx, Color("#FF7A3C"), 8, 45.0)
	_float_text(idx, "灼烧扩散", Color("#FF7A3C"))
	_set_ticker("灼烧扩散到 %s" % str(entry["name"]))


func _ev_dodge(event: Dictionary) -> void:
	if not bool(event.get("dodged", false)):
		return
	var side := int(event.get("actor_side", 0))
	var unit_id := str(event.get("actor", ""))
	var idx := _find_unit(side, unit_id, _cell_from(event.get("actor_cell", [])))
	if idx < 0:
		return
	var entry: Dictionary = _units[idx]
	_float_text(idx, "闪避", Color("#9FD8FF"))
	_set_ticker("%s 闪避了攻击" % str(entry["name"]))


## status_applied 分派（T13d A3-1）：按 status 决定文案与落点。
## 8 种目标型落在 target，2 种自身型（事件不带 target 字段）落在 actor；
## 未知 status 走中性兜底文案，不再误报「攻速↑」。
func _ev_status_applied(event: Dictionary) -> void:
	var status := str(event.get("status", ""))
	var actor_side := int(event.get("actor_side", 0))
	var actor_id := str(event.get("actor", ""))
	var actor_idx := _find_unit(actor_side, actor_id, _cell_from(event.get("actor_cell", [])))
	var target_idx := -1
	var target_id := str(event.get("target", ""))
	if not target_id.is_empty():
		target_idx = _find_unit(int(event.get("target_side", actor_side)), target_id, _cell_from(event.get("target_cell", [])))
	var visual: Dictionary = STATUS_VISUALS.get(status, {})
	var landing := str(visual.get("landing", ""))
	if landing.is_empty():
		landing = "target" if target_idx >= 0 else "actor"
	var land_idx := target_idx if landing == "target" else actor_idx
	if land_idx < 0:
		return
	var entry: Dictionary = _units[land_idx]
	var label := str(visual.get("label", STATUS_FALLBACK_LABEL))
	var ticker_text := str(visual.get("ticker", STATUS_FALLBACK_TICKER))
	var color := Color(str(visual.get("color", "#C9D4E0")))
	_float_text(land_idx, label, color)
	_burst(land_idx, color, 6, 38.0)
	_register_status(land_idx, status, float(event.get("duration", 0.0)), float(event.get("time", 0.0)))
	if status == "shield":
		entry["shield"] = maxf(0.0, float(entry.get("shield", 0.0)) + float(event.get("amount", 0.0)))
	elif status == "hot":
		entry["hot"] = true
	_update_unit_view(land_idx)
	_set_ticker(ticker_text.replace("%s", str(entry["name"])))
	_record_landing("applied", status, "", land_idx)


func _ev_atk_buff(event: Dictionary) -> void:
	var side := int(event.get("actor_side", 0))
	var unit_id := str(event.get("actor", ""))
	var idx := _find_unit(side, unit_id, _cell_from(event.get("actor_cell", [])))
	if idx < 0:
		return
	var entry: Dictionary = _units[idx]
	_register_status(idx, "atk_buff", 0.0, float(event.get("time", 0.0)))
	_update_unit_view(idx)
	_float_text(idx, "攻击↑", Color("#FFD166"))
	_burst(idx, Color("#FFD166"), 6, 35.0)
	_set_ticker("%s 获得击杀增伤" % str(entry["name"]))


## status_expired 一词两义：模拟器侧固定 self_atk_speed_buff，机制侧是 burn / hot / atk_buff；
## A1/A2 又加了 armor_break / atk_debuff / taunt 的自然到期。
## T13d A3-2：reason == "cleanse" 时按被移除的 debuff 分派「驱散」文案，**不得落默认「状态结束」**。
func _ev_status_expired(event: Dictionary) -> void:
	var side := int(event.get("actor_side", 0))
	var unit_id := str(event.get("actor", ""))
	var status := str(event.get("status", ""))
	var reason := str(event.get("reason", ""))
	var idx := _find_unit(side, unit_id, _cell_from(event.get("actor_cell", [])))
	if idx < 0:
		return
	var entry: Dictionary = _units[idx]
	if reason == "cleanse":
		_float_text(idx, str(CLEANSE_LABELS.get(status, "驱散·状态")), Color("#B9F5FF"))
		_burst(idx, Color("#B9F5FF"), 8, 45.0)
		if status == "burn":
			entry["burning"] = false
		elif status == "hot":
			entry["hot"] = false
		_clear_status(idx, status)
		_update_unit_view(idx)
		_set_ticker("%s %s" % [str(entry["name"]), str(CLEANSE_LABELS.get(status, "驱散·状态"))])
		_record_landing("expired", status, reason, idx)
		return
	match status:
		"self_atk_speed_buff":
			_float_text(idx, "攻速失效", Color("#8FA8B8"))
			_set_ticker("%s 攻速增益结束" % str(entry["name"]))
		"burn":
			entry["burning"] = false
			_float_text(idx, "灼烧结束", Color("#FF9A6C"))
			_set_ticker("%s 灼烧结束" % str(entry["name"]))
		"hot":
			entry["hot"] = false
			_set_ticker("%s 持续治疗结束" % str(entry["name"]))
		"atk_buff":
			_float_text(idx, "增伤结束", Color("#C9B08A"))
			_set_ticker("%s 击杀增伤结束" % str(entry["name"]))
		"armor_break":
			_float_text(idx, "破甲结束", Color("#FF8A5C"))
			_set_ticker("%s 破甲结束" % str(entry["name"]))
		"atk_debuff":
			_float_text(idx, "削弱结束", Color("#FF6B6B"))
			_set_ticker("%s 攻击削弱结束" % str(entry["name"]))
		"taunt":
			_float_text(idx, "嘲讽结束", Color("#FF9A3C"))
			_set_ticker("%s 嘲讽结束" % str(entry["name"]))
		_:
			_set_ticker("%s 状态结束" % str(entry["name"]))
	_clear_status(idx, status)
	_update_unit_view(idx)
	_record_landing("expired", status, reason, idx)


func _ev_death(event: Dictionary) -> void:
	var side := int(event.get("actor_side", 0))
	var unit_id := str(event.get("actor", ""))
	var idx := _find_unit(side, unit_id, _cell_from(event.get("actor_cell", [])))
	if idx < 0:
		return
	var entry: Dictionary = _units[idx]
	entry["alive"] = false
	entry["hp"] = 0.0
	_clear_all_statuses(idx)
	_update_unit_view(idx)
	_update_summary()
	var node: Control = entry["node"]
	var tw := _node_tween(idx)
	tw.tween_property(node, "modulate", Color(0.45, 0.45, 0.52, 0.55), 0.25)
	tw.parallel().tween_property(node, "scale", Vector2(0.82, 0.82), 0.25)
	_burst(idx, Color("#8899AA"), 10, 45.0)
	var killer := str(event.get("killer", ""))
	var cause := str(event.get("cause", ""))
	if killer.is_empty():
		_set_ticker("%s 阵亡" % str(entry["name"]))
	else:
		_set_ticker("%s 被 %s 击杀（%s）" % [
			str(entry["name"]), _unit_name(int(event.get("killer_side", 0)), killer), cause])


func _ev_battle_end(event: Dictionary) -> void:
	# 战斗结束：整场有效的状态标记清空（带 duration 的已随到期事件清掉）。
	for i in _units.size():
		_clear_all_statuses(i)
	var winner := int(event.get("winner", -1))
	var text := "平局"
	if winner == 0:
		text = "我方胜利"
	elif winner == 1:
		text = "敌方胜利"
	_set_ticker("战斗结束：%s" % text)


## 伤害 / 治疗事件统一落血条：用事件给的 target_hp_after / target_max_hp，不自行累加。
func _apply_target_hp(event: Dictionary, target_idx: int = -1) -> int:
	if target_idx < 0:
		var side := int(event.get("target_side", 0))
		var unit_id := str(event.get("target", ""))
		target_idx = _find_unit(side, unit_id, _cell_from(event.get("target_cell", [])))
	if target_idx < 0:
		return -1
	var entry: Dictionary = _units[target_idx]
	if event.has("target_hp_after"):
		entry["hp"] = float(event["target_hp_after"])
	if event.has("target_max_hp"):
		entry["max_hp"] = float(event["target_max_hp"])
	entry["hp"] = clampf(float(entry["hp"]), 0.0, float(entry["max_hp"]))
	if event.has("absorbed"):
		# 护盾吸收：护盾无时长，吸收多少扣多少（core 侧 DamageFormula 已同步扣 unit["shield"]）。
		var absorbed := float(event.get("absorbed", 0.0))
		if absorbed > 0.0:
			entry["shield"] = maxf(0.0, float(entry.get("shield", 0.0)) - absorbed)
	_update_unit_view(target_idx)
	_update_summary()
	return target_idx


## 跳过 / 终态：直接按 result.units 落终态（不改 log 与 replay_hash）。
func _apply_final_state() -> void:
	var table: Array = _result.get("units", [])
	var count := mini(table.size(), _units.size())
	for i in count:
		var raw: Dictionary = table[i]
		var entry: Dictionary = _units[i]
		var cell_data: Array = raw.get("cell", [0, 0])
		var cell := Vector2i(0, 0)
		if cell_data.size() >= 2:
			cell = Vector2i(int(cell_data[0]), int(cell_data[1]))
		entry["cell"] = cell
		var pos := battle_pos_for(int(entry["side"]), cell)
		entry["pos"] = pos
		entry["hp"] = float(raw.get("hp", 0.0))
		entry["max_hp"] = float(raw.get("max_hp", entry["max_hp"]))
		entry["alive"] = bool(raw.get("is_alive", false))
		if raw.has("shield"):
			entry["shield"] = maxf(0.0, float(raw["shield"]))
		else:
			# result.units 未带 shield 时回退到 log 推导的护盾账本，
			# 保证「跳过终态」与「完整回放终态」的护盾一致。
			entry["shield"] = maxf(0.0, float(_shield_ledger.get(
				_index_key(int(entry["side"]), int(entry.get("index", -1))), 0.0)))
		_clear_all_statuses(i)
		var node: Control = entry["node"]
		var old: Variant = entry["tween"]
		if old is Tween:
			var old_tw: Tween = old
			if old_tw.is_valid():
				old_tw.kill()
		node.position = pos
		node.scale = Vector2.ONE
		_update_unit_view(i)
	_update_summary()


func _update_unit_view(idx: int) -> void:
	var entry: Dictionary = _units[idx]
	var node: Control = entry["node"]
	var fill: ColorRect = node.get_node("HpFill")
	var max_hp := maxf(0.0001, float(entry["max_hp"]))
	var ratio := clampf(float(entry["hp"]) / max_hp, 0.0, 1.0)
	fill.size.x = HP_BAR_W * ratio
	fill.color = COLOR_OURS if ratio > 0.3 else Color("#FF6B6B")
	_update_shield_view(idx)
	_update_status_chips(idx)
	if not bool(entry["alive"]):
		node.modulate = Color(0.45, 0.45, 0.52, 0.55)
		node.scale = Vector2(0.82, 0.82)


func _update_summary() -> void:
	_current_hp = {"0": 0.0, "1": 0.0}
	for entry: Dictionary in _units:
		var key := str(int(entry["side"]))
		_current_hp[key] = float(_current_hp.get(key, 0.0)) + maxf(0.0, float(entry["hp"]))
	var ours_max := maxf(1.0, float(_initial_hp.get("0", 1.0)))
	var enemy_max := maxf(1.0, float(_initial_hp.get("1", 1.0)))
	_ours_bar.max_value = ours_max
	_ours_bar.value = float(_current_hp.get("0", 0.0))
	_enemy_bar.max_value = enemy_max
	_enemy_bar.value = float(_current_hp.get("1", 0.0))
	_ours_value.text = "%d" % int(round(float(_current_hp.get("0", 0.0))))
	_enemy_value.text = "%d" % int(round(float(_current_hp.get("1", 0.0))))


func _show_result_banner() -> void:
	var winner := int(_result.get("winner", -1))
	var color := COLOR_GOLD
	var text := "平局"
	if winner == 0:
		color = COLOR_OURS
		text = "胜利"
	elif winner == 1:
		color = COLOR_ENEMY
		text = "失败"
	_result_label.text = text
	var ls := _result_label.label_settings
	if ls == null:
		ls = LabelSettings.new()
		_result_label.label_settings = ls
	ls.font_color = color
	_result_label.visible = true
	_result_label.pivot_offset = _result_label.size * 0.5
	_result_label.scale = Vector2(0.6, 0.6)
	var tw := create_tween()
	tw.tween_property(_result_label, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- 演出小工具 ---

## ticker 文案统一入口：顺带记进历史序列（无头自检 G17 的确定性对账用）。
func _set_ticker(text: String) -> void:
	_ticker_label.text = text
	if not text.is_empty():
		_ticker_history.append(text)


## 状态标记登记：status → {duration, expire}。
## 带 duration 的登记到期时间（事件时间 + duration）；无 duration 的按「整场有效」处理（expire = -1）。
func _register_status(idx: int, status: String, duration: float, at_time: float) -> void:
	if idx < 0 or status.is_empty():
		return
	var entry: Dictionary = _units[idx]
	var statuses: Dictionary = entry["statuses"]
	var expire := -1.0
	if duration > 0.0:
		expire = at_time + duration
	statuses[status] = {"duration": duration, "expire": expire}


## 清掉单个状态标记（到期 / 驱散）。
func _clear_status(idx: int, status: String) -> void:
	if idx < 0 or status.is_empty():
		return
	var entry: Dictionary = _units[idx]
	var statuses: Dictionary = entry["statuses"]
	if statuses.has(status):
		statuses.erase(status)


## 清掉该单位身上全部状态标记（阵亡 / 战斗结束）。
func _clear_all_statuses(idx: int) -> void:
	if idx < 0:
		return
	var entry: Dictionary = _units[idx]
	var statuses: Dictionary = entry["statuses"]
	if statuses.is_empty():
		return
	statuses.clear()


## 状态小方块配色：取分派表里的 chip 色，未知状态用中性灰。
func _status_chip_color(status: String) -> Color:
	var visual: Dictionary = STATUS_VISUALS.get(status, {})
	if visual.is_empty():
		return Color("#8FA8B8")
	return Color(str(visual.get("chip", "#8FA8B8")))


## 刷新单位身上的状态小方块行（占位美术：只用色块）。
func _update_status_chips(idx: int) -> void:
	var entry: Dictionary = _units[idx]
	var node: Control = entry["node"]
	var statuses: Dictionary = entry.get("statuses", {})
	var sig := ""
	for key: Variant in statuses.keys():
		sig += str(key) + "|"
	if str(entry.get("chip_sig", "")) == sig:
		return
	entry["chip_sig"] = sig
	var row: Control = node.get_node("StatusRow")
	for child in row.get_children():
		row.remove_child(child)
		child.queue_free()
	var x := 0.0
	for key2: Variant in statuses.keys():
		if x + STATUS_CHIP_SIZE > STATUS_CHIP_MAX * (STATUS_CHIP_SIZE + STATUS_CHIP_GAP):
			break
		var chip := ColorRect.new()
		chip.color = _status_chip_color(str(key2))
		chip.position = Vector2(x, 0.0)
		chip.size = Vector2(STATUS_CHIP_SIZE, STATUS_CHIP_SIZE)
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(chip)
		x += STATUS_CHIP_SIZE + STATUS_CHIP_GAP


## 刷新护盾条：无护盾时隐藏；宽度按「护盾 / 血量上限」。
func _update_shield_view(idx: int) -> void:
	var entry: Dictionary = _units[idx]
	var node: Control = entry["node"]
	var bg: ColorRect = node.get_node("ShieldBg")
	var fill: ColorRect = node.get_node("ShieldFill")
	var shield := maxf(0.0, float(entry.get("shield", 0.0)))
	var has := shield > 0.0
	bg.visible = has
	fill.visible = has
	if not has:
		return
	var max_hp := maxf(0.0001, float(entry["max_hp"]))
	fill.size.x = HP_BAR_W * clampf(shield / max_hp, 0.0, 1.0)


## 护盾账本：扫一遍 log，按 (side, 实例序号) 累加 status_applied(shield) 的 amount 与事件里的 absorbed。
## result.units 未带 shield 字段时用它落终态（跳过路径），保证跳过与完整回放的终态护盾一致。
func _build_shield_ledger() -> Dictionary:
	var ledger: Dictionary = {}
	for e in _log:
		var ed: Dictionary = e
		if str(ed.get("type", "")) == "status_applied" and str(ed.get("status", "")) == "shield":
			var key := _index_key(int(ed.get("target_side", 0)), int(ed.get("target_index", -1)))
			ledger[key] = float(ledger.get(key, 0.0)) + float(ed.get("amount", 0.0))
		elif ed.has("absorbed"):
			var absorbed := float(ed.get("absorbed", 0.0))
			if absorbed > 0.0:
				var key2 := _index_key(int(ed.get("target_side", 0)), int(ed.get("target_index", -1)))
				ledger[key2] = maxf(0.0, float(ledger.get(key2, 0.0)) - absorbed)
	return ledger


## (side, 实例序号) 键：core 侧 index 是单位在该侧队伍数组里的下标。
func _index_key(side: int, index: int) -> String:
	return "%d:%d" % [side, index]


## 记录状态演出的落点（只记演出事实，不参与结算、不改 log / replay_hash）。
func _record_landing(event_kind: String, status: String, reason: String, idx: int) -> void:
	if idx < 0:
		return
	var entry: Dictionary = _units[idx]
	var cell: Vector2i = entry["cell"]
	_status_landings.append({
		"event": event_kind,
		"status": status,
		"reason": reason,
		"landing_side": int(entry["side"]),
		"landing_id": str(entry["id"]),
		"landing_index": int(entry.get("index", -1)),
		"landing_cell": [cell.x, cell.y],
	})


## 取（并终止）该单位的旧 Tween，避免位移与前冲互相打架。
func _node_tween(idx: int) -> Tween:
	var entry: Dictionary = _units[idx]
	var old: Variant = entry["tween"]
	if old is Tween:
		var old_tw: Tween = old
		if old_tw.is_valid():
			old_tw.kill()
	var tw := create_tween()
	entry["tween"] = tw
	return tw


## 贯穿弹道：从 actor 穿过 target 继续延伸的线（占位美术：Line2D，无纹理）。
func _draw_pierce_line(actor_idx: int, target_idx: int) -> void:
	var a: Vector2 = _units[actor_idx]["pos"]
	var b: Vector2 = _units[target_idx]["pos"]
	var delta := b - a
	if delta.length() < 0.01:
		return
	var dir := delta.normalized()
	var line := Line2D.new()
	line.name = "PierceLine"
	line.width = 6.0
	line.default_color = Color("#FFE08A")
	line.points = PackedVector2Array([a, b, b + dir * CELL_W * 1.6])
	_fx_layer.add_child(line)
	var tw := create_tween()
	tw.tween_property(line, "modulate:a", 0.0, 0.40)
	tw.tween_callback(line.queue_free)


## 范围圈：target 位置画固定视觉半径的圆（半径参数不可得，按 1.2 格）。
func _draw_aoe_ring(idx: int) -> void:
	var center: Vector2 = _units[idx]["pos"] + Vector2(CELL_W * 0.5, CELL_H * 0.5)
	var radius := CELL_W * 1.2
	var pts := PackedVector2Array()
	for i in 25:
		var ang := TAU * float(i) / 24.0
		pts.append(center + Vector2(cos(ang), sin(ang)) * radius)
	var ring := Line2D.new()
	ring.name = "AoeRing"
	ring.width = 4.0
	ring.default_color = Color("#FF9A6C")
	ring.points = pts
	_fx_layer.add_child(ring)
	var tw := create_tween()
	tw.tween_property(ring, "modulate:a", 0.0, 0.50)
	tw.tween_callback(ring.queue_free)


## 闪现残影：原位置留一个淡出残影（占位美术：同贴图 + 阵营色调）。
func _blink_ghost(idx: int, at: Vector2) -> void:
	var entry: Dictionary = _units[idx]
	var ghost := Control.new()
	ghost.name = "BlinkGhost"
	ghost.position = at
	ghost.size = Vector2(CELL_W, CELL_H)
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.pivot_offset = Vector2(CELL_W * 0.5, CELL_H * 0.5)
	ghost.modulate = Color(_side_color(int(entry["side"])), 0.45)
	var art := TextureRect.new()
	art.position = Vector2((CELL_W - ART_SIZE) * 0.5, 8.0)
	art.size = Vector2(ART_SIZE, ART_SIZE)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var asset_id := _asset_id_for(str(entry["id"]))
	if not asset_id.is_empty():
		art.texture = AssetResolver.resolve(asset_id)
		art.modulate = AssetResolver.tint_for(asset_id)
	ghost.add_child(art)
	_fx_layer.add_child(ghost)
	var tw := create_tween()
	tw.tween_property(ghost, "scale", Vector2(1.12, 1.12), 0.30)
	tw.parallel().tween_property(ghost, "modulate:a", 0.0, 0.30)
	tw.tween_callback(ghost.queue_free)


## 缩放脉冲（多发补击 / 通用强调；用独立 tween，不打断前冲）。
func _pulse(idx: int) -> void:
	if idx < 0:
		return
	var node: Control = _units[idx]["node"]
	var tw := create_tween()
	tw.tween_property(node, "scale", Vector2(1.10, 1.10), 0.07).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(node, "scale", Vector2.ONE, 0.11).set_trans(Tween.TRANS_QUAD)


func _lunge(idx: int, dir: Vector2, distance: float) -> void:
	var entry: Dictionary = _units[idx]
	var node: Control = entry["node"]
	var base: Vector2 = entry["pos"]
	var tw := _node_tween(idx)
	tw.tween_property(node, "position", base + dir * distance, 0.08).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(node, "position", base, 0.14).set_trans(Tween.TRANS_QUAD)


func _flash(idx: int, color: Color) -> void:
	var entry: Dictionary = _units[idx]
	var node: Control = entry["node"]
	var flash: ColorRect = node.get_node("Flash")
	flash.color = color
	var tw := create_tween()
	tw.tween_property(flash, "color:a", 0.0, 0.18)


func _float_text(idx: int, text: String, color: Color) -> void:
	var entry: Dictionary = _units[idx]
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var ls := LabelSettings.new()
	ls.font_size = 22
	ls.font_color = color
	ls.outline_size = 8
	ls.outline_color = Color(0, 0, 0, 0.9)
	label.label_settings = ls
	_fx_layer.add_child(label)
	label.size = Vector2(160.0, 32.0)
	label.pivot_offset = Vector2(80.0, 16.0)
	var base: Vector2 = entry["pos"]
	var start := base + Vector2(CELL_W * 0.5 - 80.0, 36.0)
	label.position = start
	var tw := create_tween()
	tw.tween_property(label, "position:y", start.y - 40.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(label, "modulate:a", 0.0, 0.7)
	tw.tween_callback(label.queue_free)


## 阵营色粒子（CPUParticles2D —— Compatibility 渲染器下安全，无多线程依赖）。
func _burst(idx: int, color: Color, amount: int, speed: float) -> void:
	var entry: Dictionary = _units[idx]
	var p := CPUParticles2D.new()
	p.amount = maxi(1, amount)
	p.lifetime = 0.55
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector2(0, -1)
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector2(0, 140)
	p.scale_amount_min = 3.0
	p.scale_amount_max = 7.0
	p.color = color
	var base: Vector2 = entry["pos"]
	p.position = base + Vector2(CELL_W * 0.5, 60.0)
	_fx_layer.add_child(p)
	p.emitting = true
	var timer := get_tree().create_timer(1.2)
	timer.timeout.connect(p.queue_free)


func _on_speed_pressed(speed: int) -> void:
	set_speed(speed)


func _update_speed_buttons() -> void:
	_speed1_button.modulate = Color.WHITE if _speed == 1 else Color(0.65, 0.65, 0.65)
	_speed2_button.modulate = Color.WHITE if _speed == 2 else Color(0.65, 0.65, 0.65)
	_speed4_button.modulate = Color.WHITE if _speed == 4 else Color(0.65, 0.65, 0.65)
