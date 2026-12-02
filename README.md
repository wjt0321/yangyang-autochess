# 羊羊自走棋

轻度、异步排行向的自走棋：灵兽羊棋子 + 四象阵营 / 二十八宿称号 / 五行生克羁绊 / 瑞兽高费线。美学：**玄学 · 中国风 + 赛博朋克**（霓虹道场 / 全息星宿 / 电路符箓）。目标平台：抖音小游戏，引擎锁定 **Godot 4.5.1.stable**（R01 核查），网页 HTML5 同版本备份。

## 当前状态

**M0 骨架阶段**：目录分层、数据表（R02 数值基线）、状态机、平台接口、最小 UI 已立住并在 Godot 4.5.1 无头验证通过，玩法逻辑为占位实现。可运行走通：主菜单 → 购棋 → 布阵 → 开战（占位结算）→ 再来一局 / 图鉴。GDD 已升级 v0.2（调研整合版）。

## 运行

**正式开发与导出锁定 Godot 4.5.1.stable**（抖音官方 ttsdk 仅支持 4.5 系列，见 research/R01）。本机已就位：`D:\mydev\games\Godot_v4.5.1-stable_win64.exe`（骨架已在该版本无头验证通过）；另有 4.7.2 仅供对照预览，不可用于抖音导出。打开 `project.godot`，F5 运行，主场景 `ui/main_menu.tscn`。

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
- `research/` — 平台版本核查 / 数值拆解 / 文化题材 / 美学声学 / 本地工具链盘点

## 纪律

- 数值与羁绊全部走 JSON 配置，调平衡不改代码。
- core 不引用平台 SDK；换平台只改 platform 层。
- 调研产物（供应商、链接、竞品原文）只进 research/，不进 GDD 正文。