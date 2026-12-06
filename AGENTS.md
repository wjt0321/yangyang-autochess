# 羊羊自走棋 — 项目上下文（给 AI Agent）

## 新会话先读

1. `docs/handoff/2026-12-06-对局可用性七条诉求交接.md` —— **最新交接**：本轮七条诉求改造（说明面板 / 对局菜单 / 换位 / 满星不进卡池 / 战斗 HUD 分带）、新基线、踩坑清单。
2. `docs/handoff/2026-12-06-A5收口与骨架完工交接.md` —— 上轮交接：A5 做了什么（棋盘 2×5 → 4×7 + 难度重标）、踩坑清单、命令速查。
3. `docs/tasks/任务看板.md` —— 71 项可勾选任务，当前 **71 / 71 全勾**。
4. `docs/handoff/2026-12-05-未做项总清单.md` —— 「还有什么没做」的总清单。
5. `docs/review/2026-12-04-方向裁决-自走棋骨架与高清美术.md` —— 改造方向、现状骨架诊断、市面参考、契约变更清单、分阶段路径、主人五项裁决。

> **⚠️ 基线已随「对局可用性七条诉求」改造（2026-12-06）整体变更**：`main = a674834`、smoke **954 / 0 / 0**、
> 5 seed `4887 / 9346 / 9904 / 10337 / 8670`、断言组占用到 **G30**（新组从 G31 起跳）。
> 更早文档里的 `917 / 0 / 0`、`4887 / 9540 / 9763 / 9395 / 8670`、`752 / 0 / 0`、`8920 / 10221 / …`、`2×5`、`columns=5` 均已过期。

## 硬约定（直接遵守，不要逐条问）

**流程**

- 编码走分支 → 本地 commit → 主会话审核合并；worker **不 push 不开 PR**；提交/推送只在主人明确要求时做。
- 数值只动 JSON；改动走「提案表 → 主会话裁决」。
- 单写者所有权表，越界一律 PR 提请裁决。

**确定性**

- 模拟禁 time/os 熵，用 seeded RNG + 固定遍历序（**禁依赖 Dictionary 迭代序**）。
- 动数值前先复跑 `tests/smoke.tscn -- --baseline`，5 个 seed 的胜负/分数/余血必须逐位不变（除非显式判为契约变更）。

**编码**

- GDScript 文件必须以换行结尾且末尾无多余空行。
- JSON 禁 `#` 注释，说明用 `_comment`。
- `git diff --check` 必须 exit 0；仓库 `core.autocrlf=true`（blob 纯 LF）。
- **合并新 `class_name` 脚本或新资产后必须重新导入**，否则 smoke 出现「计数全为 0」的成片失败。
  命令：`Godot_v4.5.1-stable_win64_console.exe --headless --path . --import`（**只跑 `--import`，不要加 `--quit`**）。
  ⚠️ 症状辨识：报 `Parse Error: Could not find type "XxxPool" in the current scope` 且失败成片（几十条、含「收集到真实战斗（0 场）」）
  → 是 `.godot/global_script_class_cache.cfg` 过期，**不是代码缺陷**。`.godot/` 不入库，任何人 clone 后首次跑 smoke 前都要先 `--import`。
- 引擎导入留下的 `*.import` 行尾 churn **不要提交**（先 `git diff --ignore-cr-at-eol` 确认，再 `git checkout --`）。
- `core` 不引用平台 SDK。

**美术与合规**

- 棋子必须**拟人直立羊**（四足作废）。
- 画风：高清插画风（非像素），风格锚 **A 赛璐璐**（`assets/style_anchor/mmx_probe/hd_anchor_A_cel_2101.png`）。
- 美学 = 玄学中国风 + 赛博朋克；合规三判据：不算命转运、不宗教仪式化、不恐吓诅咒。

**安全**

- 不扫描 / 不硬编码 / 不外显 env 与隐私文件；密钥只报「是否已设置 / 长度 / 掩码」。

## 不在这里堆历史

历史细节都在 `docs/handoff/` 与 `docs/review/` 里；**已完成的过程文档在 `docs/archive/{handoff,review,tasks}/`**（判据与保留清单见 `docs/archive/README.md`）；本文件只放指针与硬约定。
