extends SceneTree
## 路过挑战与扩展掷骰博弈验收脚本：覆盖规范 8.2 的自检用例。
## 运行：godot --headless --path <project> --script res://tests/challenge_system_test.gd

var _main: Node
var _fsm: Node
var _manager: Node
var _bus: Node
var _dm: Node
var _hud: Node
var _dialogue_overlay: Node

var _auto_answer_prompts: bool = true
var _auto_answer_tactical: bool = true
var _auto_fight: bool = true
var _prompt_choice: bool = false
var _prompt_answers: Array[bool] = []
var _tactical_choice: String = ""
var _last_prompt_id: int = -1
var _prompt_count: int = 0
var _tactical_count: int = 0
var _challenge_done_count: int = 0
var _property_request_count: int = 0
var _failed: bool = false

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/main_game.tscn") as PackedScene
	_main = scene.instantiate()
	root.add_child(_main)
	_fsm = _main.get_node("TurnStateMachine")
	_manager = _main.get_node("ChallengeOverlayLayer/ChallengeManager")
	_bus = root.get_node("EventBus")
	_dm = root.get_node("DialogueManager")
	_hud = _main.get_node("HudPanel")
	_dialogue_overlay = _main.get_node("DialogueOverlay")

	_bus.challenge_prompt_requested.connect(_on_prompt_requested)
	_bus.challenge_tactical_requested.connect(_on_tactical_requested)
	_bus.challenge_finished.connect(_on_challenge_finished)
	_bus.property_decision_requested.connect(_on_property_requested)

	await process_frame
	_fsm.match_started = true  # 跳过开场模态，直接进入测试场景
	_run_tests()

func _process(_delta: float) -> bool:
	_auto_clear_dialogue()
	var property_panel: Control = _hud.get_node("Root/PropertyPanel") as Control
	if property_panel != null and property_panel.visible:
		var confirm: Button = _hud.get_node("Root/PropertyPanel/ConfirmButton") as Button
		confirm.pressed.emit()
	# 赌桌认输窗口：改为主动点击「开始战斗」，模拟玩家选择
	_auto_answer_surrender()
	return false

func _auto_answer_surrender() -> void:
	if not _auto_fight:
		return
	var arena: Node = _main.find_child("DiceClashArena", true, false)
	if arena == null:
		return
	var fight_btn: Button = arena.find_child("FightButton", true, false) as Button
	if fight_btn != null and fight_btn.visible:
		fight_btn.pressed.emit()

func _auto_clear_dialogue() -> void:
	var choice: Button = _dialogue_overlay.find_child("ChoiceButton0", true, false) as Button
	if choice != null and choice.is_visible_in_tree():
		choice.pressed.emit()
		return
	var continue_button: Button = _dialogue_overlay.find_child("ContinueButton", true, false) as Button
	if continue_button != null and continue_button.is_visible_in_tree():
		continue_button.pressed.emit()

func _on_prompt_requested(request_id: int, _prompt: Dictionary, _timeout: float) -> void:
	_prompt_count += 1
	_last_prompt_id = request_id
	await process_frame
	if not _auto_answer_prompts:
		return
	var answer: bool = _prompt_choice
	if not _prompt_answers.is_empty():
		answer = _prompt_answers.pop_front()
	_bus.challenge_prompt_resolved.emit(request_id, answer)

func _on_tactical_requested(request_id: int, _side: String, _options: Array[String], _timeout: float) -> void:
	_tactical_count += 1
	await process_frame
	if _auto_answer_tactical:
		_bus.challenge_tactical_resolved.emit(request_id, _tactical_choice)

func _on_challenge_finished(_summary: String) -> void:
	_challenge_done_count += 1

func _on_property_requested(_player_id: int, tile_id: int, _is_upgrade: bool, _cost: int) -> void:
	if tile_id in [2, 3, 4]:
		_property_request_count += 1

# -----------------------------------------------------------------------------
# 测试主体
# -----------------------------------------------------------------------------

