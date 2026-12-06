# T13b 玩家血量与淘汰

分支 `feat/t13b-player-hp`｜工作树 `D:/mydev/games/_wt/t13b-player-hp`｜估时 0.5–1d
前置：**T13d-A3 必须已合并 main**（A3 拥有 `tests/smoke.gd` 与 `ui/battle_stage.gd`）

## 背景与规格来源（重要）

**GDD v0.2 对「玩家血量」「淘汰」「名次」全部未定义**——已全库核实：GDD 的对局模型是「单局 10 回合」，没有跨回合的玩家生命值概念；`score_calculator` 里的「血量项」指的是**棋子**剩余血量，与本任务的「玩家血量」是两个不同概念。

唯一规格来源是主人 2026-12-03 的拍板：

- `docs/tasks/t13a-battle-stage.md:18`「玩家血量与淘汰｜**加血量，血尽本局结束**｜T13b（不在本任务）」
- `docs/tasks/README.md:66`「玩家血量与淘汰 = 加」
- `docs/archive/handoff/2026-12-03-试玩反馈与方向待议.md:39` 诊断「无玩家血量、无淘汰、无名次」

主人未定义初始血量、扣血口径、名次规则。以下口径由**主会话裁决**（主人 2026-12-04 夜间授权自主决策），实施时按此执行，不要另行发挥。

## 主会话裁决

| 号 | 裁决 |
|---|---|
| **R1** | 初始玩家血量 **100**。 |
| **R2** | **扣血口径**：仅在我方**未获胜**的回合扣血（`winner != 0`，含平局）。`loss = max(min_loss, round_num × loss_base_per_round + Σ 敌方存活棋子 (loss_per_enemy_alive + loss_per_enemy_star × star))`；Boss 回合整体 `× boss_multiplier`。赢回合扣 0。血量下限 clamp 到 0。 |
| **R3** | **不做名次 / 排位**——GDD 无规格，且需要对手池模拟才能定义名次。记为后续待议，不在 T13b。 |
| **R4** | 淘汰后**复用既有 `FINISHED` 状态 + `eliminated` 标记**，**不新增状态机状态**（避免改 `match_state_machine` 迁移表与 G5 的迁移序列断言）。若实施时判断必须新增 `ELIMINATED` 态，**停下来提请裁决**。 |
| **R5** | `match_finished` 载荷**只增不改**：`eliminated: bool` / `player_hp: int` / `rounds_played: int`。既有键 `total` / `rounds` / `seed` / `final_win` 语义与类型不动。 |
| **R6** | **不新增战斗事件 type**——玩家血量只在 `core/game_loop` 层做纯算术，不碰 `core/combat/`，G12-2 必须保持绿。 |
| **R7** | **`score_calculator.gd` 一字不动**——玩家血量不进得分公式，避免「棋子血量 / 玩家血量」双义。 |
| **R8** | `balance.json` **新增 `player_hp` 段**（写者归 T13b）；**不动 `combat` 段**（死数据，T11 口径）。 |
| **R9** | UI：HUD 加玩家血条（`ui/game.gd` + `ui/game.tscn`），结算页加玩家血量行与淘汰终局分支（`ui/settlement.gd` + `.tscn`）。**不得改 `ui/battle_stage.gd`**（T13d A3 所有权）。 |
| **R10** | 断言组编号 **G18**（G17 已被 T13d-A3 占用，G10 保留给 T11）。**默认数值下 5 个基线 seed 必须跑满 10 回合、未被淘汰**，从而 G1–G17 一字未改；淘汰路径在 G18 内用构造场景覆盖。 |
| **R11** | 数值标定归 **T11**。T13b 只交付「口径 + 配置面 + 断言」，不调难度。 |

## 规格

### T13b-1 `balance.json` 新增段

```json
"player_hp": {
  "initial": 100,
  "loss_base_per_round": 1,
  "loss_per_enemy_alive": 2,
  "loss_per_enemy_star": 1,
  "boss_multiplier": 1.5,
  "min_loss": 1
}
```

JSON **禁 `#` 注释**；需要说明就加 `_comment` 键（与既有风格一致）。

### T13b-2 `core/game_loop/match_controller.gd`

