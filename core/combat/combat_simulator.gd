class_name CombatSimulator
extends RefCounted
## 确定性纯数据战斗：固定 0.1 秒 tick，不依赖 Node、AutoLoad 或平台 SDK。

const Damage = preload("res://core/combat/damage_formula.gd")
const Targets = preload("res://core/combat/target_selector.gd")
const TICK_SECONDS := 0.1
const MAX_TICKS := 400
const OVERTIME_START := 25.0
const OVERTIME_WINDOW := 15.0
const OVERTIME_CC_IMMUNE_AT := 33.0
const EPSILON := 0.000001


static func simulate(snapshot: Dictionary, seed: int) -> Dictionary:
	var units_a := _normalize_team(snapshot.get("units_a", []), 0)
	var units_b := _normalize_team(snapshot.get("units_b", []), 1)
	var teams: Array = [units_a, units_b]
	var units: Array = []
	units.append_array(units_a)
	units.append_array(units_b)
	var log: Array = []
	_record(log, 0, 0.0, "battle_start")

	var winner := _winner_without_combat(units_a, units_b)
	if winner != -2:
		return _finish(winner, units_a, units_b, log, 0, 0.0)

	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var final_tick := 0
	var elapsed := 0.0
	for tick in range(1, MAX_TICKS + 1):
		final_tick = tick
		elapsed = float(tick) * TICK_SECONDS
		var modifiers := overtime_modifiers(elapsed)
		for unit: Dictionary in units:
			_tick_status(unit, tick, elapsed, log)
		for unit: Dictionary in units:
			if not bool(unit.is_alive):
				continue
			var enemies: Array = teams[1 - int(unit.side)]
			_tick_attack(unit, enemies, tick, elapsed, log, rng, modifiers)
			if _has_living(enemies):
				_tick_skill(unit, enemies, tick, elapsed, log, modifiers)
			if not _has_living(enemies):
				break
		if not _has_living(units_a) or not _has_living(units_b):
			winner = 0 if _has_living(units_a) else 1
			break

	if winner == -2:
		winner = _judge_by_remaining_hp_ratio(units_a, units_b)
	return _finish(winner, units_a, units_b, log, final_tick, elapsed)


static func _normalize_team(raw_team: Array, side: int) -> Array:
	var result: Array = []
	for index in range(raw_team.size()):
		result.append(_normalize_unit(raw_team[index], side, index))
	return result


static func _normalize_unit(raw: Dictionary, side: int, index: int) -> Dictionary:
	var stats: Dictionary = raw.get("stats", {}).duplicate(true)
	var hp := maxf(0.0, float(stats.get("hp", 0.0)))
	var max_hp := maxf(0.0, float(stats.get("max_hp", hp)))
	var current_hp := clampf(float(raw.get("current_hp", hp)), 0.0, max_hp)
	var cell_data: Array = raw.get("cell", [0, 0])
	var active: Dictionary = raw.get("skill_active", {}).duplicate(true)
	var interval := maxf(0.05, float(stats.get("atk_interval", 1.0)))
	return {
		"id": str(raw.get("id", "%d:%d" % [side, index])),
		"side": side,
		"index": index,
		"cell": Vector2i(int(cell_data[0]), int(cell_data[1])),
		"stats": stats,
		"max_hp": max_hp,
		"current_hp": current_hp,
		"shield": maxf(0.0, float(raw.get("shield", 0.0))),
		"is_alive": current_hp > 0.0,
		"attack_remaining": interval,
		"skill_remaining": maxf(0.0, float(active.get("cooldown", 0.0))),
		"skill_active": active,
		"skill_passive": raw.get("skill_passive", {}).duplicate(true),
		"attack_speed_stacks": 0,
		"attack_speed_value": 0.0,
		"buff_remaining": 0.0,
	}


static func _winner_without_combat(units_a: Array, units_b: Array) -> int:
	var alive_a := _has_living(units_a)
	var alive_b := _has_living(units_b)
	if alive_a and alive_b:
		return -2
	if alive_a:
		return 0
	if alive_b:
		return 1
	return -1


static func _has_living(units: Array) -> bool:
	for unit: Dictionary in units:
		if bool(unit.is_alive):
			return true
	return false


