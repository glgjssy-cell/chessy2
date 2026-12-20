extends SceneTree
## Phase 2 集成测试：自动点击掷骰、确认购地、读完模态对话，跑 16 回合。
## 运行：godot --headless --path <project> --script res://tests/phase2_loop_test.gd

var _main: Node
var _fsm: Node
var _roll_catcher: Control
var _confirm_button: Button
var _continue_button: Button
var _property_panel: Control
var _match_end_panel: Control
var _last_state: String = ""
var _roll_count: int = 0
var _turn_count: int = 0

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/main_game.tscn") as PackedScene
	_main = scene.instantiate()
	root.add_child(_main)
	_fsm = _main.get_node("TurnStateMachine")
	_roll_catcher = _main.get_node("HudPanel/Root/RollClickCatcher") as Control
	_confirm_button = _main.get_node("HudPanel/Root/PropertyPanel/ConfirmButton") as Button
	_property_panel = _main.get_node("HudPanel/Root/PropertyPanel") as Control
	_match_end_panel = _main.get_node("HudPanel/Root/MatchEndPanel") as Control
	var overlay: Node = _main.get_node("DialogueOverlay")
	# UI 在 overlay._ready() 中构建，此处尚未就绪，改为首帧再查找
	print("[TEST] Phase 2 主场景已加载")

func _process(_delta: float) -> bool:
	var overlay: Node = _main.get_node("DialogueOverlay")
	if _continue_button == null:
		_continue_button = overlay.find_child("ContinueButton", true, false) as Button

	# Phase 3：模态末尾分支选项自动选第 0 项
	var choice_button: Button = overlay.find_child("ChoiceButton0", true, false) as Button
	if choice_button != null and choice_button.is_visible_in_tree():
		choice_button.pressed.emit()

	# 模态对话：自动点完所有句子，释放状态机
	if _continue_button != null and _continue_button.is_visible_in_tree():
		_continue_button.pressed.emit()

	# 购地/升级弹窗：一律确认，覆盖经济分支
	if _property_panel.visible:
		_confirm_button.pressed.emit()

	# 商店格：代点「离开商店」释放落点 await，避免测试假卡死。
	var shop_ui: Control = _main.get_node("ShopOverlayLayer/ShopUI") as Control
	if shop_ui != null and shop_ui.visible:
		var leave: Button = shop_ui.find_child("LeaveButton", true, false) as Button
		if leave != null:
			leave.pressed.emit()

	var state_name: String = ""
	if _fsm.current_state != null:
		state_name = String(_fsm.current_state.name)

	if state_name == "StatePreRoll":
		var p: PlayerState = _fsm.get_active_player()
		if not p.is_ai and _roll_catcher.mouse_filter == Control.MOUSE_FILTER_STOP:
			_click_roll()

	if state_name == "StateMoving" and _last_state != "StateMoving":
		_roll_count += 1
	if state_name == "StatePreRoll" and _last_state != "StatePreRoll":
		_turn_count += 1
	_last_state = state_name

	if _match_end_panel.visible:
		print("[PASS] 破产终局触发，完成 ", _roll_count, " 次掷骰 / ", _turn_count, " 回合")
		quit(0)
		return true

	if _roll_count >= 16:
		print("[PASS] 完成 16 次掷骰 / ", _turn_count, " 回合，经济+对话流程无卡死")
		quit(0)
		return true
	return false

func _click_roll() -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(10.0, 10.0)
	_roll_catcher.emit_signal("gui_input", ev)
