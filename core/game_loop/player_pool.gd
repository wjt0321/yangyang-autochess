class_name PlayerPool
extends RefCounted
## 八人淘汰赛对手池（阶段 4a · A1-7 / A1-8）。
##
## 裁决依据：`docs/review/2026-12-06-主人裁决记录-阶段3-4-战斗语义-画风.md`
##   - S4-1 **A2 纯函数生成**：对手阵容 = f(match_seed, player_id, round)，无跨回合状态；
##     「成长」由 balance 曲线表达，同一对手在同一轮永远是同一队。
##   - S4-3 **配对细则**：存活玩家一轮内不重复、出局后重置、打野回合不配对；**奇数时打野**。
##   - S4-6 **名次结算时机**：玩家淘汰即结算（名次 = 当时存活人数 + 1）——由 4b 落地。
##
## 本文件只管「有哪些玩家、谁还活着、这一轮谁打谁」，
## **不管阵容生成**（阵容由 OpponentBuilder + RngDerive.for_roster 决定）。
##
## 确定性：玩家按 id 升序存数组（不用 Dictionary 迭代序）；配对用固定旋转算法
## （circle method），同输入恒等输出。

## 玩家 id：0 = 人类玩家，1..N-1 = AI。
const HUMAN_ID := 0

## 每个玩家一条记录：{id, hp, alive, eliminated_round}。
## 数组下标 = id（玩家按 id 升序固定排列）。
var players: Array[Dictionary] = []

## 本轮配对循环的起始回合（有人出局后重置 → 下一轮起重新开始不重复配对）。
var _cycle_start_round: int = 1

## 累计已配对的轮次数（决定本轮循环内的旋转量）。
var _cycle_rounds: int = 0

## 上一轮存活人数（用于检测出局 → 重置循环）。
var _last_alive_count: int = 0


func _init() -> void:
	pass


## 按 balance.players.count 建池（默认 8）。人类玩家 id = 0。
func setup(count: int, initial_hp: int) -> void:
	players.clear()
	for i in count:
		players.append({
			"id": i,
			"hp": initial_hp,
			"alive": true,
			"eliminated_round": 0,
		})
	_cycle_start_round = 1
	_cycle_rounds = 0
	_last_alive_count = count


func count() -> int:
	return players.size()


## 存活玩家 id 列表（按 id 升序，固定顺序）。
func alive_ids() -> Array[int]:
	var out: Array[int] = []
	for p in players:
		if bool(p.get("alive", false)):
			out.append(int(p.get("id", 0)))
	return out


func alive_count() -> int:
	return alive_ids().size()


func is_alive(player_id: int) -> bool:
	if player_id < 0 or player_id >= players.size():
		return false
	return bool(players[player_id].get("alive", false))


func hp_of(player_id: int) -> int:
	if player_id < 0 or player_id >= players.size():
		return 0
	return int(players[player_id].get("hp", 0))


## 扣血：clamp 到 0；血尽即出局（记 eliminated_round）。
## 返回是否因此出局。
func apply_hp_loss(player_id: int, loss: int, round_num: int) -> bool:
	if player_id < 0 or player_id >= players.size():
		return false
	var p: Dictionary = players[player_id]
	if not bool(p.get("alive", false)):
		return false
	p["hp"] = maxi(0, int(p.get("hp", 0)) - maxi(0, loss))
	if int(p["hp"]) <= 0:
		p["alive"] = false
		p["eliminated_round"] = round_num
		return true
	return false


## 本轮配对（circle method）：返回 [[a_id, b_id], ...]。
## 规则：
##   - 存活玩家两两配对；**同一轮循环内不重复**（circle method 天然保证）；
##   - 有人出局后循环重置（下一轮起重新开始）；
##   - 奇数存活时，最后一位去打野（返回时该位不出现在任何配对里，
##     由调用方用 `odd_one_out()` 取到并走打野分支）。
## 打野回合（is_pve_round = true）不配对任何玩家 → 返回空数组。
func pair_for_round(round_num: int, is_pve_round: bool = false) -> Array:
	if is_pve_round:
		return []
	var ids := alive_ids()
	var n := ids.size()
	if n < 2:
		return []
	# 有人出局 → 循环重置（本轮重新开始配对）。
	if n != _last_alive_count:
		_cycle_start_round = round_num
		_cycle_rounds = 0
		_last_alive_count = n
	var offset := _cycle_rounds
	_cycle_rounds += 1
	# circle method：固定第一个玩家，其余按 offset 旋转。
	var head: int = ids[0]
	var rest: Array[int] = []
	for i in range(1, n):
		rest.append(ids[i])
	var m := rest.size()
	var rotated: Array[int] = []
	for i in m:
		rotated.append(rest[(i + offset) % m])
	var order: Array[int] = [head]
	order.append_array(rotated)
	var pairs: Array = []
	# 偶数：首尾配对；奇数：最后一个落单（打野）。
	var half := n / 2
	for i in half:
		pairs.append([order[i], order[n - 1 - i]])
	return pairs


## 奇数存活时落单的那位（去打野）。偶数 → -1。
func odd_one_out(pairs: Array) -> int:
	var ids := alive_ids()
	if ids.size() % 2 == 0:
		return -1
	var seen := {}
	for pair in pairs:
		var arr: Array = pair
		seen[int(arr[0])] = true
		seen[int(arr[1])] = true
	for id in ids:
		if not seen.has(id):
			return id
	return -1


## 人类玩家（id = 0）本轮的对手 id；人类已出局 / 打野回合 / 无配对 → -1。
func human_opponent(pairs: Array) -> int:
	for pair in pairs:
		var arr: Array = pair
		if int(arr[0]) == HUMAN_ID:
			return int(arr[1])
		if int(arr[1]) == HUMAN_ID:
			return int(arr[0])
	return -1


## 名次（4b 用）：玩家淘汰时名次 = 当时存活人数 + 1；最后存活者 = 1。
## 未出局返回 0（尚无确定名次）。
##
## 口径（裁决 S4-6）：名次 = 1 + 「比自己撑得更久的人数」。
##   撑得更久 = 仍存活，或出局回合更晚；同回合出局时按 id 大者排后（确定性、不重号）。
## 例：8 人局 A 第 1 回合出局、B 第 2 回合出局、6 人存活 → A = 1+6+1 = 8，B = 1+6 = 7。
func rank_of(player_id: int) -> int:
	if is_alive(player_id):
		return 0
	var eliminated_at := int(players[player_id].get("eliminated_round", 0))
	var survived_longer := 0
	for p in players:
		if p is Dictionary and bool(p.get("alive", false)):
			survived_longer += 1
			continue
		if not (p is Dictionary):
			continue
		var pid := int(p.get("id", -1))
		if pid == player_id:
			continue
		var r := int(p.get("eliminated_round", 0))
		if r > eliminated_at or (r == eliminated_at and pid > player_id):
			survived_longer += 1
	return survived_longer + 1


## 重置循环状态（新的一局）。
func reset_cycle() -> void:
	_cycle_start_round = 1
	_cycle_rounds = 0
	_last_alive_count = alive_count()
