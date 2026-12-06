# 羊羊自走棋

轻度、异步排行向的自走棋：灵兽羊棋子 + 四象阵营 / 二十八宿称号 / 五行生克羁绊 / 瑞兽高费线。美学：**玄学 · 中国风 + 赛博朋克**（霓虹道场 / 全息星宿 / 电路符箓）。目标平台：抖音小游戏，引擎锁定 **Godot 4.5.1.stable**（R01 核查），网页 HTML5 同版本备份。

## 当前状态（2026-12-06）

**骨架全部完成**：阶段 1 经济层 → 阶段 2 人口/经验 → 阶段 3 棋盘每方 4×7 → 阶段 4 八人淘汰赛 + 打野回合，均已合入 main。

| 项 | 实测值 |
|---|---|
| 无头验收 `tests/smoke.tscn` | **954 通过 / 0 失败 / 0 跳过**（断言组 G1–G30，**新组从 G31 起跳**） |
| UI 自检 `ui/game.tscn -- --t5-smoke` | **ALL GREEN**（10 回合全流程 + 五条契约信号 + 0 个 deprecated 信号连接） |
| 5 seed 确定性基线 | `4887 / 9346 / 9904 / 10337 / 8670`，全部跑满 10 回合 |
| 任务看板 | **71 / 71 全勾**（B4-4「清理已合并工作树」已于 2026-12-06 执行完） |
| 美术 | A1/A2/A3/A4/A9 已齐（10 只 HD 立绘 / 卡面 / 精灵）；**A5 动态帧、A6 特效、A7 音效、A8 图标未做** |

**已知缺口**（完整清单见 `docs/handoff/2026-12-05-未做项总清单.md`）：

- **完全没有声音** —— `assets/audio` 目录不存在
- **没有场景背景** —— 棋盘道场 / 主菜单背景（`COM-SC-001` / `COM-SC-002`）未做，试玩时是无背景的
- 棋子动态帧仍是占位，战斗表现走 Tween / 粒子程序化动画
- **段位 / 排位系统没有** —— 名次展示与 `best_rank` 已完成，段位升降 / 积分 / 赛季这一层 GDD 未定义
- 羁绊凑档受限：突击（ASA）没有职业羁绊，白虎 4 档实际不可行，CHG / SCT / HRD / ASA 各只有 1 个角色
- 等级 4（上限 6）自然打不到，只能花金币买经验
- T10 §5 的 9 项战斗语义待裁决；抖音接入因软著未落实整体后置

## 运行

引擎锁 **Godot 4.5.1.stable**（抖音官方 ttsdk 仅支持 4.5 系列，见 `research/R01`）。本机：`D:\mydev\games\Godot_v4.5.1-stable_win64.exe`（编辑器）/ `Godot_v4.5.1-stable_win64_console.exe`（无头）。另有 4.7.2 仅供对照预览，**不可用于抖音导出**。

打开 `project.godot`，F5 运行，主场景 `ui/main_menu.tscn`。

> ⚠️ **首次 clone、或合并了新 `class_name` 脚本 / 新资产之后，必须先重新导入**，否则无头跑会报
> `Could not find type "XxxPool"` 且断言计数全为 0（`.godot/` 不入库，任何人 clone 后都会遇到）：
>
> ```bash
> Godot_v4.5.1-stable_win64_console.exe --headless --path . --import   # 只跑 --import，不要加 --quit
> ```

> ⚠️ **窗口是 1080×1920 竖屏**，在常见横屏显示器上会超出屏幕高度。启动后拖小窗口即可
> （stretch 是 `canvas_items` + `aspect="keep"`，等比缩放不变形），或命令行指定：
>
> ```bash
> Godot_v4.5.1-stable_win64_console.exe --path . --resolution 810x1440
> ```

### 命令速查

```bash
GODOT="D:/mydev/games/Godot_v4.5.1-stable_win64_console.exe"

$GODOT --headless --path . --import                      # 重新导入（合并新脚本/资产后必跑）
$GODOT --headless --path . tests/smoke.tscn               # 全量断言（954）
$GODOT --headless --path . tests/smoke.tscn -- --baseline # 5 seed 确定性基线 + 50 个 replay_hash
$GODOT --headless --path . tests/smoke.tscn -- --g10      # 难度探针（吃鸡率 / 前 4 率 / 名次均值）
$GODOT --headless --path . ui/game.tscn -- --t5-smoke     # UI 自检
```

