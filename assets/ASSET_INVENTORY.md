# 资产活清单（ASSET INVENTORY）

> 状态：**活清单 v0.1（2026-12-02 建）**｜冻结门：**MVP 完成后冻结终版**并同步升级 GDD 归档（主人 2026-12-02：时机不确定，主会话判断现在建骨架供拆分任务与生产引用，MVP 后冻结）。
> 编号体系沿用 GDD v0.2 §10（归档：`docs/archive/羊羊自走棋_GDD_v0.2.md`）。配置内只写素材 ID，禁硬编码路径。
> 状态图例：✅ 已入库｜🟡 占位/部分｜⬜ 待产｜🔒 阻塞（门未过）。
> 状态列维护规则：状态列由 `tools/asset_intake.py update-inventory --asset-id <编号>` 维护；⬜→✅ 仅在该资产 QC 人工判定项全部通过、`AssetResolver.resolve` 命中正式路径（fallback=false / tint=WHITE）、落盘为真 PNG 且 `.import` 关键项与风格锚一致之后才可置 ✅。工具不自动判图，QC 判定须由人工用 `asset_intake.py qc` 录入。
> **例外（A9，2026-12-05 T28 起）**：A9 的载体是**存档数据**而非图片资产（GDD §10.3「图鉴收集记录 / 存档数据 / 本地最高星级」），上述图片判据（QC 判图 / 真 PNG / `.import` 关键项 / 风格锚一致）**均不适用**。A9 置 ✅ 的判据 = 写档链路端到端可用 **且** 有断言覆盖（现为 G25 21 条，见 §2 末 A9 说明）。
> 环境复核（2026-12-06 B 档实测）：Pillow 12.2.0 / numpy 2.4.2 / scipy 1.18.0 均已安装，`tools/asset_intake.py` 与 `tools/asset_intake_hd.py` 均可正常 import；本次 §2 的 20 个 A2/A3 单元格即由 `update-inventory` 写入（此前 2026-12-05 T26 记录的「未装 Pillow、工具跑不起来」已过期）。⚠️ 仍受限：`qc` 子命令只认 `asset_intake.py` 自建的 `intake_report.json`，而 HD 管线（`asset_intake_hd.py`）不写该报告 → HD 资产的人工 QC 判定无法用 `qc` 录入，只能记在 §2 的说明里。另：`STATUS_WIP` 现为 🟡（U+1F7E1），与本清单图例一致（T44 已修正，原 ⚡ U+26A1 不再存在）。

## 1. 编号规则

- 角色 ID：`YZ-<阵营码>-<职业码>-<三位序号>`（阵营 QL/QH/BH/XW/MT；职业 GRD/CHG/ARC/HRD/SCT/MGE/ASA）。
- 资产编号：`<角色ID>/<A类别>/<变体>`，如 `YZ-QL-CHG-001/A4/sheet01`；皮肤变体目录后缀 `_sk01`；星级徽章/光环/边框为独立叠加层不复制整帧。
- 通用资产：`COM-<类别>-<三位序号>`（类别 SPR/FX/AU/UI/SC）。
- 风格锚：`ANCH-<三位序号>`（暂定状态显式标注）。
- 类别 A1–A9 见 GDD §10.3：A1 机制数据 / A2 图鉴立绘 / A3 商店卡面 / A4 棋盘精灵 / A5 动态帧 / A6 角色特效 / A7 音效语音 / A8 图标 / A9 图鉴收集记录。

## 2. 单角色矩阵（10 只）

| 角色 ID | 名 / 营·职 | A1 | A2 | A3 | A4 | A5 | A6 | A7 | A8 | A9 |
|---|---|---|---|---|---|---|---|---|---|---|
| YZ-QL-CHG-001 | 青角羊·木·冲锋 | ✅ | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ |
| YZ-QL-SCT-001 | 林驹羊·木·斥候 | ✅ | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ |
| YZ-QL-ARC-001 | 赤尾羊·木·射手 | ✅ | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ |
| YZ-QH-MGE-001 | 朱羽羊·火·法师 | ✅ | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ |
| YZ-QH-ARC-002 | 鬼金羊·火·射手 | ✅ | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ |
| YZ-XW-GRD-001 | 霜牙羊·水·守卫 | ✅ | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ |
| YZ-XW-MGE-001 | 星目羊·水·法师 | ✅ | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ |
| YZ-BH-ASA-001 | 金威羊·金·突击 | ✅ | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ |
| YZ-MT-HRD-001 | 归牧羊·土·牧者 | ✅ | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ |
| YZ-MT-GRD-001 | 麟甲羊·土·守卫 | ✅ | ✅ | ✅ | ✅ | ⬜ | ⬜ | ⬜ | ⬜ | ✅ |

