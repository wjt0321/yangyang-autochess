class_name ScoreCalculator
extends RefCounted
## 结算分数（balance.score_formula 唯一数值源，R02 §5.8）：
## 胜 = 500 + 血量项(≤1000) + 效率 + 羁绊 + 星级；败 = 血量项×0.3 + 羁绊×0.5，最低 50。
## 血量项 = 存活棋子血量总和 / 上场棋子最大血量总和 × hp_term_max。
## 效率项仅在最终回合胜利时计入：max(0, 基准回合数 - 实际回合数) × 50（固定 10 回合结构下为 0，字段保留）。
## 单局总分 = 各回合战斗得分累计（MatchController 汇总）。

static func round_score(win: bool, hp_remaining: Array, board_units: Array[UnitInstance], active_synergies: Array, is_final_round: bool, rounds_played: int) -> Dictionary:
	var formula: Dictionary = DataRegistry.balance.get("score_formula", {})
	var max_hp_sum := 0.0
	for u in board_units:
		max_hp_sum += u.get_stat("hp")
	var hp_sum := 0.0
	for hp in hp_remaining:
		hp_sum += float(hp)
	var hp_ratio := clampf(hp_sum / max_hp_sum, 0.0, 1.0) if max_hp_sum > 0.0 else 0.0
	var hp_term := hp_ratio * float(formula.get("hp_term_max", 1000))
	var synergy_term := 0.0
	for s in active_synergies:
		var tier := int(s.get("tier", 0))
		if tier == 1:
			synergy_term += float(formula.get("synergy_tier1", 30))
		elif tier >= 2:
			synergy_term += float(formula.get("synergy_tier2", 80))
	var star_term := 0.0
	for u in board_units:
		star_term += float(maxi(0, u.star - 1)) * float(formula.get("star_per_above_1", 40))
	var efficiency := 0.0
	var win_bonus := 0.0
	var total := 0.0
	if win:
		win_bonus = float(formula.get("win_bonus", 500))
		if is_final_round:
			var base_rounds := int(formula.get("efficiency_base_rounds", 10))
			efficiency = float(maxi(0, base_rounds - rounds_played)) * float(formula.get("efficiency_per_round", 50))
		total = win_bonus + hp_term + efficiency + synergy_term + star_term
	else:
		total = hp_term * float(formula.get("fail_hp_factor", 0.3)) + synergy_term * float(formula.get("fail_synergy_factor", 0.5))
		total = maxf(total, float(formula.get("fail_floor_score", 50)))
	return {
		"win": win,
		"win_bonus": win_bonus,
		"hp_term": hp_term,
		"efficiency": efficiency,
		"synergy_term": synergy_term,
		"star_term": star_term,
		"total": int(roundf(total)),
	}
