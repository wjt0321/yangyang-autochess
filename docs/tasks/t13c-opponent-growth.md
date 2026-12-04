# T13c 对手成长（拆 T13c-1 配置面 / T13c-2 棋盘绕后）

分支 `feat/t13c-opponent-config`｜工作树 `D:/mydev/games/_wt/t13c-opponent-config`｜估时 0.5–1d
前置：**T13b 必须已合并 main**（`match_controller.gd` 与 `tests/smoke.gd` 与 T13b 同属写者，必须串行）

## 背景与规格来源

- 主人 2026-12-03 拍板（`docs/tasks/t13a-battle-stage.md:19`）：「对手来源｜**会成长的脚本队**｜T13c（不在本任务）」。
- GDD §4.8 / §2.1：异步对手 = 历史快照 + **脚本兜底队**（不做实时匹配）。
- GDD §5.1：进度档 **P1(R1–2) / P2(R3–4) / P3(R5–6) / P4(R7–8) / P5(R9–10)**。
- GDD §8.2：「多关卡难度曲线」MVP 暂不做；§9.3-6「对手 AI 进阶」= M1+。
- `docs/tasks/t11-balance-tuning.md:11`：目标「调 `opponent_builder` 预设成长曲线 + balance 敌方数值，固定 seed 基线胜率 60~80%、Boss 回合合理阵容可胜」——**这是 T11 的数值标定目标，不是 T13c 的**。

**GDD 未定义**：对手成长的具体数值曲线、敌方棋盘行数、难度系数。以下口径由**主会话裁决**（主人 2026-12-04 夜间授权自主决策）。

## 主会话裁决

| 号 | 裁决 |
|---|---|
| **R1** | **T13c 拆两块**：**T13c-1 = 对手成长曲线与配置面**（本任务书可执行部分）；**T13c-2 = 棋盘模型 / 斥候跨中线绕后**（**不在本任务**，见文末待裁决）。 |
| **R2** | **T13c-1 的默认配置必须与改动前逐位等价**——5 个基线 seed 的胜率 / 总分 / 逐回合 `replay_hash` **一字不变**。T13c-1 只交付「配置面 + 曲线形态 + 断言」，**不做数值标定**（归 T11）。 |
| **R3** | 数值全部进 `balance.json` 新增的 `opponent` 段；`opponent_builder.gd` **不得硬编码**星级 / 费用 / 系数。 |
| **R4** | **不得改 `characters/*.json`**（stats / 技能字段冻结）——敌方成长只能靠**星级 / 羁绊 / 全局系数**，不得逐只改基础数值。 |
| **R5** | **不得碰 `core/combat/`**（T13d 契约已冻结）——T13c-1 不改任何战斗层文件、不新增事件 type、不改事件字段语义。 |
| **R6** | **不碰 `ui/battle_stage.gd`**、不碰 `synergies.json`（T13d 所有权）。 |
| **R7** | 断言组编号 **G19**（G17 = T13d-A3，G18 = T13b，G10 保留给 T11）。G1–G18 一字不改。 |
| **R8** | 「跳敌方后排」（`t11:18` 裁决）属于**棋盘模型**改动，随 **T13c-2** 一起裁决，**T13c-1 不碰**；`syn_sct` 斥候 2 档 `jump_to_backline` 现状保持不变。 |

## T13c-1 规格

### 现状（已核实的事实）

`core/game_loop/opponent_builder.gd`（27 行）`build(round_num, unit_cap, rng)`：

- 数量 = 当回合 `unit_cap`（`balance.match_structure.unit_cap_by_round = [3,3,4,4,5,5,5,5,5,5]`）。
- 星级：`star = 2 if round_num >= boss_round(10) else 1` → **R1–R9 全 1★、R10 全 2★**。
- 费用档：**直接复用玩家商店当回合概率**（`ShopModel.odds_for_round` + `pick_cost`）。
- 具体棋子：该费用档候选中**均匀随机**（`candidates[rng.randi() % size]`），候选空则退回全池。
- **无成长曲线、无难度系数、无阵容策略、无星级混合、无属性成长**；全仓无 `difficulty` 字段，`balance.json` 无 `opponent` 段。

调用点：`match_controller._prepare_opponent()` → `_build_enemy_board()` → `OpponentBuilder.build` → row-major 落位 `Vector2i(i % 5, i / 5)` → 解析敌方羁绊 → `opponent_ready` 信号。`start_battle()` 复用已生成棋盘，不重抽。

