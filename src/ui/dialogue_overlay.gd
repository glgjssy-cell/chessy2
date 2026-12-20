class_name DialogueOverlay
extends CanvasLayer
## 对手情绪卡 / 轻量气泡 / 阻塞式 VN 模态框。
## 按 Phase 2 规范用 Godot 原生 Control 在代码中构建。
## 【DirA 美术接入】吐槽气泡换酒红暗紫金边九宫格；全部台词迁移为亮色体系；
## 弹出走 0.16s TRANS_BACK 缩放淡入、停留 2.8s 后 0.25s 淡出。

const EMOJI: Dictionary = {
	"normal": "🙂", "smug": "😏", "angry": "💢", "panic": "😱", "touched": "✨",
}
const EMOTION_NAMES: Dictionary = {
	"normal": "平静", "smug": "得意", "angry": "恼火", "panic": "慌张", "touched": "触动",
}
const EMOTION_COLORS: Dictionary = {
	"normal": Color(0.45, 0.72, 0.95),
	"smug": Color(0.98, 0.72, 0.25),
	"angry": Color(0.92, 0.30, 0.30),
	"panic": Color(0.75, 0.45, 0.92),
	"touched": Color(0.98, 0.60, 0.75),
}

# DirA 语义色板（文档 5.1）
const COLOR_BODY: Color = Color("#F7F1E3")    # 暖象牙白：正文
const COLOR_GOLD: Color = Color("#FCDE84")    # 璀璨烫金：标题强调
const COLOR_MUTED: Color = Color("#C8BBD8")   # 冷雾紫银：次级辅助
const COLOR_WARN: Color = Color("#FF6B7A")    # 霓虹绯红：破产/扣费告警
const COLOR_GAIN: Color = Color("#9BE85D")    # 青柠绿：羁绊增益
const COLOR_BARK: Color = Color("#FCE8EE")    # 微粉珍珠白：吐槽台词

const BUBBLE_TEX: Texture2D = preload("res://assets/sprites/ui/ui_bubble_bark_9p.png")
const BADGE_TEX: Texture2D = preload("res://assets/sprites/ui/icon_status_badges.png")
const PORTRAIT_SCENE: PackedScene = preload("res://scenes/ui/qingning_portrait_ui.tscn")

var _root: Control
var _rival_card: PanelContainer
var _portrait_block: ColorRect
var _emotion_label: Label
var _affection_label: Label
var _dom_badge: TextureRect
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

func _ready() -> void:
	layer = 10
	_build_ui()
	EventBus.character_emotion_changed.connect(_on_character_emotion_changed)
	EventBus.affection_changed.connect(_on_affection_changed)
	EventBus.portrait_state_requested.connect(_on_portrait_state_requested)
	EventBus.turn_started.connect(_on_turn_started)
	DialogueManager.bark_triggered.connect(_on_bark_triggered)
	DialogueManager.modal_started_ex.connect(_on_modal_started_ex)
	_continue_button.pressed.connect(_on_continue_pressed)
	_update_affection_label(DialogueManager.rival_affection)

# -----------------------------------------------------------------------------
# UI 构建
# -----------------------------------------------------------------------------

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = load("res://assets/fonts/cjk_theme.tres") as Theme
	add_child(_root)

	# 组件 A：右上角对手状态卡（含好感度槽与恶魔金翼支配之心徽章）
	_rival_card = PanelContainer.new()
	_rival_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_rival_card.offset_left = -300.0
	_rival_card.offset_top = 100.0
	_rival_card.offset_right = -20.0
	_rival_card.offset_bottom = 214.0
	_rival_card.pivot_offset = Vector2(140.0, 57.0)
	_root.add_child(_rival_card)

	var card_vbox: VBoxContainer = VBoxContainer.new()
	_rival_card.add_child(card_vbox)
	var name_label: Label = Label.new()
	name_label.text = "对手 · " + DialogueManager.ai_display_name
	name_label.add_theme_font_size_override("font_size", 15)
	name_label.add_theme_color_override("font_color", COLOR_GOLD)
	card_vbox.add_child(name_label)

	_portrait_block = ColorRect.new()
	# 头像已由 HUD 常驻框承载，这里仅保留一条情绪色细条作为状态提示。
	_portrait_block.custom_minimum_size = Vector2(64.0, 8.0)
	_portrait_block.size_flags_vertical = 0
	_portrait_block.color = EMOTION_COLORS["normal"]
	card_vbox.add_child(_portrait_block)

	_emotion_label = Label.new()
	_emotion_label.text = "🙂 平静"
	_emotion_label.add_theme_color_override("font_color", COLOR_BODY)
	card_vbox.add_child(_emotion_label)

	var affection_row: HBoxContainer = HBoxContainer.new()
	card_vbox.add_child(affection_row)
	_affection_label = Label.new()
	_affection_label.text = "羁绊值: 0 [普通]"
	_affection_label.add_theme_font_size_override("font_size", 15)
	_affection_label.add_theme_color_override("font_color", COLOR_MUTED)
	affection_row.add_child(_affection_label)

	# icon_status_badges 第 3 帧：恶魔金翼支配之心
	var dom_atlas := AtlasTexture.new()
	dom_atlas.atlas = BADGE_TEX
	dom_atlas.region = Rect2(96, 0, 32, 32)
	_dom_badge = TextureRect.new()
	_dom_badge.texture = dom_atlas
	_dom_badge.custom_minimum_size = Vector2(24.0, 24.0)
	_dom_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dom_atlas.set_meta("dom", true)
	affection_row.add_child(_dom_badge)

	# 组件 A：轻量吐槽气泡（酒红暗紫金边九宫格，位于对手卡下方）
	_bark_panel = PanelContainer.new()
	_bark_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_bark_panel.offset_left = -300.0
	_bark_panel.offset_top = 226.0
	_bark_panel.offset_right = -20.0
	_bark_panel.offset_bottom = 296.0
	_bark_panel.pivot_offset = Vector2(280.0, 35.0)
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
	_bark_timer.wait_time = 2.8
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

