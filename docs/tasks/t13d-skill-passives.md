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

## A2 被动实装（A1 已合并，本节为可执行规格）

分支：`feat/t13d-a2-passives`｜估时 0.5–1d

### A2-0 现状

A1 已合并 main（`383bd65`，PR #16）。8 个 `skill_passive` 仍未实装；已实装的 2 个是 `dodge_when_backline`（`_roll_dodge`）与 `self_atk_speed_buff`（`_apply_on_hit`）。

### A2-1 逐个被动语义

1. **`move_speed_buff`**（YZ-QL-SCT-001，`condition: always`，`{value: 0.2}`）
   移动间隔 × `1 / (1 + value)`（口径见 `_tick_move` 的 `interval` 取值）。开战瞬间施加一次，发 `status_applied`（`status: "move_speed_buff"`、`value`）。同一单位只一条，不叠多次。

2. **`apply_burn_stack`**（YZ-QL-ARC-001，`condition: on_hit`，`{max_stacks: 3, dps_ratio_per_stack: 0.04}`）
   普攻命中后给目标叠一层灼烧：`dps_per_stack = 有效攻击 × 0.04`，`max_stacks = 3`，`duration` 取 `balance.combat_mechanics.burn` 既有口径。
   **group 必须与羁绊灼烧分开**（`source + "#burn_passive"`），否则会与朱雀 2 档 `attack_apply_burn` 抢同一个 group 的层数上限。事件走既有 `burn_applied`（带 `source` / `source_index`）。

3. **`atk_buff_short`（角色被动）**（YZ-BH-ASA-001，`condition: on_kill`，`{value: 0.25, duration: 3.0}`）
   击杀后**击杀者自身**获得攻击增益：`Status.add_atk_buff(killer, 0.25, 3.0)`。
   **与白虎 4 档羁绊同名但独立**——羁绊走 `Mechanics.on_kill(killer, mechanic_effects, ...)` 遍历羁绊 effects；角色被动读 `killer.skill_passive`。两者**叠加**（各 +25%）。事件走既有 `atk_buff_applied`。

4. **`burn_spread`（on_skill_hit）**（YZ-QH-MGE-001，`condition: on_skill_hit`，`{spread_chance: 0.25}`）
   技能命中后按 `spread_chance` 概率（**seeded RNG**，消耗顺序固定：按技能目标数组序）把该目标身上的灼烧传播给 `Mechanics._spread_targets()` 选出的邻近敌方（`max_targets = 1`）。
   与朱雀 4 档羁绊的 `burn_spread_on_tick`（每 tick、value=目标数）是**两条独立路径**，不要合并。事件走既有 `burn_spread`。

5. **`aura_heal_received`**（YZ-MT-HRD-001，`condition: always`，`{value: 0.1, radius: "team"}`）
   全队受疗加成 +10%，开战瞬间施加，发 `status_applied`（`status: "aura_heal_received"`、`value`）。与牧土 3 档羁绊（受疗 +15%）**相加**。

6. **`aura_protect_low_hp_ally`**（YZ-MT-GRD-001，`condition: always`，`{hp_threshold: 0.35, damage_reduction: 0.12}`）
   任意**友方**（含自身）`current_hp / max_hp < 0.35` 时，该友方受到的所有伤害 × `(1 − 0.12)`。
   条件首次满足时发一条 `status_applied`（`status: "damage_reduction"`、`value`，`actor` = 该护卫、`target` = 该友方），此后不再重复发。

7. **`damage_reduction_when_low`**（YZ-XW-GRD-001，`condition: on_hurt`，`{hp_threshold: 0.4, reduction: 0.15}`）
   **自身** `current_hp / max_hp < 0.4` 时，自身受到的所有伤害 × `(1 − 0.15)`。事件口径同第 6 条（`actor` = `target` = 自身）。

8. **`reveal_enemy_intent`**（YZ-XW-MGE-001，`condition: battle_start`，params 只有 comment）
   **UI 需求，战斗层只产出数据**：开战瞬间发一条 `status_applied`（`status: "intent_reveal"`），`actor_*` = 该谋士，`target_*` = 预测的敌方主攻单位（敌方 `stats.atk` 最高者，并列取数组序第一个；无敌方则不发）。显示方式留给 A3，**A2 不改 `ui/`**。

### A2-2 减伤乘区（新）

- 新增 `Status.damage_reduction(unit) -> float`：汇总当前生效的减伤比例（第 6 / 7 条的条件在调用时判定，不落状态条目）。Σ clamp 到 0.9。
- **所有伤害入口**统一乘 `(1 − 减伤)`：普攻、技能、灼烧 DoT。**在模拟器 / 机制层乘，不要改 `DamageFormula`（保持纯函数）**。
- 无被动时减伤为 0 → **G9 现有灼烧数值断言不得破**。

