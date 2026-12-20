extends SceneTree
## 回合流转集成测试：自动替人类点击掷骰，跑 12 回合，检查无卡死。
## 通过场景节点直接驱动（自定义主循环脚本编译期看不到 Autoload 标识符）。
## 运行：godot --headless --path <project> --script res://tests/fsm_loop_test.gd

var _main: Node
var _fsm: Node
var _button: Button
var _last_state: String = ""
var _roll_count: int = 0
var _turn_count: int = 0
var _continue_button: Button
var _click_anywhere_checked: bool = false

func _initialize() -> void:
	var main_scene: PackedScene = load("res://scenes/main_game.tscn") as PackedScene
	_main = main_scene.instantiate()
	root.add_child(_main)
	_fsm = _main.get_node("TurnStateMachine")
	_button = _main.get_node("HudPanel/Root/RollButton") as Button
	print("[TEST] 主场景已加载，开始自动回合测试")

func _process(_delta: float) -> bool:
	# 开局有阻塞式模态对话，自动读完以免状态机挂起
	var overlay: Node = _main.get_node("DialogueOverlay")
	if _continue_button == null:
		_continue_button = overlay.find_child("ContinueButton", true, false) as Button
	# Phase 3：模态末尾的分支选项自动选第 0 项，再读完差分回应
	var choice_button: Button = overlay.find_child("ChoiceButton0", true, false) as Button
	if choice_button != null and choice_button.is_visible_in_tree():
		choice_button.pressed.emit()
	elif _continue_button != null and _continue_button.is_visible_in_tree():
		# 首次对话改从屏幕角落点击，验证「任意位置推进」而非按钮专用
		if not _click_anywhere_checked:
			_click_anywhere_checked = true
			var before: int = int(overlay.get("_line_index"))
			var click_event := InputEventMouseButton.new()
			click_event.button_index = MOUSE_BUTTON_LEFT
			click_event.pressed = true
			click_event.position = Vector2(10.0, 10.0)
			overlay._input(click_event)
			var after: int = int(overlay.get("_line_index"))
			if after <= before:
				printerr("[FAIL] 点击屏幕任意位置未推进对话")
				quit(1)
				return true
			print("[TEST] 点击屏幕任意位置推进对话成功")
		# 全局点击后可能已切到选项分支，此时按钮会隐藏，不能再触发
		if _continue_button.is_visible_in_tree():
			_continue_button.pressed.emit()

	var property_panel: Control = _main.get_node("HudPanel/Root/PropertyPanel") as Control
	if property_panel.visible:
		var confirm: Button = _main.get_node("HudPanel/Root/PropertyPanel/ConfirmButton") as Button
		confirm.pressed.emit()

	var state_name: String = ""
	if _fsm.current_state != null:
		state_name = String(_fsm.current_state.name)

	# 人类的掷骰前阶段：自动点击（按钮点击后立即置灰，天然防重复）
	if state_name == "StatePreRoll":
		var p: PlayerState = _fsm.get_active_player()
		if not p.is_ai and not _button.disabled:
			_button.pressed.emit()

	# 用状态切换计数，避免依赖信号连接时序
	if state_name == "StateMoving" and _last_state != "StateMoving":
		_roll_count += 1
		print("[TEST] 第 ", _roll_count, " 次掷骰，玩家索引 ", _fsm.active_player_index)
	# StateTurnStart 与 StatePreRoll 在同一帧内切换，因此用 PreRoll 计数回合
	if state_name == "StatePreRoll" and _last_state != "StatePreRoll":
		_turn_count += 1

	_last_state = state_name

	if _roll_count >= 12:
		print("[PASS] 完成 12 次掷骰 / ", _turn_count, " 个回合，无卡死")
		quit(0)
		return true
	return false