- ~~A4 🟡 = 通用占位 `COM-SPR-001` + 引擎阵营 tint；正式 sheet 待锚终定后生产。~~ **（2026-12-05 T43 删除：与下一行自相矛盾 —— 上表 A4 列 10 只全为 ✅，且锚已由主人 2026-12-04 拍板。此行是 T24 之前的遗留说明，已过期。）**
- **A4 已于 T24 换为高清插画风（256×256）**：锚图 = `assets/style_anchor/mmx_probe/hd_anchor_A_cel_2101.png`
  （赛璐璐，主人 2026-12-04 拍板），落地尺寸 256×256（显示框最大 = `ui/battle_stage.gd` `ART_SIZE := 104.0`，
  2× 迁移后）。旧的 52×52 像素精灵全部作废。
  入库工具 = `tools/asset_intake_hd.py`（**不量化 / 不块对齐降采样**；墨线屏障抠图 + 脚底裁切 + 地面特效屏蔽）。
  生产口径与 QC 记录见 `docs/tasks/t14-asset-production.md` §HD 口径。
- **A2 / A3 已于 2026-12-06（B 档）入库，各 10 张**：A2 图鉴立绘 = **256×256**（显示框 `ui/codex.tscn` Portrait `custom_minimum_size` 192×192）；A3 商店卡面 = **320×224**（卡面 `ui/shop_card.tscn` 的 `Art` 框实测 120×84 = 10:7，故按 10:7 出图；**不用** `asset_intake_hd.py` 的 `HD_TARGET_SIZES` A3 默认 256×256 —— 正方形会在 120×84 框里被 letterbox 成 84×84，白丢一半宽度）。
  生产方式 = magpie-image（`minimax-cn/MiniMax-H3-Image`）以对应 A4 的 1024 源图为 `reference_images` 做图生图：A2 = 全身正面立姿、A3 = 腰上取景。源图存 `assets/style_anchor/hd_batch/a2/` 与 `.../a3/`。
  **A3 源图入库前在底部补 64px 背景色**（`a3_<ID>_<v>_pad.jpg`）：腰上取景会让身体贴到画幅下边，抠图的边界洪水填充会从下边吃进躯干（实测朱羽羊躯干被吃空、另 8 张底边被啃出缺口）；补边后主体底边成为高对比墨线屏障，10 张抠图全部完整。
  入库命令 = `python tools/asset_intake_hd.py batch --manifest assets/style_anchor/hd_batch/hd_intake_manifest_b.json`；21 项（A2×10 + A3×10 + 麟甲羊 A4 重出）的机械校验 / `.import` 关键项 / 无头 resolve 断言全部通过。
  人工 QC（`assets/QC_CHECKLIST.md` 13 项逐张放大目检）：10 张 A2 + 10 张 A3 全部通过。**已知偏差（非本次引入）**：① 武器/面甲与 `art_direction` 的差异沿袭自 A4 源图（A4 本身即无弓/无爪/无面甲），A2/A3 与 A4 一致；② 朱羽羊、麟甲羊两张的画风比其余 8 只更扁平（模型重绘时降了细节）；③ 麟甲羊 A4 保留橙色描边辉光与脚下地面反光，与旧版持平。