### A2-3 受疗乘区

- 在既有 `Status.hot_ratio(unit)` 口径上加 `aura_heal_received` 的 value（与羁绊受疗加成相加）。

### A2-4 事件契约

同 A1：**不得新增事件 type**。全部挂 `status_applied`（新 `status` 值：`move_speed_buff` / `aura_heal_received` / `damage_reduction` / `intent_reveal`）+ 既有 `burn_applied` / `burn_spread` / `atk_buff_applied`。
有 `actor` 必有 `actor_index`、有 `target` 必有 `target_index`（走 `EventLog.actor_fields()` / `target_fields()`）。既有字段零改名零删除。

### A2-5 断言组 G15

- **G15-1 逐被动生效**：8 个被动各一条。旧代码下 8 个全不触发 → 断言必然失败。
- **G15-2 减伤**：第 6 / 7 条的阈值边界（高于阈值不生效、低于阈值生效）、A/B 伤害对比、Σ clamp 0.9、无被动时为 0。
- **G15-3 受疗**：`aura_heal_received` 使 `hot_tick` 回复量上升；与羁绊受疗相加的口径。
- **G15-4 移速**：`move_speed_buff` 使同一距离的移动 tick 数减少。
- **G15-5 灼烧叠层**：被动灼烧与羁绊灼烧 group 分离、层数各自独立。
- **G15-6 击杀增益**：角色被动与羁绊同名时各施加一次（叠加）。
- **G15-7 事件契约**：无新增事件 type（白名单 = A1 后的 20 个 type）、index 齐备、基础键未被覆盖。
- **G15-8 确定性**：同 snapshot+seed ×100 `replay_hash` 全同；`canonical_json(log)` 重算 == `replay_hash`。
- **G15-9 对账**：回放终态与 `result.units` 逐场一致。

### A2-6 所有权 / 验收 / 交付

所有权与 A1 相同：只允许改 `core/combat/*.gd` + `tests/smoke.gd`（**仅新增 G15 组** + 头注 / `ALL_GROUPS` / `_ready()` 三处登记）。禁触清单同 A1。

验收：G15 全绿 + **G1–G14 一行未改且全绿（基线 307 条）** + ≥5 seed 新基线表 + seed 20261202 逐回合 `replay_hash` + G9 机制态 hash + 契约符合性自查表 + 无头 smoke exit 0 + 编码硬约定。

交付：本地 commit（1–3 个，`feat(t13d-a2): ...`）。**不要 push、不要开 PR。**

### A2-7 裁决清单（取最保守方案并写进报告）

1. `apply_burn_stack` 的 group 是否与羁绊灼烧分离（默认分离）。
2. `atk_buff_short` 角色被动与白虎 4 档羁绊是否叠加（默认叠加）。
3. `aura_heal_received` 与牧土 3 档受疗是否相加（默认相加）。
4. `burn_spread`（on_skill_hit）概率是否消耗 RNG（默认消耗，seeded，顺序固定）。
5. 减伤是否作用于灼烧 DoT（默认作用）。
6. 减伤与护盾的先后（默认先减伤、再护盾吸收）。

### A2-8 明确不做

- 不做 A3 回放器演出、不改 `ui/`。
- 不改 `characters/*.json` / `balance.json` / `synergies.json`。
- 不做难度调参。
- 不新增事件 type、不改既有字段名或语义。

## A3 回放器技能演出（A1/A2 合并后定稿）

把 A1/A2 的新语义在 `ui/battle_stage.gd` 里演出来：技能名飘字、护盾条、嘲讽标记、破甲 / 攻击削弱图标、AoE 范围、多发与穿透弹道、闪现位移。**A3 才允许新增事件 type**（同时让回放器识别，G12-2 保持绿）。

**A3 必修（由 A1 引入）**：`ui/battle_stage.gd:804` 的 `_ev_status_applied()` 把飘字写死为「攻速↑」/「攻速提升」并画在 `actor` 身上。改动前 `status_applied` 只承载 `self_atk_speed_buff`（正确），现在护盾 / 嘲讽 / 破甲 / 攻击削弱 / 持续治疗全走这个 type → 效果在**目标**身上、画面却在**施法者**头上飘「攻速↑」。`_ev_status_expired()` 对 `reason: "cleanse"` 走默认分支飘「状态结束」。A3 必须按 `status_applied.status` 分派文案与作用单位。

### A3-0 分支、范围与所有权

