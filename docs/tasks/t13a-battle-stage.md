# T13a 战斗可见化（骨架：事件流回放 + 站位/对手修正）

分支：`feat/t13a-battle-stage`｜估时 2–3d（**分两个 PR，A1 → A2**）｜前置：T10 已合并 main（T11 / T12 派发继续暂缓）

## 背景与目标

主人 2026-12-03 首次试玩反馈（原话）：「还有很大的缺点……这个效果不太行，我本来要做自走棋的，现在看起来像卡牌对战。」

定性：**品类呈现 / 玩法形态问题，不是数值问题**。根因是 MVP 验收标准里从未包含「战斗过程可视可读」——`result.log` 事件流只用于计算 `replay_hash`（`core/combat/combat_simulator.gd:377`），`ui/` 全目录无任何 `Tween` / `AnimationPlayer` / `result["log"]` 消费，`ui/game.gd:97-125` 开战后只刷新一行底栏文字就 `call_deferred` 跳结算。玩家全程「出牌 → 看分」，没有「看棋打棋」。

本任务把「看得见的自动战斗」补成 MVP 必含项，并修掉三处让**站位**与**对手**失去意义的核心问题。

**主人 2026-12-03 拍板的方向**（本任务只做其中第一段）：

| 决策 | 结论 | 归属 |
|---|---|---|
| 战斗表现层最终形态 | 全套动画特效，**分阶段**；本任务只做骨架（程序化演出），换皮后置 | T13a 骨架 / T14 换皮 |
| 玩家血量与淘汰 | 加血量，血尽本局结束 | T13b（不在本任务） |
| 对手来源 | 会成长的脚本队 | T13c（不在本任务） |
| 推进顺序 | 先跑骨架、换皮后置 | — |

## 所有权（本波次唯一写者）

| 文件 | 说明 |
|---|---|
| `core/combat/*.gd` | 含 `combat_simulator` / `target_selector` / `combat_effects` / `combat_mechanics` / `combat_status` / `damage_formula` |
| `core/entities/synergy_resolver.gd` | 计数口径变更 |
| `core/game_loop/match_controller.gd`、`opponent_builder.gd` | 对手预生成 + 敌方羁绊解析 |
| `core/data/balance.json` | **仅允许新增 `combat_mechanics.move` 段**；其余数值不动 |
| `ui/game.{gd,tscn}`、`ui/battle_stage.{gd,tscn}`（新建） | 表现层 |
| `tests/smoke.gd` | 增 **G11** 组（G10 保留给 T11） |

禁触：`core/data/synergies.json`、`core/data/characters/*.json`（stats/技能/art_direction 冻结）、`core/game_loop` 其余文件、`ui/{main_menu,codex,shop_card,settlement}`、`project.godot`、`platform/`、`export_presets.cfg`。

## PR 拆分与顺序

**A1（core 契约与逻辑）→ 合并 → A2（表现层）。** A1 会改动确定性基线与既有断言，先合 core 再做 UI，A2 的 PR 就不必同时改基线，审核面也更清楚。

---

## A1 规格：契约扩展与逻辑修正（core，无 UI）

### A1-1 事件流扩字段（**契约变更**，回放器的硬前置）

当前 log 事件**不带 side、不带坐标、不带 HP**（见附录 R1/R2/R4），而敌我可能抽到同一个角色 id（`opponent_builder.gd:15-21` 与我方同池）→ 回放器按 id 定位**必然出错**。必须先扩字段：

