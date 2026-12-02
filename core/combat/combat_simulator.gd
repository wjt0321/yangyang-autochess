class_name CombatSimulator
extends RefCounted
## 自动战斗模拟：确定性 tick 推进，寻敌/攻击/技能/胜负判定（GDD 4.7）。
## 占位框架：接口与信号已定义；MVP 目标为 30–60 秒内结束、结果可理解。
## 纪律：纯逻辑，不引用渲染与平台 SDK；同种子可复现（供回放/异步挑战）。

signal combat_ended(result: Dictionary)
signal tick_processed(elapsed: float)

var units_a: Array[UnitInstance] = []
var units_b: Array[UnitInstance] = []
var elapsed: float = 0.0
var time_limit: float = 45.0
var rng := RandomNumberGenerator.new()
var running: bool = false

func setup(p_a: Array[UnitInstance], p_b: Array[UnitInstance], seed_value: int = 0) -> void:
	units_a = p_a
	units_b = p_b
	elapsed = 0.0
	rng.seed = seed_value
	time_limit = float(DataRegistry.balance.get("combat", {}).get("time_limit_sec", 45.0))
	running = true
	# TODO: 开战事件（羁绊 event 触发、斥候绕后、冲锋突进）

func step(dt: float) -> void:
	if not running:
		return
	elapsed += dt
	# TODO: 每 tick —— 状态效果结算(灼烧/回复) → 目标选择 → 移动 → 普攻 → 技能释放
	# 占位：直接按超时判负，保证流程可走通
	if elapsed >= time_limit:
		_finish(_judge_by_remaining_hp())
	tick_processed.emit(elapsed)

func _judge_by_remaining_hp() -> Dictionary:
	var hp_a := 0.0
	var hp_b := 0.0
	for u in units_a:
		if u.is_alive:
			hp_a += u.current_hp
	for u in units_b:
		if u.is_alive:
			hp_b += u.current_hp
	return { "win": hp_a >= hp_b, "hp_a": hp_a, "hp_b": hp_b, "elapsed": elapsed }

func _finish(result: Dictionary) -> void:
	running = false
	combat_ended.emit(result)
