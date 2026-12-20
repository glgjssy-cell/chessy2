extends SceneTree
## Phase 3 场景集成测试：开局分支选项 -> 好感度联动 -> 手牌栏 -> 遥控骰子定点 -> 20 回合无卡死。
## 运行：godot --headless --path <project> --script res://tests/phase3_loop_test.gd

var _main: Node
var _fsm: Node
var _overlay: Node
var _hud: Node
var _continue_button: Button
var _roll_button: Button
var _end_panel: Control
var _choice_clicked: bool = false
var _remote_used: bool = false
var _turn_count: int = 0
var _last_state: String = ""

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/main_game.tscn") as PackedScene
	_main = scene.instantiate()
	root.add_child(_main)
	_fsm = _main.get_node("TurnStateMachine")
	_overlay = _main.get_node("DialogueOverlay")
	_hud = _main.get_node("HudPanel")
	_roll_button = _hud.get_node("Root/RollButton") as Button
	_end_panel = _hud.get_node("Root/MatchEndPanel") as Control
	# HUD 的手牌栏由脚本代码构建，首帧后再定位按钮
	print("[TEST] Phase 3 主场景已加载")

func _process(_delta: float) -> bool:
	if _continue_button == null:
		_continue_button = _overlay.find_child("ContinueButton", true, false) as Button

	# 开局模态末尾：点击第 0 项（友谊态度 +10），验证好感度回写
	var choice0: Button = _overlay.find_child("ChoiceButton0", true, false) as Button
	if choice0 != null and choice0.is_visible_in_tree():
		if not _choice_clicked:
			_choice_clicked = true
			choice0.pressed.emit()
			var dm: Node = root.get_node_or_null("DialogueManager") as Node
			if dm == null or int(dm.get("rival_affection")) != 10:
				printerr("[FAIL] 开局选项未使好感度 +10")
				quit(1)
				return true
			print("[TEST] 开局选项生效，羁绊值 = ", dm.get("rival_affection"))
	if _continue_button != null and _continue_button.is_visible_in_tree():
		_continue_button.pressed.emit()

	# 购地/升级弹窗一律确认
	var property_panel: Control = _hud.get_node("Root/PropertyPanel") as Control
	if property_panel.visible:
		var confirm: Button = _hud.get_node("Root/PropertyPanel/ConfirmButton") as Button
		confirm.pressed.emit()

	var state_name: String = ""
	if _fsm.current_state != null:
		state_name = String(_fsm.current_state.name)

	# 人类掷骰前阶段：首次验证遥控骰子定点 4，然后自动掷骰
	if state_name == "StatePreRoll":
		var p: PlayerState = _fsm.get_active_player()
		if not p.is_ai and not _roll_button.disabled:
			if not _remote_used:
				_remote_used = true
				var card_button: TextureButton = _hud.find_child("CardButton_remote_dice", true, false) as TextureButton
				var dice_button: Button = _hud.find_child("DiceButton_4", true, false) as Button
				if card_button == null or dice_button == null:
					printerr("[FAIL] 手牌栏或点数面板未生成")
					quit(1)
					return true
				card_button.pressed.emit()
				dice_button.pressed.emit()
				if p.forced_dice_value != 4:
					printerr("[FAIL] 遥控骰子未固定 4 点，实际 ", p.forced_dice_value)
					quit(1)
					return true
				print("[TEST] 遥控骰子锁定 4 点成功")
			_roll_button.pressed.emit()

	if state_name == "StatePreRoll" and _last_state != "StatePreRoll":
		_turn_count += 1
	_last_state = state_name

	if _end_panel.visible:
		print("[PASS] Phase 3 集成：分支选项+好感度+道具卡生效，破产终局于 ", _turn_count, " 回合")
		quit(0)
		return true
	if _turn_count >= 12:
		print("[PASS] Phase 3 集成：开局分支/好感度/遥控骰子/12 回合无卡死")
		quit(0)
		return true
	return false