1. 凡有 `actor` 的事件补 `actor_side`（int 0/1）；凡有 `target` 的补 `target_side`。
2. 凡有 `actor` / `target` 的事件补 `actor_cell` / `target_cell`（`[x, y]`，**逻辑 cell**，不做战场映射），取事件发生时的当前格。
3. 位移事件补起点：`charge` / `jump_to_backline`（`combat_mechanics.gd:253-258, 268-272`）与新增 `move` 事件都要带 `from_cell` 与 `to_cell`。当前这两个位移在 tick 0 就改写了 `unit["cell"]`，snapshot 里的初始坐标对它们已是**过期值**。
4. 伤害 / 治疗类事件（`attack` / `skill` / `burn_tick` / `hot_tick` / `regen`）补 `target_hp_after` 与 `target_max_hp`（4 位取整），让回放器**零推算**、可对账。护盾吸收量另补 `absorbed`（`damage_formula.gd:16-20` 先扣 shield 再扣 HP，当前无任何 shield 事件）。
5. `death` 事件（`combat_simulator.gd:330`，当前只有 `actor`）补 `killer` / `killer_side` / `cause`（`attack` / `skill` / `burn`）。
6. 光环施加补事件：aura 在开战前一次性施加且**完全不写 log**（`combat_simulator.gd:36-38` → `combat_effects.gd:116-128`），还会改写 `max_hp`（`combat_effects.gd:219-232`）。要求对每个受影响单位记一条 `aura_applied`（tick 0，含 `actor`/`actor_side`/`stat`/`value`/`max_hp_after`）。
7. 加时开始记一条 `overtime_start`（`time = 25.0`），回放器不靠时间推算档位（`overtime_modifiers()` 当前不写 log，`combat_simulator.gd:381-393`）。
8. 统一两套 `_record` 的取整口径：机制层 `combat_mechanics.gd:323-330` 对业务字段**不取整**，模拟器侧 `combat_simulator.gd:433-443` 用 `_round4`。统一为 `_round4`。
9. 字段名不得与基础键 `tick` / `time` / `type` 冲突——`event.merge(fields, true)` 会**覆盖**基础键（`combat_simulator.gd:439`、`combat_mechanics.gd:328`）。
10. `replay_hash` 仍只对 `log` 计算（`combat_simulator.gd:377`），扩字段**会**改变 hash 值，属预期。

### A1-2 坐标模型：两军对垒（战场映射）

现状：双方共用同一 2×5 坐标空间且**不镜像**（`combat_simulator.gd:113` 原样拷贝 `cell`；敌方布阵 `match_controller.gd:269` 也是 `y=0` 起）→ 我方 `(0,0)` 与敌方 `(0,0)` 格距为 0，「前排/后排」不是两军对垒。

- **存储不变**：双方仍各持 2×5 逻辑棋盘（`BoardModel` 不动）。
- 新增纯函数（建议 `Targets.battle_cell(side: int, cell: Vector2i) -> Vector2i`）：
  - `side == 0`（我方）：`battle_row = y + 2`
  - `side == 1`（敌方）：`battle_row = 1 - y`
  - 战场为 4 行 × 5 列：row0 = 敌方后排、row1 = 敌方前排、row2 = 我方前排、row3 = 我方后排。
- `Targets.nearest_enemy`（`target_selector.gd:9`）内部先换算成战场坐标再算曼哈顿距离；`grid_distance`（`:5`）保持为纯格距函数，只接收已换算的坐标。
- 效果：我方前排与敌方前排格距 = 1，`range=1` 的近战可直接打到对面；后排需移动或射程 ≥ 2。
- **不改**闪避被动的语义：`int(target.cell.y) != 1`（`combat_simulator.gd:253`）继续读**逻辑 cell**。
- 逐点核查所有 `grid_distance` 调用点：灼烧扩散 `_spread_targets`（`combat_mechanics.gd:276-280`）是**同侧**传播，不做跨侧换算；`_apply_charge`（`:243`）敌我按 side 互斥分组，落点在新模型下需重新验证合法（不越界、不占格）。

### A1-3 移动（消除「近战整场零输出」）

现状：tick 内单位坐标从不改变，`target == null` 时把 `attack_remaining` 清零直接 return（`combat_simulator.gd:196-201`，技能同理 `:302-306`）→ **近战摆远了整场零输出挂机**。冒烟测试用 row-major 从 `(0,0)` 摆位恰好避开该情形，所以既有 150 断言全绿并不覆盖这条。