分支 `feat/t13d-a3-stage`｜工作树 `D:/mydev/games/_wt/t13d-a3-stage`｜基点 main `c7c5d8b`（A2b 已合并 + EOF 空行修复）｜估时 1d

- **只改 `ui/battle_stage.gd`**（必要时 `ui/battle_stage.tscn`，但优先与既有 `_make_unit_node()` 一样用代码建节点）+ `tests/smoke.gd`（增 G17 断言组）。
- **不改 `core/` 任何文件**——A1/A2/A2b 的 core 契约已冻结。若发现「不改 core 就演不出来」，**停下来提请裁决**，不得自行改 core。
- 不改 `characters/*.json` / `balance.json` / `synergies.json`。
- 允许新增事件 type（同时加进 `KNOWN_EVENT_TYPES`，G12-2 保持绿），但**仅限既有 type 无法承载时**；本任务书列的演出项全部可由既有 type 承载，**预期零新增**。

### A3-1 `status_applied` 按 status 分派（必修，最高优先级）

core 实际发出的 10 种 status（已逐条核对 `core/combat/*.gd` 的 `_record` 点）：

| status | actor | target | 附加字段 | 效果落在谁身上 |
|---|---|---|---|---|
| `self_atk_speed_buff` | 自身 | 无 | `stacks` / `duration` | actor |
| `move_speed_buff` | 自身 | 无 | `value` | actor |
| `aura_heal_received` | 光环源 | 受加成的友方 | `value` | **target** |
| `damage_reduction` | 保护者 | 被保护的友方 | `value` | **target** |
| `intent_reveal` | 谋士 | 被预测的敌方主攻 | 无 | **target** |
| `armor_break` | 施法者 | 被破甲的敌方 | `ratio` / `duration` | **target** |
| `shield` | 施法者 | 得盾者 | `amount` | **target** |
| `taunt` | 嘲讽者 | 被迫转火嘲讽者的敌方 | `duration` | **target** |
| `atk_debuff` | 施法者 | 被削弱的敌方 | `value` / `duration` | **target** |
| `hot` | 施法者 | 受持续治疗的友方 | `ratio` / `duration` | **target** |

要求：

- 飘字 / 粒子 / ticker 文案按 status 分派；**效果单位按上表最后一列**（有 target 的必须画在 target，只有 actor 的画在 actor）。
- 找不到对应单位时静默 `return`（与既有分支一致），不得 `push_error`。
- 未知 status 走中性兜底文案，**不得再出现「攻速↑」误报**。
- 带 `duration` 的 status 在单位 entry 上登记到期时间并在到期时清标记；无 `duration` 的（`shield` / `aura_heal_received` / `damage_reduction` / `intent_reveal` / `move_speed_buff`）按「整场有效」处理，单位阵亡或战斗结束时清空。
- 状态标记的呈现建议在 `_make_unit_node()` 里加一行小图标（Label 或 ColorRect 色块），在 `_update_unit_view()` 里刷新。**不引入新纹理资源**（占位美术阶段只用色块 + 文字 + 粒子）。

### A3-2 `status_expired` 的 cleanse 分支（必修）

`_ev_status_expired()`（`ui/battle_stage.gd:829`）现在对 `reason: "cleanse"` 落默认分支飘「状态结束」。core 侧 cleanse 口径（`combat_simulator.gd:1153` `_cleanse_unit`）：`actor` = 状态拥有者，`status` = 被移除的 debuff 类型（`burn` / `atk_debuff` / `armor_break` / `taunt`），`reason = "cleanse"`。

要求：`reason == "cleanse"` 时按被移除的 status 分派「驱散」文案（如「驱散·灼烧」），并清掉对应标记；不得落到默认「状态结束」。

### A3-3 护盾条

core 口径：护盾**无时长**，累加进 `unit["shield"]`；伤害事件带 `absorbed`（G14-4 已断言 `attack` 事件 `absorbed > 0`）；终态 `result.units[i].shield` 是权威值。

要求：

- `status_applied` 且 `status == "shield"` → `entry["shield"] += amount`；
- 带 `absorbed` 的事件（`attack` / `skill` / `burn_tick` 等）→ `entry["shield"] = max(0, shield − absorbed)`；
- `_apply_final_state()` 按 `result.units[i].shield` 落终态；
- 血条旁加护盾条（与血条颜色区分），无护盾时隐藏。

### A3-4 `skill` 事件的新语义

`skill` 事件新增 additive 字段（core `combat_simulator.gd:918-923` 已发）：`shot`（int，>0 才发）、`pierce`（bool）、`aoe`（bool）。

要求：

