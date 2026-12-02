extends Button
## 商店候选卡（占位）：正式卡面按 GDD 10.3 A3 规格制作（费用框/职业徽记/半身形象/阵营配色）。

signal card_clicked(data: Dictionary)

var data: Dictionary = {}

const CAMP_NAMES := { "QL": "青龙", "QH": "朱雀", "BH": "白虎", "XW": "玄武", "MT": "牧土" }
const PROF_NAMES := { "GRD": "护卫", "CHG": "冲锋", "ARC": "射手", "HRD": "牧者", "SCT": "斥候", "MGE": "谋士", "ASA": "突击" }

func setup(d: Dictionary) -> void:
	data = d
	var camp: String = CAMP_NAMES.get(str(d.get("camp", "")), "?")
	var prof: String = PROF_NAMES.get(str(d.get("profession", "")), "?")
	text = "%s\n%s·%s\n%d 费" % [str(d.get("name", "?")), camp, prof, int(d.get("cost", 1))]
	pressed.connect(func(): card_clicked.emit(data))
