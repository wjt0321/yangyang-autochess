# T1 确定性战斗模拟（core/combat）

分支：`feat/t1-combat-sim`｜估时 1–2d｜所有权：`core/combat/*.gd`｜禁触：ui/、core/game_loop/、balance.json 写。

## 目标
把占位战斗替换为真实确定性模拟：自动攻击/技能触发/目标选择/护甲减伤/加时收敛/死亡掉落不在此层（掉落归 T2）。

## 规格（基线 R02 / balance.json 只读）
- 伤害公式：`dmg × 100/(100+armor)`；魔抗同构。
- 目标选择：最近敌（range 格距，棋盘 2×5 坐标由 snapshot 传入）；同距取数组序先者（确定性）。
- 技能：cooldown 触发（skill_active.trigger=cooldown），效果类型占位实现 `dash_damage` 等按 JSON params；passive on_hit 叠层按 params（value/max_stacks/duration）。
- 加时收敛器：25s 触发 +15s 窗口；每秒 dmg/AS ×1.08；治疗 −10%/s 上限 −60%；8s 起 CC 免疫；40s 硬上限判剩余血量比例胜者。
- RNG：仅 seeded RandomNumberGenerator；禁 time/os 熵；浮点运算顺序固定。
- 输出契约：`simulate(snapshot, seed) -> {winner, hp_remaining, log, replay_hash}`；`replay_hash = SHA256(canonical_json(log))`（键排序、定精度）。

## 验收
1. 同 snapshot+seed 跑 100 次 hash 全同；异 seed 至少一例 hash 不同。
2. 数值抽查：50 dmg vs 40 armor → 35.71（±0.01）；升星倍率由 snapshot 传入不在本层乘。
3. 加时：构造僵局 snapshot 验证 40s 硬上限与收敛曲线单调。
4. 无头临时场景断言输出贴 PR；core 层零平台 SDK 引用、零 UI 节点引用。
5. 文件 EOF 换行； GDScript 4.5 语法。

## 交付
combat_simulator.gd / target_selector.gd / damage_formula.gd 实装 + PR（含 smoke 输出与 hash 稳定性证据）。