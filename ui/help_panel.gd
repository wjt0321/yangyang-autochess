extends Control
## 游戏内说明面板（主人 2026-12-06 诉求 1：羁绊等游戏内容没有简介，也不知道怎么选）。
##
## 触屏优先：用「说明」按钮打开 / 关闭，不依赖 hover tooltip（移动端没有 hover）。
## 文案全部从 DataRegistry 现读（角色 JSON / synergies.json / balance.json），
## 数值**只读不改**，面板不参与任何随机与结算 → 不影响确定性基线。

signal closed()

const COLOR_PANEL := Color("#141B2E")
const COLOR_LINE := Color("#1E3A4A")
const COLOR_ACCENT := Color("#00E08A")
const COLOR_TEXT := Color("#D6E8FF")
const COLOR_DIM := Color("#7FA89E")

const CAMP_NAMES := {"QL": "青龙·木", "QH": "朱雀·火", "BH": "白虎·金", "XW": "玄武·水", "MT": "中央牧土"}
const PROF_NAMES := {"GRD": "护卫", "CHG": "冲锋", "ARC": "射手", "HRD": "牧者", "SCT": "斥候", "MGE": "谋士", "ASA": "突击"}

## 羁绊效果字段 → 中文（展示层映射，数值本身仍在 synergies.json）。
const STAT_NAMES := {
	"atk_speed": "攻击速度", "armor": "护甲", "armor_pen": "破甲",
	"hp": "生命上限", "hp_regen": "生命回复", "heal_received": "受治疗量",
	"skill_power": "技能强度",
}
const EFFECT_NAMES := {
	"attack_apply_burn": "普攻附加灼烧",
	"burn_spread_on_tick": "灼烧每秒向周围蔓延",
	"charge_on_battle_start": "开战时向前冲锋",
	"jump_to_backline": "开战时跃至敌方后排",
	"atk_buff_short": "击杀后短时间提升攻击",
	"heal_over_time": "每回合开始获得持续治疗",
}
const TARGET_NAMES := {"camp": "本阵营", "profession": "本职业", "team": "全队"}

var _title: Label
var _body: RichTextLabel


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	visible = false


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.05, 0.92)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1000, 1700)
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_PANEL
	sb.border_width_left = 3
	sb.border_width_top = 3
	sb.border_width_right = 3
	sb.border_width_bottom = 3
	sb.border_color = COLOR_LINE
	sb.corner_radius_top_left = 16
	sb.corner_radius_top_right = 16
	sb.corner_radius_bottom_right = 16
	sb.corner_radius_bottom_left = 16
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)

	_title = Label.new()
	_title.label_settings = _label_settings(32, COLOR_ACCENT)
	_title.text = "说明"
	vbox.add_child(_title)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(940, 1480)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	_body = RichTextLabel.new()
	_body.bbcode_enabled = true
	_body.fit_content = true
	_body.scroll_active = true
	_body.custom_minimum_size = Vector2(900, 0)
	_body.add_theme_font_size_override("normal_font_size", 22)
	_body.add_theme_color_override("default_color", COLOR_TEXT)
	scroll.add_child(_body)

	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(0, 72)
	close_btn.pressed.connect(func() -> void: closed.emit())
	vbox.add_child(close_btn)


func _label_settings(size: int, color: Color) -> LabelSettings:
	var s := LabelSettings.new()
	s.font_size = size
	s.font_color = color
	return s


## 打开面板并写入正文（kind: overview / synergy / character）。
func open(kind: String, payload: Variant = null) -> void:
	match kind:
		"synergy":
			_title.text = "羁绊说明"
			_body.text = _build_synergy_text(payload as Dictionary)
		"character":
			_title.text = "角色说明"
			_body.text = _build_character_text(payload as Dictionary)
		_:
			_title.text = "玩法说明"
			_body.text = _build_overview_text(payload)
	visible = true


func close() -> void:
	visible = false


