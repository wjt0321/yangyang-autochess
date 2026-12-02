# T7 资产解析器与占位挂载（asset_resolver）

分支：`feat/t7-asset-resolver`｜估时 0.5–1d｜所有权：`core/assets/asset_resolver.gd`（新建）、`assets/sprites/common/*`、`characters/*.json` 的 assets/art_direction 字段｜禁触：characters stats/技能字段（设计冻结）、ui/。

## 目标
清单编号→资源路径的统一解析层：配置只写素材 ID（GDD §10 纪律），缺失回退占位 + 阵营 tint；为正式资产入库（S4 挂载）留接口。

## 规格
- `resolve(asset_id:String) -> Texture2D`：解析 `<ID>/A4/sheet01` 等编号→`assets/sprites/<ID>/sheet.png`；A2/A3/A8 同构映射 codex/cards/icons。
- 回退链：正式文件 → `COM-SPR-001` 占位 svg × 阵营 tint（modulate 用 camp_color）→ 报错日志不崩。
- 预加载缓存（Dictionary ID→Texture），禁每帧 load；AudioLibrary 式缓存纪律同理。
- 登记接口：`register(asset_id, path)` 供 S4 入库脚本调用；清单文件 `assets/ASSET_INVENTORY.md` 为编号真相源（只读引用）。
- characters JSON：仅允许补 assets 字段指向新编号（如 sprite_sheet 从 common_placeholder_sheep 改 ID 编号制），art_direction 不动（锚暂定）。

## 验收
1. 无头：10 角色 resolve 全回退占位且 tint 色 = camp_color；register 后 resolve 命中新路径。
2. 缓存：同 ID 二次 resolve 同实例（is_same）。
3. characters stats/技能字段零 diff（git diff 自查贴 PR）。
4. 不引入平台 SDK；EOF 换行。

## 交付
实装 + PR（含回退/缓存断言与字段 diff 自查）。