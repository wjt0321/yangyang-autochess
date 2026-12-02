# R01 抖音小游戏引擎支持与 Godot 版本核查

- **调研日期**：2026-12-02（所有来源均于当日访问/实测）
- **核查对象**：GDD（`羊羊自走棋_GDD.md`）第 3 行与 §8 的声称——"抖音小游戏支持 Godot 4.5，导出 tt-minigame；引擎版本以平台支持的 Godot 4.5 为准"，以及"Godot 4.7（网页备份）"。
- **方法**：直连 curl 抓取抖音开放平台官方文档原文（WebFetch 域名校验受阻，改用 curl；本地代理 10808 探针可用但直连即通）；GitHub API 核实仓库元数据/Release/源码树；**实测下载官方 ttsdk 插件包、查询 SDK 同款官方配置接口、下载官方引擎模板并测量体积**。证据分级：【已证实】=官方文档/官方发行物/仓库 README 与源码明确写出或实测；【社区报告】=博客/论坛/第三方工具文档；【推测】=本报告基于证据的推断。找不到证据处明确写"未找到"。

---

## 一、结论速览（给决策者）

1. **GDD 的说法成立，【已证实】**：抖音开放平台有官方「Godot 引擎适配」文档与官方 `ttsdk` 插件（author=bytedance），激活后导出界面新增 **`tt-minigame`** 平台；官方接入指引明文"**目前支持的 Godot 引擎版本：Godot 4.5（推荐）**"，且**不支持自定义引擎/模板**。[S02][S03][S13]
2. **比 GDD 更精确的版本事实（实测）**：官方 SDK 配置接口当前**只下发 "4.5" 一个版本的模板**，模板构建号为 **`4.5.1-rc-1.0.0.12`**（基于 Godot 4.5.1 的字节定制构建）；编辑器插件 GDExtension `compatibility_minimum = "4.5"`。**建议项目锁定 Godot 4.5.1.stable**；4.6/4.7 编辑器拿不到官方模板。[S13][S14][S15]
3. **包体可行但必须分包**：官方 2D 裁剪模板实测 `godot.wasm.br ≈ 3.98 MiB + godot.js ≈ 0.27 MiB`（整包 4.05 MiB），**略超 4MB 主包上限**；抖音官方限制为主包 ≤4MB、总包 ≤20MB（开通虚拟支付 30MB）。SDK 的 `Subpackage On` 会把 wasm+主资源包打入子包，正是为此设计。轻度 2D 自走棋在 20MB 总包内可行，需资源预算与中文字体子集化。[S05][S06][S15]
4. **iOS 是最大运行时风险**：Godot 4 只支持 WebGL2；抖音 iOS 普通模式无 JIT、iOS<15.0 无 WebGL2，**必须走"高性能模式"（WKWebView，iOS≥14.5）并建议开"高性能+"**（ttsdk 导出参数 `Enable iOS Hpp`）；官方明确要求高性能/普通两种模式都能运行，且真机调试与局域网预览不支持高性能模式。[S07][S08][S03]
5. **"Godot 4.7 网页备份"会造成双版本沟壑**：官方抖音路线锁 4.5，网页备份若用 4.7 需维护两套工程。建议**统一 4.5.1**（Web 单线程导出自 4.3 起是官方默认，iOS/macOS 兼容良好）；若坚持 4.6/4.7 上抖音，只有社区方案 AnranS/godot_for_minigame（认证 4.6.1/4.6.3/4.7.2，抖音✅，MIT，活跃），属社区维护风险。[S20][S16]

**总体判断**：抖音对 Godot 的官方支持真实存在但**年轻且窄**（SDK 1.0.x，2025-11-27 首发，仅 4.5 系列、竖屏指引、无运行时 GDExtension/C#/多线程）。本项目（2D、竖屏、gl_compatibility、轻度异步排行）与官方适配面**高度吻合**，首选"Godot 4.5.1 + 官方 ttsdk"路线，先做 1–2 天导出真机 spike 再全面铺开。

---

## 二、官方支持现状

### 2.1 抖音小游戏官方引擎清单

官方《小游戏平台引擎适配说明》原文："平台已完成对多种主流游戏引擎及技术方案的适配，包括但不限于 **Unity、Cocos、Godot、Laya、Egret**"；平台不绑定引擎，以引擎构建产物接入，支持"混合引擎"（Unity 新包体格式）。[S01，已证实]

| 引擎 | 官方支持状态 | 接入方式 | 关键约束 | 来源 |
|---|---|---|---|---|
| **Godot** | ✅ 官方适配（2025-11 起） | 官方 `ttsdk`/`ttsdk.editor` 插件 → `tt-minigame` / `tt-minigame-subpackage` 导出 | **仅 Godot 4.5（推荐）**；不支持自定义模板；Compatibility/WebGL2；无多线程/运行时 GDExtension/C# | [S02][S03][S13][S14] |
| **Unity** | ✅ 官方适配 | **TTSDK ≥6.6.3**（Unity 构建工具，菜单 ByteGame；**StarkSDK 为旧称**，文档含"旧版StarkSDK迁移指南"）；新包体格式（旧 zip 格式不再维护） | 含 Unity 产物**必须运行在性能模式**（自动置 `enableIOSHighPerformanceMode=true`，可选高性能+）；新格式要求抖音 ≥35.0.0、IDE ≥4.4.3、基础库 ≥3.77.0.0；宿主限抖音/极速版/火山版/番茄小说/红果短剧等；wasm 分包按 max(Android,iOS) 计；超限可 Data CDN（启动劣化） | [S09] |
| **Cocos** | ✅ 引擎官方内置适配 | Cocos Creator 直接选"抖音小游戏"构建目标 | 引擎侧 Adapter 抹平 BOM/DOM；开放能力（广告/支付）仍需 tt API 接入 | [S10][S23] |
| **Laya** | ✅ 引擎官方内置适配 | LayaAir 直接导出 | 同上 | [S10] |
| **Egret** | ✅ 引擎官方内置适配 | Egret 直接导出 | 同上（社区有 Egret 公司经营恶化的说法，未核实，不影响平台适配事实） | [S10] |
| StarkSDK for Godot | **未找到** | — | GitHub 搜索 "stark-sdk godot" = 0 结果；StarkSDK 是 Unity 侧旧称。但官方 Godot 模板 CDN 域名为 `lf26-stark-cdn.bdgp.cc`，说明 Godot 适配复用字节 Stark 运行时基础设施（推测） | [S28][S15] |

