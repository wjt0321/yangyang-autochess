# R06 · GDD 旧稿竞品与开源调研归档

> 归档说明：本文件是《羊羊自走棋》GDD v0.1 中的竞品调研（旧第 2 章）、开源仓库调研（旧第 3 章）与参考索引（旧附录 A）原文。
> 按主人要求"不要把供应商和调研产物带入 GDD"，自 GDD v0.2 起这些内容移出正文，统一编号归档于此。
> 其中链接与结论多为早先会话产物，时效与证据强度未重新核验；最新核查以 R01（平台）、R02（数值/开源）、R04（美学/特效库）为准。
> 归档日期：2026-12-02。

---

## 2. 竞品调研（玩法 / 数值 / 美学 / 现成资产）

### 2.1 主流商业竞品

| 产品 | 玩法要点 | 数值结构要点 | 美学方向 |
|---|---|---|---|
| **金铲铲之战（TFT 手游）** | 商店刷棋、板凳备战、棋盘布阵、羁绊激活、装备合成、自动战斗；赛季制弈子与羁绊更新 | 费用分 1–5 费；人口等级决定商店刷新概率；卡池按品质限量；利息、连胜连败经济；三星合成 | 奇幻英雄风，色彩鲜艳，3D 卡通；赛季主题皮肤化包装 <RichMediaReference>["http://news.qq.com/rain/a/20260821A0D1BB00"]</RichMediaReference> |
| **多多自走棋** | 共享棋池、种族 + 职业双羁绊、棋子升星、装备与圣物；淘汰玩家棋子回池 | 棋子品质：普通/罕见/稀有/史诗/传说；品质越高同卡数量越少；生命/攻击/护甲/魔抗/攻击间隔/攻击距离六维；技能主动单体/范围 <RichMediaReference>["https://m.baike.com/wiki/%E5%A4%9A%E5%A4%9A%E8%87%AA%E8%B5%B0%E6%A3%8B/23427190","https://m.weibo.cn/detail/5260116590335110"]</RichMediaReference> | 卡通奇幻，棋子 Q 版；种族职业体系庞大 |
| **TFT（端游原版）** | 同上；平衡补丁持续调整棋子生命、攻速、法力回复、装备经济 | 连胜连败金币按阶段分段计入；利息封顶；卡池数量随费用递减 <RichMediaReference>["https://teamfighttactics.leagueoflegends.com/zh-tw/news/game-updates/teamfight-tactics-patch-14-1-notes/"]</RichMediaReference> | 英雄联盟美术体系 |
| **Super Auto Pets 类（轻度自走棋）** | 宠物商店购买、队伍前排后排站位、回合自动对战；Roguelike 路线推进；无复杂人口经济 | 数值更轻：血量、攻击、增益词条；经济简化为回合金币；无利息系统 | 扁平卡通/像素，节奏快，单局短 |

### 2.2 羊题材相关已上线产品（避免定位撞车）

| 产品 | 类型 | 与本作关系 |
|---|---|---|
| **Sheeple（Steam，2026-12-02 发售）** | 实时自走棋 + Roguelike + 卡牌构筑；像素暗黑奇幻；卡牌召唤军队作战 <RichMediaReference>["https://store.steampowered.com/app/2921480/"]</RichMediaReference> | 同为羊/羊人题材自走棋，但走重度卡牌 + 暗黑像素；本作走轻度休闲、牧场可爱风，错位竞争 |
| **HIRT – Lamb Edition** | 本地多人羊题材竞技场乱斗（非自走棋） <RichMediaReference>["https://store.steampowered.com/app/1525740/HIRT__Lamb_Edition/?l=turkish&snr=1_300_morelikev2__105_6"]</RichMediaReference> | 玩法不同，仅题材相邻 |
| **羊题材像素素材包（LaserKiwi / Mad-Era / Andreea_mood 等）** | 64×64 / 30×30 像素羊精灵，含待机、行走、睡眠等多方向动画，可商用（部分需署名） <RichMediaReference>["http://www.shturl.cc/fe05354c5749d5652c98b34d1ba1dda9","http://www.shturl.cc/61ebc9bedc70b5a939c30f806c20772a"]</RichMediaReference> | 可作为棋子原型美术起点；正式上线前核对授权条款 |