### T13c-1-1 `balance.json` 新增 `opponent` 段

形态要求（键名可微调，但语义必须齐）：

- 按进度档（P1–P5）配置：**星级权重**（1★ / 2★ / 3★）、**费用档权重**（`null` = 沿用玩家商店当回合概率）、**属性乘数**（`hp_mult` / `atk_mult`，作用于敌方全体）。
- **Boss 覆盖**：`round` + 星级 + 属性乘数（覆盖所在档配置）。
- **默认值必须复现现状**：R1–R9 全 1★、R10 全 2★、费用档沿用商店概率、属性乘数 1.0。

JSON **禁 `#` 注释**；说明用 `_comment` 键。

### T13c-1-2 `opponent_builder.gd` 改造

- 星级 / 费用档 / 属性乘数全部读 `balance.opponent`，**零硬编码**。
- **等价性硬约束**：默认配置下，`rng` 的**调用次数与顺序**必须与改动前完全一致（否则逐回合 `replay_hash` 会变）。若权重实现需要改变 rng 调用形态，**必须用「默认配置走与现状完全相同的代码路径」的方式**保证等价，而不是靠事后调种子。
- 敌方属性乘数施加位置自定（`opponent_builder` 或 `match_controller` 的敌方 snapshot 组装），但**乘数 = 1.0 时必须是严格 no-op**（不得因浮点运算引入差异）。
- **不得改** `characters/*.json`；不得逐只改基础数值。

### T13c-1-3 断言（G19）

- **G19-1** `balance.opponent` 段存在、字段齐全（档位覆盖 R1–R10、Boss 覆盖存在）。
- **G19-2** 默认配置**等价性**：同一 seed 下，改动前后生成的敌方阵容（id / star / 费用 / cell / 属性）逐项相同（可与硬编码期望值或 `--baseline` 逐位比对）。
- **G19-3** 配置**生效**：把某档星级权重 / 费用档权重 / 属性乘数改成非默认值后，生成的对手确实随之变化（星级分布、费用分布、属性值）。
- **G19-4** Boss 覆盖生效：R10 的星级与属性乘数来自 Boss 配置。
- **G19-5** 确定性：同 seed 两次生成结果一致。
- **G19-6** 敌方羁绊仍正常解析（`synergies_b` 非空且与阵容一致）。
- **G19-7** G12-2 仍绿；未知事件 type 计数为 0。

### T13c-1-4 明确不做

- 不做数值标定 / 难度调参（R2、T11）。
- 不改 `characters/*.json`、`synergies.json`、`core/combat/*`、`ui/battle_stage.gd`、`export_presets.cfg`。
- 不做棋盘模型 / 跨中线 / 跳敌方后排（R1、R8）。
- 不做「历史快照对手」（GDD §4.8 的另一半，属后续）。
- 不改 G1–G18 任何断言。

### T13c-1-5 文件所有权

| 文件 | 写者 |
|---|---|
| `core/game_loop/opponent_builder.gd` | T13c-1 |
| `core/game_loop/match_controller.gd`（**仅**对手生成 / 敌方 snapshot 相关） | T13c-1 |
| `core/data/balance.json`（**仅**新增 `opponent` 段） | T13c-1 |
| `tests/smoke.gd`（**仅**末尾新增 G19） | T13c-1 |
| 其余一切文件 | 禁写 |

### T13c-1-6 验收

- 无头 smoke：通过数 = 398 + G18 条 + G19 条，**失败 0 / 跳过 0**，exit 0；G1–G18 计数与文案一字未改。
- `--baseline`（`tests/smoke.tscn -- --baseline`）5 个 seed 的胜率 / 总分 / 逐回合 `replay_hash` 与改动前**逐位相同**。
- `git diff --check <base>..HEAD` exit 0；GDScript 以换行结尾、末尾无多余空行、无 CRLF。

---

## T13c-2 棋盘模型 / 斥候跨中线绕后（**方案 C 已裁决并合并**，见文末「T13c-2 裁决与合并记录」；A / B 未采纳）

已核实的事实（`docs/tasks/t13d-skill-passives.md` 设计限制段 + 主会话复核）：