## 总览：玩法 + 屏幕信息 + 羁绊一览 + 角色一览。
func _build_overview_text(controller: Object) -> String:
	var lines: Array[String] = []
	lines.append("[b][color=#00E08A]一、这局怎么玩[/color][/b]")
	lines.append("1. 商店买卡 → 卡片先进「板凳」（最多 8 张）。")
	lines.append("2. 点板凳上的羊 → 再点棋盘空格 → 上场。")
	lines.append("3. 点场上已上阵的羊 → 再点另一格 → 两个位置互换（换位）；再点板凳位 → 场上与板凳互换。")
	lines.append("4. 长按棋盘格 → 撤回板凳；选中后点「卖出」→ 换回金币。")
	lines.append("5. 三张同名同星自动合成升星（1★→2★→3★），合成后位置保留。")
	lines.append("6. 点底部绿色「开始战斗」直接进入战斗，战斗结束后进结算。")
	lines.append("")
	lines.append("[b][color=#00E08A]二、屏幕上的数字是什么意思[/color][/b]")
	lines.append("• 金币：买卡 / 刷新商店 / 买经验都花它。")
	lines.append("• 回合：共 10 回合，第 10 回合是 Boss 野怪波。")
	lines.append("• 上场 x/y：已上阵人数 / 等级决定的上阵上限。")
	lines.append("• 等级 · 经验：每回合自然 +1 经验；等级 = 上阵上限；「买经验」可加经验。")
	lines.append("• 血量：你的血，输一回合扣血，扣光即淘汰。")
	lines.append("• 羁绊：只统计**上场**单位（同阵营 / 同职业凑够档位就生效）。")
	lines.append("• 商店 · 利息 +n：每 10 金 +1 利息，每回合结算时先给。")
	lines.append("• 商店 · 概率 a/b/c：这一回合抽到 1 费 / 2 费 / 3 费卡的概率。")
	lines.append("")
	lines.append("[b][color=#00E08A]三、买不到卡怎么办[/color][/b]")
	lines.append("• 金币不够 → 提示会写清楚还差多少金。")
	lines.append("• 板凳已满 → 先卖出 / 撤回上场腾位置；买同名同星的卡可以直接合成腾位。")
	lines.append("• 已满星（3★）的角色不会再出现在商店里。")
	lines.append("")
	lines.append("[b][color=#00E08A]四、羁绊一览（只统计上场单位）[/color][/b]")
	lines.append(_synergy_overview_lines(controller))
	lines.append("")
	lines.append("[b][color=#00E08A]五、角色一览（费用 / 定位 / 技能）[/color][/b]")
	lines.append(_character_overview_lines())
	return "\n".join(lines)


## 羁绊总览：档位、效果说明、当前进度。
func _synergy_overview_lines(controller: Object) -> String:
	var out: Array[String] = []
	var table: Dictionary = DataRegistry.synergies
	if table.is_empty():
		return "（羁绊表未就绪）"
	var counts: Dictionary = {}
	if controller != null:
		counts = controller.board.tag_counts()
	for group_key in ["camp_synergies", "profession_synergies"]:
		for s in table.get(group_key, []):
			var syn: Dictionary = s
			var tag := str(syn.get("tag", ""))
			var tiers: Array = syn.get("tiers", [])
			var have := int(counts.get(tag, 0))
			var tier_parts: Array[String] = []
			for t in tiers:
				tier_parts.append(str(int(t)))
			var threshold_text := "/".join(tier_parts)
			out.append("[b]%s[/b]（%s 档：%s） 当前 %d" % [
				str(syn.get("name", "")), tag, threshold_text, have])
			for e in syn.get("effects", []):
				var eff: Dictionary = e
				out.append("　· %d 档：%s" % [int(eff.get("tier", 0)), _effect_text(eff)])
			out.append("")
	return "\n".join(out)


## 单个羁绊详情（点击羁绊行时用）。
func _build_synergy_text(payload: Dictionary) -> String:
	var syn: Dictionary = payload
	var out: Array[String] = []
	out.append("[b][color=#00E08A]%s[/color][/b]" % str(syn.get("name", "")))
	out.append("标签：%s（只统计上场单位）" % str(syn.get("tag", "")))
	var tiers: Array = syn.get("tiers", [])
	var tier_names: Array[String] = []
	for t in tiers:
		tier_names.append(str(int(t)) + " 只")
	out.append("档位门槛：%s" % "、".join(tier_names))
	out.append("")
	for e in syn.get("effects", []):
		var eff: Dictionary = e
		out.append("• %d 档：%s" % [int(eff.get("tier", 0)), _effect_text(eff)])
	out.append("")
	out.append("[color=#7FA89E]提示：凑够档位后自动生效，不需要手动开启。[/color]")
	return "\n".join(out)


