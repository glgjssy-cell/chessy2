extends SceneTree
## 倍速功能回归（源码静态检查）：默认 1×、右上角按钮、1×/2× 切换。
## 不实例化场景，避免自定义主循环下 Autoload 未注入（同 ui_center_layout_test.gd）。
## 运行：godot --headless --path <project> --script res://tests/speed_control_test.gd

const HUD_TSCN: String = "res://scenes/ui/hud_panel.tscn"
const HUD_GD: String = "res://src/ui/hud_panel.gd"

func _initialize() -> void:
	var failed: bool = false
	var tscn: String = _read(HUD_TSCN)
	var gd: String = _read(HUD_GD)

	# --- 场景：右上角按钮必须贴右边缘、贴顶，且初始文案为 1× ---
	var btn: String = _node_block(tscn, "SpeedButton")
	failed = _require_anchors(btn, [
		"anchor_left = 1.0", "anchor_top = 0.0",
		"anchor_right = 1.0", "anchor_bottom = 0.0"
	], "hud_panel.tscn/SpeedButton 贴右上角") or failed
	failed = _require(btn, "type=\"Button\"", "SpeedButton 必须是 Button") or failed
	failed = _require(btn, "text = \"倍速 1×\"", "SpeedButton 默认文案为倍速 1×") or failed

	# --- 脚本：默认 1×、2× 常量、Engine.time_scale 驱动、按钮接线 ---
	failed = _require(gd, "const SPEED_NORMAL: float = 1.0", "默认 1× 常量") or failed
	failed = _require(gd, "const SPEED_FAST: float = 2.0", "2× 常量") or failed
	failed = _require(gd, "var _speed: float = SPEED_NORMAL", "初始速度为 1×") or failed
	failed = _require(gd, "Engine.time_scale = value", "用 Engine.time_scale 统一缩放") or failed
	failed = _require(gd, "_apply_speed(SPEED_NORMAL)", "_ready 中重置为 1×") or failed
	failed = _require(gd, "speed_button.pressed.connect(_on_speed_button_pressed)",
		"按钮按下接线") or failed
	failed = _require(gd, "SPEED_NORMAL if _speed == SPEED_FAST else SPEED_FAST",
		"1×/2× 来回切换") or failed
	failed = _require(gd, "\"倍速 2×\" if _speed == SPEED_FAST else \"倍速 1×\"",
		"按钮文案随速度刷新") or failed

	if failed:
		printerr("[FAIL] 倍速功能：默认 1× / 右上角按钮 / 1×↔2× 切换存在缺失")
		quit(1)
	else:
		print("[PASS] 倍速功能：默认 1×、右上角按钮、可在 1× 与 2× 间切换")
		quit(0)

func _read(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		printerr("[FAIL] 无法读取 ", path)
		return ""
	return file.get_as_text()

func _node_block(text: String, node_name: String) -> String:
	var marker: String = "[node name=\"" + node_name + "\""
	var start: int = text.find(marker)
	if start < 0:
		return ""
	var next: int = text.find("[node ", start + marker.length())
	if next < 0:
		return text.substr(start)
	return text.substr(start, next - start)

func _require(text: String, needle: String, label: String) -> bool:
	if text.find(needle) < 0:
		printerr("[FAIL] ", label)
		return true
	return false

func _require_anchors(block: String, needles: Array[String], label: String) -> bool:
	if block.is_empty():
		printerr("[FAIL] 找不到节点 ", label)
		return true
	var failed: bool = false
	for needle: String in needles:
		failed = _require(block, needle, label + " 缺少 " + needle) or failed
	return failed
