# T10 战斗机制补全（combat-mechanics · balance pass 第一步）

分支：`feat/t10-combat-mechanics`｜估时 1–2d｜所有权：`core/combat/*.gd`、`core/data/balance.json` + `core/data/synergies.json`（本波数值第一写者）、`tests/smoke.gd`（增 G9 组）｜禁触：ui/、core/game_loop/、characters stats/技能字段（设计冻结）。

## 目标

把 balance pass 清单里的**机制实装**部分做掉（数值调参归 T11）：星级技能成长 + mechanic/event 类羁绊效果从占位变真实。

## 规格

1. **skill_mult 接入**：snapshot 已带 `skill_mult`（升星技能倍率，T2 产出），`_tick_skill` 伤害乘上它——二/三星技能强度随星级成长（T1b 审核裁决②挂账项）。
2. **mechanic/event 实装**（synergies.json 已配置、T1b 范围外打印提示的那些）：
   - `attack_apply_burn`（朱雀 tier2）：攻击附加灼烧 DoT；`burn_spread_on_tick`（tier4）：灼烧传播。
   - `atk_buff_short`（白虎 tier4，on_kill 触发）：击杀后短时攻击增益。
   - 职业 mechanic（syn_chg/syn_sct 等按 JSON 实配）与 syn_hrd event：按 `effects` 字段语义实装；JSON 语义不明的条目**列清单请主会话裁决，不擅自发明**。
   - 灼烧/增益数值走 balance.json（缺字段则本任务补，占位起步值注明）；状态走 combat 现有 status_effects 基础设施，确定性 tick 结算。
3. **确定性纪律不变**：无新 RNG 源（概率触发走 seeded rng）、浮点顺序固定、canonical JSON/hash 机制不动。机制生效后 replay_hash 基线变化属预期，PR 附新基线。
4. **移除 T1b 的「mechanic/event 未接入」提示**（实装后不再打印）。
5. **G9 机制断言组**（tests/smoke.gd 扩展）：灼烧 DoT 数值/传播、击杀增益触发与到期、skill_mult 星级成长（1★/2★/3★ 技能伤害比）、机制开关（synergies 未激活时零效果）。

## 验收

1. G9 全绿 + 既有 111 断言不破（数值基线断言只锁确定性/正分/胜负分布，不锁死总分）。
2. 同 snapshot+seed ×100 hash 全同；机制开/关对照结果不同。
3. characters stats/技能零 diff；ui/ 零 diff。
4. 数值改动在 PR 单列「数值提案表」（旧值→新值→理由），主会话裁决后生效。
5. EOF 换行；core 零平台 SDK/UI 引用。

## 交付

实装 + PR（G9 证据、新 replay_hash 基线、数值提案表、语义不明条目清单）。

## 依赖与顺序

与 T9/T12 并行安全（所有权不相交）；**T11 在本任务合并后开工**（数值写者顺序交接）。