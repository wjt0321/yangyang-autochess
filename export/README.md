# export/ 导出产物与预设

**路线已定（research/R01 三重实测核查）**：Godot **4.5.1.stable** + 抖音官方 ttsdk 1.0.4 → `tt-minigame` 导出。

## 网页导出预设（已落地 · T4）

项目根目录 `export_presets.cfg` 提供 **Web** 预设（网页备份链路）：

| 项 | 取值 | 依据 |
|---|---|---|
| 平台 / 单线程 | `Web` / `variant/thread_support=false` | 4.5 Web 禁线程，R01 坑位「仅 VirtualKeyboard、无多线程」 |
| 渲染 | `gl_compatibility`（项目设置，非预设项） | `project.godot` 已锁定；**该文件唯一写者是 T6，T4 禁触** |
| 纹理压缩 | `vram_texture_compression/for_mobile=true`（ETC2/ASTC），`for_desktop=false` | 4.5 默认档 |
| 画布 | `html/canvas_resize_policy=2`（自适应，手机浏览器竖屏） | 逻辑分辨率 360×640 |
| 脚本 | `script_export_mode=2`（压缩二进制 token） | 网页包体积 |
| 体积 | `exclude_filter="*/style_anchor/*"` | style_anchor 是风格参考图 + 生成脚本（~21MB），运行时不引用，剔出网页包 |
| 产物路径 | `export/builds/web/index.html`（`export/builds/` 已 gitignore） | 产物不混入源码目录 |

**模板状态（本机）**：只安装了 `4.6.3.stable` 导出模板，**4.5.1 模板缺失**，因此 `--export-release "Web"` 会在打包阶段报「找不到导出模板」，而非预设错误——预设本身已用 Godot 4.5.1 校验通过（见 PR 描述的预设校验输出）。装模板后即可产出：

```
D:\mydev\games\Godot_v4.5.1-stable_win64.exe --headless --path <项目> --export-release "Web"
```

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
- 网页端 localStorage 受浏览器隐私模式 / 配额限制；`platform/web/web_storage.gd` 在写入失败时回退内存字典并打印标注。

导出产物统一放本目录，不混入源码目录。
