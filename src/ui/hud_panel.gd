class_name HudPanel
extends CanvasLayer
## HUD：回合/骰子/双人资产面板、购地确认弹窗、终局结算面板。
## Phase 3：底部手牌栏、遥控骰子选点面板、状态徽章、命运事件浮层、路障选格提示。
## 【DirA 美术接入】黑曜石丝绒九宫格底板 + 亮色字体迁移；骰子图集切帧演出；
## 道具卡手牌用 TextureButton 承载，附悬停上浮/微倾动画。
## 【交互改版】取消独立掷骰按钮：人类掷骰前阶段点击屏幕任意非交互区域即请求掷骰；
## 屏幕中央展示骰子并在掷骰时原地播放滚动动画（背景喷泉已移除）。

const COLOR_BODY: Color = Color("#F7F1E3")   # 暖象牙白：核心正文
const COLOR_GOLD: Color = Color("#FCDE84")   # 璀璨烫金：标题强调
const COLOR_MUTED: Color = Color("#C8BBD8")  # 冷雾紫银：次级辅助

const TEX_CARD_REMOTE: Texture2D = preload("res://assets/sprites/ui/card_remote_dice.png")
const TEX_CARD_ROADBLOCK: Texture2D = preload("res://assets/sprites/ui/card_roadblock.png")
const TEX_CARD_SHIELD: Texture2D = preload("res://assets/sprites/ui/card_rent_shield.png")

@onready var turn_label: Label = $Root/TurnLabel
@onready var dice_label: Label = $Root/DiceLabel
@onready var roll_catcher: Control = $Root/RollClickCatcher
@onready var roll_hint: Label = $Root/RollHintLabel
@onready var p1_label: Label = $Root/PlayerBarP1/P1Label
@onready var p2_label: Label = $Root/PlayerBarP2/P2Label
## Batch 3：右上角常驻头像，复用同一套 8 状态立绘节点树。
@onready var hud_avatar: QingningPortraitUI = $Root/HudOpponentCard/AvatarFrameBorder/AvatarClipBox/QingningPortraitUI

@onready var property_panel: Control = $Root/PropertyPanel
@onready var property_title: Label = $Root/PropertyPanel/PropertyTitle
@onready var property_cost: Label = $Root/PropertyPanel/PropertyCost
@onready var confirm_button: Button = $Root/PropertyPanel/ConfirmButton
@onready var cancel_button: Button = $Root/PropertyPanel/CancelButton

@onready var match_end_panel: Control = $Root/MatchEndPanel
@onready var result_label: Label = $Root/MatchEndPanel/ResultLabel
@onready var restart_button: Button = $Root/MatchEndPanel/RestartButton

## 倍速：默认 1×，右上角按钮在 1× / 2× 之间切换。
## Engine.time_scale 统一缩放 create_timer / Tween / 动画，无需逐个改动时长常量。
const SPEED_FAST: float = 2.0
const SPEED_NORMAL: float = 1.0
@onready var speed_button: Button = $Root/SpeedButton
var _speed: float = SPEED_NORMAL

var tile_configs: Dictionary = {}
var _is_human_turn: bool = false
var _hand_enabled: bool = false
var _hand_cards: Array[String] = []
var _is_jailed: bool = false
var _jail_remaining: int = 0  # 现表示出狱判定所需点数（原为剩余回合数）

# --- 出狱判定浮层：判定骰 vs 角色掷骰 ---
var _jail_panel: PanelContainer
var _jail_required_atlas: AtlasTexture
var _jail_rolled_atlas: AtlasTexture
var _jail_required_label: Label
var _jail_result_label: Label
var _jail_roll_active: bool = false
var _jail_roll_pending: bool = false
var _jail_tween: Tween
var _jail_hide_tween: Tween

# --- 点击掷骰的状态门控 ---
var _pre_roll_active: bool = false
var _modal_active: bool = false
var _select_mode: bool = false
var _roll_requested: bool = false

# --- Phase 3 代码构建的控件 ---
var _hand_hint: Label
var _hand_box: Control  # 手动布局的卡牌容器，便于悬停位移动画
var _dice_panel: PanelContainer
var _dice_row: HBoxContainer
var _status_label: Label
var _chance_panel: PanelContainer
var _chance_title: Label
var _chance_desc: Label
var _chance_tween: Tween

