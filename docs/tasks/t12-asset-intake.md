# T12 资产入库工具与编号转换（asset-intake · S4 前置）

分支：`feat/t12-asset-intake`｜估时 0.5–1d｜所有权：`tools/asset_intake.*`（新建）、`characters/*.json` 的 `assets.fx/audio/icons` 字段、`assets/ASSET_INVENTORY.md`（状态列/对照表维护；**编号规则改动需主会话批准**）｜禁触：characters stats/技能/art_direction、core/、ui/、project.godot。

## 目标

S4 正式资产入库的**管道先行**：入库工具 + 旧式名转编号（A1-2 裁决执行）。正式美术生产（mmx 出图）归主会话 + 主人锚终定，**不在本任务**——本任务交付时资产仍全是占位，管道就绪等图落盘。

## 规格

1. **入库工具 `tools/asset_intake.py`**：
   - **魔数校验**（D4 教训）：JPEG 误标 .png 自动重编码（复用 `tools/fix_jpeg_png.ps1` 逻辑的 Python 版）；未知格式拒收报错。
   - 按活清单编号落盘：`<角色ID>/<A类别>/<变体>` → 对应目录（A2 codex / A3 cards / A4 sprites / A5 frames / A6 fx / A8 icons）；COM-* 按清单位置。
   - 落盘后校验 `AssetResolver.has_formal_asset(id)` 命中（调 Godot 无头或路径断言）。
   - 生成入库报告（编号/路径/格式/尺寸/QC 状态），可更新活清单状态列（⬜→✅）。
   - **QC 检查单模板**（anchor_decision 漂移项）：角数/角型、毛色归阵营 ramp、伪文字水印、四足回退、额外 FX、似骷髅面甲——人工判定项列清单，工具不自动判图。
2. **编号转换（A1-2 执行）**：10 个 characters JSON 的 `assets.fx/audio/icons` 旧式名 → 活清单 §3 对照表编号（common_hit→COM-FX-001、prof_CHG→COM-UI-004、camp_QL→COM-UI-011 等，照表全量转换）；转换后 `AssetResolver` 回退行为不变（缺图仍占位+tint）。
3. **清单同步**：对照表标注「已转换」；状态列维护规则写进清单头部说明。

## 验收

1. 无头断言：转换后 10 角色 resolve 全回退占位且 tint 不变（编号转换零行为变化）；构造一张测试图走 intake 落盘 → resolve 命中正式路径 → 清理还原。
2. 魔数校验：JPEG 误标样本被重编码为真 PNG（构造样本测试）。
3. characters stats/技能/art_direction 零 diff（git 自查贴 PR）；core/ ui/ 零 diff。
4. `tests/smoke.tscn` 复跑全绿；EOF 换行。

## 交付

实装 + PR（转换 diff 自查、intake 演示证据、QC 检查单模板）。

## 后续（非本任务）

主人锚终定（暂定 mmx2_ql_5005）+ mmx 配额护栏上调 → 主会话跑生产轮 → 图过 QC → intake 落盘 → 清单状态更新。巨量 A5 动态帧走 ComfyUI 后备（start-E-lowram.bat）。