- 单位 `cell` 是**逻辑 cell**（每方仅 `y ∈ {0,1}`）；战场 4 行映射在 `core/combat/target_selector.gd:14` `battle_cell(side, cell)`（side1 → `(x, 1−y)`，side0 → `(x, y+2)`），逆映射 `logical_cell`。
- `_cell_free()`（**实际在 `target_selector.gd:63`**，不在 `combat_simulator.gd`）把落点限制在**本方 2×5 内**；敌方半区在逻辑坐标下**不可表达**（`logical_cell(0, row0/1)` → `y = −2 / −1` 越界）。
- 因此斥候「穿林绕后」、`blink_strike`、斥候 2 档羁绊 `jump_to_backline`（`combat_mechanics._apply_jump` 把 `row` clamp 到 `rows−1`）**实际都只是「在我方半区挪到离目标最近的空格」**；配合「`enemy_backline_lowest_hp` 不设射程门槛」的裁决，`blink_strike` 相当于远程打击。
- **UI 无独立映射规则**：`ui/battle_stage.gd:159` `battle_pos_for()` 已委托 `TargetSelector.battle_cell`，改在 TargetSelector 层则 UI 自动跟随；UI 只需改 `_ev_displace` 的 `to_cell` 语义与 `_build_grid` 行数（若战场行数变化）。

三个候选方案（**需主人裁决，不要在 T13c-1 里顺手做**）：

- **A. 战场坐标升为唯一真源**：`cell` 存 4 行战场格，`battle_cell` 退化为 identity。改动面：target_selector 全套 + combat_simulator（`_tick_move` / `_blink_landing` / `_effective_reach`）+ combat_mechanics（`_apply_charge` / `_apply_jump`）+ UI + smoke。**代价：事件契约 `actor_cell` / `target_cell` / `from_cell` / `to_cell` 的「逻辑 cell」定义被破坏（T13a A1-1 已冻结）→ 属契约变更。**
- **B. 双坐标并存**：保留逻辑 `cell`，新增权威战场坐标字段。改动面同 A。**风险：两套坐标系并存，位移 / 占用 / 距离口径分裂，最易出确定性 bug。**
- **C. 折中（不改存储 / 不改 UI / 不改事件契约）**：落点仍在我方 2×5 内，但给斥候「跨中线打击权」——把 `blink_strike` 落点判据从「逻辑距目标 = 1」改为「**战场**距目标最近的合法格」，并让 `enemy_backline_lowest_hp` 真的打敌方后排。**代价：视觉上斥候没有越过中线，回放器演不出「绕后」，属语义近似。**

任何方案都会让每回合 `replay_hash` 全变，须重出 5 seed 基线；`G11-3`（battle_cell 映射）、`G9-6`（jump 落点行）、基线表的具体值必改。

## 遗留 / 待议

- **T13c-2 方案选择**——**已裁决（方案 C）并合并 `64d8540`**，见文末「T13c-2 裁决与合并记录」；A / B 未采纳（契约变更级）。
- **对手成长数值标定**——归 T11（`t11:11`：胜率 60~80%、Boss 合理阵容可胜）。
- **历史快照对手**（GDD §4.8）——需存档数据积累，后续。
- **对手 AI 进阶**（预设阵容 → 主动编成与仇恨策略）——GDD §9.3-6 列为 M1+。

---

## T13c-1 合并记录（2026-12-04）

- **T13c-1 已合并 main**：`7dda987`（`--no-ff`），来自分支 `feat/t13c-opponent-config`（本地提交 `1bb1366` / `773beee`）。
- 范围（3 个文件，主会话独立复核）：`core/data/balance.json`（+53，**仅**新增 `opponent` 段）、`core/game_loop/opponent_builder.gd`（27 → 139 行，去硬编码）、`tests/smoke.gd`（+361，末尾新增 G19）。
- **`match_controller.gd` 一行未改**——敌方属性乘数选在 `opponent_builder` 的棋子数据层施加，因此 T13b 刚加的扣血 / 淘汰逻辑零风险。
- **禁写文件零改动**（`git diff --name-only` 复核为空）：`core/combat/*`、`characters/*.json`、`synergies.json`、`ui/*`、`score_calculator.gd`、`match_state_machine.gd`、`export_presets.cfg`。
- `tests/smoke.gd` 既有行**仅 `ALL_GROUPS` 一行被改**（登记 G19）；G1–G18 的 480 条 `[PASS]` 行与改动前日志 **diff 逐行相同**。
- 合并后主工作树复验：**通过 502 / 失败 0 / 跳过 0**、exit 0（480 + G19 22 条）。
- **基线逐位不变**（合并前 main / 工作树 / 合并后三方 `diff` 无差异）。
- `git diff --check 8f4c86e..HEAD` exit 0；3 个文件纯 LF、以单个换行结尾、EOF 无多余空行。

