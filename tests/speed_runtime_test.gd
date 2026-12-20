extends SceneTree
## 倍速功能运行时验证：实例化 HUD 场景，检查初始 1×、按钮文案与两次切换。
## --script 自定义主循环下 Autoload 不会自动注入，这里手动补挂；
## 节点 _ready 在首帧才触发，因此断言放到 process_frame 回调里。
## 运行：godot --headless --path <project> --script res://tests/speed_runtime_test.gd

var _hud: Node
var _button: Button

func _initialize() -> void:
	# 手动注入 HUD _ready 依赖的两个 Autoload。
	var bus: Node = load("res://src/autoload/event_bus.gd").new()
	bus.name = "EventBus"
	root.add_child(bus)
	var dm: Node = load("res://src/narrative/dialogue_manager.gd").new()
	dm.name = "DialogueManager"
	root.add_child(dm)

	var packed: PackedScene = load("res://scenes/ui/hud_panel.tscn")
	if packed == null:
		printerr("[FAIL] 无法加载 hud_panel.tscn")
		quit(1)
		return
	_hud = packed.instantiate()
	root.add_child(_hud)
	process_frame.connect(_run_checks, CONNECT_ONE_SHOT)

func _run_checks() -> void:
	_button = _hud.get_node("Root/SpeedButton") as Button
	var failed: bool = false
	failed = _check(is_equal_approx(Engine.time_scale, 1.0),
		"初始 Engine.time_scale 应为 1×，实际 " + str(Engine.time_scale)) or failed
	failed = _check(_button != null and _button.text == "倍速 1×",
		"初始按钮文案应为 倍速 1×，实际 " + str(_button.text if _button else "<null>")) or failed

	# 第一次点击：1× -> 2×
	_hud.call("_on_speed_button_pressed")
	failed = _check(is_equal_approx(Engine.time_scale, 2.0),
		"第一次点击后应为 2×，实际 " + str(Engine.time_scale)) or failed
	failed = _check(_button.text == "倍速 2×",
		"第一次点击后按钮文案应为 倍速 2×，实际 " + str(_button.text)) or failed

	# 第二次点击：2× -> 1×
	_hud.call("_on_speed_button_pressed")
	failed = _check(is_equal_approx(Engine.time_scale, 1.0),
		"第二次点击后应回到 1×，实际 " + str(Engine.time_scale)) or failed
	failed = _check(_button.text == "倍速 1×",
		"第二次点击后按钮文案应为 倍速 1×") or failed

	if failed:
		printerr("[FAIL] 倍速功能运行时验证未通过")
		quit(1)
	else:
		print("[PASS] 倍速功能运行时：初始 1×，按钮可 1×↔2× 切换且文案同步")
		quit(0)

func _check(ok: bool, label: String) -> bool:
	if not ok:
		printerr("[FAIL] ", label)
		return true
	return false
