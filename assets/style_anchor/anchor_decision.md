# 风格锚决策记录

## 2026-12-02 暂定资产决策（主人第五次确认·暂定）

- **暂定主锚 = mmx 修正轮 青角羊 seed 5005**（ANCH-001，mmx2_ql_5005.png）："非常符合我的猜想"；跨角色风格亦 mmx 更出色。副锚 ANCH-002 = mmx2 4004（原生像素）。
- **暂定 mmx 完成资产创作**；本地 ComfyUI 暂做后备。主人顾虑：动态帧等巨量图片产出 API 额度撑不住 → 清单 §5 分配：A5 巨量帧（≈600 帧起）ComfyUI 本地批量为主、mmx 出关键帧/风格参考；事后动态帧可能仍需 mmx 参与（关键帧层面）。
- **GDD 归档**：`docs/archive/羊羊自走棋_GDD_v0.2.md` 冻结；活决策以本文件 / `assets/ASSET_INVENTORY.md` / `docs/tasks/` 为准。
- **公开仓库**：github.com/wjt0321/yangyang-autochess（main）；MVP 拆分任务 T1–T8 见 docs/tasks/，编码模型开分支实施、主会话审核合并。
- 资产活清单 v0.1 已建（MVP 后冻结终版）。

## 2026-12-02 暂定主锚 = 候选 04（seed 4004）

- 主人暂定候选 04（ComfyUI Qwen-Image 2.1 Turbo，candidates_v2/anchor_v2_04.png）。
- 理由：主推荐 01 的角太短。04 的高直立导能角 + 最干净面部获暂定。
- **角型语言锁定**：青角羊 = 高直立式导能角，角长 ≥ 头高。已同步 `core/data/characters/YZ-QL-CHG-001.json` 与 R04 §7.4 圣经示例。
- 状态：**暂定**，待 mmx（MiniMax image-01）纯提示词对照稿比较后由主人终定。对照稿见 `mmx_probe/`。
- 像素化后处理仍未启动（等终定，避免白做）。

## 同日应用的 QC 源头修正

- 鬼金羊额铃：漂移源头是探针 prompt 与 JSON accessory 自带"金铃(祠祀丰年意象)"——祠祀措辞属仪式化意象，违反 R03/R04 去仪式化约束。已改 JSON：accessory=星宿电路额带+电路额饰，weapon=neon 短弓，wool=霓虹绛粉卷绒（归阵营 ramp，原"米白卷绒"为旧牧场风残留）。manifest_v2.json 作为历史留档不改写。
- 鬼金羊 bib 金流苏：像素化时改电路滴穗（与候选 05 同处理），尚未改 prompt 源。

## 2026-12-02 mmx（MiniMax image-01）纯提示词对照结论

