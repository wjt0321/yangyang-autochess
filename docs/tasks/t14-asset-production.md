# T14 资产生产口径（A4 棋盘精灵 · 第一阶段）

分支：feat/t14-pipeline｜性质：**生产口径文档**（本次零出图，零 mmx 额度消耗）｜
配套工具：tools/asset_intake.py（T12 入库工具 + T14 两个可选后端）

---

## 0. 一句话口径

**每个角色出 1 张 1024×1024 静态图 → GMM 场景分割 → 块对齐 nearest 降采样（几何 pitch）→
≤16 色量化 → 落盘 52×52 真 PNG → Godot 导入 → 无头 resolve 命中 → 人工 QC 放行。**

## 1. 资产范围（第一阶段）

| 类别 | 数量 | 说明 |
|---|---|---|
| **A4 棋盘精灵** | **10 张**（每角色 1 张静态图） | 第一阶段**唯一产出**类别。角色 ID 见 core/data/characters/*.json（10 个角色）。落盘：assets/sprites/<角色ID>/sheet01.png |
| A5 动态帧 | 0 | **第一阶段不产**：代码零消费点（AssetResolver 有 A5 路径模板但无调用方）。需要时另开任务走 ComfyUI 后备 |
| A6 特效 | 0 | 同上，零消费点 |
| A8 图标 | 0 | 同上，零消费点 |
| A3 商店卡面 | 0 | 排在 A4 之后（A4 链路跑通、QC 模板稳定后再开） |
| A2 图鉴立绘 | 0 | 同上 |

- **A4 是单张静态图**，不是多帧 sheet 序列（ASSET_INVENTORY 已注明）。
- 第一阶段**不做**：批量出图、批量入库、清单状态列更新（等主会话排产）。

## 2. 落盘尺寸（按代码实际显示框，不是 R04 书面规格）

| 类别 | 尺寸 | 依据 |
|---|---|---|
| A4 | **52×52** | ui/battle_stage.gd:41 「const ART_SIZE := 52.0」（美术节点 size = ART_SIZE） |
| A3 | **60×42** | ui/shop_card.tscn Art 区（offset_left=2 / top=18 / right=62 / bottom=60 → 60×42） |
| A2 | **96×96** | ui/codex.tscn:86 Portrait 「custom_minimum_size = Vector2(96, 96)」 |

- project.godot:41 「textures/canvas_textures/default_texture_filter=0」（**Nearest**）
  → 非整数倍缩放会把像素糊掉，**必须按显示框尺寸落盘**。
- 落盘尺寸由 tools/asset_intake.py 的 DEFAULT_TARGET_SIZES 按类别自动决定（A4/A3/A2 已内置）。

## 3. 出图规格

### 3.1 出图尺寸：**只用 1024×1024**

- **512×512 禁用**（v3-512 实证：出现**四足回退 + 白毛**，撞主人红线「棋子必须拟人直立羊」）。
- 1024 是 v2 出图尺寸，也是试点中唯一通过 QC 的尺寸。

### 3.2 prompt 模板：**以 v2 为准**（不要用 v3）

模板全文（1496 字符，A4 青角羊 YZ-QL-CHG-001）：

> 16-bit SNES pixel art, orthographic top-down 45-degree view, cyber-occult Chinese neon aesthetic, dark ink-blue background #141B2E, limited 16-color palette, flat cel shading, crisp hard pixel edges, no anti-aliasing, no bloom.
> Single full-body character alone on empty ground: upright bipedal sheep-folk (kemono), sheep head with BRIGHT JADE GREEN wool (#00E08A main, #6FFFC4 highlight, #0A7A4A mid, #06301F shadow, green not grey not white), sheep ears, exactly two proportionate natural-length glowing cyan energy-conducting horns (moderate sheep-horn size, not stubby, not exaggerated, no extra horns), self-emissive cyan eyes; lean youth body, forward-leaning charging stance on two legs, energy gauntlets, mecha shoulder plates, holographic star-map pauldron, plain red scarf (#FF3B30 with #FFC94D abstract circuit lines, original circuit patterns NOT paper talisman, no scarf fringe), neon star-map projection cloak, wood leaf-circuit motif.
> Neon glow = two discrete hard-edged bands: near-white core + saturated halo. 1px ink-black outline + 1px green neon rim. Clean empty corners.
> Avoid: rocks, scenery, sparks, quadruped feral animal, 3d render, photorealistic, pastel farm, taoist paper talisman, cinnabar yellow paper charm, ritual ceremony, incense worship, prayer beads, religious ritual, ghost summoning, skull, ghost fire, divination compass, fortune telling, lightning, floating props, fringe, extra horns, letter-like glyphs, hanzi, characters, writing, watermark, text, frame.

（源文件：t14 试点工作树的 prompt_v2.txt，1496 字符 / 4 行。换角色时**只替换**外观描述段，
角数、毛色 ramp、围巾句、Avoid 段按第 4 节硬约束改写。）

### 3.3 v3 的两条教训（不要重蹈）

1. **prompt 里加像素感描述无效**：v3 加了「Very chunky large pixels, 64x64 sprite scale...」——
   脸和眼睛**没有**变清楚，反而**挤掉字符预算**（逼近 1500 上限）并引入新缺陷。
   → 像素清晰度**不在 prompt 层解决**，在后处理层解决（块对齐 nearest，见第 6 节）。
2. **v3 prompt 整体不如 v2**：v3-1024 相对 v2 多了**发光地面法阵**（额外 FX），
   羊角从卷角变成**鹿角状**。
   → 生产 prompt **以 v2 为模板**，v3 只作为反面样本留存。

## 4. prompt 硬约束（出图前逐条核对）

| # | 约束 | 判定方式 |
|---|---|---|
| 1 | **总长 < 1500 字符** | 实测 len(prompt)（v2 = 1496，余量仅 4 字符；加句子前先减） |
| 2 | **ramp 四档 HEX 全写** | 角色的 art_direction.neon_ramp 是 5 档；prompt 里至少写全 4 档主色 HEX，例：#00E08A main, #6FFFC4 highlight, #0A7A4A mid, #06301F shadow |
| 3 | **角型写死** | 「exactly two proportionate natural-length ... horns (... no extra horns)」；**麟甲羊为单角**必须写成「exactly one ... horn」，同样带 no extra horns |
| 4 | **合规三判据三项齐全** | ①算命转运（divination compass, fortune telling）②宗教仪式化（ritual ceremony, incense worship, prayer beads, religious ritual）③恐吓诅咒（skull, ghost fire, ghost summoning, lightning）—— 三组词都要在 Avoid 段出现 |
| 5 | **Clean empty corners.** | 必须在 prompt 里（角落空白 → 便于抠图与合成） |
| 6 | **alone on empty ground** | 必须出现（主体孤立 → 分割时前景种子更干净） |
| 7 | **Avoid: rocks, scenery, sparks** | 三个词都要在 Avoid 段（岩石/场景/火星 = 背景污染源，直接毁掉分割） |
| 8 | **单角色、拟人直立** | Single full-body character + upright bipedal + Avoid quadruped feral animal |
| 9 | **无额外 FX** | Avoid floating props；地面不许出现法阵 / 圆环（见 QC 新增项） |

## 5. 围巾流苏：prompt 层已证明无效 → 结构性解法 + 兜底

**事实**：v2 与两张 v3 图**都**有围巾流苏。v3 已在 prompt 里写了
「no tassel, no fringe ends, no dangling strands」**并**加进 Avoid 段，**仍然失败**。
→ 这是**已知漂移项**，prompt 措辞不是有效杠杆。

**结构性解法（首选）**：把围巾描述改成**末端不可见**的结构，让流苏在画面里**不存在**，
而不是「不被描述」：

    scarf ends tucked under armor plates, no dangling ends visible

（把「描述一条有末端的东西」换成「末端被甲片收进去」，不给模型画流苏的着力点。）

**兜底（降级）**：若某角色**重跑 2 次**仍有流苏，改用**无围巾变体** ——
把围巾整句从 prompt 里删掉（Avoid 段的 fringe 可保留）。
理由：流苏是**已知漂移项**，不是合规红线（不像四足回退 / 似骷髅面甲那样必改），
**可接受降级**；但必须在 QC 备注里写明「该角色采用无围巾变体」。

**判定**：不许凭 prompt 判定「写了 no fringe 就算没有」—— 必须**放大到围巾末端看图**（见 QC 检查单）。

## 6. 后处理链

### 6.1 命令

    python tools/asset_intake.py intake \
        --asset-id YZ-QL-CHG-001/A4/sheet01 \
        --source raw_ql_chg_a4_1024_v2_true.png \
        --seg gmm --downsample block

链路（工具内部）：魔数校验 → 去背 → 降采样 → ≤16 色量化（保霓虹三档）→ 落盘真 PNG
→ Godot 导入 → .import 关键项校验 → 无头 resolve 断言 → 入库报告 + QC 检查单。

### 6.2 --seg gmm：场景背景分割（**mmx 出图必用**）

mmx 出的图背景是**场景**（垂直渐变墨蓝 + 森林岩石 + 星空粒子），不是纯色底。
**三种常见方案实测全部失败**（已写进工具源码 docstring，别重踩）：

- 纯色键控（到背景色距离 + 容差）：地面岩石亮度接近角色 → 岩石被带进前景。
- 亮度阈值：角色深色躯干与夜空背景亮度接近 → 下半身整块丢失。
- 洪水填充：背景被岩石缝隙 / 星空粒子打散不连通，且深色躯干色差小 → 漏掉角色。

**做法**：前景种子（角色独有高饱和色）+ 背景模型（画面外圈环带）各拟合一个 GMM，
取对数似然差 score = ll_fg − ll_bg；score > −margin 作 region，
再在 region 内从种子做**形态学重建（测地膨胀）**，只扩张到 region 边界。

- **默认种子色相**：green + red（绿角 / 红围巾）—— A4 试点实测掩膜与参考实现 **IoU 0.9965**。
- **换角色配色**时用 --seg-seed-colors "#RRGGBB,#RRGGBB" 指定该角色的霓虹主色，
  或 --seg-seed-hues green,red,cyan,gold,magenta 增开色相族。
- 种子不足会 **rc=2 报错**并提示改用 --seg-seed-colors（不会静默出坏图）。
- **掩膜实现 = A4 试点 `seg_gmm.character_mask` 移植**（GMM + region + 测地重建 + 清理）：
  试点样本 `raw_ql_chg_a4_1024_v2_true.png` 上与试点参考掩膜 **IoU 0.9965**、
  主体 bbox 483×505 → pitch 10（与参考图 cal_p10 同档）。与试点两处**有意**差异：
  ① 背景取样带统一 7% 短边（试点是硬编码 上90/下60/左右70）—— 更紧：30 张候选里 23 张
  bbox 更小（青鸾羊 v2f_1034 因此 pitch 从 15 回到 14）；② region **不**与取样带求交 ——
  避免角色贴到画幅边时被取样带截断（v2b_1001 实测丢左侧身体）。

### 6.3 --downsample block：块对齐 nearest（**可读性的真正杠杆**）

试点 v3 的 2×2 对照 + 周期标定（主会话目视）结论：

- **块对齐（pitch=10）+ v2 原图明显最好**：脸与眼睛可辨（此前 Lanczos 是一坨）、围巾读得出、羊角干净。
- 标定条 cal_strip_v2.png：p=4 噪点重、p=6/8 尚可、**p=10 最佳**、p=12 略粗。

**pitch 用几何规则，不用图像自估计**：

    pitch_x = 主体 bbox 宽 / 内框宽
    pitch_y = 主体 bbox 高 / 内框高
    pitch   = round((pitch_x + pitch_y) / 2)

A4 v2 实测：主体 bbox 483×505 → 等比缩放到内框 48×50 → pitch_x = 483/48 = 10.06，
pitch_y = 505/50 = 10.10 → **pitch = 10**（与肉眼标定最优一致）。

**为什么不能自估计周期**：这些图是 **painterly 渲染**（细密笔触）而不是真正的「逻辑像素块放大」。
差分自相关 / FFT / comb 三种估计器**都返回 4**（那是纹理次谐波：JPEG 压缩 + 笔触间距），
重建测试证明图里**根本不存在真周期** → 任何基于图像的周期估计都会取错值。
（相位仍由图像边缘能量梳状搜索估计 —— 相位不是周期，取错影响远小于取错周期。）

### 6.4 参数（都在文件头常量区，可 CLI 覆盖）

| 参数 | 默认 | 说明 |
|---|---|---|
| --seg | color | color=纯色键控（默认）/ gmm=GMM 场景分割。**两条路径的色板量化已统一为 int32 精确距离**（§6.5） |
| --seg-margin | 10.0 | 对数似然差阈值 |
| --seg-min-blob | 200 | 前景最小连通块像素数 |
| --seg-seed-hues | green,red | 前景种子色相族 |
| --seg-seed-colors | （空） | 前景种子独有色 #RRGGBB |
| --downsample | box | box（默认）/ lanczos / block |
| --pitch | 0（自动） | 块对齐格距；0 = 几何规则 |
| --alpha-cov | 0.40 | 块内前景覆盖率阈值 |

### 6.5 色板量化：int16 平方溢出（2026-12-04 修，color 路径同轮一并修）

上一轮「7 张普遍偏噪、明显不如参考图」的**根因不是掩膜，是量化溢出**：
`quantize_to_palette` 用 int16 算平方距离，(255−0)² = 65025 > int16 上限 32767 会溢出，
argmin 选错色板项，画面被冲成白/青噪点。

- 首轮只修了 `--seg gmm` 路径（int32），`--seg color`（默认）**保持旧行为逐字节不变**
  （T12 规矩），默认路径的溢出原样留着。
- **本轮授权解除该约束**：旧行为本身是错的，那条规矩对这条路径不再适用。
  `quantize_to_palette` 已删掉 `exact` 开关，**color / gmm 两条路径统一用 int32 精确距离**。

#### 6.5.1 错配像素数前后对照（可证伪）

样本 `t14-pilot/raw_ql_chg_a4_1024_v2_true.png`（同一张、同一套去背+降采样+建色板，
只换距离算术）。判定口径 = argmin 选中的色板项是否等于 **float64 精确最近邻**的结果。

| 路径 | 总像素 | 改前（int16）错配 | 改后（int32）错配 |
|------|--------|------------------|------------------|
| `--seg color`（默认） | 2704 | **1474** | **0** |
| `--seg gmm` | 2704 | 2280 | **0** |

- 「2280 / 2704」这个数出自 **gmm 路径**（上一轮记的数），**默认 color 路径是 1474 / 2704**
  —— 两条路径都带病，只是色板内容不同导致溢出比例不同。
- 端到端复核（`intake --seg color --downsample block`，同一样本）：
  旧工具落盘 sha256 `5dd0f918…` vs 新工具 `c101d363…`，**2704 px 里 1474 px 的 RGB 不同**
  （即改前那 1474 px 全部被量化到了错误的色板项）。
- 肉眼对比图：`t14-batch-artifacts/quant_before_after_compare.png`（4 联 8x nearest：
  pre-quant / 改前 int16 / 改后 int32 / 精确参考）。**改前面板整片被冲成白/青噪点；
  改后面板与精确参考逐像素一致。**
- 证据脚本（工作树外）：`t14-batch-artifacts/taskA_quant_evidence.py`（argmin 统计）
  与 `taskA_e2e.py`（端到端落盘比对）。

#### 6.5.2 回归口径更新

- **旧口径「默认路径逐字节不变」已解除** —— 它冻结的是错误行为，不再适用。
- **新回归口径 =「无错配像素」**：量化后的色板选择必须与 float64 精确最近邻**逐像素一致**，
  错配像素数必须为 **0**（任何路径）。
  判定方法：同一样本、同一去背/降采样/色板，只换距离算术，argmin 对比 float64 参考。
- 不再以「与旧版逐字节一致」作为任何路径的验收标准。
- **注意**：修复后 `--seg color` 的落盘结果**会**与旧版不同，这是预期内的修复行为，
  不是回归。

## 7. 配额口径

- 单张出图 ≈ **0.1% 周额度**。
- mmx quota show 只有两个可用字段：current_interval_remaining_percent /
  current_weekly_remaining_percent（**计数恒为 0**，别拿计数做判断）。
- 本任务**零出图**：只允许 mmx --help / mmx quota show 这类查询，禁止 mmx image generate。

## 8. 验收

### 8.1 QC 检查单（assets/QC_CHECKLIST.md）

- **人工判定 13 项**（含新增「无发光地面法阵」）+ **机械校验 7 项** = **20 项**，
  全部通过才放行。（任务书原写「16 项」；清单实际为 T12 建库时的 12+7=19 项，
  本任务补「无发光地面法阵 / 地面圆环」一项 → 13+7=20。）
- 工具只出清单，判定由人录入（asset_intake.py qc --asset-id ... --result pass|fail）。

### 8.2 机械断言（工具自动判定，失败退出码 4）

- 落盘尺寸 == 目标显示框尺寸（A4 52×52）
- 量化色数 <= 16（保住霓虹三档）
- 落盘是真 PNG（魔数 89504e47）
- 含 alpha 通道且背景透明
- Godot 导入零报错
- .import 关键项与风格锚一致（fix_alpha_border=true / compress/mode=0 / mipmaps=false / vram_texture=false）
- **AssetResolver 命中断言**：has_formal_asset=true / fallback=false / tint=Color.WHITE

### 8.3 目视验收（人工）

- 放大到**围巾末端**看有无流苏（不许凭 prompt 判定）。
- 确认**非四足**（红线项）、**无发光地面法阵 / 地面圆环**（额外 FX）。
- 确认角数 / 角型 / 毛色 ramp / 无似字纹 / 无伪文字。

## 9. 已知风险

1. **GMM 种子规则的泛化**：默认种子色相（green+red）是按 A4 青角羊（绿角 + 红围巾）验证的；
   其它角色配色（金系 / 红系 / 蓝系）可能需要 --seg-seed-colors 指定独有色。
   种子不足会 **rc=2 报错**（不会静默出坏图），但可能需要人工调参。
2. **numpy 回退路径**：本机有 scipy 1.18.0（走 scipy 形态学）；无 scipy 时自动回退到纯 numpy
   实现，掩膜与 scipy 路径 IoU ≈ 0.99（实测），可用但非逐像素等价。
3. **流苏仍是漂移项**：prompt 层已证明无法根除，靠第 5 节的结构性解法 + 无围巾降级兜底。
4. **毛色向白/灰漂**：v3-512 出现过白毛，属 512 尺寸特有；1024 + v2 模板未复现，仍需逐张目视。