**动数值前先复跑 `--baseline`**，5 个 seed 的胜负 / 分数 / 余血必须逐位不变（除非显式判为契约变更）。
⚠️ 后台跑时别接 `grep`（会缓冲到进程结束），用 `> file 2>&1` 再读文件。

## 目录

```
core/            # 纯玩法逻辑，不引用平台 SDK
├── assets/      # AssetResolver（编号解析 + 回退链）
├── data/        # 配置表（balance/synergies）+ characters/ 每角色一个 JSON + DataRegistry(AutoLoad)
├── entities/    # UnitInstance / BoardModel / BenchModel / CardPool / SynergyResolver
├── game_loop/   # MatchStateMachine / MatchController / OpponentBuilder / NeutralBuilder / PlayerPool / RngDerive / ShopModel / ScoreCalculator
├── combat/      # CombatSimulator / TargetSelector / DamageFormula / CombatMechanics / CombatEffects / CombatStatus / CombatEventLog
└── save/        # SaveManager(AutoLoad)，存档 schema v2（含 best_rank）
platform/        # PlatformInterface + PlatformManager(AutoLoad) + douyin/ web/ 实现
ui/              # main_menu / game / battle_stage / shop_card / settlement / codex
assets/          # cards/ codex/ sprites/ fonts/ style_anchor/ + ASSET_INVENTORY.md（活清单）+ QC_CHECKLIST.md
tests/           # smoke.tscn + smoke.gd（统一无头验收入口）
tools/           # asset_intake.py / asset_intake_hd.py / gen_hd_batch*.py / export_verify.* / smoke_runner.py / play_serve.py
research/        # 调研归档 R01–R07，见 research/README.md
docs/            # tasks/（看板 + 任务书）handoff/ review/ archive/（已完成过程文档）
export/          # 导出产物与配方说明（export/README.md）
```

## 文档

**先读这四份**（与 `AGENTS.md` 的「新会话先读」一致）：

1. `docs/handoff/2026-12-06-A5收口与骨架完工交接.md` —— **最新交接**：现状、关键实测数字、踩坑清单、下一步顺序
2. `docs/tasks/任务看板.md` —— 71 项可勾选任务，**干活的入口**
3. `docs/handoff/2026-12-05-未做项总清单.md` —— 「还有什么没做」的总清单
4. `docs/review/2026-12-04-方向裁决-自走棋骨架与高清美术.md` —— 改造方向与分阶段路径

其它：

- `docs/review/2026-12-06-主人裁决记录-阶段3-4-战斗语义-画风.md` —— 35 项裁决原文，看板每项的依据
- `docs/tasks/README.md` —— 单写者所有权表 + 现行基线 + 任务索引
- `docs/archive/` —— **已完成的过程文档**（33 份交接 / 审核 / 提案 / 任务书）+ GDD v0.2 / v0.3；
  归档判据与「为什么这些没归档」见 `docs/archive/README.md`
- `assets/ASSET_INVENTORY.md` —— 资产活清单（编号体系）；`assets/style_anchor/anchor_decision.md` —— 风格锚与生产管线活决策
- `research/` —— 平台版本核查 / 数值拆解 / 文化题材与合规 / 美学声学 / 本地工具链 / 出包实测

## 纪律

- 数值与羁绊全部走 JSON 配置，调平衡不改代码；改动走「提案表 → 主会话裁决」。
- `core/` 不引用平台 SDK；换平台只改 `platform/` 层。
- 模拟禁 time/os 熵，用 seeded RNG + 固定遍历序（**禁依赖 Dictionary 迭代序**）。
- 编码走分支 → 本地 commit → 主会话审核合并；worker **不 push 不开 PR**。
- 提交前 `git diff --check` 必须 exit 0；仓库 `core.autocrlf=true`（blob 纯 LF）。
  引擎导入留下的 `*.import` 行尾 churn **不要提交**（先 `git diff --ignore-cr-at-eol` 确认）。
- 调研产物（供应商、链接、竞品原文）只进 `research/`，不进 GDD 正文。
- 棋子必须**拟人直立羊**；画风高清插画风、风格锚 A 赛璐璐；合规三判据：不算命转运、不宗教仪式化、不恐吓诅咒。
