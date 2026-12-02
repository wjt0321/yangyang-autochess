# T9 出包链路验证（export-verify）

分支：`feat/t9-export-verify`｜估时 0.5–1d｜所有权：`export_presets.cfg`、`project.godot`（本波唯一写者）、`assets/fonts/*`（新建）、`export/README.md`、`tools/export_verify.*`（新建）｜禁触：core/、ui/、characters/balance/synergies。

## 目标

把占位版 MVP 导出成网页包并在浏览器真跑通：装 4.5.1 导出模板 + 开源 CJK 字体（Web 无系统字体回退，不带字体中文全变豆腐块）+ Web 导出 + 浏览器闭环冒烟。**验证技术链路，不是美术验收。**

## 规格

1. **导出模板**：下载 `Godot_v4.5.1-stable_export_templates.tpz`（GitHub releases，~1GB；直连不稳先探针本地代理 10808，通则 `-c http.proxy` 走代理），解压安装到 `%APPDATA%/Godot/export_templates/4.5.1.stable/`。版本必须逐字 4.5.1.stable（本机现有 4.6.3 不匹配不可用）。
2. **CJK 字体**：选开源可商用字体（Noto Sans SC / 思源黑体，OFL 授权），**授权文件随字体入库** `assets/fonts/LICENSE`。
   - **必须子集化**（fonttools `pyftsubset`）：收集 ui/*.tscn、*.gd 字面量 + characters JSON 文案字段的全部用字 + ASCII + 常用标点，子集目标 **≤500KB**（抖音主包 4MB 预算，网页包也受益）。
   - 格式 TTF（Godot 4.5 稳态支持）；子集脚本落 `tools/export_verify.*` 可复跑（文案变更后重新子集）。
3. **默认字体**：`project.godot` 设 `gui/theme/custom_font` 指向子集字体（本任务为 project.godot 唯一写者，diff 仅限字体/主题相关行）。
4. **Web 导出**：沿用 T4 预设（单线程 / ETC2-ASTC / 剔 style_anchor），产物 `export/builds/web/`（gitignore 已覆盖，不入库）。
5. **浏览器冒烟**：本地 HTTP 服务（`python -m http.server`）起包，验证：中文渲染无豆腐块 → 主菜单 → 购棋 → 布阵 → 开战 → 结算 → 再来一局全闭环；360×640 移动视口不溢出不裁切。截图证据贴 PR（临时文件不入库）。

## 验收

1. `--export-release "Web"` exit 0，产物体积报告（总包 / 字体 / wasm）。
2. 浏览器闭环可玩 + 中文正常（截图序列）。
3. 字体 ≤500KB + LICENSE 入库；子集脚本可复跑。
4. `tests/smoke.tscn` 复跑全绿（111 断言基线不破）；project.godot diff 仅字体/主题行。
5. 所有权外零 diff；EOF 换行。

## 交付

实装 + PR（含导出 exit code、体积报告、浏览器闭环截图、字体授权说明）。

## 备注

- 模板下载与字体下载均可能需代理；探针不通即停，PR 注明阻塞点，不硬试。
- 抖音真机 spike 不在本任务（M0.5 注册门未过）；本任务只验网页备份链路。