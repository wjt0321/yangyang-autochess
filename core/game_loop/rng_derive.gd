class_name RngDerive
extends RefCounted
## 派生随机种子（阶段 4a · A1-1）。
##
## 为什么需要：阶段 4 之前随机数来自**单一共享 rng 按顺序消费**（商店 → 对手 → 战斗种子）。
## 一轮 4 场对战下，AI 侧的消费会污染玩家侧序列；有人出局后配对变化会让后续所有种子漂移。
## 改为「按（match_seed + 用途键）派生」后：
##   - 任意单场对战可独立复现与校验（给定 match_seed + 双方 ID + 轮次 → 同结果）；
##   - 配对变化不影响其他对局；
##   - AI 的 3 场不污染玩家侧。
##
## 派生函数：对 `str(match_seed) + "|" + "|".join(keys)` 做 SHA-256，取前 8 字节转 int。
## 与 `replay_hash` 同族（`combat_simulator.gd` 的 `_sha256_hex` / `canonical_json` 模式）。
##
## 确定性：SHA-256 是纯函数；键以数组序拼接（调用方保证顺序固定），
## 不依赖 Dictionary 迭代序 → 同参数恒等输出。

## 派生一个 64 位种子。keys 按数组序拼接，调用方必须保证顺序固定。
## 8 字节按大端拼装；GDScript int 为 64 位有符号，最高位为 1 时自然回绕为负数
## —— 这是确定性的二进制补码行为，`RandomNumberGenerator.seed` 接受负数。
static func derive(match_seed: int, keys: Array) -> int:
	var canonical := str(match_seed)
	for k in keys:
		canonical += "|" + str(k)
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK:
		return 0
	if context.update(canonical.to_utf8_buffer()) != OK:
		return 0
	var digest := context.finish()
	var out := 0
	for i in mini(8, digest.size()):
		out = (out << 8) | int(digest[i])
	return out


## 派生一个已播种的 RandomNumberGenerator（最常用形态）。
static func make_rng(match_seed: int, keys: Array) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = derive(match_seed, keys)
	return rng


# --- 三个用途键（阶段 4a 提案 §叉 B）---

## 商店：`derive(match_seed, "shop", player_id, round)`。
static func for_shop(match_seed: int, player_id: int, round_num: int) -> RandomNumberGenerator:
	return make_rng(match_seed, ["shop", player_id, round_num])


## 阵容：`derive(match_seed, "roster", player_id, round)`。
static func for_roster(match_seed: int, player_id: int, round_num: int) -> RandomNumberGenerator:
	return make_rng(match_seed, ["roster", player_id, round_num])


## 战斗：`derive(match_seed, "battle", round, min(a_id, b_id), max(a_id, b_id))`。
## pair_key 排序 → **与配对顺序无关**（同一对无论谁先谁后，种子恒等）。
static func for_battle(match_seed: int, round_num: int, a_id: int, b_id: int) -> int:
	var lo := mini(a_id, b_id)
	var hi := maxi(a_id, b_id)
	return derive(match_seed, ["battle", round_num, lo, hi])


# --- 阶段 4c：打野回合用途键 ---

## 野怪队：`derive(match_seed, "neutral", round)`。
## 键里**不含 player_id** —— 同一回合全场所有玩家打同一波野怪（Dota Auto Chess 口径）。
static func for_neutral(match_seed: int, round_num: int) -> RandomNumberGenerator:
	return make_rng(match_seed, ["neutral", round_num])


## 打野战斗种子：`derive(match_seed, "battle", "neutral", round, player_id)`。
## 与 for_battle 的键空间不相交（多一个 "neutral" 字符串键），不会与任何玩家配对撞种子。
static func for_neutral_battle(match_seed: int, round_num: int, player_id: int) -> int:
	return derive(match_seed, ["battle", "neutral", round_num, player_id])
