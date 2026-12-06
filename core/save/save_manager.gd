extends Node
## SaveManager（AutoLoad）：本地 JSON 存档 —— 最高分 / A9 图鉴收集记录 / 设置。
##
## 存档路径：user://save.json
## schema（**v2**，阶段 4b · 裁决 S4-8）：
## {
##   "version": 2,
##   "best_score": 0,
##   "best_rank": 0,          # 历史最佳名次（1 = 吃鸡；0 = 尚无名次记录）
##   "characters": { "<角色ID>": { "max_star": 0, "best_score": 0, "unlocked": false } },
##   "settings": { "volume": 0.8 }
## }
## v1 → v2 迁移：migrate_data() 补 `best_rank`（缺省 0），既有字段一律不动。
##
## 纪律：
## - core 层不引用平台 SDK（本地文件 IO 属 core 允许）。
## - 版本迁移走 migrate_data() 钩子：旧档补齐缺失字段并升级到 CURRENT_VERSION，不崩不丢数据。
## - 结算写档只读消费 T2 的 match_finished 信号，不改 T2 文件（见 bind_match_controller）。

const SAVE_PATH := "user://save.json"
const CURRENT_VERSION := 2
const DEFAULT_VOLUME := 0.8
const SCAN_INTERVAL := 0.5

signal save_loaded(data: Dictionary)
signal save_written(data: Dictionary)
signal character_record_updated(id: String, record: Dictionary)

var data: Dictionary = {}
var _bound_controllers: Array = []
var _scan_accum := 0.0

func _ready() -> void:
	load_game()

# --- 载入 / 保存 ---

## 读取存档（不存在则建新档）；返回值即内存数据。
func load_game() -> Dictionary:
	var raw := _read_file()
	if raw.is_empty():
		data = _default_data()
	else:
		data = migrate_data(raw)
	save_loaded.emit(data)
	return data

## 写盘（user://save.json）。
func save_game() -> bool:
	data["version"] = CURRENT_VERSION
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		push_error("[SaveManager] 无法写入存档: " + SAVE_PATH)
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	save_written.emit(data)
	return true

## 是否存在存档文件（主菜单「继续」用）。
func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

## 供测试/调试：清档。
func clear_game() -> void:
	data = _default_data()
	save_game()

# --- 版本迁移钩子 ---

## 版本迁移：任何旧档都能安全升级到 CURRENT_VERSION（缺字段补默认，保留已有数据）。
static func migrate_data(raw: Dictionary) -> Dictionary:
	var out := raw.duplicate(true)
	var version := int(out.get("version", 0))
	if version < 1:
		# v0：早期占位档（可能只有 best_score），补齐 characters / settings
		out["characters"] = out.get("characters", {})
		out["settings"] = out.get("settings", {})
		version = 1
	out["version"] = version
	out["best_score"] = int(out.get("best_score", 0))
	# 阶段 4b（裁决 S4-8）：v1 → v2 补 best_rank（缺省 0 = 尚无名次记录）。
	# 既有字段一律不动 → 老存档迁移不丢数据。
	if version < 2:
		out["best_rank"] = int(out.get("best_rank", 0))
		version = 2
		out["version"] = version
	out["best_rank"] = int(out.get("best_rank", 0))

	var chars: Dictionary = out.get("characters", {})
	for id in chars.keys():
		var rec: Dictionary = chars[id]
		rec["max_star"] = int(rec.get("max_star", 0))
		rec["best_score"] = int(rec.get("best_score", 0))
		rec["unlocked"] = bool(rec.get("unlocked", false))
	out["characters"] = chars

	var settings: Dictionary = out.get("settings", {})
	settings["volume"] = clampf(float(settings.get("volume", DEFAULT_VOLUME)), 0.0, 1.0)
	out["settings"] = settings
	return out

static func _default_data() -> Dictionary:
	return {
		"version": CURRENT_VERSION,
		"best_score": 0,
		"best_rank": 0,
		"characters": {},
		"settings": { "volume": DEFAULT_VOLUME },
	}

func _read_file() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		push_warning("[SaveManager] 无法读取存档: " + SAVE_PATH)
		return {}
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	push_warning("[SaveManager] 存档解析失败，按新档处理")
	return {}

# --- 收集记录（A9） ---

## 取角色收集记录（未收录返回全 0 / 未解锁）。
func get_character_record(id: String) -> Dictionary:
	var chars: Dictionary = data.get("characters", {})
	var rec: Dictionary = chars.get(id, {})
	return {
		"max_star": int(rec.get("max_star", 0)),
		"best_score": int(rec.get("best_score", 0)),
		"unlocked": bool(rec.get("unlocked", false)),
	}

