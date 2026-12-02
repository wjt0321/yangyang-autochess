# export/ 导出产物与预设

**路线已定（research/R01 三重实测核查）**：Godot **4.5.1.stable** + 抖音官方 ttsdk 1.0.4 → `tt-minigame` 导出。

## 导出预设待办（接入 ttsdk 后配置）

- 安装官方 `addons/ttsdk` + `addons/ttsdk.editor`（抖音开放平台文档页附件，author=bytedance）。
- 导出平台选 `tt-minigame` / `tt-minigame-subpackage`；**Subpackage On 必开**（2D 裁剪引擎 wasm.br≈3.98MB，主包限 4MB）。
- 模板变体选 `web_2d_trim`（2D 裁剪，release）；渲染 gl_compatibility、单线程、竖屏。
- iOS：`Enable iOS Hpp`（高性能+），先保证高性能模式正常；上线前高性能/普通双模式均须可运行。
- 网页备份：同 4.5.1 单线程 Web 导出，先在手机浏览器跑通（官方接入指引要求）。

## 已知坑位

- 4.5 Web 平台 LineEdit 不触发 text_changed/text_submitted（改名/兑换码需 workaround）。
- 仅 VirtualKeyboard 输入；无运行时 GDExtension/C#/多线程。
- 官方文档横竖屏表述有矛盾，真机 spike 时实测。

导出产物统一放本目录，不混入源码目录。