- 新增字段：`player_hp: int`、`last_hp_loss: int`、`eliminated: bool`。`start_match()` 里按 `balance.player_hp.initial` 重置。
- 扣血时机：在 `_settle(result)` 内（战斗结果已定）。扣血所需输入：敌方存活棋子（从 `result` 的终态 / `hp_remaining` 口径取，**与 `ScoreCalculator` 现有取法保持一致**）、其星级、`round_num`、`is_boss_round()`。
- 扣血后 `player_hp = max(0, player_hp − loss)`；`player_hp <= 0` → `eliminated = true`。
- `next_round()`：`eliminated` 或 `round_num >= total_rounds()` → 转 `FINISHED` 并发 `match_finished`（载荷按 R5）；**淘汰路径不发收入、不进下一回合、不发 `round_started`**。
- 可新增信号 `player_hp_changed(hp: int, loss: int, round: int)`（additive）。**既有信号名与签名一律不改**。
- 既有字段、既有方法签名、既有 payload 键一律不改。

### T13b-3 `core/game_loop/match_state_machine.gd`

按 R4 **不改**。

### T13b-4 UI

- `ui/game.gd` + `ui/game.tscn`：HUD 加玩家血量显示（与既有金币 / 回合标签同区；主题字号用 `LabelSettings`；占位阶段只用文字 / 色块，不引入新美术资源）。
- `ui/settlement.gd` + `ui/settlement.tscn`：回合结算页加「玩家血量」行（本回合扣血 + 剩余）；终局页区分「通关」与「淘汰出局」两种文案。
- 不改 `ui/battle_stage.gd`。

### T13b-5 断言（G18）

`tests/smoke.gd` 末尾新增 G18 组（G1–G17 的文案与计数一字不改）。`MatchController` 支持 `simulator` 属性注入同签名 stub，G18 的扣血用例优先用 stub 构造确定结果，不要靠真实战斗凑数。

- **G18-1** `balance.player_hp` 段存在且 6 个字段齐全。
- **G18-2** 初始血量 = 100；赢回合扣 0；输回合扣血公式**逐项**验证（基础项 / 每个敌方存活棋子 / 星级项 / `min_loss` 兜底）。
- **G18-3** Boss 回合 `boss_multiplier` 生效。
- **G18-4** 血量扣到 0 → `eliminated == true`、状态转 `FINISHED`、`match_finished` 带 `eliminated` / `player_hp` / `rounds_played`、`rounds_played < 10`、之后不再发 `round_started`。
- **G18-5** 血量下限 clamp 0，不出现负数。
- **G18-6** 默认数值下 **5 个基线 seed 全部跑满 10 回合且未被淘汰**。**若不成立，停下来提请裁决**——不得自行改 `player_hp` 数值，也不得改 G4 / G5。
- **G18-7** 确定性：同 seed 两次对局的 `player_hp` 序列一致。
- **G18-8** G12-2 仍绿；未知事件 type 计数为 0。

### T13b-6 明确不做

- 不做名次 / 排位（R3）。
- 不改 `core/combat/` 任何文件（R6）。
- 不改 `score_calculator.gd`（R7）。
- 不改 `ui/battle_stage.gd`、`characters/*.json`、`synergies.json`、`export_presets.cfg`。
- 不做难度调参（R11）。
- 不改 G1–G17 任何断言（除非 G18-6 判定失败且经主会话裁决）。

### T13b-7 文件所有权

| 文件 | 写者 |
|---|---|
| `core/game_loop/match_controller.gd` | T13b |
| `core/data/balance.json`（**仅**新增 `player_hp` 段） | T13b |
| `ui/game.gd` / `ui/game.tscn` | T13b |
| `ui/settlement.gd` / `ui/settlement.tscn` | T13b |
| `tests/smoke.gd`（**仅**末尾新增 G18） | T13b |
| 其余一切文件 | 禁写 |

### T13b-8 验收

- 无头 smoke：通过数 = 398 + G18 条，**失败 0 / 跳过 0**，exit 0；G1–G17 计数与文案一字未改。
- `--baseline`（`tests/smoke.tscn -- --baseline`）5 个 seed 的胜率 / 总分 / 逐回合 `replay_hash` 与改动前**逐位相同**（前提：G18-6 成立）。
- `git diff --check <base>..HEAD` exit 0；GDScript 文件以换行结尾、末尾无多余空行、无 CRLF。
- 浏览器目视验证（推荐）：HUD 能看到玩家血量、输回合后下降、结算页有扣血行。截图放工作树外或 `export/screenshots/`（已 gitignore），**不要提交进仓库**；起的服务收尾时按端口 / PID 精确杀。

## 遗留 / 待议（不在 T13b）

- **名次 / 排位**：GDD 未定义，需对手池或历史快照排名模型。
- **玩家血量数值标定**：归 T11（初始 100 与扣血系数是主会话给的口径，不是调优结果）。
- **战中血条回显**：本任务不做战斗内 HUD 血条（会需要新事件 type，撞 G12-2）。

---

## T13b 合并记录（2026-12-04）