- 规则：每 tick，存活单位若存在存活敌人但全部超出自身 `range`（技能射程按 `_tick_skill` 口径，含 `dash_cells`），则向最近敌人移动 1 格。
- 路径：优先缩短行距（朝对方），目标格被占则尝试缩短列距；都不行则本 tick 原地不动。
- 冷却与步长读 `balance.json` 新增段 `combat_mechanics.move`：`{ "interval_sec": 0.5, "cells_per_step": 1 }`。
  **必须放 `combat_mechanics` 段**——该段由 `combat_effects.gd:162-168` 真实读取；而 `balance.json` 的 `combat` 段（`:47-60`，含 `tick_sec` / `time_limit_sec` / `target_rule`）**当前没有任何代码读取**，模拟器用的是硬编码常量（`combat_simulator.gd:15-20`），放那里不会生效。
- 每次移动记 `move` 事件（`actor` / `actor_side` / `from_cell` / `to_cell`）。
- 开战瞬时位移（`charge_on_battle_start` / `jump_to_backline`）保留为 tick 0 行为，之后进入常规移动。
- 确定性：遍历顺序固定（数组序），移动不得改变单位数组顺序，禁依赖 Dictionary 迭代序。

### A1-4 敌方也吃羁绊

现状：光环与机制**硬编码只对 side 0 生效**——`combat_effects.gd:123`（`apply_auras`）、`:153`（`scope_units`）、`combat_mechanics.gd:176`（`in_scope`，所有 mechanic/event 的总闸门）、`combat_simulator.gd:332`（仅我方击杀触发 `on_kill`）。敌方是「裸属性队」。

- `_resolve_synergies()`（`match_controller.gd:260`）增对 `enemy_board.all_units()` 的解析；snapshot 增 `synergies_b`，**我方 `synergies` 键名保持不变**（避免破 G4/G9 的 snapshot 断言）。
- `element_mods` 已按 side 分键输出（`synergy_resolver.gd:119-121`，键为 `str(side)`），结构无需改，只需把敌方单位纳入统计。
- `Effects.resolve_auras` / `resolve_effects` 按 side 分别解析（我方 `synergies` / 敌方 `synergies_b`），不得混用。
- `on_kill` 的 side 限制改为按**击杀者自身 side** 判定。
- **坑**：`SynergyResolver._unit_side`（`:194-205`）对 `UnitInstance` 读 `owner_side`、对 Dictionary 读 `"owner_side"` 键，而 `to_snapshot()` 只写 `side`（`unit_instance.gd:86`）→ 敌方**必须传 `UnitInstance`**（`opponent_builder.gd:22` 已设 `owner_side = 1`），不要传 snapshot 字典，否则敌方会被全部归到 side 0。

### A1-5 羁绊计数改为「不同角色才计数」（**已摘出**，2026-12-03 主人裁决）

现状：`synergy_resolver.gd:163-174` 按标签计数、只对**单位自身重复标签**去重，**同 ID 多实例各计 1** → 两张同名卡即满足 2 档，「堆同名卡」是当前最优解。

- 改为同一 tag 下按**角色 id 去重**后计数。
- **预期后果（不是 bug）**：白虎只有 1 个角色（`YZ-BH-ASA-001`），冲锋 / 斥候 / 牧者各只有 1 个 → 改后这些 2 档羁绊**永远无法达成**。本任务**不改** `synergies.json` 阈值。

> **2026-12-03 主人裁决：本条已从 A1 摘出，不随 A1 合并。**
> 实测后果比上面列的更大——按角色 id 去重后，10 角色池下**共 9 个档位不可达**：白虎 2/4 档（破甲、击杀增益）、朱雀 4 档（灼烧扩散）、青龙 4 档（攻速 +25%）、玄武 4 档（每秒回血）、牧土 3 档（受疗 +15%）、冲锋 / 斥候 / 牧者 2 档（开战冲锋、跳后排、开战治疗）。即 T10 刚实装的 6 个战斗机制里有 **5 个在对局中永不触发**，只剩朱雀 2 档的「攻击附灼烧」还活着。
> 裁决理由：当前可玩性损失大于「堆同名卡最优」这个问题的收益。**遗留问题**：羁绊仍按上场实例计数，两张同名卡即可满足 2 档，堆同名卡仍是最优解；根因是 10 角色池撑不起「按不同角色计数」的羁绊体系，需与**角色池扩容 / 阈值调整**一起裁决（归 T13c 或新任务）。
> 另：本节原写的「突击」是笔误——`synergies.json` 的职业羁绊只有 护卫 / 冲锋 / 射手 / 牧者 / 斥候 / 谋士。