- `SKILL_EFFECT_NAMES`（`ui/battle_stage.gd:51`）现在只有 3 项，A1 实装了 10 种 `effect_type`：`dash_damage` / `blink_strike` / `piercing_shot` / `multi_shot` / `single_burst_armor_break` / `aoe_magic_burn` / `shield_and_cleanse` / `taunt_shield` / `cleanse_allies_weaken_enemies` / `heal_over_time`。补全中文名表，不留空项。
- `shot > 0` 演出多发（每发一次前冲 / 粒子，文案带发数）；`pierce` 画贯穿弹道（从 actor 穿过 target 继续延伸的线）；`aoe` 在 target 位置画范围圈（半径参数不可得时用固定视觉半径，**不得为演出改 core 或 JSON**）。

### A3-5 闪现位移

`move` 事件带 `blink: true`（core `combat_simulator.gd:977`）。`_ev_displace()`（`ui/battle_stage.gd:681`）现在一律 tween 滑动。

要求：`blink == true` 时不滑动——原位置留一个淡出残影，单位直接出现在落点并做一次缩放脉冲；ticker 文案用「瞬闪」。

### A3-6 断言（G17）

在 `tests/smoke.gd` 增 G17 断言组（smoke 已有无头实例化回放器的先例：`_g12` / `_g13` / `_g15` / `_g16` 里 `load(PATH_STAGE)` + `instantiate()`，G17 照此办理）：

- **G17-1** 每个 status 的演出单位正确：8 种 target 型必须落在 target、2 种自身型落在 actor。
- **G17-2** `reason == "cleanse"` 走驱散分支，不再落默认「状态结束」。
- **G17-3** 护盾条随 `status_applied(shield)` 增加、随 `absorbed` 减少、终态与 `result.units[].shield` 一致。
- **G17-4** `skill` 的 `shot` / `pierce` / `aoe` 与 `move` 的 `blink` 都有对应演出分支；字段缺失时不报错。
- **G17-5** G12-2 仍绿；未知事件 type 计数仍为 0。
- **G17-6** 确定性与对账：同 seed 两次回放的 ticker 序列一致；`skip()` 后终态一致。

### A3-7 明确不做

- 不改 `core/`；不改 `characters/*.json` / `balance.json` / `synergies.json`。
- 不做难度调参、不动基线。
- 不引入新美术资源。
- 不改棋盘模型（斥候跨中线绕后归 T13c）。
- 不做包体优化、不动 `export_presets.cfg`。

### A3-8 验收

- 无头 smoke：`通过 398 + G17 条 / 失败 0 / 跳过 0`，exit 0；**G1–G16 的计数与文案一字未改**。
- `--baseline` 5 个 seed 的胜率 / 总分 / 逐回合 `replay_hash` 与 A2b **完全一致**（回放器改动不得影响模拟）。
- `git diff --check <base>..HEAD` exit 0；GDScript 文件以换行结尾；不引入 CRLF。
- 浏览器目视验证（推荐）：起试玩服务 → 打一场带技能的战斗 → 截图确认 status 飘字落在正确单位上；截图放工作树外或 `export/screenshots/`（已 gitignore），**不要提交进仓库**。

---

## A1 合并记录（2026-12-03）

- **A1 已合并 main**：`383bd65`（`--no-ff`），来自分支 `feat/t13d-a1-actives`（本地提交 `df740d0` / `2561f81`）。**PR #16。**
- 范围：`core/combat/` 4 个文件 + `tests/smoke.gd`（增 G14 71 条），共 +1377 / −19；`ui/`、`characters/*.json`、`balance.json`、`synergies.json`、`core/entities`、`core/game_loop`、`.tscn` 零改动。
- 合并后主工作树复验：`通过 307 / 失败 0 / 跳过 0`、exit 0（G1–G13 计数 236 一条未变）。
- **无新增事件 type**：改动后全部 type 字面量集合 = 改动前那 20 个；G12-2 与 G14-5 双路验证通过。新语义全部挂既有 type + additive 字段（见 PR 描述契约表）。
- **G9 机制态 hash 改动前后完全相同**（`4411df9a7d21`）——机制层位级未受影响。
- 新基线（复现：`tests/smoke.tscn -- --baseline`）：

