# 羊羊自走棋

轻度、异步排行向的自走棋：灵兽羊棋子 + 四象阵营 / 二十八宿称号 / 五行生克羁绊 / 瑞兽高费线。美学：**玄学 · 中国风 + 赛博朋克**（霓虹道场 / 全息星宿 / 电路符箓）。目标平台：抖音小游戏，引擎锁定 **Godot 4.5.1.stable**（R01 核查），网页 HTML5 同版本备份。

## 当前状态

**MVP 核心逻辑收口**（2026-12-02）：T1–T8 + T1b 全部合并 main——确定性战斗模拟（羁绊光环/五行生克已接入）、10 回合状态机、经济/商店/三合一升星、结算分数、战斗 UI 闭环、本地存档、图鉴、平台接口与 Web 导出预设、资产编号解析。统一无头验收入口 `tests/smoke.tscn`（111 断言 G1–G8 全绿）。收口记录 `docs/review/2026-12-02-T8审核与MVP核心收口.md`。**待办**：出包前置（4.5.1 导出模板 + CJK 字体）→ Web 真机闭环；balance pass；S4 正式资产（锚暂定 mmx2_ql_5005）；抖音注册门（M0.5）。

**进度快照（2026-12-04）**：第三波 T13a / T13d / T13b / T13c-1 / T13c-2 / T11 难度标定 全部合并 main；无头 smoke **555 断言全绿**（G1–G20）。现行确定性基线与待裁决清单见 `docs/handoff/2026-12-04-夜间自主推进交接.md`。

## 运行

**正式开发与导出锁定 Godot 4.5.1.stable**（抖音官方 ttsdk 仅支持 4.5 系列，见 research/R01）。本机已就位：`D:\mydev\games\Godot_v4.5.1-stable_win64.exe`（骨架已在该版本无头验证通过）；另有 4.7.2 仅供对照预览，不可用于抖音导出。打开 `project.godot`，F5 运行，主场景 `ui/main_menu.tscn`。

> **新工作树坑（交接清单 C3）**：新建检出后直接 `--headless` 会报 `Could not find type "PlatformInterface"` 等——`class_name` 全局类要靠编辑器导入注册。先跑一次 `Godot_v4.5.1-stable_win64.exe --headless --path . --editor --quit` 再跑无头场景即可。

## 目录

```
core/            # 纯玩法逻辑，不引用平台 SDK
├── data/        # 配置表（balance/synergies）+ characters/ 每角色一个 JSON + DataRegistry(AutoLoad)
├── entities/    # UnitInstance / BoardModel / BenchModel / SynergyResolver
├── game_loop/   # MatchStateMachine / MatchController
└── combat/      # CombatSimulator / TargetSelector / DamageFormula（占位）
platform/        # PlatformInterface + douyin/ web/ 实现 + PlatformManager(AutoLoad)
ui/              # main_menu / game / shop_card / settlement / codex
assets/          # 占位素材，编号体系见 assets/README.md 与 GDD 第 10 章
research/        # 调研归档（R01–R05 编号），见 research/README.md
export/          # 导出产物（预设待平台核查后配置）
```

## 文档

- `docs/archive/羊羊自走棋_GDD_v0.2.md` — 设计归档基线（v0.2 冻结，2026-12-02 归档）
- `assets/ASSET_INVENTORY.md` — 资产活清单（编号体系，MVP 后冻结终版）
- `assets/style_anchor/anchor_decision.md` — 风格锚与生产管线活决策（暂定项以此为准）
- `docs/tasks/` — MVP 拆分任务（其他模型开分支实施，主会话审核合并）
- `docs/review/` — 主会话审核裁决与合并记录；`docs/handoff/` — 实施会话交接待裁决清单
- `research/` — 平台版本核查 / 数值拆解 / 文化题材 / 美学声学 / 本地工具链盘点

## 纪律

- 数值与羁绊全部走 JSON 配置，调平衡不改代码。
- core 不引用平台 SDK；换平台只改 platform 层。
- 调研产物（供应商、链接、竞品原文）只进 research/，不进 GDD 正文。