### A1-6 对手预生成（战前可见）

现状：`_build_enemy_board()` 在 `start_battle()` 内才调用（`match_controller.gd:236`），玩家开战前看不到对手，敌方棋盘也无 UI 节点，赛后只在底栏显示「上轮对手：×××」（`ui/game.gd:104-117`）。

- 把敌方棋盘生成移到回合开始（`round_started` 之前），新增信号 `opponent_ready(snapshot: Dictionary)`（含 `units_b` + `synergies_b`）。
- `start_battle()` 复用已生成的敌方棋盘，不再重新抽。
- `battle_started(snapshot)` 信号保持不变（契约不破）。
- RNG 消耗顺序因此改变 → 确定性基线变化，见 A1-9。

### A1-7 终态表

- `simulate()` 返回值增 `units: Array`，每项 `{id, side, cell:[x,y], hp, max_hp, is_alive}`（**含死者**），供回放器对账与「跳过」直接跳终态。
- `MatchController.start_battle()` 会在返回值上再补 `round` / `is_boss_round` / `seed` / `win`（`match_controller.gd:239-245`），UI 侧拿到的是 8+ 键。

### A1-8 断言组 G11（`tests/smoke.gd` 新增，**用 G11，G10 留给 T11**）

- **G11-1 事件契约**：有 `actor` 的事件必带 `actor_side`；伤害/治疗类必带 `target_hp_after` / `target_max_hp`；位移类必带 `from_cell` / `to_cell`。
- **G11-2 移动回归（核心）**：构造「近战被摆在够不到任何敌人」的 snapshot，断言该单位最终 `attack` 事件数 > 0。这条直接回归「整场零输出挂机」。
- **G11-3 战场映射**：两侧 `battle_cell` 映射正确；我方前排 vs 敌方前排 `grid_distance == 1`；闪避仍读逻辑 cell。
- **G11-4 敌方羁绊**：敌方上 2 个同 tag 不同 id 的角色时 `synergies_b` 生效，且敌方单位属性被 aura 改动（开/关对比）。
- **G11-5 羁绊去重**：2 张同名卡不再满足 2 档；2 个不同 id 同 tag 满足 2 档。
- **G11-6 确定性**：移动 + 双侧羁绊下，同 snapshot+seed ×100 hash 全同；`canonical_json(log)` 重算 == `replay_hash`（沿用 G4 口径）。
- **G11-7 对账**：`result.units` 的 hp 与 log 逐条 `target_hp_after` 推演一致。
- **G11-8 零战斗边界**：一侧无单位时短路返回（`combat_simulator.gd:45-47`），log 仅 `battle_start` + `battle_end` 两条，`units` 终态仍正确。

### A1-9 基线重跑

移动、双侧羁绊、羁绊去重、对手预生成**都会改变战斗结果** → 现有基线（seed 20261202 / 总分 12094 / 9 胜 1 Boss 负 / 150 断言）作废。

- PR 附新基线：≥5 seed 的胜率 / 总分 / Boss 胜负表。
- 逐条说明 G4 / G5 / G9 中受影响断言的更新理由。
- **不做难度调参**（属 T11 / T13c），只保证不崩、分布不离谱。

---

## A2 规格：表现层（ui/）

### A2-1 `ui/battle_stage.{gd,tscn}`（新建回放器）