- **T13b 已合并 main**：`b606061`（`--no-ff`），来自分支 `feat/t13b-player-hp`（本地提交 `cf3af1d` / `3f004ba` / `ed086f7`）。
- 范围（7 个文件，全部在所有权内，主会话独立复核 `git diff --stat`）：`core/data/balance.json`（+9，**仅**新增 `player_hp` 段）、`core/game_loop/match_controller.gd`（+69）、`tests/smoke.gd`（+275）、`ui/game.gd`（+89）、`ui/game.tscn`（+12）、`ui/settlement.gd`（+19）、`ui/settlement.tscn`（+12）。
- **禁写文件零改动**：`core/combat/`、`score_calculator.gd`、`match_state_machine.gd`、`ui/battle_stage.gd`、`characters/*.json`、`synergies.json`、`export_presets.cfg` 的 diff 均为空。
- `tests/smoke.gd` 既有行**仅 `ALL_GROUPS` 一行被改**（登记 G18），其余全是新增；G1–G17 的文案与计数一字未改。
- 合并后主工作树复验：**通过 480 / 失败 0 / 跳过 0**、exit 0（431 基线 + G18 49 条）；`ui/game.tscn -- --t5-smoke` 全绿（含新增的淘汰终局文案 3 条定向断言）。
- **基线逐位不变**：合并前（`main_after_baseline.log`）/ 工作树 / 合并后三次 `--baseline` 互相 `diff` 无差异——玩家血量是纯 game_loop 算术，不进战斗模拟。
- `git diff --check 8744865..HEAD` exit 0；提交 blob 纯 LF、以单个换行结尾、无末尾空行。

### 实测：5 个基线 seed 的玩家血量（G18-6 判定依据）

| seed | 逐回合扣血 | 剩余血量 | 淘汰 |
|---|---|---|---|
| 20261202 | 7,0,0,0,0,0,19,0,0,45 | 29 | 否 |
| 20261203 | 0,0,0,0,0,0,0,0,15,45 | 40 | 否 |
| 20261204 | 0,0,0,0,0,0,0,17,18,45 | **20** | 否 |
| 20261205 | 0,0,0,0,0,0,0,0,0,45 | 55 | 否 |
| 20261206 | 0,0,0,0,0,0,0,0,0,45 | 55 | 否 |

**G18-6 成立**：5 个 seed 全部跑满 10 回合、未被淘汰（最紧 seed 余 20 血）。worker 在**改码前**用工作树外只读探针预估（复现了全部 50 个 replay_hash），改码后实测与预估完全一致。

**Boss 回合扣血 45 是当前最大单次扣血**（R10 敌方 5 只全 2★：`max(1, 10 + 5×(2+2)) = 30`，`× 1.5 = 45`）。这意味着「Boss 必败」的现状下，每局固定掉 45 血——**数值标定归 T11**（任务书 R11）。

### 主会话裁定的 worker 提请

- **`--t5-smoke` 原自检夹具会被新机制淘汰**：原夹具「只买 3 只 / 只上架 3 只」的弱策略在 seed 20261202 下第 8 回合血尽淘汰，导致自检里 `round_started ×10` 等断言失败。这是**机制正常生效**，不是实现 bug。**接受** worker 的处理：夹具改为「买满板凳位、上架到棋盘人数上限」（与 `tests/smoke.gd` 的基准驱动同强度，seed 20261202 随即 7/10 胜、余 29 血、与基线 hash 一致），并**额外补了结算页淘汰终局文案的 3 条定向断言**（标题「淘汰出局」/ 文案「血尽退场」/ 玩家血量行）。覆盖是**加强**而非削弱。

### 实施时自定的细节（已接受）

- `min_loss` 在乘 `boss_multiplier` **之前**生效（与 R2 文本顺序一致）；乘区用 `int(roundf(x))` 四舍五入。
- 存活敌方取**战斗终态表 `result.units` 的 `side==1` 且 `is_alive`** 行，星级按序取 `enemy_board.all_units()`；终态表缺失（占位战斗路径）按「无存活敌方」处理。**未新增任何战斗事件字段。**
- `player_hp_changed(hp, loss, round)` **每回合结算都发**（赢回合 `loss=0`），便于 UI 统一刷新；既有 6 个信号未动。
- `rounds_played = round_scores.size()`（已结算回合数）：通关 10、淘汰为淘汰回合数。
- HUD 血条三档配色：>50% 绿 / >20% 黄 / ≤20% 红；HUD 标签复用 `LS_hud`，结算页新增 `LS_hp`。
- G18-6 只断言「跑满 10 回合 + 未淘汰 + 剩余 > 0」，**不锁死具体血量**（T11 标定会改数值），实际余血以 `[INFO]` 打印留档。
