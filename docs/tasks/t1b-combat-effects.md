# T1b 战斗层羁绊/五行效果接入（core/combat · T1 后续补全）

分支：`feat/t1b-combat-effects`｜估时 0.5–1d｜所有权：`core/combat/*.gd`｜禁触：balance.json/synergies.json 写、ui/、core/game_loop/、core/entities/。

> 来源：主会话审核 T5 时发现规格缺口（裁决 D6）——`snapshot.synergies`（含 `active_effects`）与 `snapshot.element_mods` 由 T3 产出、T2 透传、T5 展示，但 **T1 战斗层从未消费**：羁绊光环与五行生克目前不影响战斗数值。T1 任务书未含此条款，无任务认领，故补本任务。MVP 定义含「羁绊/五行」，**本任务应在 MVP 收口前完成**。

## 输入（snapshot 已自足，无需新增跨任务改动）

- `units_a/units_b[]`：含 `camp`（QL/MT/QH/XW/BH）、`element`（wood/fire/earth/metal/water）、基础属性、`skill_*`。
- `synergies[]`：我方激活羁绊，含 `tag`（中文阵营/职业名）、`tier`、`active_effects[]`（`{tier, type, target, stat, value}` / mechanic/event 类）。
- `element_mods`：`{"0": {generating: {<元素>: {stacks, bonus}}, overcoming: {<元素>: {<被克元素>: bonus}}}, "1": {...}}`（MVP 敌方侧为空）。
- `camp_elements`：`{青龙: wood, 朱雀: fire, 白虎: metal, 玄武: water, 牧土: earth}`（主会话已预置进 snapshot）。

## 规格（MVP 范围 = aura + 五行；mechanic/event/combo 本轮不做）

1. **aura 光环**（战斗开始时一次性施加到 side 0 单位属性，确定性顺序：synergies 数组序 → units 数组序）：
   - `target:"team"` → 我方全体；`target:"camp"` → `unit.element == camp_elements[synergy.tag]` 的单位（五阵营元素唯一，等价阵营匹配）。
   - `value < 1.0` 视为百分比（`stat × (1+value)`），`≥ 1.0` 视为固定加值（如 armor +20）。**此约定为起步规则，balance pass 可改，须在 PR 注明**。
   - stat 语义：`hp`/`max_hp` 同步加；`atk` 加攻击；`atk_speed` → `atk_interval ÷ (1+value)`；`armor` 加护甲；`armor_pen` → 攻击时无视对方护甲的百分比（`armor_eff = armor × (1-armor_pen)`，上限 clamp 0.9）；`hp_regen` → 每秒回复 max_hp×value。
2. **五行生克**（攻击/治疗结算时，乘区顺序固定）：
   - 相生：攻击方元素 eA 在 `element_mods["0"].generating` 有 bonus → 该单位**造成伤害与受到治疗** ×(1+bonus)。
   - 相克：攻击方 eA 攻击被克元素目标（`overcoming[eA][eB]`）→ 伤害 ×(1+bonus)。
   - 最终伤害 = `dmg × (1+gen) × (1+ov) × 100/(100+armor_eff)`；治疗 = `heal × (1+gen)`（加时衰减照旧在其后）。
3. **mechanic/event/combo**：本轮不实现（synergies.json 数值占位，留 balance pass）；战斗开始打印一次 `[Combat] mechanic/event 效果本轮未接入（T1b 范围外）`，禁每 tick 刷屏。
4. **敌方侧**：MVP 敌方为预设 AI，无羁绊/五行加成（element_mods["1"] 空），保持现状。
5. **确定性纪律不变**：不新增 RNG 源；浮点顺序固定；canonical JSON/hash 机制不动。**数值变化导致 replay_hash 与旧基线不同是预期**，同 snapshot+seed 仍必同 hash。

## 验收

1. 无头断言：构造 2 青龙单位 snapshot → atk_interval 缩短 10%（tier2 aura）；wood 攻击 earth 目标 → 伤害 +10%（相克）；有 mods vs 无 mods 同 seed 结果不同；同 snapshot+seed ×100 hash 全同。
2. 护甲公式抽查不变（50 dmg vs 40 armor → 35.71，无 mods 时）。
3. `tools/review_smoke.tscn` 与 `ui/game.tscn -- --t5-smoke` 复跑全绿（总分基线会变，断言只要求确定性/正分，不锁死数值）。
4. 所有权外零 diff；EOF 换行；core 零平台 SDK/UI 引用。

## 交付

实装 + PR（含 aura/五行断言证据、hash 稳定性、与旧基线差异说明）。

## 与 T8 的顺序

推荐 **T1b → T8**（T8 可对最终战斗数值写断言）；若并行，T8 的战斗效果断言组按任务书 SKIP 逻辑检测，T1b 合并后启用。文件所有权不相交（core/combat vs tests/tools），并行无冲突。