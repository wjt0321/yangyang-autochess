# T13d 技能与被动实装（MVP §8.1 第 2 条收口）

分支：`feat/t13d-a1-actives`（A1）｜ `feat/t13d-a2-passives`（A2）｜ `feat/t13d-a3-stage`（A3）
估时：A1 1.5–2d、A2 0.5–1d、A3 1d｜前置：T13a A1 / A2 / A1b 已合并 main（`b7faad8`）

## 背景

GDD §8.1 第 2 条「棋子六维 + **主动技能 + 被动**」是 MVP 必含项。**当前未达标**——这是 MVP 七条必含项里唯一没真做到的一条。

主会话 2026-12-03 逐只核过 `core/data/characters/*.json` 与 `core/combat/`：

- **主动**：10 只羊的 `skill_active` 字段**全部配好**（含 `effect_type` / `target_rule` / `params`），但 `combat_simulator.gd` 的 `_tick_skill()` 只放行 3 个 `effect_type`：

  ```gdscript
  var effect := str(active.get("effect_type", ""))
  if effect not in ["dash_damage", "blink_strike", "piercing_shot"]:
      return          # ← 其余 7 个 effect_type 永不释放
  ```

  且 `target_rule` **完全没被读取**——所有技能一律 `Targets.nearest_enemy()`。放行的 3 个里只有 `piercing_shot` 语义基本对（且缺「穿透」），另 2 个语义不完整。
- **被动**：10 只羊的 `skill_passive` 全部配好，只有 2 个生效（`dodge_when_backline` 走 `_roll_dodge`、`self_atk_speed_buff` 走 `_apply_on_hit`）；其余 8 个永不触发。
  > 注意 `atk_buff_short`（白虎突击被动）与白虎 4 档羁绊**同名**，但羁绊走 `Mechanics.on_kill(killer, mechanic_effects, ...)` 遍历的是**羁绊 effects 列表**，角色自带的 `skill_passive` 并没有接上——不要因为同名就以为已实装。

### 现状逐只表

| 角色 | 职业 | `effect_type` | `target_rule` | 主动现状 | 被动 `effect` | 被动现状 |
|---|---|---|---|---|---|---|
| YZ-QL-CHG-001 | 冲锋 | `dash_damage` | nearest_enemy | ⚠ 放行但**无位移**（`dash_cells` 只加进射程） | `self_atk_speed_buff` | ✅ 已实装 |
| YZ-QL-SCT-001 | 斥候 | `blink_strike` | enemy_backline_lowest_hp | ⚠ 放行但**目标规则错**（打最近而非后排最低血）且无位移 | `move_speed_buff` | ❌ |
| YZ-QH-ARC-002 | 射手 | `piercing_shot` | nearest_enemy | ⚠ 放行但**无穿透**（只打主目标） | `dodge_when_backline` | ✅ 已实装 |
| YZ-QL-ARC-001 | 射手 | `multi_shot` | nearest_enemy | ❌ | `apply_burn_stack` | ❌ |
| YZ-BH-ASA-001 | 突击 | `single_burst_armor_break` | enemy_highest_atk | ❌ | `atk_buff_short` | ❌（同名羁绊不算） |
| YZ-QH-MGE-001 | 谋士 | `aoe_magic_burn` | enemy_cluster_aoe | ❌ | `burn_spread`（on_skill_hit） | ❌ |
| YZ-XW-MGE-001 | 谋士 | `cleanse_allies_weaken_enemies` | all_allies_and_enemies | ❌ | `reveal_enemy_intent` | ❌（UI 需求） |
| YZ-MT-GRD-001 | 护卫 | `shield_and_cleanse` | ally_lowest_hp | ❌ | `aura_protect_low_hp_ally` | ❌ |
| YZ-XW-GRD-001 | 护卫 | `taunt_shield` | self_around_enemies | ❌ | `damage_reduction_when_low` | ❌ |
| YZ-MT-HRD-001 | 牧者 | `heal_over_time` | all_allies | ❌（羁绊同名 `heal_over_time` 是另一条路径） | `aura_heal_received` | ❌ |

## 目标

- **A1（本任务书可执行部分）**：7 个主动 `effect_type` 实装 + 3 个已放行的补全语义 + `target_rule` 真正分派。
- **A2**：8 个被动实装（A1 合并后定稿，规格见文末）。
- **A3**：回放器把 A1/A2 的新语义演出来（A1/A2 合并后定稿）。

---

## A1 规格