- **麟甲羊 A4 已按 `art_direction.horns`（鹿角状独角）重出**：新源 `assets/style_anchor/hd_batch/hd_YZ-MT-GRD-001_2308c.jpg`；旧源 `..._2308.png` 是双角，与 art_direction 不符，保留备查未删。
- A5 帧量估算：10 角色 × 4 朝向 × (4 待机 + 4 攻击 + 3 技能 + 2 受击 + 2 阵亡) ≈ **600 帧** → 巨量产出，管线分配见 §5。
- **A5 于 2026-12-06 B 档（B3-1）定为挂账占位（0 帧）**：主人指示本机资源被并行任务占用、且**不用付费视频 API**；同时实测确认 **A5 当前零消费点**（`asset_resolver.gd:31` 有 `res://assets/sprites/%s/frames/` 模板但全仓零调用；战斗表现走 `ui/battle_stage.gd` 的 Tween / CPUParticles2D / ColorRect 程序化动画）→ 不产帧不缺任何东西。**帧量可降到 ≈150**：实测 `grep -rn "flip\|朝向\|facing\|rotation" --include=*.gd ui/ core/` **零命中** —— 棋子不翻转不旋转，**4 朝向用不上**；建议只做单朝向 10 × (4+4+3+2+2) = 150 帧（阶段 3/4 若引入朝向再扩）。完整规格与阻塞见 `docs/review/2026-12-06-B档-A5至A8资产生产规格与阻塞.md`。
- A9 依赖存档 schema（拆分任务 T6）。**2026-12-05 复核（T26）**：A9 载体是存档数据（GDD §10.3「图鉴收集记录 / 存档数据 / 本地最高星级」），schema（`characters.{id}.{max_star,best_score,unlocked}`）、图鉴页展示（`ui/codex.gd` 的「已录/未录」「已收录/未收录」）、autoload 自动绑定链路（`core/save/save_manager.gd` 的 `_process` → `_scan_controllers` → `bind_match_controller` → `record_match_result`）均已就位；**但 `match_finished` 载荷（`core/game_loop/match_controller.gd:645`）只含 `total`/`rounds`/`seed`/`final_win`/`eliminated`/`player_hp`/`rounds_played`/`player_level`/`final_unit_cap`，不含 `_extract_character_entries` 认的 `characters`/`roster`/`units`/`board`/`stars` 任一键** → 该函数恒返回空数组 → `update_character` 永不执行 → 收集记录永不写入（全局 `best_score` 因载荷含 `total` 仍正常）。`tests/smoke.gd` 对 A9 零断言（无 `update_character`/`record_match_result`/`unlocked`），故此前未被暴露。故 T26 先置 🟡（部分）而非 ✅。
  **2026-12-05 T28 修复（PR #37，已合并 `6af8de4`）**：① `match_controller.gd` 的 `match_finished` 载荷新增 `characters` 键（**只增不改**，既有 9 键全保留），由新增 `_final_roster_entries()` 供数（棋盘 row-major + 板凳序，**只含我方单位**，元素 `{id, star}`，纯读取、不耗随机数）；② `save_manager.gd` 的 `_extract_character_entries` 改为「源条目带 `score` 才写 `score` 键」，修掉**角色 `best_score` 恒为 0**（此前无条件写死 0，使 `record_match_result` 的 `entry.get("score", score)` 回退永远失效）。**新增 G25 断言组 21 条**覆盖载荷层 / 抽取层 / 写档层（含判别力断言 G25-5：无 `characters` 键 → 抽取必须为空），`tests/smoke.gd` 现 **752 / 0 / 0**；50 个 `replay_hash` 与 main 逐位一致。**故 10 只置 ✅。**
- 赤尾羊 ID 已于 2026-12-02 归正 QH→QL（尾宿属苍龙七宿，火相仅七曜风味）。

## 3. 通用资产