| seed | 胜率 | 总分 | Boss | 逐回合 replay_hash（头 8 位） |
|---|---|---|---|---|
| 20261202 | 7/10 | 10079 | 负 | `c05d4d74 f748fbdf 59dbd037 0c044cc3 676a36e9 5c9479aa a5bd3d8b c455951d 5dcd7527 f5bfb298` |
| 20261203 | 8/10 | 11174 | 负 | `3620ea14 fba2cce0 5113006b cc30a95a d9e32332 1ba23dfe e7e73f62 8b4090de fad8dbca 1c1e5619` |
| 20261204 | 7/10 | 10129 | 负 | `5f88a82c 9cd5827a 689a5d1c d2223a32 9ca47b48 65a79e9d a3e36ecf f932be76 082a6268 5e551d32` |
| 20261205 | 9/10 | 12905 | 负 | `428f2274 30e2e94b 99651bdd d3d3c796 fabc9ebb 414e89ee eee6a461 e38c6d23 11a700b8 9da72716` |
| 20261206 | 9/10 | 13285 | 负 | `80dc7096 7023bfce 8720fa97 45c1290f 279cfcb8 7360f2a4 2cb35d63 9775bb55 edfb445a 21e86b9c` |

  胜率 / 总分变化来自「敌方也吃技能」——两边同时变强，玩家侧在 20261203 / 20261204 各掉 1–2 回合；Boss 5 个 seed 全负。未做难度调参（归 T11）。

- **与任务书的偏差（已审核接受）**：
  - **D1** `enemy_backline_lowest_hp` **不设射程门槛**——战场 4 行里我方只能占 row2/row3、敌方后排恒在 row0，斥候 `range=1` 时该技能按射程门槛永不释放；其余单体伤害类规则仍按 `skill_range` 门槛。
  - **D2** blink 落点取「本方棋盘内战场曼哈顿距目标最近的空格」（并列取 x 小者）；无合法落点时原地不动、照常伤害。
  - **D3** `Status.atk_bonus()` 口径不动（G9 依赖），新增 `Status.atk_multiplier()` = `max(0.1, 1 + Σatk_buff − Σatk_debuff)`。
  - **D4** `armor_break` / `atk_debuff` 每次施放新增一条、独立计时；单只羊冷却 > 持续时间不会自累积。
  - **D5** 破甲对**普攻**同样生效（有效破甲 = 攻击方 `armor_pen` + 目标破甲合计，clamp 0~0.9）。
  - **D6** G14 构造快照把 `skill_active.cooldown` 压短，其余字段取角色表真值。
- **设计限制（不在 T13d 内改）**：`_cell_free()` 把落点限制在本方 `rows=2` 棋盘内，我方单位永远在战场 row2/row3、敌方在 row0/row1，**没有单位能越过中线**。因此斥候的「穿林绕后」与斥候 2 档羁绊 `jump_to_backline` 实际都只是「在我方半区挪到离目标最近的空格」；配合 D1 的无射程门槛，`blink_strike` 相当于一次远程打击。真正的绕后需要改棋盘模型（允许跨中线）或给斥候一次性越线规则——会连带改战场映射与 A2 回放器坐标换算，建议归 T13c 或单开任务。

---

## A2 合并记录（2026-12-04）

- **A2 已合并 main**：`dd10bf5`（`--no-ff`），来自分支 `feat/t13d-a2-passives`（本地提交 `fbe1f49` / `c622069`）。**PR #17。**
- 范围：`core/combat/` 3 个文件 + `tests/smoke.gd`（增 G15 71 条），共 +1014 / −18；`ui/`、`characters/*.json`、`balance.json`、`synergies.json`、`core/entities`、`core/game_loop`、`.tscn` 零改动。
- 合并后主工作树复验：`通过 378 / 失败 0 / 跳过 0`、exit 0（G1–G14 计数 307 一条未变）。
- **无新增事件 type**（`_record` type 字面量 base 20 = head 20）、**无新增字段名**（`fields["…"]` 键 base 24 = head 24）——A2 全部复用既有键。
- **G9 机制态 hash `4411df9a7d21` 与 A1 合并后完全相同**——减伤默认 0 生效，机制层位级未受影响。
- 新基线（复现：`tests/smoke.tscn -- --baseline`）：

| seed | 胜率 | 总分 | Boss | 逐回合 replay_hash（头 8 位） |
|---|---|---|---|---|
| 20261202 | 7/10 | 9987 | 负 | `8b1dff9d d2510c36 a82160e6 01e9c11e c082d697 a9f6eb9a e3017f3f 92bb4bad 09866e32 a1beeabf` |
| 20261203 | 8/10 | 11098 | 负 | `ea51cf03 aedebf8c 38772257 76d4d21a 113075c4 53c91963 f465de7e ba48e6d6 923bada8 7dee6ee6` |
| 20261204 | 7/10 | 10245 | 负 | `fcea8bce b9ff69c4 562c5778 5ed34d4e 9667470e 255d25de 8bac2fce 0628e27c d497094d 542a4828` |
| 20261205 | 9/10 | 13139 | 负 | `bf1f858a b055460d e308eff0 02cce425 afddd107 61aa7488 96716e1a 5999aaa2 1ca4a4af 348ae098` |
| 20261206 | 9/10 | 13226 | 负 | `b69dd20c 17ffde4c 95bd17cd db401fe5 a06f9e8b 40eed3c5 808209a0 7122a0e4 0ee3e54d e9e34115` |

  胜率 5 个 seed 全部不变、Boss 全负，总分在 −92 ~ +234 之间波动。未做难度调参（归 T11）。
