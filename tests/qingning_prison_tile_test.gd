extends SceneTree
## 青柠监狱格放行验收脚本：
## 1) 青柠掷骰走入监狱格 → 不入狱，事件挂点发射一次，回合直接结束；
## 2) 人类玩家走入同一格 → 仍照常入狱，且不触发青柠挂点。
## 运行：godot --headless --path <project> --script res://tests/qingning_prison_tile_test.gd

var _main: Node
var _fsm: Node
var _bus: Node
var _hook_count: int = 0
var _hook_player_id: int = -1
var _hook_tile_id: int = -1
var _failed: bool = false

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/main_game.tscn") as PackedScene
	_main = scene.instantiate()
	root.add_child(_main)
	_fsm = _main.get_node("TurnStateMachine")
	_bus = root.get_node("EventBus")
	_bus.connect("qingning_prison_tile_landed", _on_qingning_prison_tile_landed)

	await process_frame
	_fsm.match_started = true  # 跳过开场模态对话
	_run_tests()

func _run_tests() -> void:
	var rival: PlayerState = _fsm.players[1]
	var human: PlayerState = _fsm.players[0]
	var prison_tile_id: int = 6

	# 用例 1：青柠落入监狱格
	rival.current_tile_id = prison_tile_id
	rival.is_in_jail = false
	_fsm.active_player_index = 1
	_fsm.transition_to(&"StateLanded")
	await process_frame

	if _hook_count != 1:
		printerr("[FAIL] 青柠踩监狱格：事件挂点发射次数应为 1，实际 ", _hook_count)
		_failed = true
	if _hook_player_id != 2 or _hook_tile_id != prison_tile_id:
		printerr("[FAIL] 事件挂点参数错误：player=", _hook_player_id,
			" tile=", _hook_tile_id, " 期望 player=2 tile=", prison_tile_id)
		_failed = true
	if rival.is_in_jail:
		printerr("[FAIL] 青柠踩监狱格不应入狱")
		_failed = true
	if String(_fsm.current_state.name) != "StateTurnEnd":
		printerr("[FAIL] 青柠放行后应直接进入 StateTurnEnd，实际 ", _fsm.current_state.name)
		_failed = true
	if not _failed:
		print("[PASS] 青柠踩监狱格：按空白格放行、未入狱、事件挂点参数正确")

	# 用例 2：人类落入监狱格（回归，入狱在对话 await 之前同步执行）
	human.current_tile_id = prison_tile_id
	human.is_in_jail = false
	_fsm.active_player_index = 0
	_fsm.transition_to(&"StateLanded")
	if not human.is_in_jail:
		printerr("[FAIL] 人类玩家踩监狱格仍应正常入狱")
		_failed = true
	if _hook_count != 1:
		printerr("[FAIL] 人类入狱不应触发青柠挂点，累计次数 ", _hook_count)
		_failed = true
	if not _failed:
		print("[PASS] 人类踩监狱格：仍正常入狱，未触发青柠挂点")

	if _failed:
		quit(1)
	else:
		print("[PASS] 青柠监狱格放行验收全部通过")
		quit(0)

func _on_qingning_prison_tile_landed(player_id: int, tile_id: int) -> void:
	_hook_count += 1
	_hook_player_id = player_id
	_hook_tile_id = tile_id