# --- DirA 图集与动画状态 ---
var _dice_atlas: AtlasTexture
var _badge_atlas: AtlasTexture
var _dice_base_pos: Vector2
var _dice_tween: Tween

func _ready() -> void:
	_dice_atlas = ($Root/DiceFace as TextureRect).texture as AtlasTexture
	_badge_atlas = ($Root/PlayerBarP1/BadgeSprite as TextureRect).texture as AtlasTexture
	_dice_base_pos = ($Root/DiceFace as TextureRect).position
	# 网页端 canvas_items + expand 会随窗口宽高比改变逻辑视口；骰子锚在视口中心，
	# 缓存的动画基准点必须跟着重算，否则滚动后会跳回旧的 1280x720 绝对坐标。
	get_viewport().size_changed.connect(_on_viewport_size_changed)
	call_deferred("_refresh_dice_base_position")

	_build_phase3_ui()
	# Rect2(145,42,270,270) 头部窗口零偏移缩放进 88x88 裁剪框。
	hud_avatar.apply_as_hud_avatar_child(Vector2(88.0, 88.0))
	EventBus.turn_started.connect(_on_turn_started)
	EventBus.portrait_state_requested.connect(_on_portrait_state_requested)
	EventBus.dice_rolled.connect(_on_dice_rolled)
	EventBus.money_changed.connect(_on_money_changed)
	EventBus.property_decision_requested.connect(_on_property_decision_requested)
	EventBus.match_ended.connect(_on_match_ended)
	DialogueManager.modal_started.connect(_on_modal_started)
	DialogueManager.modal_completed.connect(_on_modal_completed)

	EventBus.hand_cards_updated.connect(_on_hand_cards_updated)
	EventBus.player_status_updated.connect(_on_player_status_updated)
	EventBus.player_jail_status_updated.connect(_on_player_jail_status_updated)
	EventBus.jail_roll_started.connect(_on_jail_roll_started)
	EventBus.jail_roll_resolved.connect(_on_jail_roll_resolved)
	EventBus.chance_event_triggered.connect(_on_chance_event_triggered)
	EventBus.roadblock_target_picked.connect(_on_roadblock_target_picked)
	EventBus.roadblock_select_mode_changed.connect(_on_select_mode_changed)
	EventBus.pre_roll_phase_changed.connect(_on_pre_roll_phase_changed)

	roll_catcher.gui_input.connect(_on_roll_catcher_gui_input)
	_refresh_roll_catcher()
	confirm_button.pressed.connect(func() -> void: _answer_property(true))
	cancel_button.pressed.connect(func() -> void: _answer_property(false))
	restart_button.pressed.connect(_on_restart_pressed)

	# 倍速：每次进入场景都从 1× 起步，按钮文案与引擎状态保持一致。
	_apply_speed(SPEED_NORMAL)
	_refresh_speed_button()
	speed_button.pressed.connect(_on_speed_button_pressed)

# -----------------------------------------------------------------------------
# Phase 3 UI 构建（DirA 美术资源版）
# -----------------------------------------------------------------------------

