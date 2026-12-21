extends SceneTree
## 倍速/暂停菜单回归（源码静态检查）：倍速已迁入 ESC 暂停菜单的设置页。
## 不实例化场景，避免自定义主循环下 Autoload 未注入（同 ui_center_layout_test.gd）。
## 运行：godot --headless --path <project> --script res://tests/speed_control_test.gd

const PAUSE_TSCN: String = "res://scenes/ui/pause_menu.tscn"
const PAUSE_GD: String = "res://src/ui/pause_menu.gd"
const MAIN_TSCN: String = "res://scenes/main_game.tscn"
const HUD_TSCN: String = "res://scenes/ui/hud_panel.tscn"

func _initialize() -> void:
	var failed: bool = false
	var tscn: String = _read(PAUSE_TSCN)
	var gd: String = _read(PAUSE_GD)
	var main: String = _read(MAIN_TSCN)
	var hud: String = _read(HUD_TSCN)

	# --- 暂停菜单场景：暂停层可交互、两个主选项、设置页含倍速与音量条 ---
	var layer: String = _node_block(tscn, "PauseMenuLayer")
	failed = _require(layer, "type=\"CanvasLayer\"", "PauseMenuLayer 必须是 CanvasLayer") or failed
	failed = _require(layer, "process_mode = 2", "暂停层在暂停时仍可交互(process_mode=ALWAYS)") or failed
	failed = _require(_node_block(tscn, "ResumeButton"), "text = \"返回游戏\"",
		"暂停菜单需有「返回游戏」按钮") or failed
	failed = _require(_node_block(tscn, "SettingsButton"), "text = \"设置\"",
		"暂停菜单需有「设置」按钮") or failed
	failed = _require(_node_block(tscn, "BackButton"), "text = \"返回\"",
		"设置页需有「返回」按钮") or failed
	var speed_btn: String = _node_block(tscn, "SpeedButton")
	failed = _require(speed_btn, "text = \"倍速 1×\"", "设置页倍速按钮默认文案为 倍速 1×") or failed
	failed = _require(speed_btn, "parent=\"Panel/SettingsBox/SpeedRow\"",
		"倍速按钮必须位于设置页") or failed
	var slider: String = _node_block(tscn, "VolumeSlider")
	for needle: String in [
		"type=\"HSlider\"", "min_value = 0.0", "max_value = 100.0",
		"step = 1.0", "value = 80.0",
	]:
		failed = _require(slider, needle, "音量条需含 " + needle) or failed
	failed = _require(_node_block(tscn, "SettingsBox"), "visible = false",
		"设置页默认隐藏") or failed

	# --- 主场景装配 + 旧位置清理 ---
	failed = _require(main, "res://scenes/ui/pause_menu.tscn", "主场景需引用暂停菜单") or failed
	failed = _require(main, "node name=\"PauseMenuLayer\"", "主场景需挂载暂停菜单层") or failed
	if not _node_block(hud, "SpeedButton").is_empty():
		printerr("[FAIL] HUD 不应再保留右上角倍速按钮")
		failed = true

	# --- 脚本：默认 1×、2× 常量、Engine.time_scale 驱动、按钮/滑条接线、ESC 控制 ---
	failed = _require(gd, "const SPEED_NORMAL: float = 1.0", "默认 1× 常量") or failed
	failed = _require(gd, "const SPEED_FAST: float = 2.0", "2× 常量") or failed
	failed = _require(gd, "var _speed: float = SPEED_NORMAL", "初始速度为 1×") or failed
	failed = _require(gd, "Engine.time_scale = value", "用 Engine.time_scale 统一缩放") or failed
	failed = _require(gd, "_apply_speed(SPEED_NORMAL)", "_ready 中重置为 1×") or failed
	failed = _require(gd, "speed_button.pressed.connect(_on_speed_button_pressed)",
		"倍速按钮按下接线") or failed
	failed = _require(gd, "SPEED_NORMAL if _speed == SPEED_FAST else SPEED_FAST",
		"1×/2× 来回切换") or failed
	failed = _require(gd, "\"倍速 2×\" if _speed == SPEED_FAST else \"倍速 1×\"",
		"按钮文案随速度刷新") or failed
	failed = _require(gd, "volume_slider.value_changed.connect(_on_volume_changed)",
		"音量条拖动接线") or failed
	failed = _require(gd, "event.is_action_pressed(\"ui_cancel\")", "ESC 触发暂停") or failed
	failed = _require(gd, "get_tree().paused = true", "打开菜单时暂停游戏") or failed
	failed = _require(gd, "get_tree().paused = false", "返回游戏时恢复游戏") or failed

	if failed:
		printerr("[FAIL] 暂停菜单/倍速功能：结构或接线存在缺失")
		quit(1)
	else:
		print("[PASS] 暂停菜单：ESC 暂停 / 返回游戏 / 设置；倍速 1×↔2×、音量条均在设置页")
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
