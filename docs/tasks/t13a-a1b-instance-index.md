# T13a-A1b 事件补实例序号（修「同侧同名卡击杀归属错」）

分支：`feat/t13a-a1b-index`｜估时 0.5d｜前置：T13a A1（`86f378f`）+ A2（`c004f18`）已合并 main

## 背景

A1 把事件的单位引用从裸 `id` 扩成了 `(side, id)`，解决了**敌我同池抽到同一角色**的歧义。但还剩一个洞：**同一侧可以同时上两张同名卡**（同名 2 张不合成），此时 `(side, id)` 仍不唯一。

- `combat_simulator.gd` 的 `_unit_by_side_id()` 是**首个匹配** → 灼烧致死的击杀归属（`burn_tick.source` / `death.killer`）在同侧同名多实例时可能归错。
- A2 的回放器用「同坐标优先取存活者」在 UI 层绕开了（`ui/battle_stage.gd` 的 `_find_unit(side, id, cell_hint)`），但 **core 侧的口径仍是错的**，且 core 不回收死者坐标，死者格位会被同 id 的存活者占用，坐标消歧也不可靠。
- 主人 2026-12-03 裁决：**另开 A1 补丁修**。

## 目标

给事件与终态表补**实例序号**，让 `(side, index)` 成为唯一键；`index` 用归一化单位已有的 `index` 字段（即该单位在 `units_a` / `units_b` 数组中的下标，与 `_normalize_team` 的数组序一致，row-major、确定性）。

## 规格

1. **事件扩字段（additive，不改已有字段语义）**
   - 凡有 `actor` 的事件补 `actor_index`（int）；凡有 `target` 的补 `target_index`。
   - `death` 事件补 `killer_index`。
   - 灼烧链路补来源序号：`burn_applied` / `burn_tick` / `burn_spread` 的 `source` 旁补 `source_index`（施加者实例序号），使灼烧致死的击杀归属可精确解析。
   - 建议在 `core/combat/combat_event_log.gd` 的 `actor_fields()` / `target_fields()` 里统一补，避免逐个事件手写。
   - **不得**重命名或删除任何已有字段（`actor` / `target` / `actor_side` / `actor_cell` / `from_cell` / `to_cell` / `target_hp_after` / `target_max_hp` / `absorbed` / `killer` / `killer_side` / `cause` / `max_hp_after` 全部保持原样），A2 的回放器按字段名读，不能被打破。
   - 字段名仍不得与 `tick` / `time` / `type` 冲突（`record` 会拒写）。

2. **定位口径改为 `(side, index)` 优先**
   - `_unit_by_side_id()` 增加 index 参数：传了 index 就精确匹配 `(side, index)`，未传时回退 `(side, id)` 首个匹配（保持向后兼容）。
   - `_record_death()` 的 killer 解析、灼烧致死归属一律走带 index 的路径。
   - 确认 `Mechanics.on_kill` 收到的 killer 是**正确实例**（击杀增益 `atk_buff_short` 施加给真正的击杀者）。

3. **终态表补 `index`**
   - `simulate()` 返回的 `units` 每项增 `index`（int），其余字段不变。

4. **断言组 G13**（`tests/smoke.gd` 新增；G10 保留给 T11，G11=A1、G12=A2，G13 归本任务）
   - **G13-1（核心回归）**：构造**同侧两张同名卡**的 snapshot，其中一张被灼烧烧死，断言 `death` 的 `killer` / `killer_index` 指向**真正的施加者实例**，而非同名另一实例。
   - **G13-2**：所有带 `actor` / `target` 的事件都带对应 `index`；`units` 终态表每项都有 `index` 且在同侧内唯一。
   - **G13-3**：`(side, index)` 定位与 `(side, id)` 回退两条路径都可用（不传 index 时行为与改动前一致）。
   - **G13-4**：确定性——同 snapshot+seed ×100 hash 全同；`canonical_json(log)` 重算 == `replay_hash`。
   - **G13-5**：既有 G11 / G12 断言**零改动**且全绿（additive 不得破坏回放器对账）。

5. **基线重跑**
   - 新字段会进 `log` → `replay_hash`（`canonical_json(log)`）**必然改变**。
   - PR 附 ≥5 seed 新基线表（胜率 / 总分 / Boss 胜负）+ seed 20261202 的新逐回合 hash 与 G9 机制态 hash。
   - **不做难度调参**（属 T11 / T13c）。

## 所有权

只允许改：`core/combat/*.gd`、`tests/smoke.gd`（仅新增 G13 组）。

禁触：`ui/` 全部（**含 `ui/battle_stage.gd`——回放器改用 index 属后续可选优化，不在本任务**）、`core/data/*`、`core/entities/*`、`core/game_loop/*`、`project.godot`、`platform/`、`docs/`、任何 `.tscn`。

> 说明：`core/game_loop/match_controller.gd` **不需要改**——snapshot 的 `units_a` / `units_b` 数组序就是 index 的来源，回放器与本任务都可按下标推导。

## 验收

1. G13 全绿；G1–G12 **一条未改**且全绿（当前基线 205 条）。
2. ≥5 seed 新基线表 + 新 hash。
3. 无头 smoke 输出：`D:/mydev/games/Godot_v4.5.1-stable_win64.exe --headless --path <工作树> tests/smoke.tscn`。
4. 契约符合性自查表：新增字段 → 生产方 → 消费方；并说明**没有**任何既有字段被改名或删除。
5. 编码硬约定：GDScript 文件以换行结尾；JSON 禁 `#` 注释；无头验证不用 `--check-only --script`；确定性 seeded RNG + 固定遍历序（禁依赖 Dictionary 迭代序）。

## 交付

本地 commit（1–2 个，message 用仓库风格 `fix(t13a-a1b): ...`）。**不要 push、不要开 PR。**

## 明确不做

- 不改任何既有事件字段的名字或语义。
- 不动 `ui/`（回放器改用 `(side, index)` 定位是后续可选优化）。
- 不做 A1-5 羁绊去重（主人已裁决摘出）。
- 不做难度调参、不动 `balance.json` / `synergies.json` / `characters/*.json`。
