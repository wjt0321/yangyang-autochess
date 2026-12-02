class_name WebStorage
extends RefCounted
## 网页本地存档桥接：localStorage（Web 运行时）→ 内存字典（回退，桌面/无头，标注）。
##
## 实现要点：
##   - 走 JavaScriptBridge.eval 单线程调用（与 4.5 Web 单线程导出设定一致，禁线程/Worker）。
##   - 非 Web 运行时（桌面编辑器 / 无头 smoke）没有 JavaScriptBridge，回退内存字典并打印标注，
##     同时把内存字典写穿到 user:// 镜像文件，保留本地调试期的持久性（内存字典为准）。
##   - JSON 序列化统一走 JSON.stringify，读回走 JSON.parse_string。

const BACKEND_LOCALSTORAGE := "localstorage"
const BACKEND_MEMORY := "memory"

## 桌面/无头运行时是否把内存字典写穿到 user:// 镜像文件。
const MIRROR_PATH := "user://web_local_store.json"

## 当前生效后端：BACKEND_LOCALSTORAGE 或 BACKEND_MEMORY。
var backend: String = BACKEND_MEMORY
## 回退原因（backend == BACKEND_MEMORY 时说明为什么没走 localStorage）。
var fallback_reason: String = ""
## 写穿镜像开关（默认开；纯内存模式可关掉做隔离测试）。
var mirror_to_user_file: bool = true

var _memory: Dictionary = {}
var _annotated: bool = false

func _init() -> void:
	if has_javascript_bridge():
		backend = BACKEND_LOCALSTORAGE
	else:
		backend = BACKEND_MEMORY
		fallback_reason = "当前非 Web 运行时，JavaScriptBridge 不可用"
		_load_mirror()

## Web 运行时且 JavaScriptBridge 单例可用。
static func has_javascript_bridge() -> bool:
	if not OS.has_feature("web"):
		return false
	return Engine.has_singleton("JavaScriptBridge")

## 是否跨会话持久：localStorage，或内存字典写穿镜像文件。
func is_persistent() -> bool:
	return backend == BACKEND_LOCALSTORAGE or mirror_to_user_file

## 后端描述（给日志/调试用）。
func describe() -> String:
	if backend == BACKEND_LOCALSTORAGE:
		return "localStorage"
	return "内存字典（%s）" % fallback_reason

## 写入：localStorage 优先；不可用或写入失败则回退内存字典并标注。
func save(key: String, value: Variant) -> void:
	var payload := JSON.stringify(value)
	if backend == BACKEND_LOCALSTORAGE and _js_set(key, payload):
		return
	if backend == BACKEND_LOCALSTORAGE:
		backend = BACKEND_MEMORY
		fallback_reason = "localStorage 写入失败（浏览器限制或存储配额耗尽）"
	_memory[key] = payload
	_annotate()
	_write_mirror()

## 读取：localStorage 优先，其次内存字典；都没有返回 null。
func load(key: String) -> Variant:
	if backend == BACKEND_LOCALSTORAGE:
		var raw: Variant = _js_get(key)
		if raw != null:
			return JSON.parse_string(str(raw))
	if _memory.has(key):
		return JSON.parse_string(str(_memory[key]))
	return null

## 指定键是否存在。
func has(key: String) -> bool:
	if backend == BACKEND_LOCALSTORAGE and _js_get(key) != null:
		return true
	return _memory.has(key)

## 回退标注（只打印一次）。
func _annotate() -> void:
	if _annotated:
		return
	_annotated = true
	var mirror_note := "；桌面/无头调试写穿 %s" % MIRROR_PATH if mirror_to_user_file else ""
	print("[WebStorage] localStorage 不可用（%s）：回退内存字典，内存为准%s" % [fallback_reason, mirror_note])

## localStorage 写入（单线程 eval，失败返回 false）。
func _js_set(key: String, payload: String) -> bool:
	var code := "(function(){try{window.localStorage.setItem(%s,%s);return true;}catch(e){return false;}})()" % [
		JSON.stringify(key),
		JSON.stringify(payload),
	]
	return JavaScriptBridge.eval(code, true) == true

## localStorage 读取（单线程 eval，没有该键返回 null）。
func _js_get(key: String) -> Variant:
	var code := "(function(){try{var v=window.localStorage.getItem(%s);return (v===null)?null:String(v);}catch(e){return null;}})()" % JSON.stringify(key)
	return JavaScriptBridge.eval(code, true)

## 写穿镜像（user://），让桌面/无头调试期保留历史数据。
func _write_mirror() -> void:
	if not mirror_to_user_file:
		return
	var f := FileAccess.open(MIRROR_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_memory))

## 载入镜像（user://）。
func _load_mirror() -> void:
	if not mirror_to_user_file or not FileAccess.file_exists(MIRROR_PATH):
		return
	var f := FileAccess.open(MIRROR_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		_memory = parsed