func _run_tests() -> void:
	await _wait_seconds(0.2)
	_test_data_layer()
	await _test_case1_skip_all()
	if _failed: return
	await _test_case2_challenge_stops_and_lands()
	if _failed: return
	await _test_case3_no_frequency_lock()
	if _failed: return
	await _test_case4_multi_target_in_order()
	if _failed: return
	await _test_case5_jail_circuit_breaker()
	if _failed: return
	await _test_case6_immunity_filtered()
	if _failed: return
	await _test_case7_no_auto_advance()
	if _failed: return
	await _test_case8_defend_accept_and_tribute()
	if _failed: return
	await _test_case9_final_tile_same_cell()
	if _failed: return
	print("[PASS] 挑战系统 9 项自检用例全部通过")
	quit(0)

func _test_data_layer() -> void:
	var die: CustomDieResource = load("res://resources/dice/die_vagabond.tres") as CustomDieResource
	if die == null or die.faces.size() != 6:
		printerr("[FAIL] 负债旅人骰资源未正确加载 6 个骰面")
		_failed = true
		quit(1)
		return
	var skull_count: int = 0
	for face: DieFaceData in die.faces:
		if face.special_tag == DieFaceData.SpecialTag.SKULL_BACKFIRE:
			skull_count += 1
	if skull_count != 1:
		printerr("[FAIL] 负债旅人骰缺少骷髅面")
		_failed = true
		quit(1)
		return
	var plutocrat: CustomDieResource = load("res://resources/dice/die_plutocrat.tres") as CustomDieResource
	if plutocrat == null or plutocrat.faces.size() != 6:
		printerr("[FAIL] 财阀骰资源未正确加载")
		_failed = true
		quit(1)
		return
	print("[TEST] 骰子资源与非对称词条加载正常")

	# 战败入狱落点：从当前格向前遍历到第一座监狱（6/18），含跨圈。
	var jail_probe: PlayerState = PlayerState.new(99, "JailProbe", true, Color.WHITE, 0)
	for jail_case: Array in [[5, 6], [3, 6], [6, 18], [10, 18], [20, 6]]:
		jail_probe.current_tile_id = int(jail_case[0])
		var landed: int = _manager.board.send_to_jail_tile(jail_probe)
		if landed != int(jail_case[1]):
			printerr("[FAIL] 战败入狱落点错误 from=", jail_case[0],
				" expected=", jail_case[1], " actual=", landed)
			_failed = true
			break
	if _failed:
		quit(1)
		return
	print("[TEST] 战败入狱：前方第一座监狱（含跨圈）落点正确")

	# 出生点：玩家 0 号格 / 青柠 12 号格，棋子视图也须各自落在对应格上。
	if _fsm.players[0].current_tile_id != 0 or _fsm.players[1].current_tile_id != 12:
		printerr("[FAIL] 出生格错误：玩家=", _fsm.players[0].current_tile_id,
			" 青柠=", _fsm.players[1].current_tile_id)
		_failed = true
	else:
		var board: Node = _main.get_node("BoardView")
		var pawns: Dictionary = board.get("pawn_actors")
		var tile_nodes: Dictionary = board.get("tile_nodes")
		var pawn1: Node2D = pawns[1] as Node2D
		var pawn2: Node2D = pawns[2] as Node2D
		var tile0: Node2D = tile_nodes[0] as Node2D
		var tile12: Node2D = tile_nodes[12] as Node2D
		if (pawn1.position - (tile0.position + pawn1.slot_offset)).length() > 0.01 \
			or (pawn2.position - (tile12.position + pawn2.slot_offset)).length() > 0.01:
			printerr("[FAIL] 棋子视图未落在各自出生格")
			_failed = true
	if _failed:
		quit(1)
		return
	print("[TEST] 出生点：玩家第 0 格，青柠第 12 格，棋子视图一致")

func _test_case1_skip_all() -> void:
	_reset_board()
	var p1: PlayerState = _fsm.players[0]
	var p2: PlayerState = _fsm.players[1]
	p2.current_tile_id = 2
	_auto_answer_prompts = true
	_prompt_choice = false
	await _drive_move(p1, 5)
	if p1.current_tile_id != 5:
		printerr("[FAIL] 用例1：全部放行后未继续走完剩余步数，实际 tile=", p1.current_tile_id)
		_failed = true
		quit(1)
		return
	if _prompt_count != 1 or _property_request_count != 0:
		printerr("[FAIL] 用例1：途经格不应触发落点结算")
		_failed = true
		quit(1)
		return
	print("[PASS] 用例1：途经全跳过不停留，第 2 格未结算")

