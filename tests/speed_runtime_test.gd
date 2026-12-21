extends SceneTree
## 暂停菜单运行时验证：倍速 1×↔2×、音量条数值联动、ESC 层级的直接方法调用。
## 暂停菜单脚本不依赖 Autoload，可直接实例化。
## 运行：godot --headless --path <project> --script res://tests/speed_runtime_test.gd

var _pause: Node
var _button: Button
var _slider: HSlider
var _volume_label: Label
var _main_box: Control
var _settings_box: Control

func _initialize() -> void:
	var packed: PackedScene = load("res://scenes/ui/pause_menu.tscn")
	if packed == null:
		printerr("[FAIL] 无法加载 pause_menu.tscn")
		quit(1)
		return
	_pause = packed.instantiate()
	root.add_child(_pause)
	process_frame.connect(_run_checks, CONNECT_ONE_SHOT)

func _run_checks() -> void:
	var failed: bool = false
	_button = _pause.get_node("Panel/SettingsBox/SpeedRow/SpeedButton") as Button
	_slider = _pause.get_node("Panel/SettingsBox/VolumeRow/VolumeSlider") as HSlider
	_volume_label = _pause.get_node("Panel/SettingsBox/VolumeRow/VolumeLabel") as Label
	_main_box = _pause.get_node("Panel/MainBox") as Control
	_settings_box = _pause.get_node("Panel/SettingsBox") as Control

	# 初始：1×、菜单隐藏、首页可见、音量 80%
	failed = _check(is_equal_approx(Engine.time_scale, 1.0),
		"初始 Engine.time_scale 应为 1×，实际 " + str(Engine.time_scale)) or failed
	failed = _check(_button != null and _button.text == "倍速 1×",
		"初始倍速文案应为 倍速 1×，实际 " + str(_button.text if _button else "<null>")) or failed
	failed = _check(_slider != null and is_equal_approx(_slider.value, 80.0),
		"初始音量条应为 80") or failed
	failed = _check(_volume_label != null and _volume_label.text == "音量：80%",
		"初始音量文案应为 音量：80%") or failed
	failed = _check(not _pause.visible and _main_box.visible and not _settings_box.visible,
		"初始应隐藏菜单并显示暂停首页") or failed

	# 倍速：1× -> 2× -> 1×
	_pause.call("_on_speed_button_pressed")
	failed = _check(is_equal_approx(Engine.time_scale, 2.0),
		"第一次点击后应为 2×，实际 " + str(Engine.time_scale)) or failed
	failed = _check(_button.text == "倍速 2×", "第一次点击后文案应为 倍速 2×") or failed
	_pause.call("_on_speed_button_pressed")
	failed = _check(is_equal_approx(Engine.time_scale, 1.0),
		"第二次点击后应回到 1×，实际 " + str(Engine.time_scale)) or failed
	failed = _check(_button.text == "倍速 1×", "第二次点击后文案应为 倍速 1×") or failed

	# 音量条：拖动后标签同步（不接声音系统）
	_pause.call("_on_volume_changed", 55.0)
	failed = _check(_volume_label.text == "音量：55%",
		"音量条拖到 55 后文案应为 音量：55%，实际 " + _volume_label.text) or failed

	# 暂停/恢复与设置页切换
	_pause.call("pause_game")
	failed = _check(paused and _pause.visible, "pause_game 后应暂停并显示菜单") or failed
	_pause.call("open_settings")
	failed = _check(_settings_box.visible and not _main_box.visible,
		"打开设置后应显示设置页、隐藏首页") or failed
	_pause.call("show_main")
	failed = _check(_main_box.visible and not _settings_box.visible,
		"返回后应显示暂停首页、隐藏设置页") or failed
	_pause.call("resume_game")
	failed = _check(not paused and not _pause.visible,
		"resume_game 后应恢复游戏并隐藏菜单") or failed

	if failed:
		printerr("[FAIL] 暂停菜单运行时验证未通过")
		quit(1)
	else:
		print("[PASS] 暂停菜单运行时：倍速 1×↔2×、音量条联动、暂停/恢复与设置页切换均正常")
		quit(0)

func _check(ok: bool, label: String) -> bool:
	if not ok:
		printerr("[FAIL] ", label)
		return true
	return false
