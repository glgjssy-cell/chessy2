extends SceneTree
## 诱惑事件触发挂点验收脚本：
## 1) 6 个事件常量存在；
## 2) 全局开关关闭时 maybe_trigger 不触发（保护现有流程）；
## 3) 开关开启 + 概率 0 不触发、概率 1 触发（模拟选「同意」）；
## 4) 事件挂点文案为「占位文案」，并广播 EventBus.seduction_event_triggered；
## 5) 6 个业务点静态护栏（各调用 maybe_trigger 并传入对应 EVENT_*）。
## 运行：godot --headless --path <project> --script res://tests/seduction_hooks_test.gd

var _mgr
var _dm
var _bus
var _failed: bool = false
var _captured_lines: Array[Dictionary] = []
var _event_ids: Array[String] = []
var _summaries: Array[Dictionary] = []

func _initialize() -> void:
	_mgr = root.get_node("SeductionManager")
	_dm = root.get_node("DialogueManager")
	_bus = root.get_node("EventBus")
	_dm.modal_started_ex.connect(_on_modal_started_ex)
	_bus.seduction_event_triggered.connect(_on_event_triggered)
	_mgr.seduction_finished.connect(_on_seduction_finished)

	# --- 1) 6 个事件常量 ---
	_check(str(_mgr.EVENT_SHOP_PLAYER_BUY) == "shop_player_buy", "事件常量 shop_player_buy")
	_check(str(_mgr.EVENT_SHOP_AI_PAY) == "shop_ai_pay", "事件常量 shop_ai_pay")
	_check(str(_mgr.EVENT_TOLL_AI_TRIBUTE_LAND) == "toll_ai_tribute_land", "事件常量 toll_ai_tribute_land")
	_check(str(_mgr.EVENT_TOLL_PLAYER_DOUBLE) == "toll_player_double", "事件常量 toll_player_double")
	_check(str(_mgr.EVENT_BATTLE_PLAYER_FORFEIT) == "battle_player_forfeit", "事件常量 battle_player_forfeit")
	_check(str(_mgr.EVENT_PRISON_AI_FRAME_PLAYER) == "prison_ai_frame_player", "事件常量 prison_ai_frame_player")

	var buy: String = str(_mgr.EVENT_SHOP_PLAYER_BUY)

	# --- 2) 全局开关关闭：不触发 ---
	_mgr.enable_hooks = false
	_reset_capture()
	_mgr.maybe_trigger(buy, {})
	await process_frame
	await process_frame
	_check(_event_ids.is_empty(), "开关关闭时不应触发")

	# --- 3) 开启 + 概率 0：不触发 ---
	_mgr.enable_hooks = true
	_mgr.chance_overrides[buy] = 0.0
	_reset_capture()
	_mgr.maybe_trigger(buy, {})
	await process_frame
	await process_frame
	_check(_event_ids.is_empty(), "概率 0 时不应触发")

	# --- 4) 开启 + 概率 1：触发，模拟选「同意」---
	_mgr.chance_overrides[buy] = 1.0
	_reset_capture()
	_mgr.maybe_trigger(buy, {"tag": "test"})
	await process_frame
	await process_frame
	_check(_event_ids.has(buy), "概率 1 时应广播挂点触发")
	_check(_captured_lines.size() == 2, "事件对话应有 2 句占位台词")
	for line: Dictionary in _captured_lines:
		_check(str(line.get("text", "")) == "占位文案", "事件对话文案应为「占位文案」")
	# 玩家点「同意」→ 读完回应 → 释放大对话 await。
	_dm.modal_choice_selected.emit(0)
	_dm.modal_completed.emit()
	await process_frame
	await process_frame
	_check(_summaries.size() == 1, "应收到一次 seduction_finished")
	if _summaries.size() == 1:
		_check(str(_summaries[0].get("accepted_choice_type", "")) == "seduction", "选同意时接受类型应为 seduction")

	# 恢复默认，避免影响同进程其他测试。
	_mgr.enable_hooks = false
	_mgr.chance_overrides.clear()

	# --- 5) 6 个业务点静态护栏 ---
	_assert_hook("res://src/shop/shop_tile.gd", "EVENT_SHOP_PLAYER_BUY", "商店-玩家进店买卡")
	_assert_hook("res://src/shop/shop_tile.gd", "EVENT_SHOP_AI_PAY", "商店-青柠进店代付")
	_assert_hook("res://src/fsm/states/state_landed.gd", "EVENT_TOLL_AI_TRIBUTE_LAND", "过路费-青柠上贡地产")
	_assert_hook("res://src/fsm/states/state_landed.gd", "EVENT_TOLL_PLAYER_DOUBLE", "过路费-玩家双倍上交")
	_assert_hook("res://src/challenge/ui/dice_clash_arena.gd", "EVENT_BATTLE_PLAYER_FORFEIT", "战斗-玩家认输")
	_assert_hook("res://src/fsm/states/state_landed.gd", "EVENT_PRISON_AI_FRAME_PLAYER", "监狱-青柠陷害玩家")
	var manager_source: String = FileAccess.get_file_as_string("res://src/challenge/challenge_manager.gd")
	_check(not manager_source.contains("maybe_trigger"), "战斗诱惑挂点应从 challenge_manager.gd 移除")
	_check(not manager_source.contains("EVENT_BATTLE_PLAYER_FORFEIT"), "challenge_manager.gd 不应再引用战斗诱惑事件")

	if _failed:
		quit(1)
	else:
		print("[PASS] 诱惑事件触发挂点验收全部通过")
		quit(0)

func _assert_hook(path: String, event_const: String, label: String) -> void:
	var source: String = FileAccess.get_file_as_string(path)
	_check(source.contains("maybe_trigger"), label + " 应调用 maybe_trigger")
	_check(source.contains("SeductionManager." + event_const), label + " 应传入 " + event_const)

func _reset_capture() -> void:
	_captured_lines.clear()
	_event_ids.clear()
	_summaries.clear()

func _check(condition: bool, message: String) -> void:
	if not condition:
		printerr("[FAIL] ", message)
		_failed = true

func _on_modal_started_ex(lines: Array[Dictionary], _choices: Array[Dictionary]) -> void:
	_captured_lines = lines.duplicate(true)

func _on_event_triggered(event_id: String, _context: Dictionary) -> void:
	_event_ids.append(event_id)

func _on_seduction_finished(summary: Dictionary) -> void:
	_summaries.append(summary.duplicate(true))