- 用法核实：`mmx image generate --prompt <text> --width 1024 --height 1024 --seed 4004 --out <path>`；`mmx quota show` 看配额。node 直调 mmx.mjs 传长 prompt（见 mmx_probe/gen_mmx_anchor.py）。
- API 硬约束：**prompt < 1500 字符**（首跑 ~2900 字符被拒 rc=1，未出图）；**无 negative 通道**（排除词只能走 prose）。
- 出图 1 张 25.6s（anchor_mmx_01.png）。风格结论：**平滑霓虹插画风，非 16-bit 硬边像素**——软晕 bloom 全图、渐变 shading、 painterly 岩石；拟人直立✓、长角✓ 但**角数漂移成 4 根**、眼色漂移成黄橙（应青）、机位正面平视（应 45° 俯视）、冲锋姿态丢失。
- **结论：生产线仍用本地 ComfyUI Qwen 管线；mmx image-01 不适合做像素锚**（像素化后处理需重建硬边而非仅量化）。备选：MiniMax-H3-Image 模型再探一张（额外 quota）。
- quota 核算：`quota show` 为 Token Plan 口径，出图前后（含被拒首跑）general 组 interval/weekly 计数 0→0、剩余 98%/87% 不变——**单张扣量在该接口不可见**；如需精确扣费查 MiniMax 平台控制台账单。
- **主人反馈（2026-12-02）：mmx 出图质量非常棒** → mmx 系稿升格为可选锚候选（不再仅"对照不推荐"）；批量 10 张探针兼作候选与 quota 扣量样本（总量护栏 ≤15 张）。若终定 mmx 插画风为锚，GDD C01"16-bit 硬边像素"基线需相应修订（或像素化改为可选后处理），待终定时同步。
- **ComfyUI 已按主人要求停止**（2026-12-02，PID 2396，8188 端口释放）；本地管线暂停，需要时 start-E-lowram.bat 重启。
- **批量 10 张完成（10/10 ok，累计 11/15）**：quota 曲线 = 计数字段恒 0、interval 98% 不变、weekly 87%→86%（第 10 张后降 1pp）→ 单张 ≈0.1% 周配额（整数百分比粒度上限）。逐张快照见 mmx_probe/batch_manifest.json。
- mmx 批共性漂移（验收 4 张确认）：角落伪文字水印 4/4；毛色向白/灰漂；角数/角型不稳（直长角外多生卷角=4 根）；姿态漂移（鬼金羊坐姿）；额外 FX（电弧/全息旗）；霜牙羊盾面似字霓虹 glyphs 需电路化。mmx 系推荐迭代底稿 = ql 8008（漫画硬边感+直长角）；最贴像素基线 = xw 6006（毛簇像素感）。
- 护栏余量 4 张（11/15），待主人指令跑修正轮（限双角/毛色归 ramp/站姿/去伪字）。
- **修正轮 4/4 ok（15/15 护栏用尽）**：角长回滚生效 4/4 自然比例卷角；**mmx2 4004 为原生像素 dither 艺术**（mmx 可直接出 C01 像素语言，无需后处理重建）；推荐组合 **mmx2 5005 角色主锚（拳甲/跨步冲锋/绿发光眼/硬边）+ mmx2 4004 像素语言副锚**。剩余漂移：流苏/电弧/伪字/站姿，生产轮收敛。quota：本轮 weekly 86% 无新降，累计 15 张=1pp。逐张快照 batch2_manifest.json。
- **护栏上调（主人 2026-12-02）：+10 → 累计 ≤25**。跨角色轮 10 张 = 9 只其他羊各 1 张 base_seed + 霜牙羊 6006 盾面修正（似字 glyphs→抽象电路几何）；角型按各圣经（麟甲羊设计内单角）；逐张 quota 续记 batch3_manifest.json。
- **数据归正**：赤尾羊文件/ID/技能前缀误用 QH（camp 实为 QL/wood，尾宿属苍龙七宿、火相仅七曜风味），已改名 YZ-QL-ARC-001.json 并同步 id/assets/skill id；GDScript 无硬编码 ID（grep 验证），GDD 原记 QL-ARC-001 与之吻合。
- **跨角色轮 10/10 ok（25/25 护栏用尽）**：风格语言跨角色一致成立；硬漂移：赤尾 1004 四足回退（必重跑）、麟甲 1007 单角未执行、金威 1008 面甲齿格栅似骷髅（合规必改）、毛色归 ramp 失败 4/7（朱羽/鬼金/归牧/麟甲）、流苏/伪字/似字纹/额外 FX 普遍；霜牙 6006 盾面龟甲图腾命中但下半伪字面板仍在；朱羽 1003 为原生像素第二证（seed 依赖不可稳定指定）。quota：累计 25 张 = weekly 2pp + interval 1pp，单张 ≈0.1% 周配额线性。结论：mmx 生产线需逐张 QC + 重跑循环（重跑成本低）。逐张快照 batch3_manifest.json。
- **主人三次纠正（2026-12-02）：风格上 mmx 独占优势且非常明显** → 生产管线转 mmx（MiniMax image-01）为主，ComfyUI 退为备份（已停）。**角长二次回滚**：首批 mmx 角特别长系 prompt 的 "LONG TALL / horn>=head height" 强调（源于更早"01 角太短"反馈）被过执行；角型锁改为**自然比例适中角长**（不短秃不夸张），JSON/R04 已同步。修正轮 4 张（8008/4004/1001/5005）用尽 15 护栏；逐张 quota 快照续记。

## 留档索引

- candidates/（v1 四足，作废对照）· candidates_v2/（v2 拟人化 7 张 + manifest_v2.json）
- mmx_probe/（MiniMax API 纯提示词对照 + quota 前后快照）