### 2.2 官方 Godot 适配细节（ttsdk）

**SDK 版本史（官方文档表格，[S03]）**：

| 版本 | 更新日期 | 说明 |
|---|---|---|
| 1.0.0 | 2025-11-27 | 首发（已废弃） |
| 1.0.1 | 2025-12-22 | 修复旧版本抖音加载卡住 |
| 1.0.2 | 2026-01-15 | **增加横屏导出支持** |
| 1.0.3 | 2026-01-28 | 修复音频兼容性 |
| 1.0.4 | 2026-07-15 | 新增 TTVideoStreamPlayer（mp4）；**打包新增 iOS 高性能+ 开关** |

发行物：`douyin_godot_sdk_1.0.4_6573599.zip` + 示例工程 `douyin_godot_example_1.0.4_6573599.zip`（官方文档页附件，字节 CDN 分发）。实测 zip 2,077,832 字节，Last-Modified 2026-11-01；内含 `addons/ttsdk`（运行时，注入 `tt` Autoload，封装登录/广告/分享/订阅/分包等 JS API）与 `addons/ttsdk.editor`（编辑器导出插件，Win/macOS/Linux 原生 GDExtension）。[S13，已证实·实测]

**导出链路（[S03]）**：
- 激活插件 → 导出界面新增 **`tt-minigame`** 平台；另有 **`tt-minigame-subpackage`** 平台用于把资源 PCK 导出为子包（运行时 `tt.load_subpackage` + `tt.mount_ttpkg_file` + `ProjectSettings.load_resource_pack`）。
- 关键导出参数：`Douyin/App ID`、`Canvas Resize Policy`、**`Subpackage On`（开启后 wasm 和 main pack 被打进子包）**、**`Enable iOS Hpp`（iOS 高性能+）**、`Custom Game Js`、`Remote Debugger On/Url`（可连 Godot 调试器，ws:// 局域网）、`Brotli On/Policy`（Auto/Fast=5/Size=9）、`Audio Context`（实验性，旧版抖音兼容）。
- 抖音**不允许上传 `.pck` 后缀**：SDK 自动改名 `.bin`（或 brotli 后 `.br`），Godot 代码内仍按 `.pck` 路径加载；导出 pack 须剔除 `addons/ttsdk.editor`；**暂不支持自定义导出模板**（模板由 SDK 内置/远程下发）；不支持 zip 格式 pack。

**官方兼容性矩阵（接入指引原文整理，[S02]）**：

| 条目 | 移动端 Web | 抖音小游戏 |
|---|---|---|
| Graphic API | WebGL2.0 | WebGL2.0 |
| TCP/UDP | 不支持 | 不支持 |
| 多线程 | 可选 | **不支持** |
| GDExtension | 可选 | **暂不支持**（运行时） |
| GDScript / C# | 支持 / 不支持 | 支持 / 不支持 |
| 渲染器 | Compatibility | Compatibility |
| 纹理格式 | ASTC/ETC2 | ASTC/ETC2 |
| 音频 | AudioWorklet | **ScriptProcessor**；部分旧版本不支持 STREAM |
| 键盘 / 麦克风 | IME+VirtualKeyboard / 支持 | 仅 VirtualKeyboard / **暂不支持** |
| FileAccess | IndexedDB | 包内目录只读 + `user://` 读写（空间有限） |
| HTTP / WebSocket / WebRTC | 支持 | 支持 / 支持 / **暂不支持** |
| Remote Debugger | 支持 | 支持 |
| 横竖屏 | — | **"暂时仅竖屏"**（注意：与 SDK 1.0.2"增加横屏导出支持"矛盾，指引表格疑似未更新；以最新 SDK 实测与平台审核为准） |

官方明确："小游戏运行环境目前以**移动端 Web 为基准**，请先完成移动端 Web 环境的适配（即可以在手机浏览器运行）"——这直接把**网页备份路线变成抖音路线的前置验证步骤**。[S02]

**官方已知问题（适配清单，[S04]）**：
- `LineEdit` 在 Web 平台不触发 `text_changed`/`text_submitted` 信号，**已知涉及范围：Godot 4.5**（如需玩家改名/输入兑换码，要预留 workaround）。
- 旧版 iOS 抖音（**基础库 <3.95.0.0**）AudioPlayer 仅支持 `PLAYBACK_TYPE_SAMPLE`，不支持 STREAM；官方建议无特殊混音需求一律 SAMPLE（性能与兼容性更佳）。
- 包体超限对策（官方建议）：资源分包 / CDN 下发 / brotli 压缩（谨慎，压缩率取决于资源内容）。
- 屏幕适配：`device pixel size × dpr == canvas size == framebuffer == godot viewport`；安全区域用 `tt.getSystemInfoSync` + `tt.getMenuButtonLayout`（避开刘海与胶囊按钮）。
- 加载页可部分/完全自定义（`onLoadProgress` 阶段：download → compile wasm → callmain → finished）。

### 2.3 版本核查证据链（本报告核心）

1. **官方文档**（[S02]，接入指引原文）：
   > "目前抖音小游戏仅支持**特定版本的 Godot 引擎（不支持自定义）**，未来可能会逐渐扩大适配范围。请在开发前选择合适的版本，或迁移到对应的版本。目前支持的 Godot 引擎版本如下：**Godot 4.5（推荐）**"