func _build_phase3_ui() -> void:
	var root: Control = $Root

	# 资产栏下方的状态徽章文字：[护盾生效中] / [休养跳过: N]
	_status_label = Label.new()
	_status_label.offset_left = 174.0
	_status_label.offset_top = 105.0
	_status_label.offset_right = 490.0
	_status_label.offset_bottom = 133.0
	_status_label.add_theme_font_size_override("font_size", 14)
	_status_label.add_theme_color_override("font_color", COLOR_MUTED)
	_status_label.text = ""
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_status_label)

	# 底部道具卡手牌栏（原生 120x160，间距 10px，底边中心为动画轴心）。
	# 贴底边而非写死 y=512：网页视口变高时手牌栏仍需贴住屏幕底部。
	_hand_hint = Label.new()
	_hand_hint.anchor_left = 0.0
	_hand_hint.anchor_top = 1.0
	_hand_hint.anchor_right = 0.0
	_hand_hint.anchor_bottom = 1.0
	_hand_hint.offset_left = 24.0
	_hand_hint.offset_top = -208.0
	_hand_hint.offset_right = 520.0
	_hand_hint.offset_bottom = -180.0
	_hand_hint.add_theme_font_size_override("font_size", 14)
	_hand_hint.add_theme_color_override("font_color", COLOR_MUTED)
	_hand_hint.text = "道具卡（仅掷骰前可用）："
	_hand_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hand_hint)

	_hand_box = Control.new()
	_hand_box.anchor_left = 0.0
	_hand_box.anchor_top = 1.0
	_hand_box.anchor_right = 0.0
	_hand_box.anchor_bottom = 1.0
	_hand_box.offset_left = 24.0
	_hand_box.offset_top = -174.0
	_hand_box.offset_right = 544.0
	_hand_box.offset_bottom = -14.0
	_hand_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hand_box)
	_rebuild_hand_buttons(_hand_cards)

	# 遥控骰子点数选择面板（默认隐藏，九宫格 PanelContainer 由主题提供）
	_dice_panel = PanelContainer.new()
	_set_center_anchor(_dice_panel, -200.0, -264.0, 200.0, -152.0)
	_dice_panel.visible = false
	_dice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_dice_panel)
	var dice_vbox: VBoxContainer = VBoxContainer.new()
	_dice_panel.add_child(dice_vbox)
	var dice_title: Label = Label.new()
	dice_title.text = "选择本回合固定点数："
	dice_title.add_theme_color_override("font_color", COLOR_GOLD)
	dice_vbox.add_child(dice_title)
	_dice_row = HBoxContainer.new()
	dice_vbox.add_child(_dice_row)
	for value: int in range(1, 7):
		var button: Button = Button.new()
		button.name = "DiceButton_" + str(value)
		button.text = str(value)
		button.custom_minimum_size = Vector2(48.0, 44.0)
		button.pressed.connect(_on_dice_value_pressed.bind(value))
		_dice_row.add_child(button)

	# 命运事件浮层（屏幕中央，展示后自动淡出）
	_chance_panel = PanelContainer.new()
	_set_center_anchor(_chance_panel, -300.0, -90.0, 300.0, 50.0)
	_chance_panel.visible = false
	_chance_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_chance_panel)
	var chance_vbox: VBoxContainer = VBoxContainer.new()
	_chance_panel.add_child(chance_vbox)
	_chance_title = Label.new()
	_chance_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chance_title.add_theme_font_size_override("font_size", 26)
	_chance_title.add_theme_color_override("font_color", COLOR_GOLD)
	chance_vbox.add_child(_chance_title)
	_chance_desc = Label.new()
	_chance_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chance_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_chance_desc.add_theme_font_size_override("font_size", 18)
	_chance_desc.add_theme_color_override("font_color", COLOR_BODY)
	chance_vbox.add_child(_chance_desc)

	# 出狱判定浮层：左侧固定判定骰，右侧角色掷骰，结果文字给出比较结论。
	_jail_panel = PanelContainer.new()
	_set_center_anchor(_jail_panel, -210.0, -144.0, 210.0, 116.0)
	_jail_panel.visible = false
	_jail_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_jail_panel)
	var jail_vbox: VBoxContainer = VBoxContainer.new()
	jail_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jail_vbox.add_theme_constant_override("separation", 10)
	_jail_panel.add_child(jail_vbox)
	var jail_title: Label = Label.new()
	jail_title.text = "出狱判定（掷出 ≥ 门槛点数即可出狱）"
	jail_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	jail_title.add_theme_font_size_override("font_size", 22)
	jail_title.add_theme_color_override("font_color", COLOR_GOLD)
	jail_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jail_vbox.add_child(jail_title)

	var jail_dice_row: HBoxContainer = HBoxContainer.new()
	jail_dice_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jail_dice_row.alignment = BoxContainer.ALIGNMENT_CENTER
	jail_dice_row.add_theme_constant_override("separation", 36)
	jail_vbox.add_child(jail_dice_row)

	_jail_required_atlas = _new_dice_atlas()
	var required_col: VBoxContainer = VBoxContainer.new()
	required_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_jail_required_label = Label.new()
	_jail_required_label.text = "出狱门槛：5"
	_jail_required_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_jail_required_label.add_theme_color_override("font_color", COLOR_BODY)
	_jail_required_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	required_col.add_child(_jail_required_label)
	var required_face: TextureRect = TextureRect.new()
	required_face.texture = _jail_required_atlas
	required_face.custom_minimum_size = Vector2(64.0, 64.0)
	required_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	required_face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	required_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	required_col.add_child(required_face)
	jail_dice_row.add_child(required_col)

	var versus: Label = Label.new()
	versus.text = "VS"
	versus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	versus.add_theme_font_size_override("font_size", 24)
	versus.add_theme_color_override("font_color", COLOR_MUTED)
	versus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jail_dice_row.add_child(versus)

	_jail_rolled_atlas = _new_dice_atlas()
	var rolled_col: VBoxContainer = VBoxContainer.new()
	rolled_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rolled_caption: Label = Label.new()
	rolled_caption.text = "角色掷骰"
	rolled_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rolled_caption.add_theme_color_override("font_color", COLOR_BODY)
	rolled_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rolled_col.add_child(rolled_caption)
	var rolled_face: TextureRect = TextureRect.new()
	rolled_face.texture = _jail_rolled_atlas
	rolled_face.custom_minimum_size = Vector2(64.0, 64.0)
	rolled_face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rolled_face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	rolled_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rolled_col.add_child(rolled_face)
	jail_dice_row.add_child(rolled_col)

	_jail_result_label = Label.new()
	_jail_result_label.text = ""
	_jail_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_jail_result_label.add_theme_font_size_override("font_size", 18)
	_jail_result_label.add_theme_color_override("font_color", COLOR_BODY)
	_jail_result_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	jail_vbox.add_child(_jail_result_label)