- **裁决清单实际方案**：① `apply_burn_stack` group 分离（`#burn_passive`，层数序列 [1,1,2,2,3,3] 佐证）；② `atk_buff_short` 角色被动与白虎 4 档羁绊**叠加**（×1.45）；③ `aura_heal_received` 与牧土 3 档受疗**相加**（1.0/1.1/1.15/1.25）；④ `burn_spread` 概率**消耗 RNG**（seeded，按技能目标数组序）；⑤ 减伤**作用于**灼烧 DoT；⑥ **先减伤、再护盾吸收**（`DamageFormula` 保持纯函数）。
- **A3 必修项扩到 9 种 status**：A2 新增的 `move_speed_buff` / `aura_heal_received` / `damage_reduction` / `intent_reveal` 同样走 `status_applied`，会复用写死的「攻速↑」文案并画在 `actor` 身上。

---

## A2b 两个 0 收益被动的修正（A2 合并后，主会话核实）

分支：`feat/t13d-a2b-passive-fixes`｜估时 0.5d

### A2b-0 问题（主会话已核实，不是推测）

1. **`move_speed_buff`（斥候「草上飞」+20%）实际收益 0**：`balance.combat_mechanics.move.interval_sec = 0.5`、tick 粒度 0.1s。`move_interval()` 算出 `0.5 ÷ 1.2 = 0.4167s`，但 0.5s 与 0.4167s **都要 5 个 tick 才触发移动**（0.4167 走 4 tick 剩 0.0167 > EPSILON）。实现严格按 params 语义做了，没有 bug——是**计时粒度问题**。
2. **`burn_spread`（朱雀谋士「火种」25%）几乎不触发**：被动传播半径取 `balance.combat_mechanics.burn_spread.radius = 1`，与技能 `aoe_magic_burn` 的 `params.radius_cells = 1` 相同 → AoE 圈内目标都已被同来源灼烧，而 `_spread_targets` 要求「未被该来源灼烧」→ 合法传播目标几乎不存在。

### A2b-1 移速：移动计时改为累积余数

`combat_simulator.gd` 的 `_tick_move()` 两处：

- 递减处去掉 `maxf(0.0, …)` 钳制：`unit["move_remaining"] = float(unit.get("move_remaining", 0.0)) - TICK_SECONDS`（允许为负，负值 = 本 tick 的超出量）。
- 移动后改为累积：`unit["move_remaining"] = float(unit.get("move_remaining", 0.0)) + interval`（原为 `= interval`，会吞掉余数）。

**基准不变性（必须断言）**：`interval = 0.5`、TICK 0.1 → 5 tick 后恰好 0.0（≤ EPSILON）→ 移动 → `0.0 + 0.5 = 0.5`，与改动前**逐 tick 完全一致**；无移速被动的单位行为零变化。
带 0.2 移速被动 → `0.4167` → 首次 5 tick（余 −0.0833）→ `0.3334` → 4 tick（余 −0.0666）→ 长期平均间隔 0.4167s，收益真正生效。

**必须一并核**：所有写 `move_remaining` 的位置（`_tick_move`、A1 的 dash / blink 技能位移、归一化初始化 `= 0.0`）——技能位移若也写 `= interval`，同样要改成 `+= interval` 才不会吞余数；任何读取处**不得假设 `move_remaining >= 0`**。

### A2b-2 灼烧传播：被动路径专用半径

`combat_simulator.gd` 的 `_passive_on_skill_hit()`：传播半径改为 **技能 AoE 半径 + 1**，即 `int(unit.skill_active.params.radius_cells) + 1`（`radius_cells` 缺省时退化为 `balance.combat_mechanics.burn_spread.radius + 1`）。

**只改被动路径**：`Mechanics.tick_spread()`（朱雀 4 档羁绊）继续用 `balance.combat_mechanics.burn_spread.radius`；`_spread_targets()` 的判据（同侧 / 存活 / 排除同 id / 距离 ≤ radius / 未被该来源灼烧）**一行不改**。

数值影响：传播范围变大 + 每次技能命中各判一次 25% → 触发率上升。**不做调参**，如实记录基线。

### A2b-3 断言组 G16

