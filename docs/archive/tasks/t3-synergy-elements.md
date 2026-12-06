# T3 羁绊与五行生克（synergy_resolver + synergies.json）

分支：`feat/t3-synergy-elements`｜估时 0.5–1d｜所有权：`core/entities/synergy_resolver.gd`、`core/data/synergies.json`｜禁触：balance.json 写（element_matrix/synergy_caps 只读）。

## 目标
阵营羁绊（青龙/朱雀/白虎/玄武/牧土）按上场数触发 tiers；五行生克修正接入战斗 snapshot 的 element_mods。

## 规格
- 羁绊 tiers 与效果以 synergies.json 现有 schema 为准（如牧土 2/4 阈值）；效果类型：属性加成/护盾/治疗等占位实装，数值读 json。
- 五行两层（R03）：阵营层生克用于克制修正；七曜风味层只做文案/视觉标签不参与数值。
- 生克：相生 +5% 上限 2 层；相克 +10%（balance.element_matrix 只读）；synergy_caps 上限只读遵守。
- 输出契约：`resolve(units) -> {active:Array, element_mods:Dictionary}`；同输入同输出（数组序固定）。
- 重复单位（同 ID 多实例）计数规则按 GDD：同 ID 上场计 1 还是计实例数——以 synergies.json 注释/现有实现为准，PR 中写明选择。

## 验收
1. 牧土 2 触发 / 1 不触发；4 阈值二档正确（无头断言）。
2. 生克抽查：木生火 +5%（叠 2 封顶）、金克木 +10%；caps 生效。
3. 确定性：同 units 数组跑 50 次输出全同。
4. 不改 balance.json；synergies.json schema 向后兼容（loader 不需改）。

## 交付
实装 + PR（含触发矩阵表与生克抽查）。