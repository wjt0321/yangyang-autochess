extends Control
## 结算页：回合结算（分数分解）与终局总结（总分 + 逐回合）。
##
## 分数分解键（ScoreCalculator.round_score，与 match_finished.rounds[i] 同构）：
##   win / win_bonus / hp_term / efficiency / synergy_term / star_term / total
## efficiency 在固定 10 回合下恒 0（D1 预留字段），照实显示 0，**不改公式**。
##
## B1 裁决形态：PlatformManager.impl.submit_score({"score":…,"level":…}, replay)
## replay 由旧实现的 {} 升级为真实回放数据：至少含 seed 与 replay_hash
## （取自 battle_finished.result），附阵容快照与回合号，供平台复算验分（GDD 4.8 / 7.4）。
## 提交时机：**每局一次**，在终局总结页提交单局累计得分（排行榜条目 = 单局成绩，
## 避免同局 10 条中间分占榜）；回合结算页只展示分解。

signal next_round_pressed()
signal again_pressed()
signal menu_pressed()

const COLOR_TEXT := Color("#D6E8FF")
const COLOR_ACCENT := Color("#00E08A")
const COLOR_DIM := Color("#7FA89E")

var _payload: Dictionary = {}
var _is_final: bool = false

@onready var title_label: Label = $Center/Panel/Margin/VBox/TitleLabel
@onready var result_label: Label = $Center/Panel/Margin/VBox/ResultLabel
@onready var score_label: Label = $Center/Panel/Margin/VBox/ScoreLabel
@onready var hp_label: Label = $Center/Panel/Margin/VBox/HpLabel
@onready var breakdown_box: VBoxContainer = $Center/Panel/Margin/VBox/Scroll/Breakdown
@onready var info_label: Label = $Center/Panel/Margin/VBox/InfoLabel
@onready var best_label: Label = $Center/Panel/Margin/VBox/BestLabel
@onready var again_button: Button = $Center/Panel/Margin/VBox/Buttons/AgainButton
@onready var share_button: Button = $Center/Panel/Margin/VBox/Buttons/ShareButton
@onready var menu_button: Button = $Center/Panel/Margin/VBox/Buttons/MenuButton


func _ready() -> void:
	again_button.pressed.connect(func() -> void:
		if _is_final:
			again_pressed.emit()
		else:
			next_round_pressed.emit())
	share_button.pressed.connect(_on_share_pressed)
	menu_button.pressed.connect(func() -> void: menu_pressed.emit())


## 由 ui/game.gd 调用。payload 键：
##   mode: "round" | "final"｜round:int｜result:Dictionary（battle_finished 结果）
##   breakdown:Dictionary（round_score 分解）｜rounds:Array（终局逐回合）
##   total:int｜final_win:bool｜seed:int｜comp:Dictionary（阵容快照）
##   阶段 4b（只增）：rank:int（终局名次，1 = 第一名，0 = 未记录）
##                   alive_count:int｜eliminated_players:Array｜player_count:int
func setup(payload: Dictionary) -> void:
	_payload = payload
	_is_final = str(payload.get("mode", "round")) == "final"
	_clear_rows()
	if _is_final:
		_fill_final()
	else:
		_fill_round()
	_refresh_best()


