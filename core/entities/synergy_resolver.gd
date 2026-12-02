class_name SynergyResolver
extends RefCounted
## 羁绊判定：按场上棋子标签计数，返回激活的羁绊与档位（GDD 4.4）。
## 占位框架：计数与档位判定已实现；效果施加（aura/mechanic/event/combo）待战斗层接入。

static func resolve(board: BoardModel, synergy_table: Dictionary) -> Array[Dictionary]:
	var counts := board.tag_counts()
	var active: Array[Dictionary] = []
	var groups: Array = []
	groups.append_array(synergy_table.get("camp_synergies", []))
	groups.append_array(synergy_table.get("profession_synergies", []))
	for syn in groups:
		var n: int = int(counts.get(str(syn.get("tag", "")), 0))
		var reached := 0
		for tier in syn.get("tiers", []):
			if n >= int(tier):
				reached = int(tier)
		if reached > 0:
			active.append({ "id": syn.get("id", ""), "name": syn.get("name", ""), "tier": reached, "count": n, "effects": syn.get("effects", []) })
	# TODO: 五行生克判定（element_matrix）、星宿/瑞兽组合联动、combo_synergies
	return active
