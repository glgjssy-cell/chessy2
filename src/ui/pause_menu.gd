class_name PauseMenu
extends CanvasLayer
## ESC 暂停菜单：返回游戏 / 设置；设置里放倍速开关与音量条（音量暂不接声音系统）。
## 暂停时 get_tree().paused = true，本层 process_mode = ALWAYS，保证菜单仍能点、仍能收 ESC。

const SPEED_NORMAL: float = 1.0
const SPEED_FAST: float = 2.0
const VOLUME_DEFAULT: float = 80.0

@onready var main_box: VBoxContainer = $Panel/MainBox
@onready var settings_box: VBoxContainer = $Panel/SettingsBox
@onready var resume_button: Button = $Panel/MainBox/ResumeButton
@onready var settings_button: Button = $Panel/MainBox/SettingsButton
@onready var back_button: Button = $Panel/SettingsBox/BackButton
@onready var speed_button: Button = $Panel/SettingsBox/SpeedRow/SpeedButton
@onready var volume_slider: HSlider = $Panel/SettingsBox/VolumeRow/VolumeSlider
@onready var volume_label: Label = $Panel/SettingsBox/VolumeRow/VolumeLabel

var _speed: float = SPEED_NORMAL
var _volume: float = VOLUME_DEFAULT
var _is_paused: bool = false

func _ready() -> void:
	# 场景重载（重新开始）时不能继承上一局的暂停/倍速状态。
	get_tree().paused = false
	_is_paused = false
	visible = false
	show_main()

	_apply_speed(SPEED_NORMAL)
	_refresh_speed_button()
	_set_volume(VOLUME_DEFAULT)

	resume_button.pressed.connect(resume_game)
	settings_button.pressed.connect(open_settings)
	back_button.pressed.connect(show_main)
	speed_button.pressed.connect(_on_speed_button_pressed)
	volume_slider.value_changed.connect(_on_volume_changed)

func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel") or event.echo:
		return
	# ESC 分层：设置页 -> 暂停首页 -> 回到游戏。
	if not visible:
		pause_game()
	elif settings_box.visible:
		show_main()
	else:
		resume_game()
	get_viewport().set_input_as_handled()

func pause_game() -> void:
	if _is_paused:
		return
	_is_paused = true
	get_tree().paused = true
	visible = true
	show_main()

func resume_game() -> void:
	if not _is_paused:
		return
	_is_paused = false
	get_tree().paused = false
	visible = false

func open_settings() -> void:
	main_box.visible = false
	settings_box.visible = true

func show_main() -> void:
	settings_box.visible = false
	main_box.visible = true

# -----------------------------------------------------------------------------
# 倍速：从 HUD 右上角的按钮迁移到设置页，仍由 Engine.time_scale 统一缩放。
# -----------------------------------------------------------------------------

func _on_speed_button_pressed() -> void:
	_apply_speed(SPEED_NORMAL if _speed == SPEED_FAST else SPEED_FAST)
	_refresh_speed_button()

func _apply_speed(value: float) -> void:
	_speed = value
	Engine.time_scale = value

func _refresh_speed_button() -> void:
	if speed_button == null:
		return
	speed_button.text = "倍速 2×" if _speed == SPEED_FAST else "倍速 1×"

# -----------------------------------------------------------------------------
# 音量：只做可拖动滑条与数值显示，声音系统接入时读 _volume 即可。
# -----------------------------------------------------------------------------

func _set_volume(value: float) -> void:
	_volume = clampf(value, 0.0, 100.0)
	if volume_slider != null and not is_equal_approx(volume_slider.value, _volume):
		volume_slider.value = _volume
	_refresh_volume_label()

func _on_volume_changed(value: float) -> void:
	_volume = clampf(value, 0.0, 100.0)
	_refresh_volume_label()

func _refresh_volume_label() -> void:
	if volume_label != null:
		volume_label.text = "音量：" + str(roundi(_volume)) + "%"
