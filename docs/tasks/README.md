# MVP 拆分任务总纲（其他模型实施 · 主会话审核合并）

> 建：2026-12-02｜引擎锁定 **Godot 4.5.1.stable**（`D:\mydev\games\Godot_v4.5.1-stable_win64.exe`；4.7 仅预览不可导出）。
> 设计基线：`docs/archive/羊羊自走棋_GDD_v0.2.md`（冻结）；活决策：`assets/style_anchor/anchor_decision.md`、`assets/ASSET_INVENTORY.md`。
> 分工：编码模型开分支实施下列任务；**主会话（Claude）执行 PR 审核与合并**，合并前跑无头 smoke。

## MVP 定义（本轮交付范围）

网页可玩闭环：真实确定性战斗模拟 + 商店/经济/升星 + 羁绊/五行 + 10 回合状态机 + 结算分数 + 本地存档 + 图鉴。
**不含**：抖音真机 spike（M0.5，注册延期门）、正式美术资产（占位继续，锚暂定）、音频、排行榜服务端。

## 工作流

1. 分支命名 `feat/t<N>-<slug>`（如 `feat/t1-combat-sim`），从 `main` 切出。
2. 只改本任务**所有权文件**（下表）；越界文件一律不动，需要跨任务改动时在 PR 描述提请求，由主会话协调。
3. 完成后开 PR → main；PR 描述含：改动摘要、smoke 输出、契约符合性自查。
4. 主会话审核：范围合规 → 无头 smoke → 确定性/数值抽查 → 合并。冲突由主会话裁决。
5. 单写者纪律：`balance.json` 唯一写者 T2；`project.godot` 唯一写者 T6；`characters/*.json` 的 stats/技能字段**冻结**（设计基线），assets/art_direction 字段唯一写者 T7。
   > **2026-12-05 T30 校正**：本条是**第一波**口径，**已被第二波覆盖** —— `project.godot` 现归 **T9**（第二波唯一写者），`balance.json`/`synergies.json` 为 **T10→T11 顺序**，`tests/smoke.gd` 扩展同为 **T10→T11 顺序**，`characters` 的 `assets.fx/audio/icons` 字段归 **T12**。跨波次冲突时**以最新一波为准**。完整现行口径见第四波段与 `docs/archive/handoff/2026-12-05-任务认领与并行分工.md` §11。

## 文件所有权表

