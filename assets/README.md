# assets/ 资产目录（编号体系见 GDD 第 10 章）

```
assets/
├── codex/     # A2 图鉴立绘：<角色ID>/portrait.png
├── cards/     # A3 商店卡面：<角色ID>/shop_card.png
├── sprites/   # A4/A5 棋盘精灵与动画帧：<角色ID>/sheet.png + frames/
│   └── common/  # 通用占位精灵（placeholder_sheep.svg）
├── fx/        # A6 特效：<角色ID>/ 专属；common/ 通用（命中/灼烧/护盾/治疗）
├── audio/     # A7 音效语音：<角色ID>/ 专属；common/ 通用操作/战斗音
└── icons/     # A8 图标：职业徽记 prof_*、阵营 camp_*、星级/羁绊通用模板
```

纪律：
- 角色 ID 格式 `YZ-<阵营码>-<职业码>-<三位序号>`，素材目录与 ID 同名；配置内只写素材 ID，不硬编码路径。
- 当前全部为占位阶段（M0）：通用占位精灵 + 无音频；正式资产走本地生成管线（见 research/R05）+ 人工修整，按 S1→S5 阶段门入库。
- 提示词模板与一致性美学规范见 research/R04；素材授权/来源登记后才可进入分发版本。