## 更新角色收集记录（星级 / 分数只增不减）。
func update_character(id: String, star: int = 0, score: int = 0, unlocked: bool = false) -> Dictionary:
	if id == "":
		return {}
	var chars: Dictionary = data.get("characters", {})
	var rec: Dictionary = chars.get(id, {})
	rec["max_star"] = maxi(int(rec.get("max_star", 0)), star)
	rec["best_score"] = maxi(int(rec.get("best_score", 0)), score)
	if unlocked:
		rec["unlocked"] = true
	chars[id] = rec
	data["characters"] = chars
	character_record_updated.emit(id, rec)
	return rec

# --- 设置 ---

func get_volume() -> float:
	var settings: Dictionary = data.get("settings", {})
	return clampf(float(settings.get("volume", DEFAULT_VOLUME)), 0.0, 1.0)

func set_volume(v: float) -> void:
	var settings: Dictionary = data.get("settings", {})
	settings["volume"] = clampf(v, 0.0, 1.0)
	data["settings"] = settings
	save_game()

# --- 结算写档（只读消费 T2 的 match_finished） ---

## 记录一局结果：刷新最高分与角色收集记录。
func record_match_result(payload: Dictionary) -> void:
	if payload.is_empty():
		return
	var score := _extract_score(payload)
	if score > int(data.get("best_score", 0)):
		data["best_score"] = score
	# 阶段 4b（裁决 S4-8）：记历史最佳名次（**名次越小越好** → 取 min；0 = 无记录）。
	var rank := int(payload.get("rank", 0))
	if rank > 0:
		var prev := int(data.get("best_rank", 0))
		if prev <= 0 or rank < prev:
			data["best_rank"] = rank
	for entry in _extract_character_entries(payload):
		var id := str(entry.get("id", ""))
		if id == "":
			continue
		var star := int(entry.get("star", 0))
		var per_score := int(entry.get("score", score))   # 未带单角色分数时按本局分数记
		update_character(id, star, per_score, true)
	save_game()

## 绑定对局控制器：连上它的 match_finished（只读消费，不改 T2 文件）。
func bind_match_controller(controller: Object) -> bool:
	if controller == null or _bound_controllers.has(controller):
		return false
	if not controller.has_signal("match_finished"):
		return false
	controller.connect("match_finished", _on_match_finished)
	_bound_controllers.append(controller)
	return true

func _on_match_finished(score: Dictionary) -> void:
	record_match_result(score)

func _process(delta: float) -> void:
	_scan_accum += delta
	if _scan_accum < SCAN_INTERVAL:
		return
	_scan_accum = 0.0
	_scan_controllers()

## 扫描场景树里的对局控制器并自动绑定（T2 的 match_finished 落地后即自动生效）。
func _scan_controllers() -> void:
	var tree := get_tree()
	if tree == null or tree.root == null:
		return
	_scan_node(tree.root)

func _scan_node(node: Node) -> void:
	# 只看带 controller 属性的节点（对局场景的 MatchController），避免对普通节点取值报错
	if "controller" in node:
		var controller = node.get("controller")
		if controller != null:
			bind_match_controller(controller)
	for child in node.get_children():
		_scan_node(child)

# --- 结算载荷解析（兼容 T2 未定稿的字段命名） ---

static func _extract_score(payload: Dictionary) -> int:
	for key in ["score", "total_score", "total", "points"]:
		if payload.has(key):
			var v = payload[key]
			if v is int or v is float:
				return int(v)
			if v is Dictionary:
				return int((v as Dictionary).get("value", 0))
	return 0

## 从结算载荷里抽出角色条目（id / star / score），字段命名做多路兼容。
static func _extract_character_entries(payload: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for key in ["characters", "roster", "units", "board"]:
		if not payload.has(key):
			continue
		var list = payload[key]
		if not (list is Array):
			continue
		for item in list:
			if item is String:
				out.append({ "id": str(item), "star": 0 })
			elif item is Dictionary:
				var d: Dictionary = item
				var id := str(d.get("id", d.get("character_id", "")))
				if id == "":
					continue
				var entry := { "id": id, "star": int(d.get("star", 0)) }
				# T28：源条目带 score 才写 score 键。record_match_result 靠 entry.get("score", score)
				# 回退到本局总分；此前无条件写死 0，使该回退永远失效（角色 best_score 恒为 0）。
				if d.has("score"):
					entry["score"] = int(d.get("score", 0))
				out.append(entry)
	if payload.has("stars") and payload["stars"] is Dictionary:
		var stars: Dictionary = payload["stars"]
		for id in stars.keys():
			var sid := str(id)
			var found := false
			for e in out:
				if str(e["id"]) == sid:
					found = true
					break
			if not found:
				out.append({ "id": sid, "star": int(stars[id]) })
	return out
