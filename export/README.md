# export/ 导出产物与预设

**路线已定（research/R01 三重实测核查）**：Godot **4.5.1.stable** + 抖音官方 ttsdk 1.0.4 → `tt-minigame` 导出。

## 网页导出预设（已落地 · T4）

项目根目录 `export_presets.cfg` 提供 **Web** 预设（网页备份链路）：

| 项 | 取值 | 依据 |
|---|---|---|
| 平台 / 单线程 | `Web` / `variant/thread_support=false` | 4.5 Web 禁线程，R01 坑位「仅 VirtualKeyboard、无多线程」 |
| 渲染 | `gl_compatibility`（项目设置，非预设项） | `project.godot` 已锁定；**该文件唯一写者是 T9（T4 禁触）** |
| 纹理压缩 | `vram_texture_compression/for_mobile=true`（ETC2/ASTC），`for_desktop=false` | 4.5 默认档 |
| 画布 | `html/canvas_resize_policy=2`（自适应，手机浏览器竖屏） | 逻辑分辨率 360×640 |
| 脚本 | `script_export_mode=2`（压缩二进制 token） | 网页包体积 |
| 体积 | `exclude_filter="*/style_anchor/*,export/screenshots/*,export/builds/*,*/anchor_review/*,tests/*,tools/*"` | style_anchor 是风格参考图 + 生成脚本（~21MB），运行时不引用，剔出网页包；冒烟截图与上一轮导出产物同样不是运行时资源（T9 追加）；anchor_review 是 gitignore 的选锚展示页副本（T9 追加，实测生效）；`tests/*`（无头测试产物）与 `tools/*`（出包与布局探针工具）运行时不引用，T15 追加（pck −169,808 B） |
| 产物路径 | `export/builds/web/index.html`（`export/builds/` 已 gitignore） | 产物不混入源码目录 |

## 出包链路（T9 已打通 · 全绿）

### 1. 导出模板（本机已装）