# -----------------------------------------------------------------------------
# Web 自适应定位口径
# 凡是「屏幕中央」或「贴屏幕边缘」的控件，必须用锚点相对视口定位；
# 禁止再写死 1280x720 下的绝对坐标，否则 canvas_items + expand 一变视口就偏移。
# -----------------------------------------------------------------------------

func _set_center_anchor(
	control: Control, left: float, top: float, right: float, bottom: float
) -> void:
	control.anchor_left = 0.5
	control.anchor_top = 0.5
	control.anchor_right = 0.5
	control.anchor_bottom = 0.5
	control.grow_horizontal = Control.GROW_DIRECTION_BOTH
	control.grow_vertical = Control.GROW_DIRECTION_BOTH
	control.offset_left = left
	control.offset_top = top
	control.offset_right = right
	control.offset_bottom = bottom

func _on_viewport_size_changed() -> void:
	call_deferred("_refresh_dice_base_position")

## 锚点基准点 = anchor比例 × 视口尺寸 + offset；不能用 position 反推，
## 因为骰子滚动 Tween 正在改写 position，会把抖动值误当成基准。
func _refresh_dice_base_position() -> void:
	var face: TextureRect = $Root/DiceFace
	if face == null:
		return
	var viewport_size: Vector2 = get_viewport().size
	var anchor_origin: Vector2 = Vector2(
		face.anchor_left * viewport_size.x,
		face.anchor_top * viewport_size.y
	)
	_dice_base_pos = anchor_origin + Vector2(face.offset_left, face.offset_top)
	if _dice_tween == null or not _dice_tween.is_running():
		face.position = _dice_base_pos

func _new_dice_atlas() -> AtlasTexture:
	var atlas: AtlasTexture = AtlasTexture.new()
	atlas.atlas = _dice_atlas.atlas if _dice_atlas != null else null
	atlas.region = Rect2(0.0, 0.0, 64.0, 64.0)
	return atlas

func _set_atlas_face(atlas: AtlasTexture, value: int) -> void:
	if atlas == null:
		return
	atlas.region = Rect2(float(clampi(value, 1, 6) - 1) * 64.0, 0.0, 64.0, 64.0)
	atlas.emit_changed()

# -----------------------------------------------------------------------------
# 原有事件响应
# -----------------------------------------------------------------------------

func _on_turn_started(_player_id: int, player_name: String, is_ai: bool) -> void:
	turn_label.text = "当前回合：" + player_name
	_is_human_turn = not is_ai
	_roll_requested = false
	_jail_roll_active = false
	_jail_roll_pending = false
	if _jail_panel != null:
		_jail_panel.visible = false
	_refresh_roll_catcher()
	if hud_avatar != null:
		hud_avatar.set_portrait_state("normal")

func _on_portrait_state_requested(state_id: String) -> void:
	if hud_avatar != null:
		hud_avatar.set_portrait_state(state_id)

func _on_dice_rolled(_player_id: int, value: int) -> void:
	dice_label.text = "骰子点数：" + str(value)
	_play_dice_shuffle(value)

func _on_money_changed(player_id: int, _old_cash: int, new_cash: int, _reason: String) -> void:
	if player_id == 1:
		p1_label.text = "P1 (你)：¥" + str(new_cash)
	elif player_id == 2:
		p2_label.text = "P2 (" + DialogueManager.ai_display_name + ")：¥" + str(new_cash)

