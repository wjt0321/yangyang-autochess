class_name MatchStateMachine
extends RefCounted
## 对局状态机：准备（商店 SHOP ⇄ 布阵 PREP）→ 战斗 → 结算 → 下一回合 / 终局（GDD 4.1 / 7.1）。
## R10 结算后进入 FINISHED，整局结束；非法迁移一律拒绝并告警。

enum State { SHOP, PREP, BATTLE, SETTLE, FINISHED }

signal state_changed(from: State, to: State)

var current: State = State.SHOP

const LEGAL_TRANSITIONS := {
	State.SHOP: [State.PREP],
	State.PREP: [State.SHOP, State.BATTLE],
	State.BATTLE: [State.SETTLE],
	State.SETTLE: [State.SHOP, State.FINISHED],
	State.FINISHED: [],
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