func _test_case2_challenge_stops_and_lands() -> void:
	_reset_board()
	var p1: PlayerState = _fsm.players[0]
	var p2: PlayerState = _fsm.players[1]
	p2.current_tile_id = 2
	_auto_answer_prompts = true
	_prompt_choice = true
	_manager.result_factory = func(_ctx: ChallengeContext) -> ChallengeResult:
		var result := ChallengeResult.new()
		result.tier = ChallengeResult.OutcomeTier.DRAW
		return result
	await _drive_move(p1, 6)
	if p1.current_tile_id != 2:
		printerr("[FAIL] 用例2：发起挑战后未原地截停，实际 tile=", p1.current_tile_id)
		_failed = true
		quit(1)
		return
	if _challenge_done_count != 1 or _property_request_count != 1:
		printerr("[FAIL] 用例2：挑战后未触发当前格落点结算")
		_failed = true
		quit(1)
		return
	print("[PASS] 用例2：发起挑战即截停并触发第 2 格落点效果")

func _test_case3_no_frequency_lock() -> void:
	var p1: PlayerState = _fsm.players[0]
	var p2: PlayerState = _fsm.players[1]
	p1.current_tile_id = 2
	p2.current_tile_id = 4
	_prompt_choice = true
	_manager.result_factory = func(_ctx: ChallengeContext) -> ChallengeResult:
		var result := ChallengeResult.new()
		result.tier = ChallengeResult.OutcomeTier.DRAW
		return result
	await _drive_move(p1, 3)
	if _prompt_count < 2 or p1.current_tile_id != 4:
		printerr("[FAIL] 用例3：同回合再次移动时挑战询问被锁死")
		_failed = true
		quit(1)
		return
	print("[PASS] 用例3：单回合无频次锁，再次移动仍可发起挑战")

func _test_case4_multi_target_in_order() -> void:
	_reset_board()
	_add_third_player()
	var p1: PlayerState = _fsm.players[0]
	_fsm.players[1].current_tile_id = 3
	_fsm.players[2].current_tile_id = 3
	_auto_answer_prompts = true
	_prompt_answers = [false, true]
	_manager.result_factory = func(_ctx: ChallengeContext) -> ChallengeResult:
		var result := ChallengeResult.new()
		result.tier = ChallengeResult.OutcomeTier.DRAW
		return result
	await _drive_move(p1, 5)
	if _prompt_count != 2 or _challenge_done_count != 1 or p1.current_tile_id != 3:
		printerr("[FAIL] 用例4：同格多人未按序询问 / 未截停在第 3 格")
		_failed = true
		quit(1)
		return
	print("[PASS] 用例4：同格 B/C 依次询问，只对 C 发起挑战并停在原地")

func _test_case5_jail_circuit_breaker() -> void:
	_reset_board()
	var p1: PlayerState = _fsm.players[0]
	_fsm.players[1].current_tile_id = 3
	_fsm.players[2].current_tile_id = 3
	_auto_answer_prompts = true
	_prompt_answers = [true, true]
	_manager.result_factory = func(ctx: ChallengeContext) -> ChallengeResult:
		var result := ChallengeResult.new()
		result.tier = ChallengeResult.OutcomeTier.CONTRACT_BREACH
		result.winner = ctx.defender
		result.loser = ctx.attacker
		result.send_attacker_to_jail = true
		return result
	await _drive_move(p1, 5)
	if not p1.is_in_jail:
		printerr("[FAIL] 用例5：双骷髅违约未入狱")
		_failed = true
		quit(1)
		return
	if p1.current_tile_id != 6:
		printerr("[FAIL] 用例5：战败未进入前方第一座监狱(6)，实际 tile=", p1.current_tile_id)
		_failed = true
		quit(1)
		return
	if _prompt_count != 1:
		printerr("[FAIL] 用例5：入狱后仍询问了同格下一名角色")
		_failed = true
		quit(1)
		return
	if _property_request_count != 0:
		printerr("[FAIL] 用例5：入狱后仍触发了原格落点结算")
		_failed = true
		quit(1)
		return
	print("[PASS] 用例5：中途入狱熔断，跳过 C 且未结算第 3 格")