## 全屏点击区收到 GUI 输入：只接受左键按下，且必须通过状态门控。
func _on_roll_catcher_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if not mouse_event.pressed or mouse_event.button_index != MOUSE_BUTTON_LEFT:
		return
	# 出狱判定优先消费点击：与后续正常移动掷骰是两次独立掷骰。
	if _jail_roll_active and not _jail_roll_pending:
		_jail_roll_pending = true
		_refresh_roll_catcher()
		EventBus.jail_roll_requested.emit()
		return
	if not _can_roll_by_click():
		return
	_roll_requested = true
	_refresh_roll_catcher()
	EventBus.roll_requested.emit()

func _can_roll_by_click() -> bool:
	return (
		_is_human_turn
		and _pre_roll_active
		and not _modal_active
		and not _select_mode
		and not _roll_requested
		and not _jail_roll_active
		and not _jail_roll_pending
		and not _dice_panel.visible
		and not property_panel.visible
		and not match_end_panel.visible
	)

## 仅在可掷骰时让点击区吞掉鼠标事件；其余时候放行给卡牌/地块等交互控件。
func _refresh_roll_catcher() -> void:
	var jail_click: bool = _jail_roll_active and not _jail_roll_pending
	var can_roll: bool = _can_roll_by_click()
	roll_catcher.mouse_filter = (
		Control.MOUSE_FILTER_STOP if (can_roll or jail_click) else Control.MOUSE_FILTER_IGNORE
	)
	if jail_click:
		roll_hint.text = "点击任意空白处掷出狱骰"
	else:
		roll_hint.text = "点击任意空白处掷骰" if can_roll else ""

func _on_modal_started(_lines: Array[Dictionary]) -> void:
	_modal_active = true
	_refresh_roll_catcher()

func _on_modal_completed() -> void:
	_modal_active = false
	_refresh_roll_catcher()

func _on_property_decision_requested(
	_player_id: int, tile_id: int, is_upgrade: bool, cost: int
) -> void:
	var config: TileConfig = tile_configs.get(tile_id) as TileConfig
	var tile_name: String = config.tile_name if config != null else ("地块 #" + str(tile_id))
	property_title.text = tile_name + ("\n是否升级房屋？" if is_upgrade else "\n是否购买？")
	property_cost.text = "费用：¥" + str(cost)
	property_panel.visible = true
	_refresh_roll_catcher()

func _answer_property(accepted: bool) -> void:
	property_panel.visible = false
	_refresh_roll_catcher()
	EventBus.property_decision_made.emit(accepted)

func _on_match_ended(winner_id: int, winner_name: String) -> void:
	_roll_requested = true
	result_label.text = "对局结束！\n获胜者：" + winner_name + "（P" + str(winner_id) + "）"
	match_end_panel.visible = true
	_refresh_roll_catcher()

func _on_restart_pressed() -> void:
	get_tree().reload_current_scene()

# -----------------------------------------------------------------------------
# 倍速切换：默认 1×，点击右上角按钮在 1× / 2× 之间来回切换。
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
# Phase 3 事件响应
# -----------------------------------------------------------------------------

func _on_hand_cards_updated(player_id: int, card_ids: Array[String]) -> void:
	if player_id != 1:
		return
	_rebuild_hand_buttons(card_ids)

## 用道具卡卡面替换文字按钮；pivot 设在底边中心，附 0.14s 悬停上浮与微倾。
func _rebuild_hand_buttons(card_ids: Array[String]) -> void:
	_hand_cards = card_ids.duplicate()
	for child: Node in _hand_box.get_children():
		_hand_box.remove_child(child)
		child.queue_free()
	for i: int in range(card_ids.size()):
		var card_id: String = card_ids[i]
		var button: TextureButton = TextureButton.new()
		button.name = "CardButton_" + card_id
		var texture: Texture2D = _texture_for_card(card_id)
		button.texture_normal = texture
		button.texture_hover = texture
		button.texture_pressed = texture
		button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		button.custom_minimum_size = Vector2(120.0, 160.0)
		button.position = Vector2(float(i) * 130.0, 0.0)
		button.set_meta("base_x", button.position.x)
		button.pivot_offset = Vector2(60.0, 160.0)
		button.disabled = not _hand_enabled
		button.pressed.connect(_on_card_button_pressed.bind(card_id))
		button.mouse_entered.connect(func() -> void: _animate_card(button, true))
		button.mouse_exited.connect(func() -> void: _animate_card(button, false))
		if button.texture_normal == null:
			var name_label: Label = Label.new()
			var config: CardConfig = CardSystem.get_card_config(card_id)
			name_label.text = config.card_name if config != null else card_id
			name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			name_label.add_theme_font_size_override("font_size", 15)
			name_label.add_theme_color_override("font_color", COLOR_GOLD)
			name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			button.add_child(name_label)
		_hand_box.add_child(button)