# -----------------------------------------------------------------------------
# 事件响应
# -----------------------------------------------------------------------------

func _on_character_emotion_changed(player_id: int, emotion: String) -> void:
	if player_id != DialogueManager.ai_player_id:
		return
	_apply_emotion(emotion)
	var tween: Tween = create_tween()
	tween.tween_property(_rival_card, "scale", Vector2(1.15, 1.15), 0.1)
	tween.tween_property(_rival_card, "scale", Vector2.ONE, 0.1)

func _apply_emotion(emotion: String) -> void:
	_emotion_label.text = str(EMOJI.get(emotion, "🙂")) + " " + str(EMOTION_NAMES.get(emotion, "平静"))
	_portrait_block.color = EMOTION_COLORS.get(emotion, Color(0.45, 0.72, 0.95))

## 好感度刷新 + 飘字提示（+15 / -10）。
func _on_affection_changed(new_affection: int, delta: int) -> void:
	_update_affection_label(new_affection)
	if delta == 0:
		return
	var float_label: Label = Label.new()
	float_label.text = ("+" if delta > 0 else "") + str(delta)
	float_label.add_theme_font_size_override("font_size", 24)
	var float_color: Color = COLOR_GAIN if delta > 0 else COLOR_WARN
	float_label.add_theme_color_override("font_color", float_color)
	float_label.position = Vector2(1080.0, 320.0)
	_root.add_child(float_label)
	var tween: Tween = create_tween()
	tween.tween_property(float_label, "position", float_label.position + Vector2(0.0, -48.0), 0.8)
	tween.tween_property(float_label, "modulate:a", 0.0, 0.4)
	tween.tween_callback(func() -> void: float_label.queue_free())

func _update_affection_label(value: int) -> void:
	var mood: String = "普通"
	if value >= 20:
		mood = "友善"
	elif value <= -20:
		mood = "宿敌"
	var sign: String = "+" if value > 0 else ""
	_affection_label.text = "羁绊值: " + sign + str(value) + " [" + mood + "]"
	# 支配度徽章随好感度反向着色：敌意越强蔷薇粉越亮。
	var dominance: float = clampf(float(-value) / 100.0, 0.0, 1.0)
	_dom_badge.modulate = Color(
		1.0,
		1.0 - dominance * 0.35,
		1.0 - dominance * 0.15,
		0.55 + dominance * 0.45
	)

func _on_bark_triggered(speaker_name: String, emotion: String, text: String) -> void:
	_apply_emotion(emotion)
	_bark_label.text = speaker_name + "：" + text
	_bark_panel.visible = true
	_bark_timer.start(2.8)
	if _bark_tween != null and _bark_tween.is_running():
		_bark_tween.kill()
	# Dom Bark Pop-in：右上角为锚点，0.16s TRANS_BACK 缩放淡入。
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

## Phase 3：带选项的模态对话入口（lines + choices 一并传入）。
func _on_modal_started_ex(lines: Array[Dictionary], choices: Array[Dictionary]) -> void:
	_lines = lines.duplicate(true)
	_choices = choices.duplicate(true)
	_reply_shown = false
	_clear_choice_buttons()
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
	_apply_emotion(emotion)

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

func _clear_choice_buttons() -> void:
	for child: Node in _choice_vbox.get_children():
		_choice_vbox.remove_child(child)
		child.queue_free()

## 玩家点击选项：清除按钮 -> 展示对手差分回应 -> 通知 DialogueManager 结算好感度。
func _on_choice_pressed(index: int) -> void:
	if index < 0 or index >= _choices.size():
		return
	_clear_choice_buttons()
	var choice: Dictionary = _choices[index]
	var reply_emotion: String = str(choice.get("reply_emotion", "normal"))
	var reply_text: String = str(choice.get("reply_text", ""))
	_speaker_label.text = DialogueManager.ai_display_name
	_text_label.text = reply_text
	_modal_portrait_ui.set_portrait_state(reply_emotion)
	_apply_emotion(reply_emotion)
	_reply_shown = true
	_continue_button.visible = true
	DialogueManager.modal_choice_selected.emit(index)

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
