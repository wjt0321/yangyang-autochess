# T5 战斗 UI 闭环（game / shop_card / settlement）

分支：`feat/t5-ui-battle`｜估时 1–2d｜所有权：`ui/game.{gd,tscn}`、`ui/shop_card.{gd,tscn}`、`ui/settlement.{gd,tscn}`｜禁触：core/ 全部、main_menu/codex。

## 目标
把占位 UI 接上 T1–T3 真实逻辑：购棋→板凳→布阵→开战→结算 overlays 全闭环，360×640 逻辑分辨率（cell 64、bench 48、卡 64×96、按钮 88×28 现有规格保留）。

## 规格
- 只消费总纲信号契约；T1–T3 未合并期间用 stub 发射器并行开发，集成期切换真实 MatchController。
- 取图只经 `AssetResolver.resolve(asset_id)`（T7）；T7 未合并时临时直连占位 svg 并在 PR 标注切换点。
- 商店卡：费用框/星级槽为引擎叠加层（GDD A3 独立叠加层纪律），卡面图不 baked UI。
- 结算：分数分解展示（胜/血量/效率/羁绊/星级），再来一局回准备态。
- 触屏优先：点击格布阵、长按取消；鼠标兼容保留。
- 主题字号 LabelSettings；EOF 换行；禁 theme_override_font_sizes。

## 验收
1. 手动点击闭环：购 3 棋→布阵→开战→结算→再来一局，无报错（PR 附步骤录屏或截图序列）。
2. 无头 smoke：实例化 game.tscn + stub 信号序列跑通状态迁移。
3. 分辨率：360×640 与 720×1280 override 下布局不溢出不裁切。
4. core/ 零 diff；信号消费与契约逐字一致。

## 交付
实装 + PR（含闭环证据与 stub→真实切换点清单）。