func _texture_for_card(card_id: String) -> Texture2D:
	match card_id:
		"remote_dice":
			return TEX_CARD_REMOTE
		"roadblock":
			return TEX_CARD_ROADBLOCK
		"rent_shield":
			return TEX_CARD_SHIELD
		_:
			return null

func _animate_card(card: Control, hover: bool) -> void:
	var target: Vector2 = Vector2(float(card.get_meta("base_x", 0.0)), -16.0 if hover else 0.0)
	var target_scale: Vector2 = Vector2(1.08, 1.08) if hover else Vector2.ONE
	var target_tint: Color = Color(1.12, 1.08, 1.0, 1.0) if hover else Color.WHITE
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property(card, "position", target, 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, "scale", target_scale, 0.14) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(card, "self_modulate", target_tint, 0.14)

func _on_pre_roll_phase_changed(active: bool) -> void:
	_hand_enabled = active and _is_human_turn
	_pre_roll_active = active and _is_human_turn
	if active:
		_roll_requested = false
	_dice_panel.visible = false
	for child: Node in _hand_box.get_children():
		if child is TextureButton:
			(child as TextureButton).disabled = not _hand_enabled
	_refresh_roll_catcher()

func _on_card_button_pressed(card_id: String) -> void:
	if not _hand_enabled:
		return
	var config: CardConfig = CardSystem.get_card_config(card_id)
	if config == null:
		return
	match config.needs_param:
		"dice_1_6":
			_dice_panel.visible = true
			_refresh_roll_catcher()
		"tile_id":
			_hand_hint.text = "请点击棋盘上任意格子放置路障（右键取消）"
			EventBus.roadblock_select_mode_changed.emit(true)
		"none":
			EventBus.card_use_requested.emit(card_id, -1)
		"challenge":
			_hand_hint.text = "【" + config.card_name + "】仅在掷骰博弈的抉择窗口生效"

func _on_dice_value_pressed(value: int) -> void:
	_dice_panel.visible = false
	_refresh_roll_catcher()
	EventBus.card_use_requested.emit("remote_dice", value)

func _on_roadblock_target_picked(tile_id: int) -> void:
	_hand_hint.text = "道具卡（仅掷骰前可用）："
	EventBus.card_use_requested.emit("roadblock", tile_id)

func _on_select_mode_changed(active: bool) -> void:
	_select_mode = active
	if not active:
		_hand_hint.text = "道具卡（仅掷骰前可用）："
		_dice_panel.visible = false
	_refresh_roll_catcher()

var _has_shield: bool = false
var _skip_turns: int = 0

func _on_player_status_updated(player_id: int, skip_turns: int, has_shield: bool) -> void:
	if player_id != 1:
		return
	_has_shield = has_shield
	_skip_turns = skip_turns
	_refresh_status_badges()

func _on_player_jail_status_updated(player_id: int, is_in_jail: bool, required_value: int) -> void:
	if player_id != 1:
		return
	_is_jailed = is_in_jail
	_jail_remaining = required_value
	_refresh_status_badges()

## 出狱判定开始：左侧判定骰显示所需点数，人类等待点击掷骰，AI 等待状态机自动结算。
func _on_jail_roll_started(_player_id: int, required_value: int, is_ai: bool) -> void:
	if _jail_panel == null:
		return
	_set_atlas_face(_jail_required_atlas, required_value)
	_set_atlas_face(_jail_rolled_atlas, 1)
	_jail_required_label.text = "出狱门槛：" + str(clampi(required_value, 1, 6))
	_jail_result_label.text = "对手掷骰中……" if is_ai else "点击任意空白处掷出狱骰"
	_jail_roll_active = not is_ai
	_jail_roll_pending = false
	_jail_panel.visible = true
	_refresh_roll_catcher()