func _test_case6_immunity_filtered() -> void:
	_reset_board()
	var p1: PlayerState = _fsm.players[0]
	var p2: PlayerState = _fsm.players[1]
	p2.current_tile_id = 2
	p2.has_rent_shield = true  # shield_barrier 豁免
	_auto_answer_prompts = true
	_prompt_choice = true
	await _drive_move(p1, 5)
	if _prompt_count != 0 or p1.current_tile_id != 5:
		printerr("[FAIL] 用例6：豁免角色未被静默剔除")
		_failed = true
		quit(1)
		return
	print("[PASS] 用例6：护盾豁免者在收集阶段被直接剔除，无弹窗")

func _test_case7_no_auto_advance() -> void:
	# 路过询问：玩家不回执时流程必须原地等待，不得超时自动推进。
	_reset_board()
	var p1: PlayerState = _fsm.players[0]
	_fsm.players[1].current_tile_id = 2
	_auto_answer_prompts = false
	_auto_fight = true
	p1.forced_dice_value = 5
	_fsm.transition_to(&"StateMoving")
	await _wait_until(func() -> bool: return _prompt_count >= 1, 3.0)
	# 等待超过旧的 5 秒超时阈值，状态机仍应停在 StateMoving
	await _wait_seconds(6.0)
	if String(_fsm.current_state.name) != "StateMoving" or p1.current_tile_id != 2:
		printerr("[FAIL] 用例7：玩家未选择时流程被自动推进，state=",
			_fsm.current_state.name, " tile=", p1.current_tile_id)
		_failed = true
		quit(1)
		return
	# 玩家回执「放行」后，流程须继续走完剩余步数
	_bus.challenge_prompt_resolved.emit(_last_prompt_id, false)
	await _wait_until(func() -> bool: return String(_fsm.current_state.name) != "StateMoving", 8.0)
	if p1.current_tile_id != 5:
		printerr("[FAIL] 用例7：玩家放行后未继续移动，tile=", p1.current_tile_id)
		_failed = true
		quit(1)
		return
	print("[PASS] 用例7：玩家不选择时无限等待，选择后才推进")

func _test_case8_defend_accept_and_tribute() -> void:
	# 青柠(AI) 路过人类玩家：由玩家决定接受挑战 / 上贡认输。
	# 8a：接受挑战 → 进入战斗（tactical 流程正常结算）。
	_reset_board()
	var p1: PlayerState = _fsm.players[0]
	var p2: PlayerState = _fsm.players[1]
	# 青柠为移动方：把 active index 切到青柠，让它途经玩家所在格。
	p1.current_tile_id = 2
	p2.current_tile_id = 0
	_fsm.active_player_index = 1
	_auto_answer_prompts = true
	_prompt_choice = true  # 被挑战方选择「接受挑战」
	_auto_answer_tactical = true
	_auto_fight = true
	_manager.result_factory = func(ctx: ChallengeContext) -> ChallengeResult:
		var result := ChallengeResult.new()
		result.tier = ChallengeResult.OutcomeTier.DRAW
		return result
	p2.forced_dice_value = 3  # 途经 #1、#2，在 #2 遇到玩家
	_fsm.transition_to(&"StateMoving")
	await _wait_until(func() -> bool: return String(_fsm.current_state.name) != "StateMoving", 8.0)
	if _prompt_count != 1 or _challenge_done_count != 1:
		printerr("[FAIL] 用例8a：青柠发起被挑战询问/接受后未进入战斗，prompt=",
			_prompt_count, " done=", _challenge_done_count)
		_failed = true
		quit(1)
		return
	# 8b：上贡认输 → 不进战斗，仅结算现金转移。
	_reset_board()
	p1 = _fsm.players[0]
	p2 = _fsm.players[1]
	p1.current_tile_id = 2
	p2.current_tile_id = 0
	_fsm.active_player_index = 1
	_auto_answer_prompts = true
	_prompt_choice = false  # 被挑战方选择「上贡认输」
	_auto_fight = false
	var cash_before: int = p1.cash
	p2.forced_dice_value = 3
	_fsm.transition_to(&"StateMoving")
	await _wait_until(func() -> bool: return String(_fsm.current_state.name) != "StateMoving", 8.0)
	if _prompt_count != 1:
		printerr("[FAIL] 用例8b：青柠路过玩家未弹出被挑战询问，prompt=", _prompt_count)
		_failed = true
		quit(1)
		return
	# 上贡认输走统一结算（仍会 emit challenge_finished），但不应进入赌桌战术窗口
	if _tactical_count != 0 or p1.cash >= cash_before:
		printerr("[FAIL] 用例8b：上贡认输不应进入战斗，且玩家现金应减少，tactical=",
			_tactical_count, " cash=", p1.cash)
		_failed = true
		quit(1)
		return
	print("[PASS] 用例8：青柠路过玩家可接受的挑战/上贡认输分支正常")