- 消费 `battle_finished.result.log` + `battle_started.snapshot`。
- **单位以 `(side, id)` 为键**（附录 R1）；位置一律以事件里的 `actor_cell` / `target_cell` / `from_cell` / `to_cell` 为准，**不要**拿 snapshot 初始 cell 当作位移后单位的坐标（R2）。
- 血条用 `target_hp_after` / `target_max_hp`，**不要自行累加**（R4）；上限以 `aura_applied` 事件为准。
- 事件按**数组序**播放，不得只按 tick 分组丢序——tick 0 有多条事件（`heal_over_time` / `charge` / `jump_to_backline`，`combat_mechanics.gd:225, 253, 268`）（R11）。
- `status_expired` 按 `status` 值分流：模拟器侧固定 `"self_atk_speed_buff"`（`combat_simulator.gd:186`），机制侧是 `"burn"` / `"hot"` / `"atk_buff"`（`combat_mechanics.gd:167-170`）（R10）。
- 事件字段是**平铺**的、无 `payload` 子字典，按 `type` 分支读顶层键并容忍字段缺失（R8）。
- 加时表现读 `overtime_start` 事件，不靠时间推算（R6）。
- **不为未实装的技能/被动做表现**：`_tick_skill` 只认 `dash_damage` / `blink_strike` / `piercing_shot`（`combat_simulator.gd:296`），被动只实装 `dodge_when_backline` 与 `self_atk_speed_buff`；角色 JSON 里的 `shield_and_cleanse` / `aura_protect_low_hp_ally` 等永不触发（R9）。未知 `type` 静默忽略并 `push_warning` 一次，**不得报错**。
- `EFFECT_COMBO`（`combat_effects.gd:34`）是死常量，不要为它做表现。
- 目标选择是纯曼哈顿最近 + 数组序 tie-break，**无前排优先**（`target_selector.gd:5-21`；`balance.json:58` 的 `nearest_front_row` 未实现），不要按「必定先打前排」做动画假设（R12）。

### A2-2 战前对手预览

准备阶段在棋盘上方显示敌方 2×5 迷你棋盘（缩小尺寸），数据来自 `opponent_ready`。当前敌方**完全没有节点**（R13）。

### A2-3 时序改造

- `battle_finished` 后进入回放；回放自然播完或被跳过后，才 `call_deferred("_present_round_settlement", result)`（现为立刻跳结算，`ui/game.gd:119-125`）。
- 回放期间禁用商店 / 板凳 / 布阵 / 开战按钮。
- `battle_finished` 早于 `_settle`（`match_controller.gd:246` vs `:248`），此刻 `controller.last_score` 仍是上一回合的——沿用现有 `call_deferred` 约定读取分数分解。

### A2-4 倍速与跳过

1× / 2× / 4× + 跳过。跳过直接跳到终态（用 `result.units`），**不得改变 log 与 replay_hash**（回放纯表现，不参与结算）。

### A2-5 布局预算

- 逻辑分辨率 360×640、`stretch/mode="canvas_items"`、`aspect="keep"`（`project.godot [display]`）。
- `ui/game.gd:723-731` 的 `_check_layout()` 断言不得破：VBox 最小尺寸 ≤ 360×640、棋盘 / 板凳 / 商店宽度 ≤ 344。
- 战斗舞台用独立 `CanvasLayer` 覆盖，不参与 VBox 预算；**不要接管 `BoardGrid`**（它是 5 列 `GridContainer` 里的 64×64 `Button`，承载准备阶段的点击/长按交互，`ui/game.gd:164-174, 371-379`）。
- 战前预览的实际占用尺寸需在 PR 里给实测值。

### A2-6 UI 侧对账

扩展 `--t5-smoke`（`ui/game.gd:35, 66-70`）：回放结束后的单位 HP / 存活 / 坐标必须与 `result.units` 一致。

### A2-7 美术与动画

- 全部走 `AssetResolver.resolve()` + `tint_for()`（占位图 + 阵营 tint），**不引入任何新美术资产**。
- 动画用程序化手段：Tween 位移 / 缩放 / 闪白 / 飘字 / 阵营色粒子。逐帧美术与特效资产留给 T14。

---

## 验收

