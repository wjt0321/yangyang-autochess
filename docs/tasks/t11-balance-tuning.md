# T11 数值调参（balance-tuning · balance pass 第二步，T10 合并后开工）

分支：`feat/t11-balance-tuning`｜估时 1d｜所有权：`core/data/balance.json` + `core/data/synergies.json`（接 T10 数值写者）、`core/game_loop/opponent_builder.gd`、`core/combat/*.gd`（仅 stat 语义读取处）、`tests/smoke.gd`（增 G10 组）｜禁触：ui/、characters stats/技能字段（设计冻结）、core/game_loop 其余文件。

## 目标

机制实装（T10）之后调难度与数值口径。**所有数值改动走「提案→主会话裁决」模式**：PR 附提案表（旧值→新值→理由→模拟证据），裁决通过才合并。

## 规格

1. **难度曲线**：当前确定性基线 1~9 回合全胜、仅第 10 Boss 败（T1b 审核观察⑥，偏松）。调 `opponent_builder` 预设成长曲线 + balance 敌方数值，目标：**固定 seed 基线胜率 60~80%、Boss 回合合理阵容可胜**；另抽 5 个 seed 验证胜率分布不极端。轻度排行向定位：挫败感低但 Boss 有压力。
2. **stat 语义类型明确化**（T1b 裁决④）：synergies.json 效果条目增 `"mode": "percent" | "flat"` 显式字段；combat 读取优先 mode、缺省回退 value<1.0 阈值启发（向后兼容）；消除「≥1.0 的百分比」歧义。
3. **牧土阈值复核**（T8 裁决①）：现 [2,3]，对照青龙 [2,4] 与 GDD 档位语义，提案维持或改 [2,4]，附理由。
4. **分数量级复核**（D1）：逐回合累计基线 ~11947，排行榜量级是否合适（对比 win_bonus/hp_term 权重），提案调整或维持。
5. **G10 调参断言组**：难度曲线断言（固定 seed 胜率区间断言，区间断言不锁死单局胜负）、mode 字段解析（percent/flat/缺省回退三态）、阈值档位。
6. **T10 裁决遗留语义切换**（2026-12-03 主会话裁决，见 docs/review/2026-12-03-T9-T10审核裁决.md）：
   - **aura 改累加口径**：已达档位及以下全部生效（GDD 4A.5；白虎 4 档 = 破甲 + 击杀增益），与 mechanic/event 口径统一；G9 相关断言与基线同步更新。
   - **jump_to_backline 改跳敌方后排**（GDD 绕后突袭语义；现为己方后排），落点行取敌方最后一行，保留列；断言同步。
   - **charge 冲撞伤害**：GDD 4A.6 突进带冲撞伤害——补 synergies.json/balance.json 数据字段 + 数值提案表，主会话裁决后实装（不做则 PR 注明维持纯位移的理由）。
   - 所有权相应扩展：core/combat/*.gd 不限于 stat 语义读取处，含上述切换点；synergies.json 效果字段可增 mode/伤害字段。

## 验收

1. G10 全绿 + 既有断言不破（胜负分布断言按新难度更新区间，PR 注明）。
2. 多 seed 模拟证据表（≥5 seed × 胜率/总分/Boss 胜负）。
3. 数值提案表全量列出，主会话逐项裁决。
4. characters stats/技能零 diff；EOF 换行。

## 交付

实装 + PR（提案表、多 seed 证据、G10 输出、新基线 hash）。

## 依赖

**T10 合并后开工**（机制影响难度，先实装后调参）；与 T9/T12 所有权不相交可并行。

---

## T11 夜间自主版（2026-12-04 主会话缩范围）

> 主人 2026-12-04 夜间授权主会话自主推进，并要求「测试完成就直接 PR 合并推送」。原任务书 6 项里有 4 项属于**语义切换 / 契约级改动**（aura 累加口径、jump_to_backline 改跳敌方后排、charge 冲撞伤害、stat `mode` 字段），风险与裁决成本都高，且 `jump_to_backline` 已被 T13c-2（棋盘模型，待主人裁决 A/B/C）挡下。**本轮只做「难度曲线标定 + G10 断言」这一项**，其余全部留待主人裁决。

### T11-N0 分支与前置

分支 `feat/t11-difficulty`｜工作树 `D:/mydev/games/_wt/t11-difficulty`｜前置：**T13c-1 已合并**（交付 `balance.opponent` 配置面，本轮只调数值不改代码）

### T11-N1 范围与所有权（极窄）

| 文件 | 写者 | 允许改什么 |
|---|---|---|
| `core/data/balance.json` | T11-N | **仅** `opponent` 段的数值（可新增子键，但不得改语义结构） |
| `tests/smoke.gd` | T11-N | **仅**末尾新增 **G10** 断言组 + 必要登记行 |
| 其余一切文件 | 禁写 | 含 `core/combat/*`、`synergies.json`、`characters/*.json`、`ui/*`、`opponent_builder.gd`、`match_controller.gd`、`score_calculator.gd`、`match_state_machine.gd`、`export_presets.cfg` |

**不得改 `balance.player_hp` 段的任何数值**——`tests/smoke.gd` 的 G18-2 已把 `initial = 100` 与扣血系数（`loss_base_per_round` / `loss_per_enemy_alive` / `loss_per_enemy_star` / `min_loss`）的结果值写死，G18-3 断言 `boss_multiplier` 生效。改这些会直接破 G18。

### T11-N2 目标（可验证）

1. **胜率区间**：5 个基线 seed（`20261202`–`20261206`）的胜率落在 **60% ~ 80%**（即 6~8 胜 / 10 回合）。用**区间断言**，不锁死单局胜负。
2. **Boss 可胜**：以 `tests/smoke.gd` 的基准驱动（买满板凳位 + 上架到棋盘人数上限）作为「合理阵容」，要求 5 个基线 seed 中 **Boss 回合胜场 ≥ 2**（不要求全胜，避免把 Boss 调成送分）。
3. **硬约束（不可破）**：5 个基线 seed **仍不得血尽淘汰**（G18-6 断言「跑满 10 回合 + 未淘汰 + 剩余血量 > 0」）。若标定导致某 seed 淘汰，**优先继续调对手强度**，**不许改 `player_hp`、不许改 G18**；若确实无法同时满足，**停下来提请裁决**。
4. **分布不极端**：另抽 **5 个新 seed**（不得与基线 5 个重复）验证，每个 seed 胜率落在 **40% ~ 90%**，无全胜、无全负。
5. **G10 断言组**：① 基线 5 seed 胜率区间；② Boss 胜场 ≥ 2；③ 新 5 seed 胜率区间；④ 5 基线 seed 未淘汰（与 G18-6 同口径，作为本轮标定的回归闸）；⑤ 确定性（同 seed 两次胜率一致）。

### T11-N3 交付

- **数值提案表**：逐项「旧值 → 新值 → 理由 → 模拟证据」，主会话逐项裁决后才合并（沿用项目既有「提案→裁决」纪律）。
- **新基线表**：5 个基线 seed 的胜率 / 总分 / Boss 胜负 / 逐回合 `replay_hash`（改动必然让 hash 全变）。**在任务书里注明：t13d / t13b 文档中的历史基线表自此成为历史记录，现行基线以本表为准。**
- G10 输出与最终 smoke 汇总。
- 本地 commit（1–3 个）。**不要 push、不要开 PR。**

### T11-N4 明确不做（留待主人裁决）

- **aura 改累加口径**（原任务书 §6.1）——会改 G9 机制态 hash 与大量断言。
- **`jump_to_backline` 改跳敌方后排**（原 §6.2）——已被 **T13c-2 棋盘模型**挡下，需主人先在 A/B/C 三方案里定。
- **charge 冲撞伤害**（原 §6.3）——需新数据字段 + 裁决。
- **stat `mode` 字段**（原 §2）——改 `synergies.json` + combat 读取口径。
- **牧土阈值复核**（原 §3）——改 `synergies.json`。
- **分数量级复核**（原 §4）——改 `score_formula`，会动总分基线，与本轮难度目标无关。
- 任何 `core/combat/` 改动。