### 2.3 竞品结论（本作差异化空间）
- **市场空位**：轻度、可爱牧场风、异步排行向的羊题材自走棋少见；主流自走棋偏重竞技对抗与复杂经济。
- **可借鉴**：商店刷棋、板凳备战、羁绊激活、三星合成、站位前后排、自动战斗结算这套成熟骨架。
- **需克制**：不要在 MVP 复刻庞大种族职业树、装备合成树、连胜连败利息等复杂经济；先做小闭环。

---

## 3. 开源仓库调研（同类项目与可复用资产）

### 3.1 已发现的开源 / 原型项目

| 项目 | 引擎/语言 | 可参考内容 | 许可与注意 |
|---|---|---|---|
| **Phase Snow Autobattler**（GitHub: neopawlino/phase-snow-autobattler） | Godot，HTML5 导出 | 商店购棋、拖拽上阵、同类合成升级、技能点升级；单人自走棋原型完整循环 <RichMediaReference>["http://www.shturl.cc/aaaddc9945e0a306608080b0099bf8b0"]</RichMediaReference> | 开源仓库；复用代码前核对仓库 LICENSE；Godot 工程结构最贴近本作 |
| **Spirzen/AutoBattler（"塔影"）** | Python（桌面窗口） | 60+ 卡牌/棋子、棋盘战斗逻辑、菜单与流程架构；适合参考状态机与数据组织 <RichMediaReference>["https://games.spirzen.ru/games/9-04-razrabotka-igr/praktikum-razrabotki-igr/7/"]</RichMediaReference> | Python 实现，不能直接进 Godot；参考逻辑与数据设计 |
| **Pixel Fortress** | 开源 GPL v3，浏览器可玩 | 基地建设 + 单位自动战斗 + 寻路；单位、建筑、升级体系；地图编辑器；单人 vs AI、三档难度 <RichMediaReference>["https://dorianbayart.github.io/pixel-fortress/"]</RichMediaReference> | GPL v3：若衍生分发，需同样开源；美术像素风可参考 |
| **Scrap Squad（Godot 4 框架，付费原型）** | Godot 4.6.3，GDScript 全源码 | 商店 → 战斗闭环；6 格上场 + 5 格板凳；部件购买、标签羁绊、自动战斗；胜利推进遭遇模板，失败重建 <RichMediaReference>["http://www.shturl.cc/ce3035c7309f73cb3d012dee433bf06e"]</RichMediaReference> | 付费商业资产，非开源；购买后可改 JSON 数据、GDScript、像素精灵与音效 |
| **Card Combat Engine（Godot Asset Library）** | Godot 4，纯逻辑引擎 | 回合状态机、手牌/牌库/墓地、法力池、生物与法术效果；无渲染无场景 <RichMediaReference>["https://godotengine.org/asset-library/asset/5291"]</RichMediaReference> | AGPLv3；若只参考战斗状态机思路，注意 copyleft 传染性 |
| **Essence Wars** | Rust 核心 + Svelte 前端 + Python ML | 完美信息、确定性种子 RNG、分路战斗；多种 Bot 与 ML 训练框架 <RichMediaReference>["https://pypi.org/project/essence-wars/0.11.4/"]</RichMediaReference> | 偏引擎/AI 研究；本作 MVP 不需要 ML 对手，仅作远期参考 |
| **Pixelfx**（patch-gg/pixelfx，MIT） | JS 代码生成 244 个像素特效；工具导出精灵图 + Aseprite 风格 JSON 给 Godot | **视角中性的粒子特效**（火焰柱、冰晶、治疗光环、护盾、灼烧/中毒/减速状态、爆炸、投射物轨迹）可作占位参考；**带人物动作的 moves / melee / impacts 为横版人形起手挥砍，不适配俯视棋盘** | MIT 不含库内字体（打包前看 NOTICE）；项目 2026-10 新上线、API 可能变动，先锁 commit；演示人偶 24×38，套用到羊棋子需重新生成 |