| 任务 | 所有权文件 | 禁止触碰 |
|---|---|---|
| T1 战斗模拟 | core/combat/*.gd | ui/、core/game_loop/、balance.json 写 |
| T1b 战斗效果接入（T1 后续，D6） | core/combat/*.gd | balance.json/synergies.json 写、ui/、game_loop/、entities/ |
| T2 回合与经济 | core/game_loop/*.gd、core/entities/{unit_instance,board_model,bench_model}.gd、core/data/balance.json | core/combat/、synergies.json |
| T3 羁绊五行 | core/entities/synergy_resolver.gd、core/data/synergies.json | balance.json 写（element_matrix 只读） |
| T4 平台与导出 | platform/platform_interface.gd、platform/platform_manager.gd、platform/web/*、export_presets.cfg（新建）、export/README.md | platform/douyin/ 实现内容（签名对齐豁免见下方裁决注记）、project.godot |
| T5 战斗 UI | ui/game.{gd,tscn}、ui/shop_card.{gd,tscn}、ui/settlement.{gd,tscn} | core/ 全部、main_menu/codex |
| T6 元 UI 与存档 | ui/main_menu.{gd,tscn}、ui/codex.{gd,tscn}、core/save/save_manager.gd（新建）、project.godot | ui/game 等 T5 文件 |
| T7 资产解析 | core/assets/asset_resolver.gd（新建）、assets/sprites/common/*、characters/*.json 的 assets/art_direction 字段 | characters stats/技能字段、ui/ |
| T8 测试Harness | tests/*（新建）、tools/smoke_runner.*（新建） | 生产代码（只读调用） |

> **2026-12-02 合并裁决注记**（详见 `docs/archive/review/2026-12-02-裁决与合并记录.md`）：
> ① T4 所有权表补 `platform_manager.gd`（原表遗漏，T4 任务书本就含选型）；② `ui/settlement.gd` 调用点签名对齐豁免（B1-1，契约优先），**T5 保持新调用形态** `submit_score({"score":…,"level":…}, replay)`；③ `platform/douyin/` 仅签名对齐豁免，实现内容仍禁改（注册门未过）；④ **T1–T8 + T1b 全部合并 main，MVP 核心逻辑收口**（2026-12-02，收口记录 docs/archive/review/2026-12-02-T8审核与MVP核心收口.md）；D2 收紧/D6 补全/D7 契约已执行；**统一验收入口 `tests/smoke.tscn`**（111 断言 G1–G8，T8 已收编 review_smoke）；balance pass 清单见 T1b 审核记录 §4。

## 信号/接口契约（并行编译依据，改动需主会话批准）

- `MatchController`：`round_started(round:int)`、`shop_refreshed(cards:Array)`、`battle_started(snapshot:Dictionary)`、`battle_finished(result:Dictionary)`、`match_finished(score:Dictionary)`
- `CombatSimulator.simulate(snapshot:Dictionary, seed:int) -> Dictionary`：`{winner:int, hp_remaining:Array, log:Array, replay_hash:String}`；同 snapshot+seed 必同 hash。
- **snapshot 单位形状（D7，2026-12-02）**：扁平键为唯一规范形态（生产方 T2 `UnitInstance.to_snapshot`）：`id/name/side/star/cell/hp/max_hp/atk/armor/magic_resist/atk_interval/range/skill_mult/skill_active/skill_passive/tags/camp/element`；战斗层保留嵌套 `stats` 防御兼容。snapshot 顶层另含 `synergies[]`（含 active_effects）、`element_mods`、`camp_elements`（T1b 战斗效果接入用）。
- `SynergyResolver.resolve(units:Array) -> Dictionary`：`{active:Array, element_mods:Dictionary}`。**D2 已收紧（2026-12-02，T5 合并后主会话执行）**：BoardModel 兼容分派与 deprecated 信号（`round_advanced/gold_changed/score_settled`）已移除，调用方一律传 `all_units()` 数组。
- `PlatformInterface`：`login()`、`submit_score(score:Dictionary, replay:Dictionary)`、`fetch_leaderboard()`、`save_local(key,value)`、`load_local(key)`；core 层禁引用任何平台 SDK。
- `AssetResolver.resolve(asset_id:String) -> Texture2D`（T7）：查清单编号→路径；缺失回退 `COM-SPR-001` 占位 + 阵营 tint。T5/T6 只经此 API 取图。

## 第二波任务（MVP 核心收口后，2026-12-02 拆分）

> 任务书：`docs/archive/tasks/t9-export-verify.md` / `docs/archive/tasks/t10-combat-mechanics.md` / `t11-balance-tuning.md` / `docs/archive/tasks/t12-asset-intake.md`。工作流与第一波完全一致（Orca 工作树 → feat 分支 → PR → 主会话审核合并）。

| 任务 | 所有权文件 | 禁止触碰 |
|---|---|---|
| T9 出包链路 | export_presets.cfg、project.godot（本波唯一写者）、assets/fonts/*、export/README.md、tools/export_verify.* | core/、ui/、数据表 |
| T10 战斗机制补全 | core/combat/*.gd、balance.json + synergies.json（数值第一写者）、tests/smoke.gd（增 G9） | ui/、game_loop/、characters stats/技能 |
| T11 数值调参 | balance.json + synergies.json（接 T10）、opponent_builder.gd、core/combat/*.gd（仅 stat 语义读取）、tests/smoke.gd（增 G10） | ui/、characters stats/技能、game_loop 其余 |
| T12 资产入库工具 | tools/asset_intake.*、characters assets.fx/audio/icons 字段、ASSET_INVENTORY.md 状态列 | stats/技能/art_direction、core/、ui/、project.godot |

**顺序**：T9 ∥ T10 ∥ T12 可立即并行开工（所有权不相交）；**T11 必须等 T10 合并**（数值写者顺序交接 + 机制影响难度）。

**单写者（第二波）**：`project.godot`=T9；`balance.json/synergies.json`=T10→T11 顺序；`characters assets 字段`=T12；`tests/smoke.gd 扩展`=T10→T11 顺序。数值改动一律「提案表→主会话裁决」模式。

**留在主会话/主人的事（不进工作树）**：风格锚终定（主人）→ mmx 正式资产生产（主会话，配额护栏需主人上调）→ QC → intake 落盘；抖音注册 + M0.5 真机 spike（注册门过后另拆）；GDD 归档升级措辞同步。

> **新会话先读**（2026-12-06 T53 更新，**按此顺序**）：
> 1. **`docs/tasks/任务看板.md`** —— **勾选式任务清单（71 项，A 档串行主线 51 + B 档并行线 20）**。做完一项把 `[ ]` 改 `[x]` 并补结论。**这是干活的入口。**
> 2. `docs/review/2026-12-06-主人裁决记录-阶段3-4-战斗语义-画风.md` —— **35 项裁决 / 8 轮**，看板每一项的依据都在这里。
> 3. `docs/handoff/2026-12-05-未做项总清单.md` —— 权威待办全景（骨架三阶段 / 玩法遗留 / 资产 / 平台线 / 技术债 / 工作树）。
> 4. `docs/archive/review/2026-12-05-阶段4提案-八人淘汰赛与打野.md` / `docs/archive/review/2026-12-05-阶段3提案-棋盘4x7.md` —— 两条主线的技术细节与取证。
>
> ⚠️ `docs/archive/handoff/2026-12-04-夜间自主推进交接.md` 与 `docs/archive/handoff/2026-12-04-高清美术合并收口交接.md` **已过期**（记录的是 `c428f05`/`b7b0110` 时代，smoke 692）。**不要按它们排期。**
> ⚠️ `docs/archive/handoff/2026-12-05-任务认领与并行分工.md` §11 的任务单（T29/T43 派发）**已全部完成**，不再是现行任务来源 —— 现行任务看 `任务看板.md`。

## 第三波任务（T13 方向裁决后，2026-12-03 拆分）

> 触发：主人 2026-12-03 首次试玩反馈「本来要做自走棋的，现在看起来像卡牌对战」。定性为**品类呈现问题**，方向裁决见 `docs/archive/handoff/2026-12-03-试玩反馈与方向待议.md`。
> 主人拍板：表现层最终形态 = 全套动画特效（分阶段）；玩家血量与淘汰 = 加；对手 = 会成长的脚本队；推进顺序 = **先跑骨架、换皮后置**。

| 任务 | 任务书 | 所有权 | 状态 |
|---|---|---|---|
| T13a 战斗可见化（骨架） | `t13a-battle-stage.md` | core/combat/*.gd、core/entities/synergy_resolver.gd、core/game_loop/{match_controller,opponent_builder}.gd、balance.json（**仅**新增 combat_mechanics.move）、ui/game.{gd,tscn} + ui/battle_stage.*（新建）、tests/smoke.gd（增 G11 / G12 / G13） | **A1 / A2 / A1b 已合并 main**（PR #13 / #14 / #15）；A1b 任务书 `docs/archive/tasks/t13a-a1b-instance-index.md` |
| T13d 技能与被动实装 | `t13d-skill-passives.md` | core/combat/*.gd、tests/smoke.gd（增 G14 / G15 / G16）、ui/battle_stage.gd（A3，增 G17） | **A1 主动已合并**（`383bd65`，PR #16）、**A2 被动已合并**（`dd10bf5`，PR #17）、**A2b 修两个 0 收益被动已合并**（`56aad92`，PR #18 MERGED）、**A3 回放器演出已合并**（`d170fbd`，G17 33 条，**431 断言全绿**，基线逐位不变）。**T13d 全部收口。** |
| T13b 血量与淘汰 | `docs/archive/tasks/t13b-player-hp-elimination.md` | match_controller.gd、balance.json（**仅**新增 `player_hp` 段）、ui/game.{gd,tscn}、ui/settlement.{gd,tscn}、tests/smoke.gd（增 G18） | **已合并**（`b606061`，G18 49 条，**480 断言全绿**，基线逐位不变）；5 个基线 seed 余血 29/40/20/55/55，无淘汰。名次未做（规格未定义）。数值标定归 T11 |
| T13c 对手成长 | `docs/archive/tasks/t13c-opponent-growth.md` | T13c-1：opponent_builder.gd、match_controller.gd（对手生成）、balance.json（**仅**新增 `opponent` 段）、tests/smoke.gd（增 G19） | **T13c-1 已合并**（`7dda987`，G19 22 条，**502 断言全绿**，基线逐位不变；`balance.opponent` 段交付星级权重 / 费用档 / 属性乘数 / Boss 覆盖配置面）；**T13c-2 已合并**（`64d8540`，[PR #23](https://github.com/wjt0321/yangyang-autochess/pull/23)，**方案 C**：只改 `_blink_landing` 落点判据 → 本方棋盘内战场曼哈顿距目标最近的空格；G20 32 条，**555 断言全绿**，5 seed 基线逐字节不变，零新增事件 type / 字段名；A / B 未采纳） |
| T11 难度标定（夜间自主版） | `t11-balance-tuning.md` | balance.json（**仅** `opponent` 数值）、tests/smoke.gd（增 G10） | **已合并**（`d46f723`，**523 断言全绿**）：基线 5 seed 胜率 6/8/7/8/7、Boss 胜场 4/5、无淘汰；**现行基线以此为准** |
| T14 动画特效换皮 | `t14-asset-production.md`（**已写**，2026-12-04） | 待定（预计 ui/、assets/） | 任务书已写；**A4 批量出图线已部分落地**（`7f25e4a` 鬼金羊 A4 重出图等，10 张 256×256 HD 角色图已入库）。**换皮本体未开工** —— 依赖风格锚终定（已拍板 A 赛璐璐）+ mmx 配额 |

**顺序**：T13a（三个 PR：**A1 core 契约与逻辑 → A2 表现层 → A1b 事件补实例序号**，已全部合并）→ **T13d（三个 PR：A1 主动技能 → A2 被动 → A3 回放器演出）** → T13b → T13c → T14。T13b / T13c 的任务书等 T13d 合并后再写（技能实装会再改一次基线，数值要等契约稳定）。

**T11 夜间自主版已合并**（`d46f723`，G10 21 条，**523 断言全绿**）：难度曲线标定 P1 0.95 / P4 1.45 / P5 1.5 / Boss 2★ hp 0.40 atk 0.50 → 基线 5 seed 胜率 **6/8/7/8/7**、Boss 胜场 **4/5**、无淘汰。**现行确定性基线以 `t11-balance-tuning.md` 的 T11 合并记录为准**，t13d / t13b 文档中的基线表已转为历史记录。**T11 剩余 4 项语义/契约级改动**（aura 累加口径 / `jump_to_backline` 改跳敌方后排 / charge 冲撞伤害 / stat `mode` 字段）+ 牧土阈值 + 分数量级 **留待主人裁决**。**G10 断言编号**已由 T11 夜间版使用（T13a 用 G11 / G12 / G13）。

**T12** 与 T13a 所有权不相交，可并行。

**留在主会话 / 主人的事**：风格锚终定（主人）→ mmx 配额护栏上调（主人，现 25/25 已用尽）→ 正式资产生产（主会话）→ T14 换皮；抖音注册 + M0.5 真机 spike；GDD §6A / §8.1 已按本次裁决同步（2026-12-03）。

## 第四波任务（文档收口与并行分工，2026-12-05）

> **本段为 T30 补录**。此前所有权表停在 T13 系列 + T14 占位，**T26–T29 四个已合并任务完全无条目** —— 即 2026-12-05 的作业是在「没有登记的制度」下进行的。补录目的是让表重新可信，不是追认。
> **现行任务单与认领登记表**：`docs/archive/handoff/2026-12-05-任务认领与并行分工.md` §11（A 档零裁决可并行 / B 档待裁决 / C 档外部阻塞）。**认领前先填登记表**。
> **现行基线**：`main` = `a674834`（**2026-12-06 对局可用性七条诉求改造合并后更新**）；smoke **954 / 0 / 0**`=== T8 SMOKE ALL GREEN ===`；UI 自检 **ALL GREEN**；5 seed 基线 **4887 / 9346 / 9904 / 10337 / 8670**（全部跑满 10 回合）。**断言组已占用到 G30（`tests/smoke.gd` 的 `ALL_GROUPS` 实测），新组从 G31 起跳。**
> **⚠️ A5（棋盘 2×5 → 4×7 + 难度重标）已作废此前所有基线数字**：50 个 `replay_hash` 全部变化。
> 历史基线留档：A5 收口时（`1ca932c`）smoke **917 / 0 / 0**、5 seed `4887 / 9540 / 9763 / 9395 / 8670`、断言组占用到 G29；
> `a63bbdd` 时代 smoke **752 / 0 / 0**、5 seed `8920 / 10221 / 10907 / 10919 / 9043`、断言组占用到 G25。
> **⚠️ hash 会变**：本段 hash 只在下次合并前有效。**任何 agent 开工前请自己跑 `git rev-parse --short main` 核对**，别拿文档里的 hash 当基线判据。

| 任务 | 所有权 | 状态 |
|---|---|---|
| T26 文档收口 | `assets/ASSET_INVENTORY.md`、`docs/handoff/2026-12-05-未做项总清单.md`、`docs/archive/review/2026-12-05-GDD-C01画风修订记录.md`（新建） | **已合并**（PR #35，`e61dfc1`）。A9 列 10 只 ⬜→🟡；**证伪「A9 机制已通」**；5.4 推送状态证伪；E 盘工作树 14→12 |
| T27 阶段 3/4 提案 | `docs/archive/review/2026-12-05-阶段3提案-棋盘4x7.md`、`docs/archive/review/2026-12-05-阶段4提案-八人淘汰赛与打野.md`（均新建） | **已合并**（PR #36，`9a925f9`）。552 增 0 删，零代码改动 |
| T28 A9 收集链路修复 | `core/game_loop/match_controller.gd`、`core/save/save_manager.gd`、`tests/smoke.gd`（增 G25） | **已合并**（PR #37，`6af8de4`）。`match_finished` 载荷**只增不改**加 `characters` 键 + `_final_roster_entries()`；修 `_extract_character_entries` 写死 `score=0` 使回退失效 → 角色 `best_score` 恒 0；G25 21 条。**基线逐位不变** |
| T29 文档维护与任务单派发 | `docs/archive/handoff/2026-12-05-任务认领与并行分工.md`（**首次入库**）、`docs/handoff/2026-12-05-未做项总清单.md`、`assets/ASSET_INVENTORY.md`、两份阶段提案 | **已合并**（PR #38，`e505502`）。A9 🟡→✅ + 置 ✅ 规则补 A9 例外；清单 §7 顺序改写；两份提案「G25 起跳」→G26 |
| T30 补所有权表（本任务） | `docs/tasks/README.md` | **已合并**（PR #39，`76cd49e`）。补 T26–T29 条目 + 修 T14 状态 + 标 `card_pool.gd` 待裁决 + 跨波次冲突校正 + 「新会话先读」指针更新。**2026-12-05 T43 修正**：本行原写「进行中」已过期 |
| T40 利息/概率上 UI（任务单 T30） | `ui/game.gd`（必要时 `ui/game.tscn`） | **已合并**（PR #41，`fa97832`）。走 `ShopTitle` 单行 Label，文案 `商店 · 利息 +2 · 概率 45/40/15`；`vbox_min` 高度 **1253.0 零增长**；UI smoke 全绿。**注意分支名 `feat/t40-*` 对应任务单 T30，编号双轨已撞号**。⚠️ **2026-12-06 A5 抬视口到 1080×1920 后，`vbox_min=1253.0` 这个数字已失效**（C2 路线），引用时注意 |
| T42 登记表与 UI 硬约束 | `docs/archive/handoff/2026-12-05-任务认领与并行分工.md` | **已合并**（PR #42，`41d1e92`）。登记表 T30 标已完成 + 补 UI 增强硬约束（27px 余量） |
| T43 重新分工 + 注释/文档修正 | `docs/handoff/**`、`docs/tasks/README.md`、`assets/ASSET_INVENTORY.md`、`ui/game.gd`（**仅注释**）、`ui/shop_card.gd`（**仅注释**） | **已合并**（PR #43，`580794b`）。① §12/§13 重新分工（派 T44 / T46 给并行 agent）；② 修 `ui/game.gd:361/373` 与 `ui/shop_card.gd:2` 过时尺寸注释（3 处，UI smoke 实测全绿、`vbox_min=1253.0` 零增长）；③ 修 6 个伪问题 + 大面积行号/基线漂移。**2026-12-05 T50 修正**：本行原写「本轮」已过期 |
| T44 `tools/` 状态字符 + 导入守卫 + 依赖声明 | `tools/asset_intake.py`、`tools/asset_intake_hd.py`、`tools/requirements.txt`（**新建**） | **已合并**（PR #44，`8cd99d8`）。① `STATUS_WIP` 由 ⚡（U+26A1，图例里没有）改 🟡（`\U0001f7e1`）+ 加 `STATUS_LEGEND` 与两条 assert；② `asset_intake_hd.py` 的 numpy/PIL 裸导入补 `try/except` + 可读 stderr；③ **新建 `tools/requirements.txt`**（仓库此前零依赖声明）。**实测**：两个工具报错首行即为可读提示；零 `core/`/`tests/` 触碰 |
| T46 纯只读取证 R1 + R2 | **零写入**（结论只在 PR 描述里） | **已合并**（PR #46，`c7bc709`，**空提交、零文件改动**）。R1 死配置扫描（命中 `balance.combat` 12 键全零消费等）；R2 两份提案 316 条行号引用逐条复核。**⚠️ 其 row-major 行号结论是错的**（把「基准值本身就错」当漂移处理），已由 T49 纠正 |
| T48 R3/R4/R5 取证结论落盘 | `docs/handoff/**`、`docs/archive/review/2026-12-05-阶段4提案-八人淘汰赛与打野.md` | **已合并**（PR #45，`3fa67ab`，叠在 #43 之上）。**R4 复跑证实「玩家分排 66%→74%」原文数字一字不差**（现行 5 seed，row-major 侧总分与基线逐位一致 → 探针等价）；R3 Boss 口径今日等价但属「配置巧合」；R5 双驱动护栏比文档描述更稳。纯文档 |
| T49 T46 结论落盘 + 提案行号全量修订 | `docs/handoff/**`、`docs/review/**`（两份提案） | **已合并**（PR #47，`64da71a`）。**纠正 T46 的 row-major 错误结论**（真实值 `666/1619/4123/4728/6073/6295` 共 6 处）；R1 死配置清单落盘为未做项 §5.5 + §5.5.1；两份提案 **121 条引用中 19 条漂移已全修**（回基准提交 `05ed771` 实读内容指纹定位，非偏移换算），独立验收 21 OK / 0 BAD。纯文档 |
| T50 文档收口 | `docs/handoff/**`、`docs/tasks/README.md`、`assets/ASSET_INVENTORY.md` | **已合并**（PR #48，`5dcd6f9`）。基线/条目补录 + 三张登记表状态归位。纯文档 |
| **T51 主人裁决记录** | `docs/review/2026-12-06-主人裁决记录-阶段3-4-战斗语义-画风.md`（**新建**）、`docs/tasks/README.md` | **已合并**（PR #49，`e3822fa`）。分 **8 轮**采集主人裁决 **35 项**：阶段 4 全 11 项 / 阶段 3 全 10 项 / 战斗语义 9 项（含**补登记 T10 §5 漏跟进的 ②③⑥⑦⑧⑨ 六项**）/ 画风美术 7 项 / 技术债 2 项 / 补充轮 4 项。**关键裁决**：先阶段 4 后阶段 3；授权重出基线并废弃 `G19-2`；拆 4a/4b/4c 三 PR；`card_pool.gd` 归 T2 线；战斗语义 9 项中 **7 项保持 T10 现状（零代码改动）**、仅 ④冲撞伤害 ⑤跳敌方后排 两项要改且动基线（并入 4a）。**取证发现全阵营角色数不足**（白虎 2 档、青龙/朱雀/玄武 4 档、牧土 3 档全部不可达）。纯文档，**零 `core/` / `tests/` 触碰，基线未动** |
| **T52 任务看板** | `docs/tasks/任务看板.md`（**新建**）、`docs/tasks/README.md` | **已完成（2026-12-06）**。把 35 项裁决拆成 **71 个可勾选小任务**（A 档串行主线 51 + B 档并行线 20），做完一项改 `[ ]` → `[x]` 并补结论。含 C 档「明确不做」与 D 档「挂账」。**直接推 main，不走 PR**（主人 2026-12-06 指定）。**当前进度 71 / 71 全勾**（B4-4「清理已合并工作树」已于 2026-12-06 主人确认后执行） |
| **T53 对局可用性七条诉求改造** | `core/game_loop/{match_controller,shop_model}.gd`、`ui/{game,battle_stage,shop_card}.{gd,tscn}`、`ui/{help_panel,game_menu}.gd`（**新建**）、`tests/smoke.gd`（增 G30） | **已合并 main**（`a674834`）。七条诉求：①说明面板（玩法/数字释义/羁绊全表/角色一览）②满星角色不进卡池 ③战斗 HUD 分带不压战场 ④独立醒目「开始战斗」大按钮 ⑤购买失败原因照实显示 + 商店卡「已有 N」角标 ⑥棋盘换位 / 棋盘↔板凳互换 ⑦对局内菜单。**G30 断言组 37 条**，smoke **954 / 0 / 0**，基线 `4887 / 9346 / 9904 / 10337 / 8670` |

### 所有权空白（必须裁决，不能留空）

> **2026-12-06 T51 更新**：`card_pool.gd` 归属**已裁决** —— 归 `match_controller` 写者（T2 线）。见 `docs/review/2026-12-06-主人裁决记录-阶段3-4-战斗语义-画风.md` §1 G4。下方原「所有权表未列」状态已失效，保留原文供追溯。

| 文件 | 现状 | 为什么必须定 |
|---|---|---|
| `core/entities/card_pool.gd` | ~~**所有权表未列**（T1–T30 全表零条目）~~ → **✅ 已裁决归 T2 线**（2026-12-06 T51） | 阶段 1 经济层新建（`8b0dc9f`）。`balance.json` 的 `card_pool` 段 `_comment` 已预告「阶段 4 接 8 人局时同一池对象被 8 个玩家共用」→ **阶段 4 实施必然要改它** |
| `core/game_loop/match_state_machine.gd` | 表内归 T2（`core/game_loop/*.gd` 通配），但阶段 4 要**扩状态**（新增 `PAIRING`） | 通配归属够用；**扩 `PAIRING` 已于 2026-12-06 T51 裁决批准**（裁决 S4-9），属契约变更，`G5` 迁移序列断言必红需重写 |

> **契约变更注记（T28 实证）**：`match_finished` 载荷已因 T28 多出 `characters` 键。阶段 4 提案写作时未含此键 —— **提案与代码已出现偏差，实施前须以代码为准重新核对载荷键集合**。

## 编码硬约定（历史踩坑）

- GDScript 文件**必须以换行结尾**（EOF 单行 lambda 无换行会 Parse Error）。
- 主题字号用 `LabelSettings`，不用 `theme_override_font_sizes`。
- JSON 配置禁 `#` 注释（loader 仅容忍行首 #）；新增字段同步 loader/registry。
- 无头验证不要用 `--check-only --script`（autoload 标识符不可解析）；用临时场景 Node `_ready` 跑断言后删临时文件，或 T8 harness。
- 数值只动 JSON；确定性模拟用 seeded `RandomNumberGenerator`，遍历顺序固定（数组序，禁 Dictionary 迭代序依赖）。

## 无头 smoke 基线命令

```
D:\mydev\games\Godot_v4.5.1-stable_win64.exe --headless --path D:\mydev\games\羊羊自走棋 tests/smoke.tscn
```
（T8 交付后统一入口；此前各任务自建临时场景验证并在 PR 附输出。）

**首次运行（或刚拉了带新 `class_name` / 新资产的提交）前必须先重新导入**：

```
D://mydev//games//Godot_v4.5.1-stable_win64_console.exe --headless --path D://mydev//games//羊羊自走棋 --import
```

`.godot/` 不入库 → 类缓存与导入产物都是本地的。漏了这步会看到
`Parse Error: Could not find type "XxxPool" in the current scope` + 成片失败（几十条、含「收集到真实战斗（0 场）」），
**这是环境问题，不是代码缺陷**，导入后重跑即全绿。

## 任务索引与估时

| 任务 | 文件 | 估时 | 依赖 |
|---|---|---|---|
| T1 | docs/archive/tasks/t1-combat-sim.md | 1–2d | 无（契约先行） |
| T2 | docs/archive/tasks/t2-loop-economy.md | 1–2d | 无 |
| T3 | docs/archive/tasks/t3-synergy-elements.md | 0.5–1d | 无 |
| T4 | docs/archive/tasks/t4-platform-web-export.md | 0.5d | 无 |
| T5 | docs/archive/tasks/t5-ui-battle.md | 1–2d | T1/T2/T3 契约（可 stub 并行） |
| T6 | docs/archive/tasks/t6-ui-meta-save.md | 1d | 无 |
| T7 | docs/archive/tasks/t7-asset-resolver.md | 0.5–1d | 清单编号（已建） |
| T8 | docs/archive/tasks/t8-test-harness.md | 1d | T1–T3 落地后跑全量 |

并行组：{T1,T2,T3,T4,T6,T7} 首轮全并行；T5 契约 stub 并行、集成待 T1–T3；T8 收尾全量。

> **2026-12-05 T30 补注**：本索引表只列第一波 T1–T8（当时唯一有任务书的八个）。**T9–T30 的任务书与状态见上方第二 / 三 / 四波段**，不要以为 T9 之后无任务。**2026-12-06 归档后**：已完成的任务书已移入 `docs/archive/tasks/`；**仍在 `docs/tasks/` 的只有 4 份** —— `t11-balance-tuning.md`（剩 4 项待裁决）、`t13a-battle-stage.md`（2 项遗留）、`t13d-skill-passives.md`（2 项未做）、`t14-asset-production.md`（进行中）。**T26–T30 无独立任务书**（轻量文档/收口任务，直接在 `docs/archive/handoff/2026-12-05-任务认领与并行分工.md` §11 派单）。