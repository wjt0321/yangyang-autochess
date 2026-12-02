extends Control
## 对局主界面（占位框架）：HUD / 棋盘 / 板凳 / 商店 / 操作。
## 交互占位已可走通：购棋 → 点选板凳 → 点格布阵 → 开战 → 结算。
## 正式拖拽、合成演出、羁绊点亮动效在 M1 接入（GDD 9.1）。

const ShopCardScene := preload("res://ui/shop_card.tscn")
const SettlementScene := preload("res://ui/settlement.tscn")

var controller: MatchController
var selected_bench_index: int = -1
var cell_buttons: Dictionary = {}
var last_result: Dictionary = {}

@onready var gold_label: Label = $Margin/VBox/HUD/GoldLabel
@onready var round_label: Label = $Margin/VBox/HUD/RoundLabel
@onready var synergy_label: Label = $Margin/VBox/HUD/SynergyLabel
@onready var board_grid: GridContainer = $Margin/VBox/BoardGrid
@onready var bench_row: HBoxContainer = $Margin/VBox/BenchRow
@onready var shop_row: HBoxContainer = $Margin/VBox/ShopRow
@onready var lock_button: Button = $Margin/VBox/Controls/LockButton

func _ready() -> void:
	controller = MatchController.new()
	controller.gold_changed.connect(func(_g): _refresh_hud())
	controller.round_advanced.connect(func(_r): _refresh_all())
	controller.shop_refreshed.connect(func(_o): _refresh_shop())
	controller.battle_finished.connect(func(r): last_result = r)
	controller.score_settled.connect(_show_settlement)
	$Margin/VBox/Controls/RefreshButton.pressed.connect(func(): controller.refresh_shop())
	lock_button.pressed.connect(_on_lock_pressed)
	$Margin/VBox/Controls/BattleButton.pressed.connect(func(): controller.start_battle())
	_build_board()
	controller.start_match()
	_refresh_all()

func _build_board() -> void:
	for y in controller.board.rows:
		for x in controller.board.cols:
			var cell := Vector2i(x, y)
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(64, 64)
			btn.text = "空"
			btn.pressed.connect(_on_cell_pressed.bind(cell))
			board_grid.add_child(btn)
			cell_buttons[cell] = btn

func _refresh_all() -> void:
	_refresh_hud()
	_refresh_board()
	_refresh_bench()
	_refresh_shop()

func _refresh_hud() -> void:
	gold_label.text = "金币: %d" % controller.gold
	round_label.text = "回合: %d" % controller.round_num
	var active := SynergyResolver.resolve(controller.board, DataRegistry.synergies)
	if active.is_empty():
		synergy_label.text = "羁绊: 无"
	else:
		var names: Array[String] = []
		for s in active:
			names.append("%s(%d)" % [str(s.get("name", "")), int(s.get("tier", 0))])
		synergy_label.text = "羁绊: " + " ".join(names)

func _refresh_board() -> void:
	for cell in cell_buttons:
		var btn: Button = cell_buttons[cell]
		var u := controller.board.get_unit(cell)
		btn.text = ("%s\n%s★" % [str(u.data.get("name", "")), u.star]) if u != null else "空"

func _refresh_bench() -> void:
	for child in bench_row.get_children():
		child.queue_free()
	for i in controller.bench.units.size():
		var u: UnitInstance = controller.bench.units[i]
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(48, 48)
		btn.text = "%s\n%d★" % [str(u.data.get("name", "")), u.star]
		btn.modulate = Color(1.2, 1.2, 0.8) if i == selected_bench_index else Color.WHITE
		btn.pressed.connect(_on_bench_pressed.bind(i))
		bench_row.add_child(btn)

func _refresh_shop() -> void:
	for child in shop_row.get_children():
		child.queue_free()
	for offer in controller.shop_offers:
		var card := ShopCardScene.instantiate()
		shop_row.add_child(card)
		card.setup(offer)
		card.card_clicked.connect(_on_card_clicked)

func _on_card_clicked(data: Dictionary) -> void:
	var idx := controller.shop_offers.find(data)
	if idx >= 0:
		controller.buy_offer(idx)
		_refresh_bench()

func _on_bench_pressed(index: int) -> void:
	selected_bench_index = index if selected_bench_index != index else -1
	_refresh_bench()

func _on_cell_pressed(cell: Vector2i) -> void:
	var occupied := controller.board.get_unit(cell)
	if selected_bench_index >= 0:
		var u := controller.bench.remove_at(selected_bench_index)
		selected_bench_index = -1
		if u != null:
			if occupied != null:
				controller.board.remove(cell)
				controller.bench.add(occupied)
			if not controller.board.place(u, cell):
				controller.bench.add(u)
	elif occupied != null:
		controller.board.remove(cell)
		controller.bench.add(occupied)
	_refresh_board()
	_refresh_bench()
	_refresh_hud()

func _on_lock_pressed() -> void:
	controller.shop_locked = not controller.shop_locked
	lock_button.text = "已锁定" if controller.shop_locked else "锁店"

func _process(delta: float) -> void:
	# 战斗 tick 推进位（占位）：M0 结算为即时占位，正式战斗在 M1 接入逐 tick 演出。
	if controller != null and controller.fsm.current == MatchStateMachine.State.BATTLE:
		pass

func _show_settlement(score: int) -> void:
	var panel := SettlementScene.instantiate()
	add_child(panel)
	panel.setup(score, last_result)