- **G16-1 移速**：① 无移速被动的单位，move 事件 tick 序列与改动前**逐 tick 相同**（回归断言）；② 带 0.2 移速被动的单位走完同样距离**确实少用 tick**，且多次移动的平均间隔 ≈ 0.4167（误差 ≤ 1 tick）。
- **G16-2 传播**：构造「AoE 圈外 1 格有敌方」的排布 → 被动传播命中该单位；对照：同一排布下**羁绊路径**半径仍为 1、不受影响。
- **G16-3 通用契约**：无新增事件 type、无新增字段名、index 齐备、基础键未被覆盖、确定性 ×100、对账。

### A2b-4 所有权 / 验收 / 交付

所有权同 A2：`core/combat/*.gd` + `tests/smoke.gd`（**仅新增 G16**）。禁触清单同 A2（含 `ui/`、`balance.json`、`characters/*.json`）。

验收：G16 全绿 + **G1–G15 一行未改且全绿（基线 378 条）** + ≥5 seed 新基线表 + seed 20261202 逐回合 hash + G9 机制态 hash + 契约符合性自查表 + 无头 smoke exit 0 + 编码硬约定。

交付：本地 commit（1–2 个，`fix(t13d-a2b): ...`）。**不要 push、不要开 PR。**

### A2b-5 裁决清单

1. dash / blink 技能位移是否也改成 `+= interval`（默认改，保持余数语义一致）。
2. 被动传播半径是否固定 `+1`（默认 +1）。
3. `radius_cells` 缺省时的退化口径（默认 `burn_spread.radius + 1`）。

### A2b-6 明确不做

- 不做 A3 回放器演出、不改 `ui/`。
- 不改 `balance.json` / `synergies.json` / `characters/*.json`。
- 不做难度调参。
- 不新增事件 type、不改既有字段名或语义、不改 `_spread_targets` 判据、不改羁绊传播路径。

---

## A2b 合并记录（2026-12-04）

- **A2b 已合并 main**：`56aad92`（`--no-ff`），来自分支 `feat/t13d-a2b-passive-fixes`（本地提交 `ee6c22d` / `cec1319`）。**PR #18（MERGED）。**
- 范围：`core/combat/` + `tests/smoke.gd`（增 G16 20 条）。`ui/`、`characters/*.json`、`balance.json`、`synergies.json`、`.tscn` 零改动。
- 合并后主工作树复验：`通过 398 / 失败 0 / 跳过 0`、exit 0（G1–G15 计数 378 一条未变）。
- **无新增事件 type**（`_record` type 字面量 20 → 20）、**无新增字段名**（`fields["…"]` 键 24 → 24）。
- `smoke.gd` 既有行仅 1 行删除（`ALL_GROUPS`）。
- **裁决（主会话）**：任务书 A2b-1 的字面公式（递减不钳制 + 移动后 `+= interval`）会让**无移速单位相位前移 1 tick**（`[1,6,11,16]` → `[1,5,10,15]`），违反「基准不变性」硬约束。采纳 worker 的「**准时不欠账 + 本 tick 没移动则计数归零**」口径——`ready_now := remaining <= EPSILON`；4 条「本 tick 没移动」早退路径显式 `move_remaining = 0.0`；移动后 `= interval if ready_now else remaining + interval`。这是唯一同时满足「修好移速收益」与「基准不变」两条约束的解法。
- 主会话手算验证：基准 0.5s → move tick `[1,6,11,16]`（与改动前逐 tick 相同）；移速 0.4167s → `[1,6,10,14]`（少 2 tick，收益真实生效）。
- 传播半径：**只改被动路径**（`radius_cells + 1`，缺省 `burn_spread.radius + 1`）；羁绊路径 `Mechanics.tick_spread()` 与 `_spread_targets()` 判据一字未改。
- worker 实测「改动前同组对照 392 / 失败 4」，证明 G16 断言确实抓得住旧行为。
- **新基线**（复现：`tests/smoke.tscn -- --baseline`）：

| seed | 胜率 | 总分 | Boss | 逐回合 replay_hash（头 8 位） | 与 A2 对比 |
|---|---|---|---|---|---|
| 20261202 | 7/10 | 9980 | 负 | `8b1dff9d d2510c36 a82160e6 01e9c11e 516178db a9f6eb9a e3017f3f a8196ef5 09866e32 a1beeabf` | 9987 → 9980（R5 / R8 hash 变） |
| 20261203 | 8/10 | 11098 | 负 | `ea51cf03 aedebf8c 38772257 76d4d21a 113075c4 53c91963 f465de7e ba48e6d6 923bada8 7dee6ee6` | 一致 |
| 20261204 | 7/10 | 10245 | 负 | `fcea8bce b9ff69c4 562c5778 5ed34d4e 9667470e 255d25de 8bac2fce 0628e27c d497094d 542a4828` | 一致 |
| 20261205 | 9/10 | 13137 | 负 | `bf1f858a b055460d e308eff0 02cce425 5a525016 61aa7488 96716e1a 5999aaa2 1ca4a4af 348ae098` | 13139 → 13137（R5 hash 变） |
| 20261206 | 9/10 | 13226 | 负 | `b69dd20c 17ffde4c 95bd17cd db401fe5 a06f9e8b 40eed3c5 808209a0 7122a0e4 0ee3e54d e9e34115` | 一致 |

  胜率 5 个 seed 全不变、Boss 全负；真实对局 `burn_spread` 事件数 1 → 3。