| 资产编号 | 内容 | 位置 | 状态 | 管线 |
|---|---|---|---|---|
| COM-SPR-001 | 通用占位羊 | assets/sprites/common/placeholder_sheep.svg | ✅ | 手绘占位 |
| COM-SPR-002 | 阵营 tint 占位变体 | 引擎 modulate | 🟡 | 引擎 |
| COM-FX-001 | 通用命中 | assets/fx/common/ | ⬜ | 引擎粒子+mmx 关键帧 |
| COM-FX-002 | 护盾 | assets/fx/common/ | ⬜ | 同上 |
| COM-FX-003 | 治疗 | assets/fx/common/ | ⬜ | 同上 |
| COM-FX-004 | 灼烧/持续 | assets/fx/common/ | ⬜ | 同上 |
| COM-AU-001 | 操作点击音 | assets/audio/common/ | ⬜ | 本地音频模型(R05) |
| COM-AU-002 | 战斗命中音 | assets/audio/common/ | ⬜ | 同上 |
| COM-AU-003 | BGM（器乐优先） | assets/audio/common/ | ⬜ | 同上·授权登记门 |
| COM-UI-001 | 通用卡框 | assets/icons/common/ | ⬜ | mmx/本地矢量 |
| COM-UI-002 | 星级徽章叠加层 | assets/icons/common/ | ⬜ | 同上 |
| COM-UI-003 | 羁绊框叠加层 | assets/icons/common/ | ⬜ | 同上 |
| COM-FX-005 | 暴击 | assets/fx/common/ | ⬜ | 引擎粒子+mmx 关键帧 |
| COM-FX-006 | 减益 | assets/fx/common/ | ⬜ | 同上 |
| COM-AU-004 | 技能音·斩击 | assets/audio/common/ | ⬜ | 本地音频模型(R05) |
| COM-AU-005 | 技能音·火焰 | assets/audio/common/ | ⬜ | 同上 |
| COM-AU-006 | 技能音·奥术 | assets/audio/common/ | ⬜ | 同上 |
| COM-AU-007 | 技能音·治疗 | assets/audio/common/ | ⬜ | 同上 |
| COM-AU-008 | 技能音·护盾 | assets/audio/common/ | ⬜ | 同上 |
| COM-UI-004 | 职业徽记·冲锋 CHG | assets/icons/common/ | ⬜ | mmx/本地矢量 |
| COM-UI-005 | 职业徽记·守卫 GRD | assets/icons/common/ | ⬜ | 同上 |
| COM-UI-006 | 职业徽记·牧人 HRD | assets/icons/common/ | ⬜ | 同上 |
| COM-UI-007 | 职业徽记·弓手 ARC | assets/icons/common/ | ⬜ | 同上 |
| COM-UI-008 | 职业徽记·刺客 ASA | assets/icons/common/ | ⬜ | 同上 |
| COM-UI-009 | 职业徽记·法师 MGE | assets/icons/common/ | ⬜ | 同上 |
| COM-UI-010 | 职业徽记·斥候 SCT | assets/icons/common/ | ⬜ | 同上 |
| COM-UI-011 | 阵营徽记·苍龙 QL | assets/icons/common/ | ⬜ | 同上 |
| COM-UI-012 | 阵营徽记·牧土 MT | assets/icons/common/ | ⬜ | 同上 |
| COM-UI-013 | 阵营徽记·朱雀 QH | assets/icons/common/ | ⬜ | 同上 |
| COM-UI-014 | 阵营徽记·玄武 XW | assets/icons/common/ | ⬜ | 同上 |
| COM-UI-015 | 阵营徽记·白虎 BH | assets/icons/common/ | ⬜ | 同上 |
| COM-SC-001 | 棋盘霓虹道场背景 | assets/（场景目录待建） | ⬜ | mmx 关键帧+引擎 tiled |
| COM-SC-002 | 主菜单背景 | 同上 | ⬜ | 同上 |

> **2026-12-06 B 档（B3-2 / B3-3 / B3-4）实测结论 —— 本表 COM-FX / COM-UI / COM-AU 全部暂不生产**：
> ① **零消费点**：`assets.fx` / `assets.icons` / `assets.audio` 三个字段**全仓零读取**（`grep -rn "COM-FX\|COM-UI\|COM-AU\|\.fx\b\|\.icons\b\|\.audio\b" --include=*.gd core/ ui/ platform/ tests/` → 空）；活消费点只有 A2 `codex_portrait`（`ui/codex.gd:80`）、A3 `shop_card`（`ui/shop_card.gd:46`）、A4 `sprite_sheet`（`ui/battle_stage.gd:663` / `ui/game.gd:355,623`）。
> ② **无解析路径**：`core/assets/asset_resolver.gd:37-39` 的 `COMMON_PATHS` **只有 `COM-SPR-001`** → `COM-FX-*` / `COM-UI-*` / `COM-AU-*` 全部 unresolvable；`register()`（`:95`）存在但**零调用者**。
> ③ **目录不存在**：`assets/` 下无 `fx/` / `icons/` / `audio/`（本轮**不创建**空目录）。
> ④ **A6 贴图当前根本不需要**：`ui/battle_stage.gd:1511-1531` `_burst()` 的 `CPUParticles2D` **不设 `texture`**（靠 `scale_amount` 3–7 + `color` 出方块粒子），血条 / 护盾 / 闪白全是 `ColorRect` → 裁决「A6 = 引擎粒子为主」**已由代码满足**。
> ⑤ **入库管线无法验收**：`tools/asset_intake_hd.py` 的 `resolve_hit` 断言要求 `AssetResolver.resolve` 命中正式路径（`fallback=false`）→ 现在生产必失败，属「无法验收的预投入」。
> ⑥ **A7 无工具**：本机无音频生成 MCP（`magpie-image` 只有图片 / 视频，视频已禁用）；本机 ASR 不可用 → 挂账。
> **将来要做的两处前置（都不在 B 档所有权内）**：`COMMON_PATHS` 补条目（`asset_resolver.gd` 属 **T7 资产解析**，不在 A/B 档任一侧 → 需 PR 提请裁决）+ `ui/` 消费点（A 档单写者）。规格表见 `docs/review/2026-12-06-B档-A5至A8资产生产规格与阻塞.md` §3.3 / §4.2。
>
> **2026-12-02 主会话裁决增补（交接清单 C2/A1）**：以上 FX-005~006 / AU-004~008 / UI-004~015 为职业/阵营徽记与技能音效预登记编号。characters JSON 的 `assets.fx/audio/icons` 旧式名→编号对照：`common_hit→COM-FX-001`、`common_shield→COM-FX-002`、`common_heal→COM-FX-003`、`common_burn→COM-FX-004`、`common_crit→COM-FX-005`、`common_debuff→COM-FX-006`；音频 `common_hit→COM-AU-002`、`common_skill_slash/fire/arcane/heal/shield→COM-AU-004~008`；`prof_<职业>→COM-UI-004~010`（CHG/GRD/HRD/ARC/ASA/MGE/SCT 顺序）、`camp_<阵营>→COM-UI-011~015`（QL/MT/QH/XW/BH 顺序）。**A1-2 编号转换已于 2026-12-04 执行**（分支 feat/t12-asset-intake）：10 个 characters JSON 的 `assets.fx/audio/icons` 旧式名已全量转编号；行为零变化（该三字段当前无代码消费点，`core/`+`ui/` grep 命中为零，转换工具只改这三项并自检禁改字段）。

