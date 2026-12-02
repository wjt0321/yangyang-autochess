# T4 平台接口与网页导出（platform/web + export preset）

分支：`feat/t4-platform-web-export`｜估时 0.5d｜所有权：`platform/platform_interface.gd`、`platform/web/*`、`export_presets.cfg`（新建）｜禁触：platform/douyin/（注册门未过）、project.godot。

## 目标
网页备份链路可导出：PlatformInterface 契约完善 + web 实现（本地存档 localStorage 桥接 / 排行榜 stub）+ 单线程 gl_compatibility 导出预设。

## 规格
- 接口按总纲契约；web 实现：save_local/load_local 走 JavaScriptBridge（单线程 eval，禁线程）；login/submit_score/fetch_leaderboard 返回 stub 成功+本地回显（服务端不在 MVP）。
- 导出预设：web、单线程、gl_compatibility、纹理格式 ETC2/ASTC 按 4.5 默认；主包体积意识（MVP 不接抖音分包）。
- PlatformManager 按 feature tag 选实现（web vs douyin stub）；core 零 SDK。
- 抖音 impl 保持 stub 不动；R01 约束（4.5 系列/分包/iOS 高性能）写入 export/README 备注即可，不改实现。

## 验收
1. 无头：PlatformManager 在 web feature 下选 web 实现；save/load 回环一致（JavaScriptBridge 无头不可用时回退内存字典并标注）。
2. `--headless --export-release "Web"` 能产出（模板缺失时 PR 注明并给预设校验输出，不阻塞合并）。
3. 接口签名与总纲契约逐字一致；douyin 目录零 diff。

## 交付
实装 + export_presets.cfg + PR（含导出日志或模板缺失说明）。