### A1-1 `target_rule` 分派

`_tick_skill` 必须按 `active.target_rule` 选目标，不再一律 `nearest_enemy`。8 种规则（并列一律按**单位数组序**取第一个，确定性）：

| `target_rule` | 语义 |
|---|---|
| `nearest_enemy` | 战场坐标曼哈顿最近（沿用 `Targets.nearest_enemy`，受 `skill_range` 约束） |
| `enemy_backline_lowest_hp` | 敌方**后排**（敌方逻辑 y 值较大的一行 = 战场 row0）中 `current_hp` 最低者 |
| `enemy_highest_atk` | 敌方 `stats.atk` 最高者 |
| `enemy_cluster_aoe` | 敌方单位最密集的格：以每个敌方单位为中心、半径 `params.radius_cells` 内敌方数最多者；并列取数组序第一个。该中心格半径内**所有**敌方单位为受影响目标 |
| `all_allies` | 全体存活友方（含施法者自身） |
| `all_allies_and_enemies` | 全体存活单位（友方与敌方各自按规则处理） |
| `ally_lowest_hp` | 友方 `current_hp` 最低者（含自身） |
| `self_around_enemies` | 以自身为中心、曼哈顿距离 ≤ 1 的所有存活敌方 |

**射程约束**：单体伤害类技能（`nearest_enemy` / `enemy_backline_lowest_hp` / `enemy_highest_atk`）沿用现有 `skill_range`（`stats.range` + `dash_cells`）口径；目标不在射程内时 `skill_remaining = 0` 等下一 tick（**不改**现有行为）。群体/友方类（`all_allies` / `all_allies_and_enemies` / `ally_lowest_hp` / `self_around_enemies` / `enemy_cluster_aoe`）**不设射程**。

### A1-2 逐个 effect 语义

伤害乘区一律沿用 `_tick_skill` 现有口径：
`有效攻击 × damage_mult × skill_mult × 加时伤害 × 技能威力 × (1+相生) × (1+相克) → 减伤`。
**物理**走 `Damage.apply_detailed(target, raw, false, armor_pen)`，**魔法**走 `is_magic = true`（吃魔抗不吃护甲、不吃破甲）。

1. **`aoe_magic_burn`**（朱雀谋士；`damage_mult 1.6` / `radius_cells 1` / `burn_dps_ratio 0.1` / `burn_duration 3.0`）
   对 A1-1 选出的**所有**受影响敌方：魔法伤害各结算一次；随后各附加一层灼烧（`dps = 有效攻击 × burn_dps_ratio`，`duration = burn_duration`，层数 1，`max_stacks` 取 `balance.json combat_mechanics.burn` 的既有上限）。灼烧走既有 `Status.add_burn`（带 `source_index`），**复用** `Mechanics._apply_burn` 的事件口径（`burn_applied`）。
   每个目标独立 `_record_death(..., "skill")`。

2. **`multi_shot`**（青龙射手；`shots 3` / `damage_mult_per_shot 0.7`）
   对同一目标按 `shot` 序（1..shots）连续结算 `shots` 次物理伤害，每次一条 `skill` 事件（带 `shot` 序号）。每次独立做闪避判定（`_roll_dodge`，与普攻口径一致；RNG 消耗顺序按 shot 序固定）。目标在第 n 发死亡则后续不再结算、不再发事件。

3. **`single_burst_armor_break`**（白虎突击；`damage_mult 2.2` / `armor_break_ratio 0.3` / `armor_break_duration 4.0`）
   单体物理伤害；随后给目标施加「破甲」状态（见 A1-4）。有效破甲 = `clamp(unit.armor_pen + Σ armor_break.ratio, 0, 0.9)`——由模拟器汇总后传入 `Damage.apply_detailed`，**`DamageFormula` 保持纯函数不改**。

4. **`shield_and_cleanse`**（牧土护卫；`shield_ratio_max_hp 0.2` / `cleanse_debuffs true`）
   目标 = 友方血量最低者。护盾量 = `目标 max_hp × shield_ratio_max_hp`，累加进既有 `unit["shield"]`（`DamageFormula` 已按 `shield` 吸收并回传 `absorbed`，不要另造一套）；护盾**无时长**，到战斗结束或被吸收完。
   `cleanse_debuffs` 为真时驱散目标身上全部 debuff：**burn / atk_debuff / armor_break / taunt**；**不动** hot / atk_buff / shield。

