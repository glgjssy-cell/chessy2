class_name DialogueOverlay
extends CanvasLayer
## 轻量吐槽气泡 / 阻塞式 VN 模态框（对手姓名与资金由 HUD 顶部头像栏承载）。
## 按 Phase 2 规范用 Godot 原生 Control 在代码中构建。
## 【DirA 美术接入】吐槽气泡换酒红暗紫金边九宫格；全部台词迁移为亮色体系；
## 弹出走 0.16s TRANS_BACK 缩放淡入、停留 4.0s 后 0.25s 淡出。

# DirA 语义色板（文档 5.1）
const COLOR_BODY: Color = Color("#F7F1E3")    # 暖象牙白：正文
const COLOR_GOLD: Color = Color("#FCDE84")    # 璀璨烫金：标题强调
const COLOR_WARN: Color = Color("#FF6B7A")    # 霓虹绯红：破产/扣费告警
const COLOR_GAIN: Color = Color("#9BE85D")    # 青柠绿：兴奋增益
const COLOR_BARK: Color = Color("#FCE8EE")    # 微粉珍珠白：吐槽台词

const BUBBLE_TEX: Texture2D = preload("res://assets/sprites/ui/ui_bubble_bark_9p.png")
const PORTRAIT_SCENE: PackedScene = preload("res://scenes/ui/qingning_portrait_ui.tscn")

## 小对话气泡锚点：棋盘上青柠像素棋子的头顶。
## 单帧 32x48、AnimatedSprite2D.centered=true、offset=(0,-18) → 头顶在棋子节点局部 y=-42；
## 棋盘整体 scale=2，故需乘棋子的全局缩放换算到视口坐标。
const PAWN_HEAD_TOP_LOCAL_Y: float = -42.0
## 气泡底边到头顶的留白，以及气泡贴视口边缘时的安全边距。
const BUBBLE_GAP_Y: float = 10.0
const BUBBLE_SCREEN_MARGIN: float = 8.0
const BUBBLE_MIN_SIZE: Vector2 = Vector2(280.0, 70.0)
## 小对话停留时长：出现 4 秒后自动淡出消失（不暂停游戏）。
const BARK_DURATION: float = 4.0

var _root: Control
var _bark_panel: PanelContainer
var _bark_label: Label
var _bark_timer: Timer
var _bark_tween: Tween

var _dimmer: ColorRect
var _modal_root: Control
var _modal_portrait_ui: QingningPortraitUI
var _speaker_label: Label
var _text_label: Label
var _choice_vbox: VBoxContainer
var _continue_button: Button

var _lines: Array[Dictionary] = []
var _line_index: int = 0
# Phase 3 分支选项状态
var _choices: Array[Dictionary] = []
var _reply_shown: bool = false

# 诱惑对话架构：选项按钮引用 / 本次对话内判定失败的锁定项。
var _choice_buttons: Dictionary = {}          # choice_index -> Button
var _locked_choice_indices: Dictionary = {}   # choice_index -> true
# 判定失败时的全屏闪红遮罩：置于最上层但不拦截点击（玩家仍可改选其他选项）。
var _red_flash: ColorRect
var _red_flash_tween: Tween

func _ready() -> void:
	layer = 10
	_build_ui()
	EventBus.excitement_changed.connect(_on_excitement_changed)
	EventBus.portrait_state_requested.connect(_on_portrait_state_requested)
	EventBus.turn_started.connect(_on_turn_started)
	DialogueManager.bark_triggered.connect(_on_bark_triggered)
	DialogueManager.modal_started_ex.connect(_on_modal_started_ex)
	_continue_button.pressed.connect(_on_continue_pressed)

