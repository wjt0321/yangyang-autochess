# T8 无头测试 Harness（tests/ + tools/）

分支：`feat/t8-test-harness`｜估时 1d｜所有权：`tests/*`（新建）、`tools/smoke_runner.*`（新建）｜禁触：生产代码（只读调用）。

## 目标
统一无头验收入口 `tests/smoke.tscn`：聚合 T1–T3/T6/T7 断言 + 确定性回放校验，供主会话合并审核一键跑。

## 规格
- smoke.tscn：Node `_ready` 顺序跑断言组，全过 `get_tree().quit(0)`，任一失败打印失败组名 `quit(1)`。
- 断言组：
  G1 数据：10 角色加载、synergies/balance schema 关键字段存在。
  G2 数值：护甲公式 35.71、升星 900→1620/55→82.5、star3 倍率。
  G3 羁绊：牧土 2/3 阈值（数据真相源，2026-12-02 裁决修订；青龙 2/4 覆盖契约阈值语义）、生克 +5% cap2 / +10%。
  G4 确定性：同 snapshot+seed ×100 hash 全同；回放 log 重放 hash 一致。
  G5 经济：10 回合状态迁移、金币序列、商店概率 ±3%（seed 固定样本 1000）。
  G6 存档：写→读回环、version 迁移。
  G7 资产：resolve 回退/tint/缓存。
- 基线命令：`Godot_v4.5.1-stable_win64.exe --headless --path . tests/smoke.tscn`；CI 无要求，本地跑。
- 断言失败信息含期望/实际值；禁 swallow 异常。
- 依赖未合并任务的组用 `has_method`/feature 检测跳过并打印 SKIP（不报失败），合并后自动启用。

## 验收
1. 当前 main（占位逻辑）跑 smoke：G1 过、其余 SKIP/占位适配过，exit 0。
2. T1–T3 合并后全组启用且过（主会话审核时跑）。
3. 故意注入错误（临时改断言期望）验证 exit 1 与失败组名打印，随后还原。
4. 不修改生产代码；EOF 换行。

## 交付
tests/smoke.tscn + smoke.gd + tools/smoke_runner.py（可选包装）+ PR（含 exit code 证据）。