### 等价性是怎么保证的（4 层，主会话已复核实现）

1. **机制层**：默认配置下每抽一只单位消耗的随机数与改动前完全相同——`ShopModel.pick_cost(odds, rng)` → 1 次 `randf`；`rng.randi()` → 1 次 `randi`。**星级抽取不消耗随机数**（权重表只有一项 > 0 → 确定性取值）。
2. **rng 终态机器校验**（G19-2）：两个同 seed RNG 分别跑「改动前参考实现」与「新实现」至 R10，再各抽 4 个后续值逐个比对全同 ⇒ 消耗的随机数**次数与顺序完全一致**，不是「结果碰巧相同」。
3. **阵容逐位一致**（G19-2 / G19-3）：参考实现（改动前算法逐行复刻）+ **改动前实跑抓取的 43 行黄金值**（`G19_GOLDEN`，R1–R10 共 43 只）逐项比对 id / 星级 / 费用 / hp / atk 全同。
4. **端到端**：5 seed 基线 `replay_hash` 全同。

**没有靠事后调种子凑**——等价性由「默认配置走完全相同的代码路径」保证。关键实现：

- `_scaled_data()` 在 `hp_mult == 1.0 and atk_mult == 1.0` 时**直接返回 `DataRegistry` 里的原字典对象**（不 `duplicate`、不写 `stats`、不做任何乘法）→ 默认配置下连一次浮点运算都没发生。
- 费用档 `cost_odds: null` = 沿用玩家商店当回合概率，且走**原样的** `ShopModel.pick_cost`（不是复刻）。
- Boss 覆盖用 `round >= boss.round`（与旧代码 `round_num >= boss_round` 逐位等价）。
- 权重表键按**数值升序**遍历，不依赖 Dictionary 迭代序 → 可复现。

### `balance.opponent` 段结构

- `stages_by_progress`：P1–P5 五档（`rounds` / `star_weights` / `cost_odds` / `hp_mult` / `atk_mult`）。
- `boss`：`round` + 同样 4 个键，**整段覆盖**所在进度档配置。
- 默认值 = 改动前行为：R1–R9 全 1★、R10 全 2★、费用档沿用商店概率、属性乘数 1.0。
- `_semantics` 键写明语义与「多项非零权重会多消耗 1 次 `randf` → 基线会变」的代价。

### 主会话裁定的 worker 提请

1. **任务书验收公式笔误**：T13c-1-6 写「通过数 = 398 + G18 条 + G19 条」，但 398 是**到 G16 为止**的累计。正确公式 `398 + G17 33 + G18 49 + G19 22 = 502`。实际 502 与「改动前 480 + 22」吻合，非实现偏差。**任务书该处口径以此为准。**
2. **项目数据约定（新增，值得记住）**：**Godot 4 的 JSON 解析把所有数字都变成 float**（`typeof == TYPE_FLOAT`），因此 `Array.has(1)` 对 `[1.0]` 返回 `false`、`Dictionary` 的 int 键查不到。配置驱动的断言必须先 `int()` / `float()` 转换再比对。生产代码不受影响（`_round_config` 用 `int(rounds[0])`）。
3. **两个「Boss 回合 10」并存**：`opponent.boss.round = 10` 与 `match_structure.boss_round = 10`。若将来 `total_rounds > 10`，对手 Boss 覆盖会从 R10 起持续生效，而 `match_controller.is_boss_round()` 是 `== 10` → R11 起不同步。**记为待办**，建议 T11 标定时统一到一处或单开任务。
4. 工作树里 40 个 `*.import` 的 modified 是引擎导入留下的**行尾 churn**（内容 diff 为空），**不提交**，保持现状。

### 遗留

- **T13c-2 棋盘 / 绕后**：**已裁决方案 C 并合并**（见文末「T13c-2 裁决与合并记录」）；真正的跨中线绕后仍需 A / B，另议。
- **对手成长数值标定**：归 T11（夜间自主版见 `docs/tasks/t11-balance-tuning.md` 的「T11 夜间自主版」段）。
- **两个 Boss 回合口径统一**：见上面第 3 条。