2. **官方插件实测**（[S13]）：`addons/ttsdk.editor/ttsdkeditor.gdextension` 含 `compatibility_minimum = "4.5"`；`plugin.cfg` author="bytedance" version="1.0.4"。
3. **官方配置接口实测**（[S14]，SDK 编辑器插件同款接口 `is.snssdk.com/service/settings/v3/?aid=247&caller_name=gameplus_uge`，2026-12-02 查询）：`godot_sdk_config.engine_templates` **仅含键 `"4.5"`**，无 4.6/4.7/3.x；模板构建目录 **`4.5.1-rc-1.0.0.12`**，四种变体 `web`（完整）/`web_2d`/`web_trim`/`web_2d_trim`（2D 裁剪），各分 debug/release，CDN `lf26-stark-cdn.bdgp.cc`，带 MD5 校验；另有 engine-adapter JS（plugin_version 1.1.27）。插件源码按编辑器 `major.minor` 取模板（`export_settings.gd`），**4.6/4.7 编辑器将取不到模板**。
4. **官方模板实测**（[S15]，2026-12-02 下载测量，Last-Modified 2026-08-27）：
   - `web_release.zip`（完整）= 6,558,448 B ≈ **6.25 MiB**
   - `web_2d_trim_release.zip` = 4,247,249 B ≈ **4.05 MiB**，内含 `godot.js` 286,679 B + **`godot.wasm.br` 4,169,467 B ≈ 3.98 MiB**
5. **Godot 版本时间线**（[S21]，GitHub API）：4.5-stable 发布于 **2025-09-15**；当前最新稳定版 **4.7.2-stable（2026-08-18）**。官方抖音支持落后最新稳定版约两个 minor。

**结论**：GDD"抖音支持 Godot 4.5、导出 tt-minigame"【已证实】。精确表述应为：**官方仅支持 Godot 4.5 系列，内置模板基于 4.5.1 定制构建（4.5.1-rc-1.0.0.12）**；文档未写明编辑器 patch 号，【推测·建议】编辑器锁定 **4.5.1.stable** 与模板基线一致（4.5.stable 理论可用，需实测）。"4.5"之外的版本走官方链路**当前不可行**。

### 2.4 微信对照（切勿与抖音混同）

- 微信官方《引擎适配概述》（[S24]，已证实）：Cocos Creator/LayaAir/Egret 为**引擎官方内置导出**；Unity/团结引擎为 **WebAssembly 转换适配**；Cocos2d-x、UE 为 WebAssembly 通用适配；**"其他原生引擎 → WebAssembly 通用适配 → 需评估"**——Godot 未被点名，即**微信无官方 Godot 适配**，全靠社区。
- 社区实测案例（[S22]，掘金 2026-11-02，微信侧）：Godot 4.7 + godothub 4.7 模板上微信小游戏；iOS 黑屏根因是**微信后台"高性能模式"未开通**（路径：游戏能力地图→研发能力→生产提效包），测试号无法开通；开通前打开过的包会被缓存成普通模式，需删除重进。
- 抖音与微信差异（[S16][S19]）：分包字段抖音 `subPackages`（驼峰）vs 微信 `subpackages`；抖音 game.json 用 `enableIOSHighPerformanceMode`，微信用 `iOSHighPerformance`；抖音目前不启用 workers（微信音频 worklet 走 workers）；微信禁 `eval`/`new Function`（Godot jsbb 动态编译需引擎源码级处理），抖音侧未见同等限制记载（未找到官方明文，需实测）。

---

## 三、社区 Godot→小游戏方案清单

GitHub API 实测（2026-12-02）；搜索 "godot douyin" 仅 1 结果、"tt-minigame godot" 0 结果、"stark-sdk godot" 0 结果。[S28]

| 项目 | Stars | 最近推送 | 许可 | 实测支持 Godot 版本 | 目标平台 | 导出原理 | 状态/关键限制 |
|---|---|---|---|---|---|---|---|
| **AnranS/godot_for_minigame** [S16] | 105 | **2026-11-30**（v0.3.4） | MIT | **4.6.1 / 4.6.3 / 4.7.2**（精确匹配认证模板，CI 三平台导出冒烟；4.6.1 内置，4.6.3/4.7.2 一键下载，Emscripten 4.0.3，2d_full） | 微信✅ 抖音✅ TikTok Native🧪beta | 编辑器插件 + **自建单线程 WebGL2 引擎模板**（去 SIMD/wasm 异常/多线程，真机 WXWebAssembly 不支持这些特性）+ JS 适配层 + MiniGameSDK（230 方法/86 信号，wx/tt/TTMinis 三宿主） | 最活跃的抖音社区方案。引擎+资源进 `engine/` 分包，主包只留 loader；**每次导出仅一个资源包，不支持自定义资源分包**；无 Thread/GDExtension/C#/WebRTC；CJK 字体必须自带子集；`user://` 每 5s+onHide 写回宿主；真机白屏两大主因：用了官方 Web 模板（wasm 特性不兼容）或基础库<3.0 取不到 GameGlobal.canvas；iPhone7 级机型 wasm 编译 8–12s；自动冒烟≠真机认证 |
| **godothub/godot-minigame** [S17] | 230 | 2026-09-15 | MIT | versions.yaml 实测：**3.6.0；4.3.0 / 4.4.0 / 4.5.1 / 4.6.2 / 4.7.0**（模板 tpz：4.5.1≈8.01MiB、4.7.0≈11.22MiB） | **仅微信**（仓库 206 个路径无任何 douyin/tt/bytedance 相关；README/topics 均为微信） | C++ 编辑器插件（GDExtension）按编辑器版本匹配/下载/缓存/解压 Release 模板；附 `skills/` 引擎源码补丁（如 4.6.2-rc core：构建与运行胶水、原生音频路由、九宫格扩展）供 AI 辅助移植 | 微信侧最活跃。模板与编辑器版本需匹配；插件为进编辑器的原生代码（有社区作者只取模板不用插件，[S22]） |
| **yuchenyang1994/godot-love-wechat** [S18] | 403 | 2026-01-28 | 无许可 | **4.3**（自编译 wasm：恢复 ScriptProcessor 音频、裁剪高级文本/webrtc/webxr/openxr/javascript_eval） | 微信 | Windows 桌面转换工具（WebView2 依赖，仅 Win11；macOS"等待开发"）+ 自编译引擎 + 文件系统定时同步 | **README 明确声明停止维护**（"本人已不研究微信小游戏了……项目就到此为止"）。配套模板仓库 godot-minigame-template（45★，2025-10-17，`threads=no` 等 custom.py）。新项目不建议 |
| **mkdevkit/godot-minigame** [S19] | 12 | 2026-07-08（创建于 2026-07-06） | MIT | 项目示例 **4.6.4**；引擎与 pck 必须**同 patch 版本**（UID 哈希不兼容会报 Unrecognized UID） | 微信 + 抖音（运行时 `wx\|\|tt`，差异只在 game.json） | Node 脚本对 Godot 4.x **标准 Web 导出产物就地改造**：8 处胶水补丁 + WebAssembly→WXWebAssembly 路由 + wxfs 替代 IndexedDB + pck 改名 zip + 分包 | 实测数据：标准 build.wasm 22MB→brotli 4.7MB；**标准 wasm 带 wasm-eh，真机/模拟器直接 CompileError**，必须换无 EH/无 SIMD 引擎（**不随仓库提供，需自备**）；微信禁 eval → jsbb 需源码级替换；总包≈19–20MB 逼近上限。生命周期短、星少，仅作参考 |
| Godot 工具箱（get.godots.app） [S27] | —（工具站，未找到 GitHub 统计） | 文档持续维护 | — | 模板随版本（文档以微信为主） | 微信（iOS 高性能文档明确"指微信小游戏"） | 模板导出 + 字体裁剪 + 分包配置 | 微信侧辅助工具；其 iOS 文档对抖音无直接效力 |
| jarjin/godot-minigame-exporter [S29] | 0 | 2026-04-21 | — | **3.6.2 mono** | 微信、抖音 | 导出器 | 极小众（Godot 3 + C# 路线），未验证，仅记录存在 |