5. **`taunt_shield`**（玄武护卫；`taunt_duration 3.0` / `shield_ratio_max_hp 0.15`）
   对自身周围（曼哈顿 ≤1）的每个敌方施加「嘲讽」（见 A1-4 / A1-5）；自身获得护盾 = `自身 max_hp × shield_ratio_max_hp`。

6. **`cleanse_allies_weaken_enemies`**（玄武谋士；`cleanse_debuffs true` / `enemy_atk_reduction 0.2` / `duration 4.0`）
   全体友方：驱散 debuff（口径同第 4 条）。全体敌方：施加「攻击削弱」状态（见 A1-4），持续 `duration`。

7. **`heal_over_time`（技能版）**（牧土牧者；`heal_ratio_atk 0.9` / `duration 4.0`）
   全体友方挂 `hot` 状态。**总量口径**：总治疗量 = `施法者有效攻击 × heal_ratio_atk × skill_mult`，在 `duration` 秒内均摊 → 换算成既有 `hot` 状态的 `ratio`（每秒回复 `max_hp × ratio`）：`ratio = 总量 / (目标 max_hp × duration)`。**沿用既有 `hot` 状态结构与 `hot_tick` 事件**，受疗加成 / 相生 / 加时衰减照常生效。
   > 与羁绊版 `heal_over_time`（`Mechanics._apply_heal_over_time`，按最大生命比例）是**两条独立路径**，不要合并。

8. **修 `dash_damage`**（青龙冲锋；`dash_cells 1`）
   放技能时先向目标移动最多 `dash_cells` 格（复用 `_tick_move` 的 `Targets.step_towards` + `occupied_cells` 逻辑），发既有 `move` 事件；再结算伤害。`skill_range` 仍含 `dash_cells`（`_effective_reach` 口径不变）。

9. **修 `blink_strike`**（青龙斥候；`damage_mult 1.8`）
   目标按 `enemy_backline_lowest_hp` 选；位移到**与目标曼哈顿距离 1 的空格**（优先靠近我方一侧；落点选取沿用 `jump_to_backline` 的既有口径），发 `move` 事件并带 `blink: true`；再结算伤害。位移**不受** `dash_cells` 限制。若无合法落点则原地不动、照常伤害。

10. **修 `piercing_shot`**（朱雀射手；`damage_mult 1.3`）
    主目标伤害后，沿「攻击者 → 主目标」的格向量方向从主目标格起逐格向后扫（最多 2 格），取第一个存活的敌方单位作为**次级目标**，造成同系数伤害（各自一条 `skill` 事件，次级带 `pierce: true`）。找不到次级目标则只打主目标。格向量为 0 时不产生次级目标。

### A1-3 事件契约：**只用既有 type + additive 字段**

> **硬约束（务必先读）**：`tests/smoke.gd` 的 **G12-2** 断言「真实战斗 log 里出现的每个事件 type 都被 `ui/battle_stage.gd` 识别」。A1 **禁止改 `ui/`、禁止改 G1–G13 任何一行**，所以**不得新增事件 type**——新语义一律挂到既有 type 上：

| 语义 | 承载事件（既有 type） | 新增字段 |
|---|---|---|
| 技能伤害（含多发 / 穿透 / AoE） | `skill` | `shot`（int，多发序号）、`pierce`（bool，次级目标）、`aoe`（bool） |
| 护盾施加 | `status_applied` | `status: "shield"`、`amount` |
| 嘲讽施加 | `status_applied` | `status: "taunt"`、`duration` |
| 破甲施加 | `status_applied` | `status: "armor_break"`、`ratio`、`duration` |
| 攻击削弱施加 | `status_applied` | `status: "atk_debuff"`、`value`、`duration` |
| 持续治疗施加 | `status_applied` | `status: "hot"`、`ratio`、`duration`（`hot_tick` 沿用既有） |
| 驱散 | `status_expired` | `reason: "cleanse"`、`status`（被移除的类型） |
| 闪现位移 | `move` | `blink: true` |

- `status_applied` / `status_expired` / `move` / `skill` 都是既有 type，回放器已识别 → **G12-2 不会破**。
- **既有字段零改名零删除**（`actor` / `target` / `actor_side` / `actor_index` / `actor_cell` / `target_*` / `from_cell` / `to_cell` / `amount` / `absorbed` / `target_hp_after` / `target_max_hp` / `killer` / `killer_side` / `killer_index` / `cause` / `effect` 等全部原样）。
- 新字段名**不得**与 `tick` / `time` / `type` 冲突（`_record` 会拒写）。
- 有 `actor` 的事件必须带 `actor_index`、有 `target` 的必须带 `target_index`（A1b 契约，G13-2 会校验）——**走 `EventLog.actor_fields()` / `target_fields()`，不要手写**。