func _fill_round() -> void:
	var breakdown: Dictionary = _payload.get("breakdown", {})
	var result: Dictionary = _payload.get("result", {})
	var round_num := int(_payload.get("round", 1))
	var round_total := int(breakdown.get("total", 0))
	var win := bool(breakdown.get("win", result.get("win", false)))

	title_label.text = "第 %d 回合结算" % round_num
	result_label.text = "旗开得胜" if win else "再整旗鼓"
	score_label.text = "本回合 +%d" % round_total
	# T13b：玩家血量行（本回合扣血 + 剩余）。
	var player_hp := int(_payload.get("player_hp", 0))
	var hp_loss := int(_payload.get("hp_loss", 0))
	hp_label.text = ("玩家血量 %d ｜ 本回合 -%d" % [player_hp, hp_loss]) if hp_loss > 0 else ("玩家血量 %d ｜ 本回合未扣血" % player_hp)

	_add_row("胜利奖励", _fmt(breakdown.get("win_bonus", 0)))
	_add_row("血量项", _fmt(breakdown.get("hp_term", 0)))
	_add_row("效率项", _fmt(breakdown.get("efficiency", 0)))
	_add_row("羁绊项", _fmt(breakdown.get("synergy_term", 0)))
	_add_row("星级项", _fmt(breakdown.get("star_term", 0)))
	_add_row("本回合合计", _fmt(round_total), true)
	if not win:
		# 败局合计只取 血量×系数 + 羁绊×系数 并保底（ScoreCalculator.round_score），
		# 与上面逐项原值不等——此处照实说明，避免玩家对不上账。
		var formula: Dictionary = DataRegistry.balance.get("score_formula", {})
		_add_note("败局计分只取 血量×%s + 羁绊×%s（保底 %d）" % [
			str(formula.get("fail_hp_factor", 0.3)),
			str(formula.get("fail_synergy_factor", 0.5)),
			int(formula.get("fail_floor_score", 50))])

	var hp: Array = result.get("hp_remaining", [])
	var mine := "-" if hp.size() < 2 else str(int(hp[0]))
	var theirs := "-" if hp.size() < 2 else str(int(hp[1]))
	info_label.text = "累计 %d ｜ 我方余血 %s ｜ 敌方余血 %s ｜ 回放 #%s" % [
		int(_payload.get("total", 0)), mine, theirs, _short_hash(result)
	]
	var total_rounds := int(_payload.get("total_rounds", 10))
	# T13b：被淘汰时本回合结算即为终局，按钮不再显示「下一回合」。
	var eliminated := bool(_payload.get("eliminated", false))
	again_button.text = "查看总战绩" if (round_num >= total_rounds or eliminated) else "下一回合"


func _fill_final() -> void:
	var rounds: Array = _payload.get("rounds", [])
	var total := int(_payload.get("total", 0))
	# T13b：终局区分「通关」与「淘汰出局」（R3 不做名次 / 排位）。
	var eliminated := bool(_payload.get("eliminated", false))
	var player_hp := int(_payload.get("player_hp", 0))
	var total_rounds := int(_payload.get("total_rounds", 10))
	var rounds_played := int(_payload.get("rounds_played", rounds.size()))
	# 阶段 4b（裁决 S4-6）：终局名次 / 存活人数 / 已淘汰名单（全部为只增载荷键）。
	var rank := int(_payload.get("rank", 0))
	var alive_count := int(_payload.get("alive_count", 0))
	var player_count := int(_payload.get("player_count", 0))
	var eliminated_players: Array = _payload.get("eliminated_players", [])
	title_label.text = "淘汰出局" if eliminated else "终局结算"
	result_label.text = "血尽退场" if eliminated else ("旗开得胜" if bool(_payload.get("final_win", false)) else "再整旗鼓")
	score_label.text = "总分 %d" % total
	hp_label.text = "玩家血量 %d ｜ 存活回合 %d/%d" % [player_hp, rounds_played, total_rounds]
	# 名次行置于逐回合列表之上（最显眼位置）；rank = 0 视为未记录，不显示。
	if rank > 0:
		var denom := (" / %d 人" % player_count) if player_count > 0 else ""
		_add_row("最终名次", "第 %d 名%s" % [rank, denom], true)
	for i in rounds.size():
		var r: Dictionary = rounds[i]
		_add_row("第 %d 回合" % (i + 1), _fmt(r.get("total", 0)))
	_add_row("单局总分", _fmt(total), true)
	_add_note("单局总分 = 各回合战斗得分累计（D1 口径）")
	if rank > 0:
		# 照实说明名次口径，避免玩家对不上账（与 MatchController._final_rank 同源）。
		if eliminated:
			_add_note("名次口径：最后存活者 = 第 1 名；每淘汰一人，名次 = 当时存活人数 + 1。")
		else:
			_add_note("名次口径：本局存活到终局，记为第 1 名。")
		_add_note("终局存活 %d 人 ｜ 已淘汰 %d 人" % [alive_count, eliminated_players.size()])
	var comp: Dictionary = _payload.get("comp", {})
	# 阶段 2：最终等级与上场上限（只增不改的载荷键）。
	var player_level := int(_payload.get("player_level", 0))
	var final_cap := int(_payload.get("final_unit_cap", 0))
	info_label.text = "种子 %d ｜ 回放 #%s ｜ 羁绊 %d 项 ｜ 等级 %d ｜ 上阵上限 %d" % [
		int(_payload.get("seed", 0)),
		_short_hash(_payload.get("result", {})),
		(comp.get("synergies", []) as Array).size(),
		player_level,
		final_cap,
	]
	again_button.text = "再来一局"
	_submit_score()


