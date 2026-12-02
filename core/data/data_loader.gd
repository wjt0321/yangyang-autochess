class_name DataLoader
extends RefCounted
## 数据加载工具：所有配置表（棋子/羁绊/数值）统一从这里读取。
## 纪律：代码只实现通用规则，具体内容由 JSON 数据表驱动（GDD 7.4）。

const CHARACTERS_DIR := "res://core/data/characters/"

static func load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("[DataLoader] 配置文件不存在: " + path)
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("[DataLoader] 无法打开: " + path)
		return {}
	var text := f.get_as_text()
	# 容错：跳过文件开头的整行注释（配置表允许 # 注释头）
	while text.begins_with("#"):
		var nl := text.find("\n")
		if nl < 0:
			break
		text = text.substr(nl + 1)
	var parsed = JSON.parse_string(text)
	if parsed == null or not (parsed is Dictionary):
		push_error("[DataLoader] JSON 解析失败: " + path)
		return {}
	return parsed

static func load_all_characters() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var dir := DirAccess.open(CHARACTERS_DIR)
	if dir == null:
		push_error("[DataLoader] 角色目录不存在: " + CHARACTERS_DIR)
		return result
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if fname.ends_with(".json"):
			var data := load_json(CHARACTERS_DIR + fname)
			if not data.is_empty():
				result.append(data)
		fname = dir.get_next()
	dir.list_dir_end()
	result.sort_custom(func(a, b): return str(a.get("id", "")) < str(b.get("id", "")))
	return result
