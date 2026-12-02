class_name MatchStateMachine
extends RefCounted
## 对局状态机：商店 → 布阵 → 战斗 → 结算（GDD 4.1 / 7.1）。
## 占位框架：状态与合法迁移已定义，各状态的业务逻辑由 MatchController 填充。

enum State { SHOP, PREP, BATTLE, SETTLE }

signal state_changed(from: State, to: State)

var current: State = State.SHOP

const LEGAL_TRANSITIONS := {
	State.SHOP: [State.PREP],
	State.PREP: [State.SHOP, State.BATTLE],
	State.BATTLE: [State.SETTLE],
	State.SETTLE: [State.SHOP],
}

func transition(to: State) -> bool:
	if to == current:
		return false
	if not (to in LEGAL_TRANSITIONS.get(current, [])):
		push_warning("[MatchStateMachine] 非法迁移: %s -> %s" % [State.keys()[current], State.keys()[to]])
		return false
	var from := current
	current = to
	state_changed.emit(from, to)
	return true

func reset() -> void:
	current = State.SHOP
