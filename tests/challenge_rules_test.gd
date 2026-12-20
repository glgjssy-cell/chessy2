extends SceneTree
## 本轮规则验收：① 青柠路过必发起挑战；② 战斗平局重掷，无平局结算。
## 运行：godot --headless --path <project> --script res://tests/challenge_rules_test.gd

var _failed: bool = false
var _bus: Node
var _roll_rounds: int = 0
var _tie_prompts: int = 0
var _tactical_requests: int = 0

func _initialize() -> void:
	await process_frame
	_bus = root.get_node("EventBus")
	_bus.challenge_tactical_requested.connect(_on_tactical_requested)
	await _test_qingning_always_initiates()
	await _test_tie_reroll()
	if not _failed:
		print("[PASS] 青柠必挑战 + 平局重掷无平局 全部通过")
	quit(1 if _failed else 0)

func _on_tactical_requested(
	_request_id: int, _side: String, _options: Array[String], _timeout: float
) -> void:
	_tactical_requests += 1

func _check(condition: bool, message: String) -> void:
	if not condition:
		printerr("[FAIL] " + message)
		_failed = true

func _test_qingning_always_initiates() -> void:
	var ai: AIChallengeController = AIChallengeController.new()
	root.add_child(ai)
	ai.setup(null)
	var mover := PlayerState.new(1, "青柠", true, Color.GREEN, 0)
	var target := PlayerState.new(2, "玩家", false, Color.RED, 2)
	target.cash = 1  # 旧收益评分下会被判为不值得挑战
	var wants: bool = await ai.ask_initiate_challenge(mover, target, null)
	_check(wants, "青柠路过低现金玩家仍应发起挑战")
	ai.queue_free()
	print("[TEST] 青柠必定发起挑战")

func _test_tie_reroll() -> void:
	var arena: Control = load("res://scenes/ui/dice_clash_arena.tscn").instantiate() as Control
	root.add_child(arena)
	await process_frame
	arena._stage = null  # 跳过舞台演出，专注结算规则
	arena.rng.seed = _find_tie_seed()
	_check(arena.rng.seed > 0, "未找到首轮平局的随机种子")

	_bus.connect("challenge_phase_changed", _on_phase)
	var stub: ParticipantController = ParticipantController.new()
	arena._human = stub
	arena._ai = stub
	var p1 := PlayerState.new(1, "玩家", false, Color.RED, 0)
	var p2 := PlayerState.new(2, "青柠", true, Color.GREEN, 0)
	var ctx := ChallengeContext.new(p1, p2, null, 300)

	var done: Array = [null]
	var runner := func() -> void:
		done[0] = await arena.run_minigame(ctx, stub, stub)
	runner.call()
	arena._on_fight_pressed()  # 跳过掷骰前认输窗口

	# 结算演出结束后应停在待机循环，等玩家点击「离开战斗」才返回结果。
	var exit_button: Button = arena.find_child("ResultExitButton", true, false) as Button
	_check(exit_button != null, "缺少离开战斗按钮")
	if exit_button == null:
		return
	var wait_start: int = Time.get_ticks_msec()
	while not exit_button.visible and Time.get_ticks_msec() - wait_start < 20000:
		await process_frame
	_check(exit_button.visible, "结算后未出现离开战斗按钮")
	_check(done[0] == null, "玩家未点击离开战斗前不应返回结果")
	if not exit_button.visible:
		return
	exit_button.pressed.emit()

	var start: int = Time.get_ticks_msec()
	while done[0] == null and Time.get_ticks_msec() - start < 20000:
		await process_frame
	_check(done[0] != null, "赌桌流程未在 20s 内结束")
	if done[0] == null:
		return
	var result: ChallengeResult = done[0]
	_check(result.tier != ChallengeResult.OutcomeTier.DRAW, "最终结算不应为平局")
	_check(_roll_rounds >= 2, "平局后未开启新一轮掷骰，roll_rounds=" + str(_roll_rounds))
	_check(_tie_prompts >= 1, "平局未触发重掷提示")
	_check(_tactical_requests == 0, "掷骰后不应再出现战术抉择窗口")
	_bus.disconnect("challenge_phase_changed", _on_phase)
	arena.queue_free()
	print("[TEST] 平局重掷生效，最终无平局（掷骰轮数=" + str(_roll_rounds) + "）")

func _find_tie_seed() -> int:
	for s: int in range(1, 50000):
		var probe := RandomNumberGenerator.new()
		probe.seed = s
		var a1: int = probe.randi_range(1, 6)
		var d1: int = probe.randi_range(1, 6)
		var a2: int = probe.randi_range(1, 6)
		var d2: int = probe.randi_range(1, 6)
		if a1 == d1 and a2 != d2:
			return s
	return -1

func _on_phase(phase: String, _info: Dictionary) -> void:
	if phase == "PHASE_INITIAL_ROLL":
		_roll_rounds += 1
	elif phase == "PHASE_TIE_REROLL":
		_tie_prompts += 1
