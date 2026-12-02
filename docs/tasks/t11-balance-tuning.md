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