static func _tick_status(unit: Dictionary, tick: int, elapsed: float, log: Array) -> void:
	if int(unit.attack_speed_stacks) <= 0:
		return
	unit["buff_remaining"] = float(unit.buff_remaining) - TICK_SECONDS
	if float(unit.buff_remaining) <= EPSILON:
		unit["buff_remaining"] = 0.0
		unit["attack_speed_stacks"] = 0
		unit["attack_speed_value"] = 0.0
		_record(log, tick, elapsed, "status_expired", {"actor": unit.id, "status": "self_atk_speed_buff"})


static func _tick_attack(unit: Dictionary, enemies: Array, tick: int, elapsed: float, log: Array, rng: RandomNumberGenerator, modifiers: Dictionary) -> void:
	var speed := (1.0 + float(unit.attack_speed_value) * int(unit.attack_speed_stacks)) * float(modifiers.attack_speed)
	unit["attack_remaining"] = float(unit.attack_remaining) - TICK_SECONDS * speed
	if float(unit.attack_remaining) > EPSILON:
		return
	var stats: Dictionary = unit.stats
	var interval := maxf(0.05, float(stats.get("atk_interval", 1.0)))
	while float(unit.attack_remaining) <= EPSILON:
		var target: Variant = Targets.nearest_enemy(unit, enemies, float(stats.get("range", 1.0)))
		if target == null:
			unit["attack_remaining"] = 0.0
			return
		unit["attack_remaining"] = float(unit.attack_remaining) + interval
		if _roll_dodge(target, tick, elapsed, log, rng):
			continue
		var raw_damage := float(stats.get("atk", 0.0)) * float(modifiers.damage)
		var hp_damage := Damage.apply(target, raw_damage)
		_record(log, tick, elapsed, "attack", {
			"actor": unit.id,
			"target": target.id,
			"amount": _round4(hp_damage),
		})
		_apply_on_hit(unit, tick, elapsed, log)
		_record_death_if_needed(target, tick, elapsed, log)


static func _roll_dodge(target: Dictionary, tick: int, elapsed: float, log: Array, rng: RandomNumberGenerator) -> bool:
	var passive: Dictionary = target.get("skill_passive", {})
	if passive.get("condition", "") != "always" or passive.get("effect", "") != "dodge_when_backline":
		return false
	var params: Dictionary = passive.get("params", {})
	if params.get("require_row", "") == "back" and int(target.cell.y) != 1:
		return false
	var chance := clampf(float(params.get("dodge_chance", 0.0)), 0.0, 1.0)
	if chance <= 0.0:
		return false
	var roll := rng.randf()
	var dodged := roll < chance
	_record(log, tick, elapsed, "dodge_check", {
		"actor": target.id,
		"roll": _round4(roll),
		"dodged": dodged,
	})
	return dodged


static func _apply_on_hit(unit: Dictionary, tick: int, elapsed: float, log: Array) -> void:
	var passive: Dictionary = unit.get("skill_passive", {})
	if passive.get("condition", "") != "on_hit" or passive.get("effect", "") != "self_atk_speed_buff":
		return
	var params: Dictionary = passive.get("params", {})
	var max_stacks := maxi(0, int(params.get("max_stacks", 0)))
	if max_stacks <= 0:
		return
	var stacks := mini(max_stacks, int(unit.attack_speed_stacks) + 1)
	unit["attack_speed_stacks"] = stacks
	unit["attack_speed_value"] = float(params.get("value", 0.0))
	unit["buff_remaining"] = maxf(0.0, float(params.get("duration", 0.0)))
	_record(log, tick, elapsed, "status_applied", {
		"actor": unit.id,
		"status": "self_atk_speed_buff",
		"stacks": stacks,
		"duration": _round4(float(unit.buff_remaining)),
	})


static func _tick_skill(unit: Dictionary, enemies: Array, tick: int, elapsed: float, log: Array, modifiers: Dictionary) -> void:
	var active: Dictionary = unit.skill_active
	if active.is_empty() or active.get("trigger", "") != "cooldown":
		return
	unit["skill_remaining"] = float(unit.skill_remaining) - TICK_SECONDS
	if float(unit.skill_remaining) > EPSILON:
		return
	var effect := str(active.get("effect_type", ""))
	if effect not in ["dash_damage", "blink_strike", "piercing_shot"]:
		return
	var params: Dictionary = active.get("params", {})
	var stats: Dictionary = unit.stats
	var skill_range := float(stats.get("range", 1.0))
	if effect == "dash_damage":
		skill_range += maxf(0.0, float(params.get("dash_cells", 0.0)))
	var target: Variant = Targets.nearest_enemy(unit, enemies, skill_range)
	if target == null:
		unit["skill_remaining"] = 0.0
		return
	var raw_damage := float(stats.get("atk", 0.0)) * float(params.get("damage_mult", 1.0)) * float(modifiers.damage)
	var hp_damage := Damage.apply(target, raw_damage)
	unit["skill_remaining"] = float(unit.skill_remaining) + maxf(0.0, float(active.get("cooldown", 0.0)))
	_record(log, tick, elapsed, "skill", {
		"actor": unit.id,
		"target": target.id,
		"effect": effect,
		"amount": _round4(hp_damage),
	})
	_record_death_if_needed(target, tick, elapsed, log)