## 单个角色详情。
func _build_character_text(payload: Dictionary) -> String:
	var c: Dictionary = payload
	var out: Array[String] = []
	out.append("[b][color=#00E08A]%s[/b]　称号：%s" % [str(c.get("name", "")), str(c.get("title", ""))])
	out.append("阵营 / 职业：%s · %s　　费用：%d 金" % [
		str(CAMP_NAMES.get(str(c.get("camp", "")), "?")),
		str(PROF_NAMES.get(str(c.get("profession", "")), "?")),
		int(c.get("cost", 1))])
	out.append("")
	var stats: Dictionary = c.get("stats", {})
	out.append("[b]属性[/b]　生命 %s　攻击 %s　攻速间隔 %ss　射程 %s　护甲 %s　魔抗 %s" % [
		str(stats.get("hp", 0)), str(stats.get("atk", 0)), str(stats.get("atk_interval", 0)),
		str(stats.get("range", 0)), str(stats.get("armor", 0)), str(stats.get("magic_resist", 0))])
	out.append("[color=#7FA89E]站位建议：%s[/color]" % _position_hint(c))
	out.append("")
	var active: Dictionary = c.get("skill_active", {})
	out.append("[b]主动 · %s[/b]：%s" % [str(active.get("name", "")), str(active.get("comment", ""))])
	var passive: Dictionary = c.get("skill_passive", {})
	out.append("[b]被动 · %s[/b]" % str(passive.get("name", "")))
	out.append("")
	out.append("来历：%s" % str(c.get("title_source", "")))
	out.append("性格：%s" % str(c.get("personality", "")))
	out.append("台词：「%s」" % str(c.get("quote", "")))
	return "\n".join(out)


## 角色一览（表格式摘要）。
func _character_overview_lines() -> String:
	var out: Array[String] = []
	for c in DataRegistry.characters:
		var d: Dictionary = c
		var active: Dictionary = d.get("skill_active", {})
		var passive: Dictionary = d.get("skill_passive", {})
		out.append("[b]%s[/b]（%d 金 · %s · %s）%s" % [
			str(d.get("name", "")), int(d.get("cost", 1)),
			str(CAMP_NAMES.get(str(d.get("camp", "")), "?")),
			str(PROF_NAMES.get(str(d.get("profession", "")), "?")),
			_position_hint(d)])
		out.append("　主动：%s　被动：%s" % [
			str(active.get("name", "")), str(passive.get("name", ""))])
	return "\n".join(out)


## 站位建议（按射程 + 职业推导，纯展示）。
func _position_hint(c: Dictionary) -> String:
	var stats: Dictionary = c.get("stats", {})
	var rng := float(stats.get("range", 1))
	var prof := str(c.get("profession", ""))
	if rng <= 1.0:
		return "前排承伤位"
	if rng >= 3.0:
		return "后排输出位"
	if prof == "SCT":
		return "前排切入 / 优先敌方后排"
	return "中排位"


## 羁绊效果 → 一句中文。
func _effect_text(eff: Dictionary) -> String:
	var kind := str(eff.get("type", ""))
	var target := str(eff.get("target", ""))
	var scope := str(TARGET_NAMES.get(target, target))
	if kind == "aura":
		var stat := str(eff.get("stat", ""))
		var value := float(eff.get("value", 0.0))
		return "%s 全%s +%s" % [scope, str(STAT_NAMES.get(stat, stat)), _fmt_value(stat, value)]
	if kind == "mechanic":
		return "%s %s" % [scope, str(EFFECT_NAMES.get(str(eff.get("effect", "")), str(eff.get("effect", ""))))]
	if kind == "event":
		var trigger := str(eff.get("trigger", ""))
		var when: String = str({"on_kill": "击杀后", "round_start": "回合开始"}.get(trigger, trigger))
		return "%s时 %s" % [when, str(EFFECT_NAMES.get(str(eff.get("effect", "")), str(eff.get("effect", ""))))]
	return "（未配置说明）"


## 数值格式化：百分比类加成转成整数百分比，其余原值。
## armor_pen / hp_regen 等是比例加成（0.15 = 15%），armor 是绝对值（20 = +20）。
func _fmt_value(stat: String, value: float) -> String:
	if stat == "armor":
		return "%d" % int(value)
	if absf(value) < 1.0:
		return "%d%%" % int(round(value * 100.0))
	return "%d" % int(round(value))