# -----------------------------------------------------------------------------
# UI 构建
# -----------------------------------------------------------------------------

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = load("res://assets/fonts/cjk_theme.tres") as Theme
	add_child(_root)

	# 组件 A：轻量吐槽气泡（酒红暗紫金边九宫格，锚定棋盘上青柠像素棋子头顶）
	# 顶左锚点 + 运行时 position 跟随棋子；不写死 1280x720 绝对坐标，兼容 Web 自适应视口。
	_bark_panel = PanelContainer.new()
	_bark_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_bark_panel.custom_minimum_size = BUBBLE_MIN_SIZE
	_bark_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bark_panel.visible = false
	_root.add_child(_bark_panel)

	var bubble_style := StyleBoxTexture.new()
	bubble_style.texture = BUBBLE_TEX
	bubble_style.texture_margin_left = 16.0
	bubble_style.texture_margin_top = 16.0
	bubble_style.texture_margin_right = 16.0
	bubble_style.texture_margin_bottom = 16.0
	bubble_style.content_margin_left = 18.0
	bubble_style.content_margin_top = 12.0
	bubble_style.content_margin_right = 18.0
	bubble_style.content_margin_bottom = 12.0
	_bark_panel.add_theme_stylebox_override("panel", bubble_style)

	_bark_label = Label.new()
	_bark_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bark_label.add_theme_font_size_override("font_size", 15)
	_bark_label.add_theme_color_override("font_color", COLOR_BARK)
	_bark_panel.add_child(_bark_label)

	_bark_timer = Timer.new()
	_bark_timer.one_shot = true
	_bark_timer.wait_time = BARK_DURATION
	add_child(_bark_timer)
	_bark_timer.timeout.connect(_on_bark_timeout)

	# 组件 B：模态遮罩（拦截底层点击）
	_dimmer = ColorRect.new()
	_dimmer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dimmer.color = Color(0.0, 0.0, 0.0, 0.55)
	_dimmer.mouse_filter = Control.MOUSE_FILTER_STOP
	_dimmer.visible = false
	_root.add_child(_dimmer)

	# 组件 B：底部 VN 立绘（青柠 8 状态，底边贴齐屏幕 y=720，置于对话框右侧后方）
	_modal_portrait_ui = PORTRAIT_SCENE.instantiate() as QingningPortraitUI
	_modal_portrait_ui.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_modal_portrait_ui.offset_left = -600.0
	_modal_portrait_ui.offset_top = -800.0
	_modal_portrait_ui.offset_right = 0.0
	_modal_portrait_ui.offset_bottom = 0.0
	_modal_portrait_ui.pivot_offset = Vector2(600.0, 800.0)
	_modal_portrait_ui.scale = Vector2(0.85, 0.85)
	_modal_portrait_ui.visible = false
	_root.add_child(_modal_portrait_ui)

	# 组件 B：底部 VN 对话框（底板由主题九宫格提供）
	_modal_root = Control.new()
	_modal_root.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_modal_root.offset_left = 80.0
	_modal_root.offset_top = -240.0
	_modal_root.offset_right = -80.0
	_modal_root.offset_bottom = -24.0
	_modal_root.visible = false
	_root.add_child(_modal_root)

	var dialogue_box: PanelContainer = PanelContainer.new()
	dialogue_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	dialogue_box.offset_left = 24.0
	_modal_root.add_child(dialogue_box)

	var dialogue_vbox: VBoxContainer = VBoxContainer.new()
	dialogue_box.add_child(dialogue_vbox)

	_speaker_label = Label.new()
	_speaker_label.add_theme_font_size_override("font_size", 20)
	_speaker_label.add_theme_color_override("font_color", COLOR_GOLD)
	dialogue_vbox.add_child(_speaker_label)

	_text_label = Label.new()
	_text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text_label.add_theme_font_size_override("font_size", 20)
	_text_label.add_theme_color_override("font_color", COLOR_BODY)
	dialogue_vbox.add_child(_text_label)

	# Phase 3：分支选项容器（最后一句台词时动态生成按钮）
	_choice_vbox = VBoxContainer.new()
	dialogue_vbox.add_child(_choice_vbox)

	_continue_button = Button.new()
	_continue_button.name = "ContinueButton"
	_continue_button.text = "点击屏幕任意位置继续 ▶"
	_continue_button.custom_minimum_size = Vector2(160.0, 48.0)
	_continue_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	dialogue_vbox.add_child(_continue_button)

	# 诱惑对话架构：判定失败的全屏闪红层，最后加入以置于最上层。
	_red_flash = ColorRect.new()
	_red_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_red_flash.color = Color(1.0, 0.12, 0.16, 0.42)
	_red_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_red_flash.visible = false
	_root.add_child(_red_flash)

# -----------------------------------------------------------------------------
# 事件响应
# -----------------------------------------------------------------------------

## 兴奋值飘字提示（+15 / -10）；兴奋槽本身由 BondGaugeUI 节点独立承载。
func _on_excitement_changed(_new_excitement: int, delta: int) -> void:
	if delta == 0:
		return
	var float_label: Label = Label.new()
	float_label.text = ("+" if delta > 0 else "") + str(delta)
	float_label.add_theme_font_size_override("font_size", 24)
	var float_color: Color = COLOR_GAIN if delta > 0 else COLOR_WARN
	float_label.add_theme_color_override("font_color", float_color)
	# 跟随左侧兴奋槽：贴在槽右侧向上飘散。
	float_label.position = Vector2(112.0, 260.0)
	_root.add_child(float_label)
	var tween: Tween = create_tween()
	tween.tween_property(float_label, "position", float_label.position + Vector2(0.0, -48.0), 0.8)
	tween.tween_property(float_label, "modulate:a", 0.0, 0.4)
	tween.tween_callback(func() -> void: float_label.queue_free())