其他相关：`prince121212/douzhan-sanguo-wxgame`（0★，2026-10-23，"斗战三国·微信小游戏，Godot 4 + Brotli 分包"）为真实游戏项目案例；`AzureSkyHuHu/godot-minigame-templates`（0★）为 godothub 模板镜像；`TEnDayF/godot-to-wechat-workflow`（0★）为 AI 工作流文档。[S28]

**抖音侧 Godot 真机公开实测报告：未找到**权威基准测试。社区博客（[S25]，2026-07-22，自称"可能是错的"）称抖音官方插件"出乎意料地友好"、首款 Godot 抖音作品《潜艇进击》2026 年 1 月发布、评级"早期 ⭐⭐⭐"——**该上架信息未能在官方渠道核实，仅作参考**。官方示例工程（douyin_godot_example_1.0.4）是最可靠的验证起点。

---

## 四、包体与运行时限制

### 4.1 官方包体限制（抖音，[S05][S06]，已证实）

| 项 | 限制 |
|---|---|
| 未配置分包 | 上传代码包总大小 ≤ **20MB** |
| 配置分包后·整体包 | ≤ **20MB**；**开通虚拟支付后 ≤30MB** |
| 单个主包 | ≤ **4MB** |
| 单个分包 | ≤ **20MB**；开通虚拟支付后 ≤30MB |
| 开放数据域 | ≤ **4MB**（类子包） |
| 分包能力门槛 | 基础库 ≥1.88.0；IDE 1.1.0+ 执行体积校验 |
| 体积计算排除 | unix dot 隐藏文件/目录、node_modules、.js.map |
| 上传文件类型白名单 | 含 `.wasm`、`.br`、`.wasm.br`、`.bin`、`.zip`、图片/音频/字体等；**`.pck` 不在白名单**（SDK 自动改名 .bin/.br） |

超限后果：预览/上传被拦截。远程资源：官方适配清单允许"分离资源包，通过 CDN 进行下发"[S04]；网络请求域名需配置白名单（Unity 文档明确，Godot 侧 HttpRequest 同样走平台域名校验，[S09][S02]）。

### 4.2 引擎 wasm 体积量级（多源实测/报告）

| 来源 | 版本/构建 | 数据 |
|---|---|---|
| **官方模板 CDN 实测** [S15] | 4.5.1-rc-1.0.0.12 web_2d_trim release | **godot.wasm.br 3.98 MiB + godot.js 0.27 MiB**；整 zip 4.05 MiB |
| **官方模板 CDN 实测** [S15] | 同上 web release（完整） | 整 zip **6.25 MiB** |
| AnranS Release 资产实测 [S16] | 4.7.2 模板 zip（含引擎+适配层） | **6.52 MiB** |
| godothub Release 资产实测 [S17] | 4.5.1 / 4.7.0 模板 tpz | 8.01 / 11.22 MiB |
| mkdevkit README [S19] | Godot 4.6.4 标准 Web 导出 | build.wasm **22MB（raw）→ brotli 4.7MB**；无 EH 兼容引擎 godot.wasm.br 6.0MB；示例总包≈19–20MB |
| 掘金微信案例 [S22] | godothub 4.7 模板 | godot.wasm 压缩后 **8.4MB** + 资源 3.8MB + 胶水 0.5MB；总包 22.6MB 被微信服务器拒（20MB 上限），压到 12.9MB |

**冲突与解法**：Godot 4 引擎 wasm（brotli 后约 4–8.5MB）**必然超 4MB 主包**（官方 2D 裁剪版 4.05MB 也略超）。解法即官方/社区一致做法：**引擎进分包**（ttsdk `Subpackage On` 把 wasm+main pack 打入子包；AnranS 默认 `engine/` 分包；mkdevkit `engine/` 分包），主包只留 game.js/loader/加载图（社区案例主包 0.4–0.63MB）。总包 20MB 下，游戏资源预算约 **≤13–15MB（压缩后）**；开虚拟支付可到 30MB。Godot 官方文档亦建议编译裁剪模板显著减小 wasm 体积 [S20]——官方已提供 web_2d_trim/web_trim 裁剪变体，2D 自走棋应选 **web_2d_trim**。

### 4.3 iOS 运行时（wasm 可行性核心）

