# T6 元 UI 与本地存档（main_menu / codex / save_manager）

分支：`feat/t6-ui-meta-save`｜估时 1d｜所有权：`ui/main_menu.{gd,tscn}`、`ui/codex.{gd,tscn}`、`core/save/save_manager.gd`（新建）、`project.godot`（唯一写者）｜禁触：ui/game 等 T5 文件。

## 目标
主菜单→对局入口→图鉴→本地存档闭环；存档 schema 落地 A9（图鉴收集记录：每角色本地最高星级/最佳分数）。

## 规格
- save_manager：JSON 文件存档（user://save.json），schema `{version, best_score, characters:{<ID>:{max_star, best_score, unlocked}}, settings:{volume}}`；迁移钩子 version 字段。
- 注册 AutoLoad `SaveManager`（project.godot 唯一写者本任务）；core 层不引用平台 SDK（本地文件 IO 属 core 允许）。
- 图鉴：10 角色条目读 DataRegistry；立绘经 AssetResolver（缺失回退占位）；文案用 JSON personality/quote/title_source（合规：称号保留典籍专名、无功效宣称）。
- 主菜单：继续/新对局/图鉴/设置（音量占位）；玄学赛博暗色 UI 基调（#0A0A12/#141B2E + 阵营 neon accent）。
- 结算后写存档经 T2 match_finished 信号消费（只读消费，不改 T2 文件）。

## 验收
1. 无头：写档→重启进程→读档一致（临时场景两阶段断言）；schema version 迁移旧档不崩。
2. 图鉴 10 条目全显示、最高星级回写正确。
3. project.godot diff 仅 autoload 行；EOF 换行；LabelSettings 纪律。
4. 与 T5 文件零冲突（PR 前 rebase main 检查）。

## 交付
实装 + PR（含存档回环证据与 schema 文档段）。