func _on_bark_triggered(speaker_name: String, _emotion: String, text: String) -> void:
	_bark_label.text = speaker_name + "：" + text
	_bark_panel.visible = true
	# 固定尺寸：不用 get_combined_minimum_size()，避免 Label 在零宽度下逐字换行把气泡撑高。
	_bark_panel.size = BUBBLE_MIN_SIZE
	# 缩放锚点放在底边中心，让气泡从棋子头顶方向弹出。
	_bark_panel.pivot_offset = Vector2(BUBBLE_MIN_SIZE.x * 0.5, BUBBLE_MIN_SIZE.y)
	_position_bark_on_pawn()
	_bark_timer.start(BARK_DURATION)
	if _bark_tween != null and _bark_tween.is_running():
		_bark_tween.kill()
	# Dom Bark Pop-in：棋子头顶为锚点，0.16s TRANS_BACK 缩放淡入。
	_bark_panel.modulate.a = 0.0
	_bark_panel.scale = Vector2(0.88, 0.88)
	_bark_tween = create_tween().set_parallel(true)
	_bark_tween.tween_property(_bark_panel, "modulate:a", 1.0, 0.16)
	_bark_tween.tween_property(_bark_panel, "scale", Vector2.ONE, 0.16) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_bark_timeout() -> void:
	_bark_tween = create_tween()
	_bark_tween.tween_property(_bark_panel, "modulate:a", 0.0, 0.25)
	_bark_tween.tween_callback(func() -> void: _bark_panel.visible = false)

func _process(_delta: float) -> void:
	# 小对话不暂停游戏：棋子移动或视口变化时气泡持续跟随头顶。
	if _bark_panel.visible:
		_position_bark_on_pawn()

## 把气泡底边中点对齐青柠棋子头顶，并限制在视口内避免被裁切。
func _position_bark_on_pawn() -> void:
	var pawn: Node2D = get_tree().get_first_node_in_group("qingning_pawn") as Node2D
	if pawn == null:
		return
	var head_top: Vector2 = pawn.global_position + Vector2(
		0.0, PAWN_HEAD_TOP_LOCAL_Y * pawn.global_scale.y
	)
	var bubble_size: Vector2 = _bark_panel.size
	var bubble_pos := Vector2(
		head_top.x - bubble_size.x * 0.5,
		head_top.y - BUBBLE_GAP_Y - bubble_size.y
	)
	var viewport_size: Vector2 = _root.size
	bubble_pos.x = clampf(
		bubble_pos.x, BUBBLE_SCREEN_MARGIN,
		maxf(BUBBLE_SCREEN_MARGIN, viewport_size.x - bubble_size.x - BUBBLE_SCREEN_MARGIN)
	)
	bubble_pos.y = clampf(
		bubble_pos.y, BUBBLE_SCREEN_MARGIN,
		maxf(BUBBLE_SCREEN_MARGIN, viewport_size.y - bubble_size.y - BUBBLE_SCREEN_MARGIN)
	)
	_bark_panel.position = bubble_pos

## Phase 3：带选项的模态对话入口（lines + choices 一并传入）。
func _on_modal_started_ex(lines: Array[Dictionary], choices: Array[Dictionary]) -> void:
	_lines = lines.duplicate(true)
	_choices = choices.duplicate(true)
	_reply_shown = false
	_clear_choice_buttons()
	# 新一轮对话：清掉上一轮残留的闪红演出。
	if _red_flash_tween != null and _red_flash_tween.is_running():
		_red_flash_tween.kill()
	_red_flash.visible = false
	if _lines.is_empty():
		DialogueManager.modal_completed.emit()
		return
	_line_index = 0
	_dimmer.visible = true
	_modal_portrait_ui.visible = true
	_modal_root.visible = true
	_show_line()

func _show_line() -> void:
	if _line_index < 0 or _line_index >= _lines.size():
		return
	var line: Dictionary = _lines[_line_index]
	var emotion: String = str(line.get("emotion", "normal"))
	_speaker_label.text = str(line.get("speaker_name", ""))
	_text_label.text = str(line.get("text", ""))
	_modal_portrait_ui.set_portrait_state(emotion)

	# 呼吸闪现只改亮度；缩放与 pivot 保持不动，避免破坏底边贴齐规则。
	var tween: Tween = create_tween()
	tween.tween_property(_modal_portrait_ui, "self_modulate", Color(1.12, 1.12, 1.12, 1.0), 0.1)
	tween.tween_property(_modal_portrait_ui, "self_modulate", Color.WHITE, 0.1)

	# 最后一句且带分支选项：隐藏「点击继续」，生成选项按钮
	var at_last: bool = _line_index == _lines.size() - 1
	var show_choices: bool = at_last and not _choices.is_empty()
	_continue_button.visible = not show_choices
	if show_choices:
		_build_choice_buttons()