## 4. 风格锚登记（暂定）

| 锚编号 | 内容 | 文件 | 状态 |
|---|---|---|---|
| ANCH-001 | 角色主锚（青角羊·修正轮） | assets/style_anchor/mmx_probe/mmx2_ql_5005.png | **暂定**（主人 2026-12-02） |
| ANCH-002 | 像素语言副锚（原生 dither） | assets/style_anchor/mmx_probe/mmx2_ql_4004.png | **暂定** |
| ANCH-003 | 跨角色一致性参考池（10 张） | assets/style_anchor/mmx_probe/mmx3_*.png | 参考·非锚 |
| ANCH-004 | ComfyUI 备选池（v2 七张，04 曾暂定） | assets/style_anchor/candidates_v2/ | 后备参考 |

- 候选全池 34 张展示页：`anchor_review/index.html`（git 不跟踪）/ artifact v6；逐张 prompt/seed/quota 见各 manifest。
- 硬漂移重跑清单（生产轮前置）：赤尾 1004 四足回退、金威 1008 面甲齿格栅似骷髅、麟甲 1007 单角未执行、毛色归 ramp 4/7、流苏/伪字/似字纹/额外 FX。见 anchor_decision.md。

## 5. 生产管线分配（暂定·主人 2026-12-02）

| 资产类 | 主生产线 | 后备/补充 | 理由 |
|---|---|---|---|
| A2 立绘 / A3 卡面 / 关键帧 / 场景关键图 | **mmx image-01** | ComfyUI | 风格主人认可独占优势；单张 ≈0.1% 周配额，逐张 QC+重跑循环成本低 |
| A5 巨量动态帧（≈600 帧起） | **ComfyUI 本地批量** | mmx 出关键帧/风格参考 | API 额度撑不住巨量帧（主人顾虑）；本地 8s/帧免费 |
| A6 特效 | 引擎粒子为主 | mmx 关键帧参考 | 包体与性能 |
| A7 音频 | 本地音频模型（R05） | — | 授权登记门 |
| A8 图标/叠加层 | mmx 或本地矢量 | — | 小尺寸硬边 |

- mmx 硬约束：prompt <1500 字符、无 negative 通道（排除词走 prose）、原生像素为 seed 依赖意外产出（不可稳定指定）→ 像素化后处理保留为可选工序。
- 护栏纪律：单轮出图上限由主人逐次上调（历史 15→25）；每轮逐张 quota 快照入 manifest。
- ComfyUI 现状：已停（8188 释放），启用时 `E:\AI\ComfyUI\start-E-lowram.bat`。

## 6. 验收与入库纪律

- 阶段门 S1–S5 沿用 GDD §10.4；机制冻结后再进美术；数值只动 JSON 不返工帧。
- 新资产入库前对照 ANCH-001 验收四项：色板 / 描边 / 视角 / 发光；合规四项：无纸符字形 / 鬼火骷髅 / 罗盘 / 仪式动作。
- 授权/来源登记后才可进分发版本（R05 缺口：各模型商用许可未核、BGM 器乐优先）。
- 本清单 MVP 后冻结终版：补齐全部 ✅/⬜ 状态、帧表索引、包体核算，并同步升级 GDD 归档。