# T2 回合状态机与经济/升星（core/game_loop + entities + balance）

分支：`feat/t2-loop-economy`｜估时 1–2d｜所有权：`core/game_loop/*.gd`、`core/entities/{unit_instance,board_model,bench_model}.gd`、`core/data/balance.json`｜禁触：core/combat/、synergies.json。

## 目标
10 回合完整状态机：准备（商店/布阵）→ 战斗（调 T1 契约）→ 结算 → 下一回合；R10 Boss 回合标记；胜负与分数公式落地。

## 规格（R02 基线，balance.json 为唯一数值源）
- 回合结构 10；unit_cap 3→4→5（按 balance.match_structure）。
- 经济：每回合 5 金 + 胜 1；利息默认关（balance.economy.interest 开关，cap 3 可选）。
- 商店：P1–P5 概率档（100/0/0 → 70/30/0 → 45/40/15 → 25/40/35 → 15/30/55）；刷新费按 balance；卡池软上限 24/16/10 可选开关。
- 升星：3 同合 1；star_growth 分离倍率（star2 hp1.8/atk1.5/skill1.5；star3 3.24/2.25/2.25）在 unit_instance 应用；护甲/攻速不随星变。
- 棋盘 2×5 / 板凳容量按 balance；布阵合法性（格占用/上限）校验。
- 分数：胜 500 + 血量项 1000 + 效率 + 羁绊 + 星级；败底 50（balance.score_formula）。
- 信号按总纲契约发射；battle_started 的 snapshot 含双方单位全状态（供 T1 确定性模拟与回放）。

## 验收
1. 无头跑完整 10 回合（脚本购棋/布阵）状态迁移无非法跳变；R10 boss 标记正确。
2. 经济抽查：连胜/连败金币序列与公式一致；利息开关两态各验一例。
3. 升星抽查：900→1620 hp、55→82.5 atk（star2）；star3 3.24/2.25。
4. 商店概率：固定 seed 大样本（≥1000 抽）各档频率 ±3% 内。
5. balance.json 改动仅本任务字段；JSON 无 # 注释；EOF 换行。

## 交付
实装 + PR（含 10 回合日志、经济/概率抽查表）。