### 3.2 开源资产复用判断
- **代码层**：优先参考 Godot 原生项目（Phase Snow、Scrap Squad 框架思路）；Python/Rust 项目只借鉴架构与数据模型，不直接搬代码。
- **许可红线**：GPL/AGPL 代码若进入分发版本，会要求衍生作品同许可；商用闭源目标下，应隔离或重写受 copyleft 保护的部分。
- **美术资产**：开源仓库内精灵多为占位像素；正式棋子美术建议沿用你已定版的 C01 正交俯视像素风基准，或基于素材包二次绘制。
- **Pixelfx 视角判断**：只把无角色、视角中性的粒子特效作为 MVP 占位参考；横版人形动作（出招/挥砍/受击倒地）不进入俯视棋盘，角色攻击动作与棋盘特效需按 C01 正交俯视基准自制。

---


---

## 附录 A：竞品与开源参考索引
- 金铲铲赛季机制：http://news.qq.com/rain/a/20260821A0D1BB00
- 多多自走棋棋子与羁绊：https://m.baike.com/wiki/%E5%A4%9A%E5%A4%9A%E8%87%AA%E8%B5%B0%E6%A3%8B/23427190
- TFT 连胜连败经济调整：https://teamfighttactics.leagueoflegends.com/zh-tw/news/game-updates/teamfight-tactics-patch-14-1-notes/
- 商店概率与卡池参考：https://noxutft.com/zh/tft-shop-odds
- 自走棋经济系统拆解：https://bbs.gameres.com/thread_841302_1_1.html
- Phase Snow Autobattler（Godot 开源原型）：http://www.shturl.cc/aaaddc9945e0a306608080b0099bf8b0
- Pixel Fortress（GPL v3 开源自走棋）：https://dorianbayart.github.io/pixel-fortress/
- Scrap Squad Godot 4 框架（付费原型）：http://www.shturl.cc/ce3035c7309f73cb3d012dee433bf06e
- Sheeple（Steam 羊题材自走棋竞品）：https://store.steampowered.com/app/2921480/
- 像素羊素材包参考：http://www.shturl.cc/fe05354c5749d5652c98b34d1ba1dda9
- 四象与星宿体系（道教协会）：http://www.taoist.org.cn/getDjzsById.do?id=73
- 二十八宿名录与动物配属：https://m.baike.com/wiki/%E6%98%9F%E8%B1%A1/1919547
- 二十八宿分组：https://m.baike.com/wiki/%E4%BA%8C%E5%8D%81%E5%85%AB%E5%AE%BF/19393539
- 瑞兽名录（麒麟/白泽/貔貅等）：http://www.shturl.cc/9f91a4856761e8efabed2eae2a99ab4c
- 生肖未羊五行与寓意：https://m.baike.com/wiki/%E7%BE%8A%E5%B9%B4/4537731
- 五行相生相克关系：https://www.newton.com.tw/wiki/%E4%BA%94%E8%A1%8C
- 山海经异兽名录（九尾狐/陆吾等）：https://m.baike.com/wiki/%E5%B1%B1%E6%B5%B7%E7%BB%8F%E5%BC%82%E5%85%BD/726509
- 陆吾/开明兽昆仑守护：https://m.baike.com/wiki/%E9%99%86%E5%90%BE/20021417
- TFT 羁绊机制参考（阵营/职业/联动羁绊）：https://teamfighttactics.leagueoflegends.com/en-us/news/game-updates/enchanted-wilds-overview/
- 多多自走棋羁绊效果范式：https://m.baike.com/wiki/%E5%A4%9A%E5%A4%9A%E8%87%AA%E8%B5%B0%E6%A3%8B/23427190