1. G11 全绿，G1–G9 不破（受影响断言的更新须在 PR 逐条说明）。
2. 新基线表（≥5 seed × 胜率 / 总分 / Boss 胜负）。
3. 无头 smoke 输出：`python tools/smoke_runner.py`（或 `Godot_v4.5.1-stable_win64.exe --headless --path . tests/smoke.tscn`）+ `--t5-smoke` 输出。
4. 手动冒烟：`python tools/play_serve.py` 起服务，浏览器确认五件事——战前能看到对手阵容与站位；开战后看得见出手 / 掉血 / 死亡；近战会走位；跳过与倍速可用；结算与存档正常。
5. 契约符合性自查表：每个新增 / 变更字段列出生产方与消费方。
6. 编码硬约定：GDScript 文件以换行结尾；主题字号用 `LabelSettings`；JSON 禁 `#` 注释（loader 仅容忍行首 #）；无头验证不用 `--check-only --script`；确定性模拟用 seeded `RandomNumberGenerator` + 固定遍历序。

## 交付

两个 PR（A1 → A2），各附：改动摘要、smoke 输出、契约符合性自查、基线 / 布局实测值。

## 依赖与协调

- **前置**：T10 已合并 main。
- **本任务是上表所有权文件的本波次唯一写者**；越界一律不动，需要跨任务改动在 PR 描述提请主会话裁决。
- **T11 继续暂缓**，等 T13a 合并（数值写者顺序 + 基线已变）；T11 的 G10 编号保留不用。
- **T12（资产入库工具）** 与本任务所有权不相交，可并行。
- **后续（不在本任务）**：T13b 血量与淘汰、T13c 对手成长、T14 动画换皮。
- **GDD 同步**（§6A 表现层由「暂不实装」改为分阶段；§8.1 MVP 必含项补「战斗过程可视可读」）由主会话在 A2 合并后统一改，不进工作树。

## 明确不做

- **A1-5 羁绊按不同角色计数**（2026-12-03 主人裁决摘出，见该节与文末合并记录）。
- 不加玩家血量 / 淘汰（T13b）。
- 不改对手生成逻辑，仍按回合现抽随机队（T13c 再改成长）。
- 不做逐帧美术动画与特效资产（T14）。
- 不实装未实装的技能 / 被动，也不为它们做表现。
- 不动 `balance.json` 的 `combat` 段（当前无代码读取，改造留给 T11 统一）。
- 不改 T11 裁决遗留的三项语义切换（aura 累加口径 / 斥候跳敌方后排 / 冲锋冲撞伤害）；但移动上线后斥候落点合法性需自检。

---

## 附录：回放器必须先看的坑（读码核实，附位置）