**官方高性能模式**（[S07]，已证实）：
- 原理：利用 iOS **WKWebView**（替代无 JIT 的 JavaScriptCore 环境），使 iOS 小游戏获得 **JIT**；内测 80 分位 FPS 平均 **+69.01%**（32.53→54.98）。Unity 小游戏已默认全量开启。
- 门槛：抖音 ≥**31.6.0**、基础库 ≥**3.43.0**、iOS ≥**14.5**（2024-10 时约 96.7% 用户满足）；不满足则回落普通模式，**官方要求上线前保证两种模式均可正常运行**。
- 开启：game.json `enableIOSHighPerformanceMode: true`；判定 `GameGlobal.isIOSHighPerformanceMode`（普通模式 undefined）；vConsole 蓝色=高性能。
- 代价：运行于**非抖音进程（WebContent）**，内存限制更严——官方建议**平均 ≤800MB、峰值 ≤1.1GB**；代码必须严格模式；麦克风/相机/人脸/手势 API 不支持，video 不能 paintTo WebGL canvas；**局域网快速预览与 IDE 真机调试不支持高性能模式**（调试期性能数据不可作为运行性能参考）。
- 已知系统坑：iOS 14.x 帧率低可试 `antialias:true`；iOS 14–15.3 多 drawcall 共享 vertex/indexBuffer 的性能问题（约 6.7% 机型，主流引擎已修复，Cocos 3.8.3+ 内置）。

**官方高性能+模式**（[S08]，已证实）：
- 解决 iOS 严格内存限制与 **WebGL2 渲染兼容性**；内测：内存降 150–300MB、GPU 占用降 30%；双线程运行（渲染内存转移至抖音 App，热缓存时间可能缩短，平台仍在观察）。
- 门槛：iOS ≥14.5、抖音 ≥**32.7.0**、基础库 ≥**3.54.0.0**、IDE ≥4.3.5、cli ≥2.0.14；开启 `enableIOSHighPerformanceModePlus: true`（先保证高性能模式正常）；vConsole 红色。
- **WebGL2 兼容矩阵（官方原文，对 Godot 至关重要）**：iOS **15.0 以下不支持 WebGL2**；iOS 15.x 对 WebGL2 支持存在兼容问题（画面无法正常显示/卡顿/卡死）；iOS 15.4–16.4 默认 WebGL via Metal，性能问题；iOS 16.7–17.1 存在 WebGL context lost（切后台回来渲染异常）；iOS 16.7–17.5 部分渲染内存异常大。**官方推荐用高性能+解决**。
- ttsdk 1.0.4 导出参数 `Enable iOS Hpp` 即对接此能力 [S03][S13]。

**内存红线（Cocos 官方抖音 iOS 指南，[S23]）**：2G RAM 机型（iPhone 6s/7/8）内存限制 **1GB**、3G RAM（7P/8P/X/XR/XS Max/11）**1.4GB**，超限即被系统杀进程；基础库自身占用约 65MB；高性能模式兼容性/内存/稳定性**必须单独测试**，不能复用普通模式结果。

**对 Godot 的含义**：Godot 4 = WebGL2-only → **iOS 15 以下设备基本无法运行**（普通模式无 WebGL2；高性能模式门槛 iOS 14.5 但 WebGL2 仍受系统限制）【推测，基于 S08 官方矩阵】；iOS 15.x–17.x 各版本有渲染/内存坑，**高性能+ 是官方推荐解**。老机型 wasm 编译耗时长（AnranS：iPhone7 级 8–12s [S16]），加载页需耐心设计。Android 侧无 JIT 问题，wasm 直接运行（官方 Godot 兼容性矩阵以移动端 Web 为基准）。

### 4.4 其他运行时限制（抖音 Godot）

- **音频**：ScriptProcessor 驱动；旧基础库（<3.95.0.0）仅 SAMPLE 播放；Godot 4.3+ Web 默认 Sample 模式（无 AudioEffects/混响/多普勒/程序化音频）[S04][S20] → 音频设计按 SAMPLE 规划，BGM 注意内存。
- **字体**：小游戏无系统字体，Godot 内置后备字体仅拉丁 → **中文必须自带字体并子集化**（完整 CJK 字体十几 MB 会拖垮包体与内存；社区案例：427 字子集 111KB [S22]；AnranS 提供 pyftsubset 流程 [S16]）。本项目传统文化题材文本量大，**需尽早收集字符集**。
- **存储**：包内只读（先 `tt.mount_ttpkg_file`）；`user://` 读写但空间有限；异步排行/存档建议服务端兜底。
- **网络**：HTTP/WebSocket 支持，TCP/UDP/WebRTC 不支持 → 异步排行用 HTTPS/WSS + 自建后端或官方"抖音云"（接入指引提及一站式后端托管 [S02]）。
- **输入**：仅 VirtualKeyboard；LineEdit 信号在 4.5 Web 有已知 bug [S04]。
- **多线程/GDExtension/C#**：运行时一律不支持 → 纯 GDScript；第三方 C++ 插件不可用（编辑器侧 GDExtension 如 ttsdk.editor 不受影响）。

---

## 五、Godot 4.x Web 导出（网页 HTML5 备份路线）

Godot 官方文档（stable=4.7，[S20]，已证实）：
- Web 导出要求浏览器支持 **WebAssembly + WebGL 2.0**；Godot 4 仅 **Compatibility** 渲染器可上 Web（Forward+/Mobile 不支持，无 WebGPU）；**C# 项目无法导出 Web**（Godot 4）。
- **单线程导出自 4.3 起为默认与推荐**：多线程需 SharedArrayBuffer + 完整跨源隔离（COOP:same-origin / COEP:require-corp，意味着不能挂广告/第三方集成）；单线程"在 macOS 和 iOS 上表现很好"（多线程在这两处历来有兼容问题），且更适合 itch.io/Poki/CrazyGames 等发行环境。
- **Safari 的 WebGL2 支持有若干独有问题**，官方建议尽量用 Chromium/Firefox；移动端可跑但有 caveats：性能远低于原生导出，建议编译裁剪模板减小 wasm 体积、用 Feature tags 做低端设置。
- 音频默认 Sample（Web Audio API），低延迟但无音效处理；Stream 模式延迟升高（单线程下尤甚）。
- 其余限制：HTTPS 安全上下文；`user://` 持久化依赖 IndexedDB/cookie 允许；后台标签页暂停 `_process`；全屏/鼠标捕获需用户输入事件触发；自动播放需用户手势解锁；低层网络不可用（仅 HTTP/WebSocket/WebRTC）。
- iOS Safari 自 iOS 15 起提供 WebGL2（社区通说，官方抖音文档亦证 iOS<15.0 无 WebGL2 [S08][S22]）；iOS 15.x–17.x 的 WebGL2  quirks 见 §4.3。