### A1-4 新状态（`core/combat/combat_status.gd`）

现有 3 种：`burn` / `hot` / `atk_buff`。A1 新增 3 种，字段固定、到期自动移除、结算顺序固定：

| type | 字段 | 语义 |
|---|---|---|
| `armor_break` | `ratio: float`、`remaining: float` | 破甲比例；可叠加（各自独立计时） |
| `atk_debuff` | `value: float`、`remaining: float` | 攻击削弱比例；可叠加 |
| `taunt` | `source: String`、`source_index: int`、`remaining: float` | 被谁嘲讽；到期自动失效 |

- 攻击有效值改为：`atk × max(0.1, 1 + Σ atk_buff.value − Σ atk_debuff.value)`（同乘区相减，下限 0.1）——改 `CombatSimulator._effective_atk()` / `Status.atk_bonus()` 口径，**G9 现有的 `atk_buff` 断言不得破**。
- 护盾**不是**状态条目，是既有 `unit["shield"]` 字段（`DamageFormula` 已读）。
- 驱散只移除上表 4 类 debuff（`burn` / `atk_debuff` / `armor_break` / `taunt`）。

### A1-5 嘲讽与目标选择（`core/combat/target_selector.gd`）

- 嘲讽只影响**普攻目标选择**与**移动方向**（`_tick_attack` / `_tick_move` 两条路径），**不影响技能**（技能按 `target_rule` 走）。
- 实现建议：`Targets.nearest_enemy(attacker, enemies, max_range, respect_taunt := false)`——`respect_taunt` 为真且 `attacker` 身上有未到期的 `taunt` 状态、且嘲讽者仍存活时，**只把嘲讽者当候选**（仍受 `max_range` 约束；超射程则照常移动靠近）。默认 `false` 保持现有行为不变。
- 嘲讽者死亡或状态到期后，嘲讽自动失效。
- **不要**改 `grid_distance` / `battle_cell` / `logical_cell` / `step_towards` 的现有语义。

### A1-6 确定性纪律

- 禁 `time` / `os` 熵；只用既有 seeded `RandomNumberGenerator`，**RNG 消耗顺序固定**（多发按 shot 序）。
- 遍历一律按**数组序**（单位序 / `status_effects` 施加序），**禁止依赖 Dictionary 迭代序**。
- 并列一律取数组序第一个（`enemy_highest_atk` / `ally_lowest_hp` / `enemy_cluster_aoe` / `enemy_backline_lowest_hp` 全部如此）。
- 浮点取整沿用既有 `_round4` 口径（机制层与模拟器侧已统一，**不要**引入口径分叉）。

### A1-7 断言组 G14（`tests/smoke.gd` 新增）

G10 保留给 T11，G11=A1、G12=A2、G13=A1b，**G14 归本任务**。G14 至少覆盖：

- **G14-1 逐 effect 生效**：10 只羊各自的主动技能在一场构造战斗中**至少释放一次**并产生预期事件（`skill` / `status_applied` / `move` / `burn_applied`）。**这是本任务的核心断言**——旧代码下 7 个 effect 永不释放，断言必然失败。
- **G14-2 target_rule 分派**：8 种 `target_rule` 各一条，选中的目标符合规则（尤其 `enemy_backline_lowest_hp` 不等于 `nearest_enemy`、`enemy_highest_atk` 不等于最近）。
- **G14-3 语义补全**：`dash_damage` 产生 `move` 事件；`blink_strike` 目标在敌方后排且带 `blink: true`；`piercing_shot` 产生次级目标 `skill` 事件（`pierce: true`）或明确无次级目标。
- **G14-4 新状态**：护盾被 `absorbed` 吸收；破甲降低有效护甲；攻击削弱降低 `skill`/`attack` 伤害；驱散移除 debuff 且不动 hot / atk_buff / shield；嘲讽到期失效。
- **G14-5 事件契约**：带 `actor` 的事件都带 `actor_index`、带 `target` 的都带 `target_index`；**没有出现任何新事件 type**（log 里出现的 type 集合 ⊆ 改动前的集合）；新字段不覆盖 `tick` / `time` / `type`。
- **G14-6 确定性**：同 snapshot+seed ×100 `replay_hash` 全同；`canonical_json(log)` 重算 == `replay_hash`。
- **G14-7 对账**：回放终态与 `result.units` 逐场一致（新增字段不得打破 A2 回放器对账）。