## 成绩提交（每局一次，终局总结页触发）。
## B1 裁决形态：submit_score({"score":…,"level":…}, replay)。
## replay 含 battle_finished.result 的 seed / replay_hash + 阵容快照，平台可复算验分。
## 阶段 4b（裁决 S4-7）：score 字典**只增** `rank` 键（终局名次，1 = 第一名）；
## `level` 继续写回合数、语义不变（去留等抖音真接入时再定）。
func _submit_score() -> void:
	var result: Dictionary = _payload.get("result", {})
	var comp: Dictionary = _payload.get("comp", {})
	var total := int(_payload.get("total", 0))
	var level := int(_payload.get("round", 1))
	var rank := int(_payload.get("rank", 0))
	var replay := {
		"seed": int(result.get("seed", _payload.get("seed", 0))),
		"replay_hash": str(result.get("replay_hash", "")),
		"round": int(result.get("round", level)),
		"match_seed": int(_payload.get("seed", 0)),
		"comp": comp,
	}
	PlatformManager.impl.submit_score({"score": total, "level": level, "comp": comp, "rank": rank}, replay)


func _on_share_pressed() -> void:
	var result: Dictionary = _payload.get("result", {})
	PlatformManager.impl.share({
		"score": int(_payload.get("total", 0)),
		"level": int(_payload.get("round", 1)),
		"final": _is_final,
		"seed": int(_payload.get("seed", 0)),
		"replay_hash": str(result.get("replay_hash", "")),
		"placeholder": true,
	})


func _refresh_best() -> void:
	var best := 0
	var saved: Variant = SaveManager.data.get("best_score", 0)
	if saved != null:
		best = int(saved)
	var platform_best: Variant = PlatformManager.impl.load_local("best_score")
	if platform_best != null:
		best = maxi(best, int(platform_best))
	best_label.text = "本地最高 %d" % best
	# 阶段 4b（裁决 S4-8）：历史最佳名次（名次越小越好；0 = 尚无名次记录，不显示）。
	var saved_rank: Variant = SaveManager.data.get("best_rank", 0)
	var best_rank := int(saved_rank) if saved_rank != null else 0
	if best_rank > 0:
		best_label.text += " ｜ 最佳名次 第 %d 名" % best_rank


func _add_row(label: String, value: String, emphasize: bool = false) -> void:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var settings := LabelSettings.new()
	settings.font_size = 26 if emphasize else 22
	settings.font_color = COLOR_ACCENT if emphasize else COLOR_TEXT
	var left := Label.new()
	left.text = label
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.label_settings = settings
	var right := Label.new()
	right.text = value
	right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.label_settings = settings
	row.add_child(left)
	row.add_child(right)
	breakdown_box.add_child(row)


## 说明行（暗色小字）：解释计分口径，不参与数值。
func _add_note(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var settings := LabelSettings.new()
	settings.font_size = 18
	settings.font_color = COLOR_DIM
	lbl.label_settings = settings
	breakdown_box.add_child(lbl)


func _clear_rows() -> void:	for child in breakdown_box.get_children():
		breakdown_box.remove_child(child)
		child.queue_free()


func _fmt(value: Variant) -> String:
	return "%+d" % int(round(float(value)))


func _short_hash(result: Dictionary) -> String:
	var h := str(result.get("replay_hash", ""))
	if h.is_empty():
		return "--------"
	return h.substr(0, 8)