**结论**：网页备份路线技术上成熟可行，**单线程 + gl_compatibility + 裁剪模板**是移动浏览器最佳实践；且官方抖音接入指引要求"先在手机浏览器跑通"——**Web 导出验证就是抖音适配的第一步**，两条路线天然共用。若抖音锁 4.5.1，Web 备份同用 4.5.1 即可（4.5 同样具备单线程默认导出），无需 4.7。

---

## 六、版本决策表

| # | 路线 | 引擎×版本 | 证据强度 | 成熟度 | 主要风险 | 判定 |
|---|---|---|---|---|---|---|
| A | **抖音官方 ttsdk 1.0.4 → tt-minigame** | **Godot 4.5.1.stable**（官方模板 4.5.1-rc-1.0.0.12，web_2d_trim） | 【已证实】官方文档+SDK+配置接口+模板实测 [S02–S04][S13–S15] | 官方但早期（1.0.x，约 1 年） | 版本锁死 4.5；iOS 高性能/+ 适配与真机验证成本；总包 20MB；指引"仅竖屏"与 SDK 横屏导出矛盾待实测；LineEdit 4.5 bug | ✅ **首选**（与本项目 2D/竖屏/gl_compatibility 现状完全吻合） |
| B | AnranS 社区插件 → 抖音/微信/TikTok | Godot **4.6.1 / 4.6.3 / 4.7.2**（精确匹配） | 【已证实】仓库/Release/CI 实证；社区性质 [S16] | 活跃（v0.3.4，2026-11-30），105★，MIT | 社区维护、非官方背书；无自定义资源分包；真机认证自理；TikTok 仅 beta | 备选：需要 4.6/4.7 特性或"三平台一套工程"时的主路线 |
| C | godothub 插件 → **微信** | Godot 3.6 / 4.3–4.7（含 4.5.1） | 【已证实】versions.yaml/Release 实测 [S17] | 230★，活跃至 2026-09 | **不支持抖音**；微信 iOS 高性能需后台开通（测试号不可）[S22] | 微信备份路线首选 |
| D | godot-love-wechat → 微信 | Godot 4.3 | 【已证实】README 停更声明 [S18] | 403★ 但**已停止维护**，仅 Win11 | 版本旧、无许可、无维护 | 不建议新项目 |
| E | mkdevkit 转换脚本 → 微信/抖音 | 4.6.4（示例），引擎需自备无 EH 构建 | 【已证实】README [S19] | 12★，生命周期短 | wasm-eh/eval/UID 同 patch 等硬坑；引擎不随仓库 | 仅作原理参考 |
| F | **Godot Web 导出（HTML5 备份）** | **4.5.1**（与抖音同版本）或 4.7.2 | 【已证实】官方文档 [S20][S21] | 成熟（4.3+ 单线程默认） | iOS Safari WebGL2 quirks；移动性能 caveats；4.7 与抖音 4.5 形成双版本维护 | ✅ 可行；**建议与抖音统一 4.5.1** |
| G | Cocos Creator 3.8 LTS 重写 → 抖音/微信 | Cocos 3.8（双平台官方内置导出） | 【已证实】[S10][S23] | 小游戏侧最成熟 | GDScript→TypeScript 重写、场景/资源重建、团队学习成本；轻度 2D 玩法重写量可控（定性判断，未量化） | 风险厌恶型备选 |
| H | Unity/团结 TTSDK 重写 → 抖音 | Unity 2021+/团结（TTSDK ≥6.6.3 新包体） | 【已证实】[S09] | 成熟但重 | 包体/启动耗时显著大于 Godot/Cocos；重写成本最高；必须性能模式 | 轻度自走棋**不建议** |

---

## 七、风险与建议

### 7.1 风险清单（按影响排序）

1. **版本锁定与生态年轻**（高）：官方只支持 4.5 系列，"未来可能扩大适配范围"无时间表 [S02]；4.6/4.7 的新特性（如 4.7 的 Android GABE 等）与抖音路线无缘。若官方长期不扩版，社区方案（AnranS）是唯一的"新版本上抖音"通道，但其真机成熟度需自行验证。
2. **iOS 运行时**（高）：WebGL2-only + iOS 各版本渲染/内存坑（§4.3）；高性能模式内存红线（2G RAM 机型 1GB）；真机调试/局域网预览不支持高性能模式 → 验证流程只能靠预览码/体验版 + vConsole，迭代慢；老机型 wasm 编译 8–12s。
3. **包体预算**（中）：总包 20MB（虚拟支付 30MB）；引擎 ~4–6.3MB 后资源余量 ~13–15MB；中文字体、音频（SAMPLE 模式全量入内存）、传统文化题材美术是主要消耗。需从 MVP 起建立包体预算与 CI 检查（社区案例：总包 22.6MB 被拒后两轮压缩到 12.9MB [S22]）。
4. **发布资质与主体**（中，长周期）：官方入驻文档显示**个人主体（身份证）可创建"小玩法/小游戏/小程序"**，企业/个体工商户需对公验证（个体户需对公账户）[S11][S12]；小游戏上线前需**作品备案 + ICP 备案**（官方接入指引明确 [S02]）。社区报告（2026）称个人主体仅纯广告（IAA）变现、**虚拟支付需企业/个体户**，软著基本必备且主体/名称须与账号一致，IAP 需版号 [S30]。注意：V2EX 2025 年"个人只能做直播小玩法"的说法与当前官方入驻文档不一致，以官方文档+后台实测为准 [S26][S11]。**虚拟支付直接关系 30MB 包体上限**，若资源超 20MB 则被迫走企业/个体户+版号路径。
5. **官方文档内部矛盾/已知 bug**（低-中）：横竖屏表述矛盾（§2.2）；LineEdit 信号 bug（4.5）；旧基础库音频 SAMPLE 限制。均可规避但需预留工作量。
6. **抖音侧 Godot 公开真机案例稀少**（中）：未找到权威真机基准；官方示例工程是最低成本验证手段。博客宣称的首款上架作品未经核实 [S25]。