static func _record_death_if_needed(target: Dictionary, tick: int, elapsed: float, log: Array) -> void:
	if bool(target.is_alive):
		return
	_record(log, tick, elapsed, "death", {"actor": target.id})


static func _judge_by_remaining_hp_ratio(units_a: Array, units_b: Array) -> int:
	var max_a := _side_max_hp(units_a)
	var max_b := _side_max_hp(units_b)
	var ratio_a := _side_hp(units_a) / max_a if max_a > 0.0 else 0.0
	var ratio_b := _side_hp(units_b) / max_b if max_b > 0.0 else 0.0
	if absf(ratio_a - ratio_b) <= EPSILON:
		return -1
	return 0 if ratio_a > ratio_b else 1


static func _side_max_hp(units: Array) -> float:
	var total := 0.0
	for unit: Dictionary in units:
		total += float(unit.max_hp)
	return total


static func _side_hp(units: Array) -> float:
	var total := 0.0
	for unit: Dictionary in units:
		total += float(unit.current_hp)
	return total


static func _finish(winner: int, units_a: Array, units_b: Array, log: Array, tick: int, elapsed: float) -> Dictionary:
	var hp_remaining: Array = [_round4(_side_hp(units_a)), _round4(_side_hp(units_b))]
	_record(log, tick, elapsed, "battle_end", {"winner": winner, "hp_remaining": hp_remaining})
	return {
		"winner": winner,
		"hp_remaining": hp_remaining,
		"log": log,
		"replay_hash": _sha256_hex(canonical_json(log)),
	}


static func overtime_modifiers(elapsed: float) -> Dictionary:
	var level := 0
	if elapsed >= OVERTIME_START:
		var overtime_elapsed := clampf(elapsed - OVERTIME_START, 0.0, OVERTIME_WINDOW)
		level = mini(15, int(floor(overtime_elapsed + EPSILON)) + 1)
	var damage := 1.0 if level == 0 else pow(1.08, float(level))
	return {
		"damage": damage,
		"attack_speed": damage,
		"healing": maxf(0.4, 1.0 - 0.1 * float(level)),
		"cc_immune": elapsed >= OVERTIME_CC_IMMUNE_AT,
	}


static func canonical_json(value: Variant) -> String:
	match typeof(value):
		TYPE_NIL:
			return "null"
		TYPE_BOOL:
			return "true" if value else "false"
		TYPE_INT:
			return str(value)
		TYPE_FLOAT:
			return "%.4f" % _round4(float(value))
		TYPE_STRING, TYPE_STRING_NAME:
			return JSON.stringify(str(value))
		TYPE_ARRAY:
			var parts := PackedStringArray()
			for item: Variant in value:
				parts.append(canonical_json(item))
			return "[" + ",".join(parts) + "]"
		TYPE_DICTIONARY:
			var keys: Array = value.keys()
			keys.sort()
			var parts := PackedStringArray()
			for key: Variant in keys:
				parts.append(JSON.stringify(str(key)) + ":" + canonical_json(value[key]))
			return "{" + ",".join(parts) + "}"
		_:
			push_error("canonical_json only supports JSON-compatible values")
			return ""


static func _sha256_hex(canonical: String) -> String:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return ""
	if context.update(canonical.to_utf8_buffer()) != OK:
		return ""
	return context.finish().hex_encode()


static func _record(log: Array, tick: int, elapsed: float, event_type: String, fields: Dictionary = {}) -> void:
	var event := {
		"tick": tick,
		"time": _round4(elapsed),
		"type": event_type,
	}
	event.merge(fields, true)
	log.append(event)


static func _round4(value: float) -> float:
	var rounded := roundf(value * 10000.0) / 10000.0
	return 0.0 if absf(rounded) <= EPSILON else rounded