func _input(event: InputEvent) -> void:
	## 模态对话期间，点击屏幕任意位置推进；分支选项仍需玩家明确选择。
	if not _modal_root.visible:
		return
	var press_pos: Vector2
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
			return
		press_pos = mouse_event.position
	elif event is InputEventScreenTouch:
		var touch_event := event as InputEventScreenTouch
		if not touch_event.pressed:
			return
		press_pos = touch_event.position
	else:
		return

	if _choices_pending():
		return
	# 按钮自身会发出 pressed 信号；跳过其命中区域，避免重复推进一句。
	if _continue_button.visible and _continue_button.get_global_rect().has_point(press_pos):
		return
	_on_continue_pressed()

func _choices_pending() -> bool:
	if _reply_shown or _choices.is_empty():
		return false
	if _line_index != _lines.size() - 1:
		return false
	for child: Node in _choice_vbox.get_children():
		if child is Button and child.visible:
			return true
	return false

func _on_continue_pressed() -> void:
	if _reply_shown:
		_finish_modal()
		return
	if _line_index < _lines.size() - 1:
		_line_index += 1
		_show_line()
		return
	_finish_modal()

func _build_choice_buttons() -> void:
	for i: int in range(_choices.size()):
		var choice: Dictionary = _choices[i]
		var button: Button = Button.new()
		button.name = "ChoiceButton" + str(i)
		button.text = str(choice.get("choice_text", "选项 " + str(i + 1)))
		button.custom_minimum_size = Vector2(430.0, 46.0)
		button.pressed.connect(_on_choice_pressed.bind(i))
		_choice_vbox.add_child(button)
		_choice_buttons[i] = button

func _clear_choice_buttons() -> void:
	for child: Node in _choice_vbox.get_children():
		_choice_vbox.remove_child(child)
		child.queue_free()
	_choice_buttons.clear()
	_locked_choice_indices.clear()

## 玩家点击选项：解除锁定 -> 清除按钮 -> 展示对手差分回应 -> 通知 DialogueManager 结算兴奋值。
func _on_choice_pressed(index: int) -> void:
	if index < 0 or index >= _choices.size():
		return
	# 诱惑对话架构：理智选项先过判定；失败则闪红并锁定该选项，停留在选项界面，
	# 必须改选其他选项才能推进（不清按钮、不展示回应、不发 modal_choice_selected）。
	var choice: Dictionary = _choices[index]
	if _is_reason_choice(choice):
		var verdict: Dictionary = SeductionManager.try_reason_choice(index)
		if not bool(verdict.get("accepted", false)):
			_lock_choice_button(index, str(choice.get("choice_text", "")))
			_flash_red()
			return
	_clear_choice_buttons()
	var reply_emotion: String = str(choice.get("reply_emotion", "normal"))
	var reply_text: String = str(choice.get("reply_text", ""))
	_speaker_label.text = DialogueManager.ai_display_name
	_text_label.text = reply_text
	_modal_portrait_ui.set_portrait_state(reply_emotion)
	_reply_shown = true
	_continue_button.visible = true
	DialogueManager.modal_choice_selected.emit(index)

func _is_reason_choice(choice: Dictionary) -> bool:
	return str(choice.get("choice_type", SeductionManager.TYPE_SEDUCTION)) == SeductionManager.TYPE_REASON

## 判定失败：禁用该选项按钮并标注，本次对话内不可再选。
func _lock_choice_button(index: int, base_text: String) -> void:
	_locked_choice_indices[index] = true
	var button: Button = _choice_buttons.get(index) as Button
	if button != null:
		button.disabled = true
		button.text = base_text + "（判定失败）"

## 判定失败：全屏红闪一次（不拦截点击，玩家仍可改选其他选项）。
func _flash_red() -> void:
	if _red_flash_tween != null and _red_flash_tween.is_running():
		_red_flash_tween.kill()
	_red_flash.visible = true
	_red_flash.modulate.a = 1.0
	_red_flash_tween = create_tween()
	_red_flash_tween.tween_property(_red_flash, "modulate:a", 0.0, 0.35)
	_red_flash_tween.tween_callback(func() -> void: _red_flash.visible = false)

func _finish_modal() -> void:
	_dimmer.visible = false
	_modal_portrait_ui.visible = false
	_modal_root.visible = false
	_reply_shown = false
	_clear_choice_buttons()
	DialogueManager.modal_completed.emit()

## 事件联动：高光姿势（victory_peace / taunt_finger / mock_clap）由状态机显式广播。
func _on_portrait_state_requested(state_id: String) -> void:
	if _modal_portrait_ui != null:
		_modal_portrait_ui.set_portrait_state(state_id)

## 新回合复位为常态，避免上一回合的高光姿势残留。
func _on_turn_started(_player_id: int, _player_name: String, _is_ai: bool) -> void:
	if _modal_portrait_ui != null:
		_modal_portrait_ui.set_portrait_state("normal")