| # | 坑 | 位置 |
|---|---|---|
| R1 | log 事件**不带 side**，而敌我同池可能抽到同一角色 id；模拟器内部按 id 线性扫取首个匹配，id 冲突时灼烧致死归属会归错 → **必须以 `(side, id)` 为键** | `combat_simulator.gd:210-214, 314-319, 330, 337-344`；`opponent_builder.gd:15-21` |
| R2 | 战斗事件**不带坐标**；位移事件只有落点无起点，且 tick 0 就改写了 `unit["cell"]` → snapshot 初始坐标对位移单位已过期 | `combat_mechanics.gd:251, 253-258, 266, 268-272` |
| R3 | 双方共用 2×5 且不镜像；闪避用逻辑 `cell.y != 1` 判后排，镜像时不要翻转 y 语义 | `combat_simulator.gd:113, 253`；`match_controller.gd:269` |
| R4 | 事件无「伤害后 HP」、无 `max_hp`、`death` 无击杀者；护盾吸收不可见 | `combat_simulator.gd:213, 312, 330`；`damage_formula.gd:13-25` |
| R5 | aura 施加**完全无 log**，且会改写 `max_hp` | `combat_simulator.gd:36-38`；`combat_effects.gd:116-128, 219-232` |
| R6 | 加时修正不写 log；`TICK_SECONDS` / `MAX_TICKS` / `OVERTIME_*` 是硬编码常量，**不要从 `balance.json.combat` 读时长** | `combat_simulator.gd:15-20, 58-59, 381-393` |
| R7 | 两套 `_record` 取整口径不一致：机制层不取整（`burn_tick.amount` / `hot_tick.amount` / `burn_spread.dps` 是原始 float）。显示层自行取整；**不要用 log 数值反推 hash**（`canonical_json` 走 `"%.4f"`） | `combat_mechanics.gd:323-330`；`combat_simulator.gd:395-421, 443` |
| R8 | 事件字段平铺、`merge(fields, true)` 可覆盖 `tick` / `time` / `type` | `combat_simulator.gd:439`；`combat_mechanics.gd:328` |
| R9 | 技能白名单极窄（3 个 `effect_type`），大量角色技能永不触发；被动只实装 2 种 | `combat_simulator.gd:246-284, 296` |
| R10 | `status_expired` 一词两义 | `combat_simulator.gd:186`；`combat_mechanics.gd:167-170` |
| R11 | tick 0 有多条事件，必须保序；一侧无单位时 log 只有 2 条 | `combat_mechanics.gd:225, 253, 268`；`combat_simulator.gd:43, 45-47` |
| R12 | 目标选择无前排优先，与 `balance.json` 的 `target_rule` 不符 | `target_selector.gd:5-21`；`balance.json:58` |
| R13 | 现有 UI 无战斗舞台；`battle_finished` 后立刻跳结算，中间无回放窗口；布局预算被断言卡死 | `ui/game.gd:119-125, 164-174, 723-731` |
| R14 | `simulate` 在 `start_battle` 内**同步**跑完，回放器只能拿完整 log，无法流式插值；`battle_finished` 早于 `_settle` | `match_controller.gd:228-249` |
| R15 | snapshot 的 `side` 在战斗层是死字段（被队伍参数覆盖），判断敌我应按 `units_a` / `units_b` 归属 | `combat_simulator.gd:88-91, 111`；`unit_instance.gd:86` |

---

## A1 合并记录（2026-12-03）

- **A1 已合并 main**：`86f378f`（`--no-ff`），来自分支 `feat/t13a-a1-core`（本地提交 `d88c423` / `2b67c38` / `41dbfa0`）。**PR #13 已 MERGED。**
- 合并后在主工作树复验：`通过 191 / 失败 0 / 跳过 0`、exit 0（G1 10 / G2 16 / G3 21 / G4 10 / G5 34 / G6 7 / G7 8 / G8 5 / G9 41 / G11 39）。
- **A1-5 已摘出**（见该节）：摘出后 G3 回到 21 条、G11 为 39 条（去掉 G11-5 的 2 条），`synergy_resolver.gd` 与 main 零 diff。
- **新基线**（替代已作废的 seed 20261202 / 总分 12094 / 150 断言；复现：`tests/smoke.tscn -- --baseline`）：

| seed | 胜率 | 总分 | Boss（第 10 回合） |
|---|---|---|---|
| 20261202 | 7/10 | 9995 | 负 |
| 20261203 | 9/10 | 12380 | 负 |
| 20261204 | 9/10 | 12004 | 负 |
| 20261205 | 9/10 | 12829 | 负 |
| 20261206 | 9/10 | 13240 | 负 |

  未做难度调参。Boss 常负不是本次引入（旧基线同样 9 胜 1 Boss 负）；分数较旧基线下降主要来自敌方也开始吃羁绊与对手预生成改变了 RNG 消耗顺序。

- **与任务书的偏差（已审核接受）**：`charge` / `jump_to_backline` 移除 `cell` 字段、只留 `from_cell` + `to_cell`；零战斗短路前移到光环施加之前（否则零战斗会留下 `aura_applied` 事件、违反 G11-8）；灼烧扩散档位改按**来源方**取；`regen` / `hot_tick` / `burn_tick` 补 `target`；新增 `core/combat/combat_event_log.gd` 统一两套 `_record` 的取整口径；`tests/smoke.gd` 增 `--baseline` 模式。
- **A2 需注意的移动语义边界**：我方前排无法再前进（逻辑棋盘只有 2 行，跨到敌方半区会越界），只能缩列距；被己方前排挡住时原地等待，前线阵亡后自动继续。