## 所有权

只允许改：`core/combat/*.gd`（含 `combat_simulator` / `combat_mechanics` / `combat_status` / `target_selector` / `combat_effects` / `combat_event_log` / `damage_formula`）、`tests/smoke.gd`（**仅新增 G14 组** + 头注 / `ALL_GROUPS` / `_ready()` 三处登记）。

禁触：`ui/` 全部（含 `ui/battle_stage.*`）、`core/data/characters/*.json`（**stats/技能字段冻结**，只读 `params`）、`core/data/synergies.json`、`core/data/balance.json`（确需新增 `combat_mechanics` 子段时走下方裁决清单）、`core/entities/*`、`core/game_loop/*`、`project.godot`、`platform/`、`docs/`、任何 `.tscn`。

## 验收

1. G14 全绿；**G1–G13 一行未改**且全绿（当前基线 236 条）。
2. ≥5 seed 新基线表（胜率 / 总分 / Boss 胜负）+ seed 20261202 逐回合 `replay_hash` + G9 机制态 hash。**不做难度调参**——本任务会让 8 只羊获得新能力，胜率 / 总分 / Boss 胜负**必然变化**，如实记录即可。
3. 无头 smoke 输出：`D:/mydev/games/Godot_v4.5.1-stable_win64.exe --headless --path <工作树> tests/smoke.tscn`（exit 0）。
4. 契约符合性自查表：新增字段 → 生产方 → 消费方；并声明**没有任何既有字段被改名或删除、没有新增事件 type**。
5. 编码硬约定：GDScript 文件以换行结尾；JSON 禁 `#` 注释；无头验证不用 `--check-only --script`；确定性 seeded RNG + 固定遍历序。

## 交付

本地 commit（1–3 个，message 用仓库风格 `feat(t13d-a1): ...`）。**不要 push、不要开 PR。**

## 裁决清单（遇到就提请主会话，不要自行决定）

1. 某机制需要 `balance.json` 新增 `combat_mechanics` 子段（例：护盾是否随时间衰减、嘲讽是否可被驱散以外的方式解除）。
2. `piercing_shot` 的格向量在 2×5 逻辑棋盘下几何不可行（找不到任何次级目标）→ 提请降级为纯单体。
3. `blink_strike` 找不到合法落点时的口径（原地伤害 vs 放弃本次技能）。
4. `enemy_cluster_aoe` 在敌方只剩 1 个单位时的选格口径。
5. 任何需要改 `characters/*.json` 的 `params` 才能落地的语义（**默认禁止**——先按现有 params 实现）。

## 明确不做

- 不做被动（A2）。
- 不做回放器演出（A3）。
- 不改任何既有事件字段的名字或语义、**不新增事件 type**。
- 不做难度调参、不动 `balance.json` / `synergies.json` / `characters/*.json`。
- 不做 A1-5 羁绊按角色去重（主人已裁决摘出）。

---

## A2 被动实装（A1 合并后定稿）

8 个被动：`move_speed_buff` / `apply_burn_stack` / `atk_buff_short`（**角色被动**，与羁绊同名但独立）/ `burn_spread`（on_skill_hit，25% 概率）/ `aura_heal_received` / `aura_protect_low_hp_ally` / `damage_reduction_when_low` / `reveal_enemy_intent`。

- 复用 A1 建好的状态基础设施（`atk_debuff` 的对称实现、受疗/减伤乘区、灼烧叠层走既有 `add_burn`）。
- `reveal_enemy_intent` 是 **UI 需求**（开战显示敌方主攻方向），战斗层只能产出数据：建议出一条既有 type 的事件承载「预测的敌方主攻单位」，具体显示方式留给 A3。
- `aura_heal_received`（牧者 +10% 受疗）会与牧土 3 档羁绊（受疗 +15%）叠加——叠加口径列入 A2 裁决清单。
- 同样禁止新增事件 type、禁止动 `ui/` 与 G1–G14。

## A3 回放器技能演出（A1/A2 合并后定稿）

把 A1/A2 的新语义在 `ui/battle_stage.gd` 里演出来：技能名飘字、护盾条、嘲讽标记、破甲 / 攻击削弱图标、AoE 范围、多发与穿透弹道、闪现位移。**A3 才允许新增事件 type**（同时让回放器识别，G12-2 保持绿）。