### 7.2 建议（结合项目现状）

项目 `project.godot` 已按 **4.5 features + gl_compatibility + 竖屏 360×640** 配置——与官方抖音适配面完全一致，**无需改架构**。

1. **锁定 Godot 4.5.1.stable**（官方模板基线 4.5.1；4.5.stable 需实测确认），网页备份同版本单线程导出，消除双版本沟壑。GDD 中"Godot 4.7（网页备份）"建议改为"4.5.1（与抖音同源）"，或明确接受双版本成本。
2. **先做 1–2 天导出 spike，再全面开发**：
   - 装官方 ttsdk 1.0.4 + 示例工程 → `tt-minigame` 导出（**web_2d_trim 模板 + Subpackage On + Brotli Auto + Enable iOS Hpp**）→ 抖音开发者工具（最新版；高性能+ 需基础库 ≥3.54.0.0、抖音 ≥32.7.0）。
   - Android 真机 + iOS 真机各跑通一遍（iOS 用预览/体验版+vConsole，勿用真机调试/局域网预览验高性能）；确认 `GameGlobal.isIOSHighPerformanceMode(Plus)`。
   - 量包体：主包 ≤4MB、总包 ≤20MB；跑通 `load_subpackage`/`mount_ttpkg_file`/`user://` 存档写回。
   - 验证音频 SAMPLE、中文字体子集、LineEdit workaround（若需要）。
3. **资源纪律从 MVP 开始**：字符集收集→pyftsubset 字体子集；贴图有损压缩/ASTC；音频 q 值与时长预算；大资源走 CDN（官方允许）；把包体检查写进构建脚本。
4. **资质并行启动**（长周期项）：确定变现模式（IAA→个人主体可起步；IAP/虚拟支付→个体户/企业+对公+软著+版号）；软著、作品备案、ICP 提前办理；后端排行用 HTTPS/WSS（自建或抖音云）。
5. **保留 B 计划**：若 spike 暴露官方链路不可接受的坑（尤其 iOS），切换 AnranS v0.3.4（4.6.3/4.7.2，抖音✅）并预算真机验证时间；若团队决定彻底规避 Godot 小游戏风险，Cocos Creator 3.8 LTS 重写是双平台官方支持的最稳路线（轻度 2D 自走棋重写量可控）。**不建议** Unity 重写（对轻度玩法过重）或押注官方短期扩版。
6. **微信备份**：若日后上微信，用 godothub（4.5.1 模板现成）或 AnranS 同源导出；提前注册微信小游戏账号（"游戏"类目注册时选定不可改）并申请 iOS 高性能模式（测试号不可开通）[S22][S17][S16]。

---

## 八、来源清单（访问日期均为 2026-12-02）

**抖音开放平台官方文档（curl 直抓原文，已证实）**
- [S01] 小游戏平台引擎适配说明：https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/guide/game-engine/engine-adaptation-instructions
- [S02] Godot 接入指引（版本声明/兼容性矩阵/备案/抖音云）：https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/guide/game-engine/godot/godot-engine-integration-guide
- [S03] Godot SDK 使用说明（版本表/导出参数/分包/brotli）：https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/guide/game-engine/godot/sdk-usage-guide
- [S04] Godot 适配清单（已知问题/包体对策/文件访问）：https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/guide/game-engine/godot/adaptation-checklist
- [S05] 代码包（分包体积限制）：https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/guide/basic-function/subpackages/introduction
- [S06] 开发指南（体积限制/文件类型白名单/运行环境）：https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/guide/dev-guide/bytedance-mini-game
- [S07] 高性能模式：https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/guide/performance-optimization-both/performance-optimization/high-performance-mode
- [S08] 高性能+模式（WebGL2 兼容矩阵）：https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/guide/performance-optimization-both/performance-optimization/high-performance-plus-mode
- [S09] Unity 包体格式更新（TTSDK/旧 StarkSDK 迁移/性能模式/Data CDN）：https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/guide/game-engine/rd-to-SCgame/unity-game-access/install-connect/unity-new
- [S10] Cocos/Laya/Egret 引擎适配：https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/develop/guide/game-engine/cocos-laya-egret
- [S11] 入驻开发者平台（主体类型表：个人可创建小玩法/小游戏/小程序）：https://developer.open-douyin.com/docs/resource/zh-CN/developer/join/join-into-developer-platform
- [S12] 注册与入驻（小游戏）：https://developer.open-douyin.com/docs/resource/zh-CN/mini-game/guide/minigame/register

**官方发行物/接口实测（已证实·实测）**
- [S13] 官方 SDK zip：https://p9-douyin-open.byteimg.com/tos-cn-i-9nona0m7ha/16021fc9d036420c98fa513ee9c3480a~tplv-9nona0m7ha-image.image （douyin_godot_sdk_1.0.4_6573599.zip，2,077,832 B；plugin.cfg author=bytedance；ttsdkeditor.gdextension compatibility_minimum="4.5"；export_templates.gd 远程模板+MD5+按 major.minor 缓存）
- [S14] SDK 同款配置接口：https://is.snssdk.com/service/settings/v3/?aid=247&caller_name=gameplus_uge&device_id=…（godot_sdk_config.engine_templates 仅 "4.5"；构建 4.5.1-rc-1.0.0.12；web/web_2d/web_trim/web_2d_trim；engine-adapter plugin_version 1.1.27）
- [S15] 官方模板 CDN：https://lf26-stark-cdn.bdgp.cc/obj/game-res-cn/godot/templates/web/4.5.1-rc-1.0.0.12/web_release.zip （6,558,448 B）；…/web_2d_trim_release.zip（4,247,249 B；godot.wasm.br 4,169,467 B + godot.js 286,679 B；Last-Modified 2026-08-27）