---

## A2 合并记录（2026-12-03）

- **A2 已合并 main**：`c004f18`（`--no-ff`），来自分支 `feat/t13a-a2-stage`（本地提交 `7e798e8` / `a12c8ca`）。**PR #14 已 MERGED。**
- 范围：`ui/battle_stage.gd`（+1078）、`ui/battle_stage.tscn`（+349）、`ui/game.gd`（+228 / −6）、`ui/game.tscn`（+26）、`tests/smoke.gd`（+173，增 G12 14 条）；`core/` 零改动。
- 合并后主工作树复验：`通过 205 / 失败 0 / 跳过 0`；`ui/game.tscn -- --t5-smoke` R1–R10 逐回合「回放终态与 `result.units` 一致」全 PASS。
- 布局实测（`_check_layout()` 断言未改）：`vbox_min=336×607 board=336 bench=308 shop=336 preview=194×61 stage=360×640`。
- 浏览器实测五项全过：战前对手预览可见、开战后 4×5 战场 / 血条 / 飘字 / 粒子 / 播报 / 双方总血条、1×/2×/4×/跳过可用、跳过直落结算、结算正常。

---

## A1b 合并记录（2026-12-03）

任务书：`docs/archive/tasks/t13a-a1b-instance-index.md`

- **A1b 已合并 main**：`3a866f3`（`--no-ff`），来自分支 `feat/t13a-a1b-index`（本地提交 `e0d7374` / `4fe6fd7`）。**PR #15。**
- 范围：`core/combat/` 5 个文件 + `tests/smoke.gd`（增 G13 31 条），共 +323 / −15；`ui/`、`core/data/`、`core/entities/`、`core/game_loop/`、`balance.json`、`.tscn` 零改动。
- 合并后主工作树复验：`通过 236 / 失败 0 / 跳过 0`、exit 0（G1–G12 计数 205 一条未变）。
- **纯 additive**：既有事件字段零改名零删除；新增 `actor_index` / `target_index` / `killer_index` / `source_index` / 终态表 `index` / `burn_applied.source`。
- **A1 的 `replay_hash` 全部作废**（新字段进 log → hash 必变）；胜率 / 总分 / Boss 胜负与 A1 基线完全一致。当前基线（复现：`tests/smoke.tscn -- --baseline`）：

| seed | 胜率 | 总分 | Boss | 逐回合 replay_hash（头 8 位） |
|---|---|---|---|---|
| 20261202 | 7/10 | 9995 | 负 | `86078a7e 875abc0f ea3163d2 37cc9978 110f5462 d8fbb0cb 86174357 56879ba3 c1355f35 0947cb2e` |
| 20261203 | 9/10 | 12380 | 负 | `2b1ae418 405bc025 d79c94ca a8fb66a8 ce01ac72 0b0d8229 7b321396 c9f80816 31975fbb 7bd9b5c0` |
| 20261204 | 9/10 | 12004 | 负 | `9979af4d b96ceb15 8c52ab30 ea62f18a ff3fab0f ad3ebd58 84bf3773 4d9eef68 da81f5e5 2582e943` |
| 20261205 | 9/10 | 12829 | 负 | `b177002b 20f109d2 882ac6a1 bdfd5b53 274ac668 cd78c1cf b3097470 ac8a1256 adf709db da54758a` |
| 20261206 | 9/10 | 13240 | 负 | `fb340ff3 75802500 4a7edd75 cc4748ec 77126116 7535bd65 5ac2008d 1dde67a5 63aaa49d 88926efd` |

- **遗留（不阻塞）**：① 同名两实例都对同一目标施加灼烧时，合并条目只记首次施加者序号 → 击杀归属仍可能指向先施加者（与改前一致，非回归）；② `burn_applied.source_index`（本次施加者）与条目内 `source_index`（首次施加者）在合并场景下可能不一致；③ A2 回放器仍按 `(side,id)` + 坐标消歧，同侧同名多实例时画面仍可能指错单位（任务书划为后续可选优化）。