func _test_case9_final_tile_same_cell() -> void:
	# 新口径：回合内与对手同格即触发挑战，含「最终停留格」（不再仅限途经格）。
	_reset_board()
	var p1: PlayerState = _fsm.players[0]
	var p2: PlayerState = _fsm.players[1]
	# p1 走 3 步正好停在 p2 所在的 #3；#1/#2 为空，途中不应询问。
	p2.current_tile_id = 3
	_auto_answer_prompts = true
	_prompt_choice = true
	_manager.result_factory = func(_ctx: ChallengeContext) -> ChallengeResult:
		var result := ChallengeResult.new()
		result.tier = ChallengeResult.OutcomeTier.DRAW
		return result
	await _drive_move(p1, 3)
	if _prompt_count != 1 or _challenge_done_count != 1 or p1.current_tile_id != 3:
		printerr("[FAIL] 用例9：最终停留格与对手同格未触发挑战，prompt=", _prompt_count,
			" done=", _challenge_done_count, " tile=", p1.current_tile_id)
		_failed = true
		quit(1)
		return
	print("[PASS] 用例9：最终停留格与对手同格触发挑战并截停")

# -----------------------------------------------------------------------------
# 工具
# -----------------------------------------------------------------------------

func _reset_board() -> void:
	for tile_id: int in _fsm.tile_runtimes.keys():
		var runtime: TileRuntime = _fsm.tile_runtimes[tile_id] as TileRuntime
		runtime.owner_id = -1
		runtime.building_level = 0
		runtime.has_roadblock = false
	for player: PlayerState in _fsm.players:
		player.current_tile_id = 0
		player.cash = 8000
		player.is_bankrupt = false
		player.is_in_jail = false
		player.jail_turns = 0
		player.skip_turns = 0
		player.is_imprisoned = false
		player.has_rent_shield = false
		player.is_challenge_immune = false
		player.forced_dice_value = 0
	_fsm.active_player_index = 0
	_manager.result_factory = Callable()
	_prompt_count = 0
	_tactical_count = 0
	_challenge_done_count = 0
	_property_request_count = 0
	_prompt_answers.clear()
	_auto_answer_prompts = true
	_auto_answer_tactical = true
	_auto_fight = true
	_prompt_choice = false
	_tactical_choice = ""
	_last_prompt_id = -1

func _add_third_player() -> void:
	if _fsm.players.size() >= 3:
		return
	var p3 := PlayerState.new(3, "测试对手C", true, Color.BLUE, 0)
	p3.character_id = "human"
	_fsm.players.append(p3)
	# board.players 与 fsm.players 是同一个数组引用，避免重复追加。
	if not _manager.board.players.has(p3):
		_manager.board.players.append(p3)

func _drive_move(p: PlayerState, steps: int) -> void:
	p.forced_dice_value = steps
	_fsm.transition_to(&"StateMoving")
	await _wait_until(func() -> bool: return String(_fsm.current_state.name) != "StateMoving", 20.0)

func _wait_seconds(seconds: float) -> void:
	var start: int = Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - start) < seconds * 1000.0:
		await process_frame

func _wait_until(condition: Callable, timeout_sec: float) -> void:
	var start: int = Time.get_ticks_msec()
	while not bool(condition.call()) and float(Time.get_ticks_msec() - start) < timeout_sec * 1000.0:
		await process_frame