## 判定结果：角色骰滚动后定格，与判定骰同屏比较。
func _on_jail_roll_resolved(_player_id: int, required_value: int, rolled_value: int, success: bool) -> void:
	if _jail_panel == null:
		return
	_set_atlas_face(_jail_required_atlas, required_value)
	_jail_required_label.text = "出狱门槛：" + str(clampi(required_value, 1, 6))
	_jail_result_label.text = (
		"掷出 " + str(rolled_value) + " ≥ " + str(required_value) + "，成功出狱！"
		if success else
		"掷出 " + str(rolled_value) + " < " + str(required_value) + "，继续服刑（门槛 -1）"
	)
	_jail_roll_active = false
	_jail_roll_pending = false
	_refresh_roll_catcher()
	_play_jail_dice(rolled_value)
	if _jail_hide_tween != null and _jail_hide_tween.is_running():
		_jail_hide_tween.kill()
	_jail_hide_tween = create_tween()
	_jail_hide_tween.tween_interval(1.8)
	_jail_hide_tween.tween_callback(func() -> void: _jail_panel.visible = false)

func _play_jail_dice(value: int) -> void:
	if _jail_tween != null and _jail_tween.is_running():
		_jail_tween.kill()
	_jail_tween = create_tween()
	for _i: int in range(10):
		_jail_tween.tween_callback(func() -> void: _set_atlas_face(_jail_rolled_atlas, randi_range(1, 6)))
		_jail_tween.tween_interval(0.05)
	_jail_tween.tween_callback(func() -> void: _set_atlas_face(_jail_rolled_atlas, value))

func _refresh_status_badges() -> void:
	var badges: Array[String] = []
	if _has_shield:
		badges.append("[护盾生效中]")
	if _skip_turns > 0:
		badges.append("[休养跳过: " + str(_skip_turns) + "]")
	if _is_jailed:
		badges.append("[服刑中 · 出狱需 ≥" + str(_jail_remaining) + "]")
	var text: String = ""
	for badge: String in badges:
		text += badge + "  "
	_status_label.text = text
	# icon_status_badges 四帧：0 筹码金币 / 1 豁免蓝盾 / 2 急救红十字 / 3 支配之心
	var region: Rect2 = Rect2(0, 0, 32, 32)
	if _has_shield:
		region = Rect2(32, 0, 32, 32)
	elif _skip_turns > 0:
		region = Rect2(64, 0, 32, 32)
	if _badge_atlas != null:
		_badge_atlas.region = region

func _on_chance_event_triggered(_player_id: int, title: String, description: String) -> void:
	_chance_title.text = "命运 · " + title
	_chance_desc.text = description
	_chance_panel.visible = true
	_chance_panel.modulate.a = 1.0
	if _chance_tween != null and _chance_tween.is_running():
		_chance_tween.kill()
	_chance_tween = create_tween()
	_chance_tween.tween_interval(1.2)
	_chance_tween.tween_property(_chance_panel, "modulate:a", 0.0, 0.3)
	_chance_tween.tween_callback(func() -> void: _chance_panel.visible = false)

# -----------------------------------------------------------------------------
# DirA：重注骰子滚动演出（0.05s 切帧 11 次 + ±8px 弹跳 + 定格回弹）
# -----------------------------------------------------------------------------

func _set_dice_face(index: int) -> void:
	if _dice_atlas == null:
		return
	_dice_atlas.region = Rect2(float(clampi(index, 0, 5) * 64), 0.0, 64.0, 64.0)
	var face: TextureRect = $Root/DiceFace
	face.texture = null
	face.texture = _dice_atlas

func _play_dice_shuffle(value: int) -> void:
	if _dice_tween != null and _dice_tween.is_running():
		_dice_tween.kill()
	var face: TextureRect = $Root/DiceFace
	face.scale = Vector2.ONE
	_dice_tween = create_tween()
	for _i: int in range(11):
		_dice_tween.tween_callback(func() -> void:
			_set_dice_face(randi_range(0, 5))
			face.position = _dice_base_pos + Vector2(0.0, float(randi_range(-8, 8)))
		)
		_dice_tween.tween_interval(0.05)
	_dice_tween.tween_callback(func() -> void:
		_set_dice_face(value - 1)
		face.position = _dice_base_pos
		face.scale = Vector2(1.25, 1.25)
	)
	_dice_tween.tween_property(face, "scale", Vector2.ONE, 0.18) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