---

## T13c-2 裁决与合并记录（2026-12-04）

- **裁决（主人 2026-12-04 授权主会话自主决策）**：走 **方案 C**——不改存储 / 不改 UI / 不改事件契约的语义近似。A（战场坐标升为唯一真源）/ B（双坐标并存）**不采纳**：二者都会破坏 T13a A1-1 冻结的 `actor_cell` / `target_cell` / `from_cell` / `to_cell` 逻辑 cell 语义，属契约变更级。
- **实施范围锁死在一处**：`core/combat/combat_simulator.gd` 的 `_blink_landing()`。删除「候选格与目标**逻辑格**曼哈顿距离 = 1」过滤（跨 side 比逻辑格距在语义上无意义），候选集改为本方 `rows × cols` 内所有战场坐标未被占用的格；排序键 `(战场曼哈顿距目标, x, y)` 三级全序、枚举序 `for x in cols: for y in rows`、无候选返回 `{}`（原地不动、照常结算伤害）**一字未改**。
- **已合并 main**：`64d8540`（`--no-ff`），来自分支 `feat/t13c2-blink-landing`（本地提交 `458cf5b` / `f2d60c9`），[PR #23](https://github.com/wjt0321/yangyang-autochess/pull/23) MERGED。
- 范围（2 个文件，主会话独立复核）：`core/combat/combat_simulator.gd`（12 行变动，代码改动仅删除 2 行过滤 + 头注重写）、`tests/smoke.gd`（+308，末尾新增 **G20 32 条** + `ALL_GROUPS` 登记一行）。
- **禁写文件零改动**（`git diff --name-only` 复核为空）：`core/combat/target_selector.gd`（含 `_cell_free`）、`core/combat/combat_mechanics.gd`（含 `_apply_jump`，R8 保持）、`core/combat/combat_event_log.gd`、`core/data/**`、`ui/**`、`docs/**`。
- **零新增事件 type、零新增字段名**（守 G16-3 硬门：20 type / 42 字段键）；`_record(log, …, "type")` 第 4 参字面量去重集合 base 与 HEAD 逐项相同。
- 合并后复验（主会话实跑，非自报）：**通过 555 / 失败 0 / 跳过 0**、exit 0（523 + G20 32 条）；G1–G19 逐组计数与改动前完全一致。
- **5 seed 基线逐字节不变**（胜率 / 总分 / Boss / 10 个 `replay_hash` 全同）；G10 新 seed 20261207–20261211 亦未变；**G9 机制态 hash `4411df9a7d21` 未变**（本次为首次复验）。
- `git diff --check b6b37ab..HEAD` exit 0；`tests/smoke.gd` 既有行仅 `ALL_GROUPS` 一行被改。

### 事实修正（任务书原文有误导，实施时按代码事实处理）

1. 原文「让 `enemy_backline_lowest_hp` 真的打敌方后排」——**该规则当前已经打敌方后排**（`combat_simulator.gd:776`–`:786` 按逻辑 `cell.y != 1` 过滤，`tests/smoke.gd:2292`–`:2293` 的 G14-2 已绿）。缺的只是**位移够不到**，不是目标选不中。**未改该函数。**
2. 原文「`ui/battle_stage.gd:159` `battle_pos_for()`」——实际在 **`ui/battle_stage.gd:237`**（行号漂移）。
3. 原文「任何方案都会让每回合 `replay_hash` 全变」——方案 C 实测**基线逐字节不变**（见上）。

### 方案 C 的代价与遗留

- **语义近似仍在**：斥候落点恒在本方 2×5 内，视觉上不越中线，回放器演不出「绕后」。真正的跨中线需要 A / B（契约变更级），**另议**。
- **T11 难度基线对本改动无覆盖力**：5 个基线 seed 的对局未触及新旧判据的差异路径（改动本身确已生效——G20-1 构造的场景在旧代码下必红）。若要提高覆盖，需在基线驱动里保证有斥候且触发 `blink_strike`。
- **行为后果（符合 D2 裁决，非缺陷）**：自身原格被 `occupied` 排除后，斥候每次施放都会重新落点，可能连续产生带 `blink: true` 的 `move` 事件。