- 版本：**4.5.1.stable**（与项目锁定引擎逐字一致，模板版本号必须等于引擎 `version.txt`）。
- 安装位置：`%APPDATA%\Godot\export_templates\4.5.1.stable\`（`version.txt` 内容必须是 `4.5.1.stable`）。
- 来源：`Godot_v4.5.1-stable_export_templates.tpz`（1,355,592,535 bytes）。国内直连 GitHub release 资产极慢（实测 ≈0 B/s），需经本地代理 10808；分块并行下载可到 ~2MB/s。
- Web 单线程预设实际使用 `templates/web_nothreads_release.zip`。

### 2. 中文字体（已入库）

Web 导出**没有系统字体回退**，不挂中文字体则全篇中文渲染为豆腐块。

| 项 | 取值 |
|---|---|
| 源字体 | Noto Sans SC 可变字体（`wght` 100–900），google/fonts `ofl/notosanssc` |
| 授权 | **OFL 1.1**，随字体入库：`assets/fonts/LICENSE` |
| 入库产物 | `assets/fonts/NotoSansSC-Subset.ttf` — **314,388 bytes（307 KB ≤ 500KB 契约上限）** |
| 处理方式 | `fontTools.varLib.instancer` 实例化到 `wght=400` → `fontTools.subset` 按项目实际用字子集化 |
| 用字规模 | 1442 字（CJK 964），来源：`ui/*.tscn`、`ui/*.gd`、`core/data/characters/*.json`、`core/data/synergies.json`、`core/data/balance.json` |
| 挂载 | `project.godot` → `[gui] theme/custom_font="res://assets/fonts/NotoSansSC-Subset.ttf"` |

子集脚本落在 `tools/export_verify.py`（可复跑，见下）。

### 3. 导出命令

```bash
# 1) 目标目录必须先手工建（Godot 4.5.1 不会自动创建导出目录）
mkdir -p export/builds/web
# 2) 导出
D:/mydev/games/Godot_v4.5.1-stable_win64_console.exe \
  --headless --path . --export-release "Web" export/builds/web/index.html
```

实测 **exit 0**。

### 4. 产物体积报告（Web release · 4.5.1）

下表为 **T15 改动后重新导出**的实测值（分支 `feat/t15-export-slim`，commit 基线 `c10a792`）：

| 项 | bytes | 折算 |
|---|---|---|
| 总包 | 38,920,369 | 37.12 MB |
| index.wasm | 38,034,280 | 36.27 MB |
| index.pck | 522,408 | 0.50 MB |
| index.js | 305,185 | 0.29 MB |
| index.html | 5,445 | 5.3 KB |
| index.apple-touch-icon.png | 14,728 | 14.4 KB |
| index.icon.png | 6,609 | 6.5 KB |
| index.png | 21,443 | 20.9 KB |
| index.audio.position.worklet.js | 2,973 | 2.9 KB |
| index.audio.worklet.js | 7,298 | 7.1 KB |
| 字体（包内） | 314,388 | 307 KB |

体积大头是 wasm 运行时（非游戏资源）；游戏资源 `.pck` 仅 0.50MB。连续两次导出的 `.pck` 字节数完全一致（522,408），即包体是确定性的。

**T15 改动前后对照**（同一工程、同一引擎、同一预设，剔 `tests/*` + `tools/*` 前）：

| 项 | 改动前 | 改动后 | 差值 |
|---|---|---|---|
| index.pck | 692,216 | 522,408 | **−169,808** |
| 总包 | 39,090,177 | 38,920,369 | −169,808 |
| index.wasm | 38,034,280 | 38,034,280 | 0 |
| index.js | 305,185 | 305,185 | 0 |

pck 条目数 **106 → 98**：剔掉 `tests/smoke.gdc`、`tests/smoke.tscn`（及 .remap）、`tools/export_verify_layout.gdc`、`tools/export_verify_layout.tscn`（及 .remap）与两份 `.godot/exported/*.scn` 编译产物。

### 5. 包体防回归断言（`verify` 子命令）

`python tools/export_verify.py verify` 除字体断言外，新增三条**硬断言**（超限即非零退出）：

| 断言 | 阈值 | 改动后实测 |
|---|---|---|
| `index.wasm` | ≤ 40,000,000 B | 38,034,280 |
| `index.pck` | ≤ 600,000 B | 522,408 |
| 导出目录总包 | ≤ 40,000,000 B | 38,920,369 |
| 字体（原有，未改） | ≤ 500 KB | 314,388 |

另有一项**只报告不判定**的指标：`index.wasm` 的 brotli q11 压缩体积，以及它与抖音「主包 ≤ 4 MB」门槛的差距。压缩在内存/管道内完成，不落盘到导出目录（q11 压 38MB wasm 约需 1 分钟，加 `--no-brotli` 可跳过）。

**为什么只防回归、不假装已达标**：包体真正的胜负手是换抖音 2D 裁剪模板 + 分包（需 ttsdk，属平台线，见下节）。本断言只保证「别悄悄变大」。

## 验证工具 `tools/export_verify.py`

一个脚本覆盖「取字体 → 子集化 → 布局探针 → 产物体积核验 → 真浏览器闭环冒烟」，全部可复跑：

| 子命令 | 作用 |
|---|---|
| `fetch-font` | 经代理下载可变字体源 + OFL 授权到 `E:/DevCache/fonts` |
| `subset` | 收集用字 → 实例化 wght=400 → 子集化 → 写 `assets/fonts/NotoSansSC-Subset.ttf` + 复制 LICENSE，并校验 ≤500KB |
| `layout` | 无头跑 `tools/export_verify_layout.tscn`，导出主菜单/商店/板凳/棋盘/结算关键控件矩形 JSON（浏览器冒烟的点击坐标来源） |
| `verify` | 核验字体体积、LICENSE 存在性、导出产物体积清单 |
| `browser-smoke` | 起本地 HTTP 服务 → 真浏览器 360×640 视口跑完整闭环 → 逐步截图 + 像素统计 + 报告 |
| `chars` | 打印用字清单（去重后 1442 字） |

### 浏览器闭环冒烟

`python tools/export_verify.py browser-smoke` 覆盖链路：
**主菜单 → 开始挑战 → 商店购棋 → 选板凳位 → 点棋盘格布阵 → 开战 → 战斗结算 → 下一回合**。

- 视口 360×640（与逻辑分辨率 1:1，验证不溢出、不裁切）。
- 浏览器：系统 Chrome（Playwright `channel="chrome"`；playwright 自带 chromium 版本缺失，需回退系统 Chrome）。
- 判据：每步截图两两像素不同（防「假绿」）、`page_errors` 为空（console 的 AssetResolver 占位图 WARNING 仅提示）。
- 实测 7 步截图互不相同、**无 JS 异常**、中文全部正常（无豆腐块）、`画布 360×640 == 窗口 360×640`（无溢出裁切）。
- 报告：`export/screenshots/report.json`（含每步截图尺寸、stddev、是否重复）。

## 已知坑位

### T9 出包链路

- **Web 导出配置错误无文本**：`Cannot export project with preset "Web" due to configuration errors:` 后面是空的。根因是 `EditorExportPlatformWeb::has_valid_project_configuration` 在 preset `vram_texture_compression/for_mobile=true` 而项目未启用 ETC2/ASTC 导入时**只置 valid=false、不写错误文本**。修法：`project.godot` 的 `[rendering]` 段内加 `textures/vram_compression/import_etc2_astc=true`。
- **`project.godot` INI 段式键名**：段名是属性名第一段，`[rendering]` 段内写 `rendering/textures/...=true` 会变成 `rendering.rendering/...` 而**静默失效**；正确写法是段内只写 `textures/vram_compression/import_etc2_astc=true`。
- **导出目录不会自动创建**：目标目录不存在时导出在写文件前就失败（`创建目录 export/builds/web 失败`），需先 `mkdir -p`。
- **非运行时资源会被打进 pck**：Godot 导出的是项目里所有已导入资源。冒烟截图（`export/screenshots/*.png`）和上一轮导出产物（`export/builds/**/*.png`）若不剔出，会被当纹理打进 `.pck`（实测 +108KB），且**每导出一次就把上一轮产物再打进包里**，包体随导出次数膨胀。已在 preset `exclude_filter` 追加 `export/screenshots/*,export/builds/*`。
- **测试产物也会被打进 pck（T15 修正）**：`tests/smoke.tscn`（无头测试 harness）与 `tools/export_verify_layout.tscn`（布局探针）虽然运行时不引用，但 Godot 导出会把它们连同 `.gdc` / `.remap` / `.godot/exported/*.scn` 编译产物一起打进 `.pck`（实测 pck 106 条目 / 692,216 B → 剔后 98 条目 / 522,408 B，**−169,808 B**）。已在 preset `exclude_filter` 追加 `tests/*,tools/*`。
  - **安全边界**：`tests/smoke.tscn` 由**工程侧**跑（`Godot --headless --path . tests/smoke.tscn`），布局探针由 `tools/export_verify.py layout` 从**工程侧**跑（`tools/export_verify.py:223` 的 `--path REPO` + `tools/export_verify_layout.tscn`），浏览器冒烟同样先调 `cmd_layout`（`tools/export_verify.py:333`）拿布局 JSON——**两者都不从导出产物里取场景**，所以剔 `tools/*` 不影响冒烟闭环。
- **浏览器冒烟坐标要采「初始态」**：Godot 侧探针若采到「购买后」布局（商店剩 4 张卡），浏览器初始态是 5 张卡，点击坐标会落进卡缝 → 表现为「点了没反应」的假绿。探针须同时输出初始态与购买后布局。

### T4 及更早

- 4.5 Web 平台 LineEdit 不触发 text_changed/text_submitted（改名/兑换码需 workaround）。
- 仅 VirtualKeyboard 输入；无运行时 GDExtension/C#/多线程。
- 官方文档横竖屏表述有矛盾，真机 spike 时实测。
- 网页端 localStorage 受浏览器隐私模式 / 配额限制；`platform/web/web_storage.gd` 在写入失败时回退内存字典并打印标注。

## 导出预设待办（接入 ttsdk 后配置）

抖音限制（`research/R01:128-131`）：**单个主包 ≤ 4 MB、总包 ≤ 20 MB**。当前 Web 导出远不达标，必须换模板 + 分包。

### 已实测的关键数字（勿重测）

| 项 | bytes | 说明 |
|---|---|---|
| 官方 2D 裁剪模板 `web_2d_trim_release.zip` | 4,247,249 | zip 本体 |
| 其中 `godot.wasm.br` | 4,169,467 | **压缩态**引擎，宿主解压后使用 |
| 其中 `godot.js` | 286,679 | JS 胶水层 |
| `godot.wasm.br` 解压后 wasm | 25,078,585 | 解压态体积 |
| 当前完整 `index.wasm`（未裁剪） | 38,034,280 | 现有 Web 预设产物 |
| 当前完整 `index.wasm` brotli q11 | 6,383,578 | **仍超 4 MB 主包上限** |
| 当前 `index.pck` | 522,408 | 游戏资源包（T15 剔 tests/tools 后） |
| 当前 `index.pck` brotli q11 | 449,930 | 参考值 |

**结论**：当前完整 wasm 压到 brotli q11 仍是 6.38 MB，**超过 4 MB 主包上限 2,189,274 B**。所以「只换压缩」这条路走不通，**必须换 `web_2d` 裁剪模板 + 开 `Subpackage On` 分包**，把 wasm 与资源分到不同包里。

### 可执行规格

1. 安装官方 `addons/ttsdk` + `addons/ttsdk.editor`（抖音开放平台文档页附件，author=bytedance）。
2. 导出平台选 `tt-minigame` / `tt-minigame-subpackage`；**Subpackage On 必开**。
3. 模板变体选 `web_2d_trim`（2D 裁剪，release）；渲染 gl_compatibility、单线程、竖屏。
4. **不要试图把普通 Web 预设的 `custom_template/release` 直接指向裁剪模板**——`web_2d_trim_release.zip` 内只有 `godot.wasm.br`，**缺 `godot.wasm` 成员**，普通 Web 预设要求 zip 内含未压缩的 `godot.wasm`，直接指过去会导致导出产物缺引擎或加载失败。裁剪模板只能由 `tt-minigame` 预设使用。
5. **`.br` 由抖音宿主解压**，引擎侧与 `index.js` 均无 brotli 解压逻辑：不能指望在网页备份链路里复用 `.br` 产物，`.br` 方案只存在于抖音宿主内。
6. iOS：`Enable iOS Hpp`（高性能+），先保证高性能模式正常；上线前高性能/普通双模式均须可运行。
7. 网页备份：同 4.5.1 单线程 Web 导出，先在手机浏览器跑通（官方接入指引要求）。

### 当前网页链路的定位

普通 Web 预设（含本仓库 `export_presets.cfg`）是**网页备份链路**，不是抖音上线产物。它现在的职责是「能跑 + 别变大」：

- `verify` 的包体断言守住 wasm / pck / 总包三条线，任何回退都会让验证变红。
- 抖音主包 4MB 的达标路径属于平台线（ttsdk + 裁剪模板 + 分包），不在本仓库 Web 预设的职责内。

导出产物统一放本目录，不混入源码目录。
