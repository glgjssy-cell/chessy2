extends SceneTree
## 小对话气泡锚点验收：
## 1) BARK 触发后气泡底边中点贴在青柠像素棋子头顶（不再固定右上角头像）；
## 2) 棋子移动后气泡跟随；
## 3) 棋子贴近视口边缘时气泡被夹在视口内，不被裁切；
## 4) 气泡停留 4 秒后自动消失。
## 运行：godot --headless --path <project> --script res://tests/bark_pawn_anchor_test.gd

const HEAD_TOP_LOCAL_Y: float = -42.0
const BUBBLE_GAP_Y: float = 10.0
const MARGIN: float = 8.0

var _main: Node
var _overlay: Node
var _panel: Control
var _pawn: Node2D
var _dm: Node
var _failed: bool = false

func _initialize() -> void:
	var scene: PackedScene = load("res://scenes/main_game.tscn") as PackedScene
	_main = scene.instantiate()
	root.add_child(_main)
	_overlay = _main.get_node("DialogueOverlay")
	_dm = root.get_node("DialogueManager")
	await process_frame
	await process_frame
	# _ready() 建树完成后才能取到代码构建的面板引用
	_panel = _overlay.get("_bark_panel") as Control

	var pawns: Array[Node] = get_nodes_in_group("qingning_pawn")
	if pawns.size() != 1:
		printerr("[FAIL] 青柠棋子应且仅应登记到 qingning_pawn 组，实际数量=", pawns.size())
		quit(1)
		return
	_pawn = pawns[0] as Node2D

	_run_tests()

func _run_tests() -> void:
	# 无头 Script 模式下窗口尺寸为 0，显式设定逻辑视口（与 Web 自适应同一坐标系）。
	var ui_root: Control = _overlay.get("_root") as Control
	ui_root.size = Vector2(1280.0, 720.0)
	# 把棋子放到视口中部，避免首个用例触发边界夹取。
	_pawn.global_position = Vector2(640.0, 500.0)
	_dm.bark_triggered.emit("青柠", "normal", "气泡锚点测试")
	await process_frame
	await process_frame

	if not _panel.visible:
		printerr("[FAIL] 触发 BARK 后气泡未显示")
		_failed = true

	# 用例 1：气泡底边中点 = 棋子头顶 - 留白。
	var actual: Vector2 = _panel.position + Vector2(_panel.size.x * 0.5, _panel.size.y)
	var expected: Vector2 = _head_top() + Vector2(0.0, -BUBBLE_GAP_Y)
	if actual.distance_to(expected) > 2.0:
		printerr("[FAIL] 气泡未锚定棋子头顶: 实际=", actual, " 期望=", expected)
		_failed = true
	else:
		print("[PASS] 气泡底边中点贴在青柠棋子头顶上方")

	# 用例 2：棋子移动后气泡跟随（小对话不暂停游戏）。
	var before: Vector2 = _panel.position
	_pawn.global_position += Vector2(-120.0, 0.0)
	await process_frame
	await process_frame
	var after: Vector2 = _panel.position
	if absf(after.x - before.x) < 100.0:
		printerr("[FAIL] 棋子移动后气泡未跟随: 前=", before, " 后=", after)
		_failed = true
	else:
		print("[PASS] 棋子移动后气泡跟随")

	# 用例 3：棋子贴近视口左上角时气泡仍完整留在视口内。
	_pawn.global_position = Vector2(20.0, 100.0)
	await process_frame
	await process_frame
	var viewport_size: Vector2 = ui_root.size
	if _panel.position.x < MARGIN - 0.5 or _panel.position.y < MARGIN - 0.5:
		printerr("[FAIL] 气泡越出视口左上边界: position=", _panel.position)
		_failed = true
	if _panel.position.x + _panel.size.x > viewport_size.x - MARGIN + 0.5:
		printerr("[FAIL] 气泡越出视口右边界: position=", _panel.position)
		_failed = true
	if not _failed:
		print("[PASS] 气泡被夹在视口内，不会被裁切")

	# 用例 4：停留 4 秒后自动消失（含 0.25s 淡出）。
	var timer: Timer = _overlay.get("_bark_timer") as Timer
	if timer == null or absf(timer.wait_time - 4.0) > 0.01:
		printerr("[FAIL] 气泡停留时长应为 4 秒，实际=", timer.wait_time if timer else -1)
		_failed = true
	await create_timer(4.4).timeout
	if _panel.visible:
		printerr("[FAIL] 气泡应在 4 秒停留 + 淡出后自动消失")
		_failed = true
	if not _failed:
		print("[PASS] 气泡停留 4 秒后自动消失")

	if _failed:
		quit(1)
	else:
		print("[PASS] 小对话气泡棋子锚点验收全部通过")
		quit(0)

func _head_top() -> Vector2:
	return _pawn.global_position + Vector2(0.0, HEAD_TOP_LOCAL_Y * _pawn.global_scale.y)