- **遗留**：移速收益仍受 tick 粒度量化（实测平均移动间隔 0.4333s vs 理想 0.4167s）；`burn_spread` 触发率仍偏低（1 局 10 回合 3 次），归 T11。
- 另修：`tests/smoke.gd` 末尾多余空行导致 `git diff --check` 报 `new blank line at EOF`（`c7c5d8b`）。

---

## A3 合并记录（2026-12-04）

- **A3 已合并 main**：`d170fbd`（`--no-ff`），来自分支 `feat/t13d-a3-stage`（本地提交 `f850891` / `f19c691`）。
- 范围：`ui/battle_stage.gd`（+533 / −35）+ `tests/smoke.gd`（+439 / −1，增 G17 33 条）。**`core/`、`ui/battle_stage.tscn`、`balance.json`、`characters/*.json`、`synergies.json` 零改动**（主会话独立复核 `git diff --stat fc6dd98..HEAD -- core/` 为空）。
- 合并后主工作树复验：`通过 431 / 失败 0 / 跳过 0`、exit 0；G1–G16 逐组计数与改动前**逐行相同**（10/16/21/10/34/7/8/5/41/39/14/31/71/71/20）。
- `smoke.gd` 既有行仅 1 行删除（`ALL_GROUPS`）。
- **`KNOWN_EVENT_TYPES` 仍为 20 个 type（零新增）**；`SKILL_EFFECT_NAMES` 由 3 项补全到 10 种 `effect_type`。
- **基线逐位不变**：主会话在合并前 / 合并后各跑一次 `--baseline`，`diff` 无差异（回放器改动不影响模拟）。
- `git diff --check fc6dd98..HEAD` exit 0；两文件纯 LF、以单个 `\n` 结尾、无末尾空行。
- **10 种 status 落点零偏差**（8 目标型落 `target`、2 自身型落 `actor`）：`self_atk_speed_buff` / `move_speed_buff` 落 actor；`aura_heal_received` / `damage_reduction` / `intent_reveal` / `armor_break` / `shield` / `taunt` / `atk_debuff` / `hot` 落 target。**「攻速↑」误报已消除**（未知 status 走中性兜底）。
- **驱散分支**：`reason == "cleanse"` 按被移除的 debuff 分派「驱散·灼烧 / 驱散·削弱 / 驱散·破甲 / 驱散·嘲讽」，不再落默认「状态结束」。
- **护盾条**：`status_applied(shield).amount` 累加、带 `absorbed` 的事件扣减、终态落 `result.units[].shield`（该键存在时）或回退到 `setup()` 扫 log 推导的护盾账本。
- **新演出**：`shot`（多发逐发粒子 + 文案带发数）、`pierce`（Line2D 贯穿弹道）、`aoe`（Line2D 范围圈，固定视觉半径）、`move.blink`（不滑动 + 原位残影 + 落点缩放脉冲）。
- **主会话裁定的 worker 提请**：
  - ① `result.units[].shield` 在 core 里**不存在**（`_unit_state()` 只返回 `id/side/index/cell/hp/max_hp/is_alive`）→ A3-3 的「终态取 `result.units[].shield` 权威值」无法字面成立。**接受 worker 的兼容实现**：该键存在时按它落终态（core 未来补上即自动生效），缺失时回退到 log 推导账本。**不为此改 core。**
  - ② `shot` 的真实语义是**发序号**（core `_skill_multi_shot` 每发一条 `skill` 事件，`shot = 1..N`），不是总发数。worker 按发序号实现，**正确，无需改 core**。
  - ③ 「战斗结束时清空状态标记」照 A3-1 执行，终帧无状态色块。接受。
  - ④ worker 顺带补了 `armor_break` / `atk_debuff` / `taunt` 的**自然到期文案**（原落默认「状态结束」）。接受（属「按 status 分派」的补齐）。
- **未做**：浏览器目视验证（A3-8 标为可选）。无遗留进程。