**GitHub（API 实测元数据 + README/源码，已证实）**
- [S16] https://github.com/AnranS/godot_for_minigame （105★，MIT，pushed 2026-11-30，v0.3.4；README + docs/USAGE_zh.md + releases 资产尺寸；模板 4.6.1/4.6.3/4.7.2）
- [S17] https://github.com/godothub/godot-minigame （230★，MIT，pushed 2026-09-15；versions.yaml：3.6.0/4.3.0/4.4.0/4.5.1/4.6.2/4.7.0；仓库树无 douyin/tt 路径；skills/patches 引擎源码补丁）
- [S18] https://github.com/yuchenyang1994/godot-love-wechat （403★，无许可，pushed 2026-01-28，README 停更声明，Godot 4.3）；https://github.com/yuchenyang1994/godot-minigame-template （45★，pushed 2025-10-17，threads=no 编译配置）
- [S19] https://github.com/mkdevkit/godot-minigame （12★，MIT，pushed 2026-07-08；4.6.4；wasm 22MB→br 4.7MB；wasm-eh/eval/UID 限制）
- [S21] https://api.github.com/repos/godotengine/godot/releases （4.5-stable 2025-09-15；latest 4.7.2-stable 2026-08-18）
- [S28] GitHub 搜索 API："godot douyin"=1（AnranS）；"tt-minigame godot"=0；"stark-sdk godot"=0；"godot 微信小游戏"=7（含 [S29] jarjin/godot-minigame-exporter，0★，2026-04-21，Godot 3.6.2 mono 微信/抖音导出器）

**Godot 官方文档（已证实）**
- [S20] Exporting for the Web（stable=4.7）：https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html

**引擎官方/社区（分级标注）**
- [S22] 掘金 ZzT《vibe coding 做小游戏·问题排查篇》2026-11-02【社区报告，微信案例】：https://juejin.cn/post/7703007994456260642 （Godot 4.7+godothub 模板；wasm 压缩后 8.4MB；20MB 服务器上限；iOS 高性能模式后台开通/缓存坑；字体子集 427 字 111KB）
- [S23] Cocos Creator 3.8《iOS 抖音小游戏内存与性能优化指南》【引擎官方文档，已证实】：https://docs.cocos.com/creator/3.8/manual/zh/editor/publish/bytedance-ios-optimize.html （2G RAM→1GB / 3G RAM→1.4GB 红线；基础库 ~65MB；高性能模式需单独测试）
- [S24] 微信官方《引擎适配概述》【已证实】：https://developers.weixin.qq.com/minigame/dev/guide/game-engine/engine-overview.html （其他原生引擎→WebAssembly 通用适配→需评估；Godot 未点名）
- [S25] teamtime.cc《Godot 引擎六平台支持全景分析（2026-07）》2026-07-22【社区报告，低置信，作者自注"可能是错的"】：https://www.teamtime.cc/blog/2026/2026-07-22-godot-platform-analysis （抖音官方插件✅/早期；《潜艇进击》2026-01 上架说**未核实**）
- [S26] V2EX《[Godot] 抖音小游戏有 v 友接过吗》2025-07-18（末回复 2026-03-28）【社区报告，部分说法与现行官方文档冲突】：https://global.v2ex.co/t/1146069
- [S27] Godot 工具箱《小游戏 iOS 真机运行》【社区工具文档，微信语境】：https://get.godots.app/docs/app/ios
- [S30] 小游戏资质类社区文章（2026，搜索摘要，未逐篇全文核验）【社区报告】：https://zhuanlan.zhihu.com/p/2035746369894400050 ；https://www.pinlekeji.com/wiki/developer-qualification-comparison.html ；https://www.miniappmarket.com/docs/platforms/douyin-mini-game （个人主体 IAA-only/虚拟支付需企业个体户/软著/备案/版号；其中"抖音无官方云开发"说法与官方接入指引"抖音云"矛盾，以官方为准）

---

## 附录：关键原始证据摘录

**A. 官方接入指引版本声明（[S02] 原文）**
> 目前抖音小游戏仅支持特定版本的 Godot 引擎（不支持自定义），未来可能会逐渐扩大适配范围。请在开发前选择合适的版本，或迁移到对应的版本。目前支持的 Godot 引擎版本如下：
> • Godot 4.5（推荐）

**B. 官方配置接口返回（[S14]，2026-12-02 实测，节选）**
```json
"engine_templates": {
  "4.5": {
    "web":           { "release": { "url": "https://lf26-stark-cdn.bdgp.cc/obj/game-res-cn/godot/templates/web/4.5.1-rc-1.0.0.12/web_release.zip",           "md5": "da443fb53f59b365fd798429de5ff381" } },
    "web_2d_trim":   { "release": { "url": ".../4.5.1-rc-1.0.0.12/web_2d_trim_release.zip",   "md5": "da782e2e35bacc4ff2ddf320a26b17f0" } }
  }
},
"plugin_download_url": "https://lf26-stark-cdn.bdgp.cc/obj/game-res-cn/godot/js/engine-adapter/1.1/index.1954a1.js",
"plugin_version": "1.1.27"
```
（实测返回中 engine_templates 仅 "4.5" 一个键；web/web_2d/web_trim/web_2d_trim 四变体各含 debug/release。）

**C. 官方插件 GDExtension（[S13]，zip 内原文）**
```ini
[configuration]
entry_symbol = "ttsdkeditor_library_init"
compatibility_minimum = "4.5"
reloadable=true
```

**D. 官方 2D 裁剪模板内容（[S15]，实测）**
```
godot.js       286,679 B
godot.wasm.br  4,169,467 B   (≈3.98 MiB)
zip 总计       4,247,249 B   (≈4.05 MiB，略超 4MB 主包上限 → 需 Subpackage On)
```

**E. 证据留存**：官方文档 HTML/提取文本、SDK zip、模板 zip、配置接口 JSON、GitHub README 等原始文件留存于本次会话工作目录 `C:\Users\wxb\AppData\Roaming\orca\chat-scratch\38d683c7045c788c0fa29fb6a788db58\`（dy_*.html/*_text.txt、sdk_dl/、anrans_usage_zh.md 等）；该目录为会话临时区，如需长期留档请另行归档。本报告为项目内唯一新增文件。