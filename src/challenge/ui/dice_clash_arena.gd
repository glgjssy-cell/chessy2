class_name DiceClashArena
extends Control
## 掷骰博弈子游戏：双方各掷 1 颗标准 1~6 骰，点数高者胜。
## 本轮临时规则：败方上贡 ¥500 并入狱；掷骰前仅人类玩家可主动认输上贡 ¥300。
## 只在浮层内实例化；不触碰主棋盘节点，不调用 change_scene_to_*。

const DICE_SHEET: Texture2D = preload("res://assets/sprites/ui/icon_dice_faces.png")
const PANEL_TEX: Texture2D = preload("res://assets/sprites/ui/ui_panel_parchment_9p.png")
const STANDARD_DIE_SIDES: int = 6
const LOSS_TRANSFER: int = 500
const SURRENDER_TRIBUTE: int = 300
const SURRENDER_WINDOW: float = 3.0

signal arena_finished(result: ChallengeResult)

var ctx: ChallengeContext
var rng := RandomNumberGenerator.new()
var atk_faces: Array[DieFaceData] = []
var def_faces: Array[DieFaceData] = []
var _fallback_die: CustomDieResource
var _human: ParticipantController
var _ai: ParticipantController
var _dice_atlases: Array[AtlasTexture] = []
var _tactical_tween: Tween
var _choice_callbacks: Array[Callable] = []
var _active_tactical_id: int = -1
var _surrender_requested: bool = false

@onready var _table: PanelContainer = $Root/ContractTablePanel
@onready var _header: Label = $Root/ContractTablePanel/ContentVBox/HeaderStakesBar
@onready var _attacker_name: Label = $Root/ContractTablePanel/ContentVBox/PortraitsStage/AttackerPortrait/AttackerName
@onready var _defender_name: Label = $Root/ContractTablePanel/ContentVBox/PortraitsStage/DefenderPortrait/DefenderName
@onready var _die_a0: TextureRect = $Root/ContractTablePanel/ContentVBox/DiceTrayZone/AttackerDiceBox/DieA0
@onready var _die_a1: TextureRect = $Root/ContractTablePanel/ContentVBox/DiceTrayZone/AttackerDiceBox/DieA1
@onready var _die_d0: TextureRect = $Root/ContractTablePanel/ContentVBox/DiceTrayZone/DefenderDiceBox/DieD0
@onready var _die_d1: TextureRect = $Root/ContractTablePanel/ContentVBox/DiceTrayZone/DefenderDiceBox/DieD1
@onready var _atk_total: Label = $Root/ContractTablePanel/ContentVBox/DiceTrayZone/AttackerDiceBox/AttackerTotal
@onready var _def_total: Label = $Root/ContractTablePanel/ContentVBox/DiceTrayZone/DefenderDiceBox/DefenderTotal
@onready var _timer_bar: ProgressBar = $Root/ContractTablePanel/ContentVBox/TacticalWindowBar/TimerBar
@onready var _tactical_prompt: Label = $Root/ContractTablePanel/ContentVBox/TacticalWindowBar/TacticalPrompt
@onready var _choice_box: HBoxContainer = $Root/ContractTablePanel/ContentVBox/TacticalWindowBar/ChoiceButtons
@onready var _outcome: Label = $Root/ContractTablePanel/ContentVBox/OutcomeBanner
@onready var _surrender_hint: Label = $Root/ContractTablePanel/ContentVBox/SurrenderRow/SurrenderHint
@onready var _surrender_button: Button = $Root/ContractTablePanel/ContentVBox/SurrenderRow/SurrenderButton

func _ready() -> void:
	rng.randomize()
	theme = load("res://assets/fonts/cjk_theme.tres") as Theme
	_fallback_die = _build_fallback_die()
	var panel_style := StyleBoxTexture.new()
	panel_style.texture = PANEL_TEX
	panel_style.texture_margin_left = 16.0
	panel_style.texture_margin_top = 16.0
	panel_style.texture_margin_right = 16.0
	panel_style.texture_margin_bottom = 16.0
	panel_style.content_margin_left = 24.0
	panel_style.content_margin_top = 16.0
	panel_style.content_margin_right = 24.0
	panel_style.content_margin_bottom = 16.0
	_table.add_theme_stylebox_override("panel", panel_style)
	# 本轮每人只掷 1 颗骰：第二颗骰位常驻隐藏，后续修正需恢复时直接改回 visible。
	_die_a1.visible = false
	_die_d1.visible = false
	for rect: TextureRect in [_die_a0, _die_a1, _die_d0, _die_d1]:
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		var atlas := AtlasTexture.new()
		atlas.atlas = DICE_SHEET
		atlas.region = Rect2(0.0, 0.0, 64.0, 64.0)
		atlas.filter_clip = true
		rect.texture = atlas
		_dice_atlases.append(atlas)
	EventBus.challenge_tactical_requested.connect(_on_tactical_requested)

func _exit_tree() -> void:
	if EventBus.challenge_tactical_requested.is_connected(_on_tactical_requested):
		EventBus.challenge_tactical_requested.disconnect(_on_tactical_requested)

func run_minigame(
	p_ctx: ChallengeContext,
	p_human: ParticipantController,
	p_ai: ParticipantController
) -> ChallengeResult:
	ctx = p_ctx
	_human = p_human
	_ai = p_ai
	_setup_stage_ui()

	# PHASE_SURRENDER：掷骰前唯一的人类认输窗口（3 秒，超时自动开打）。
	if await _run_surrender_window():
		if ctx == null:
			return ChallengeResult.new()
		var human: PlayerState = ctx.attacker if not ctx.attacker.is_ai else ctx.defender
		var rival: PlayerState = ctx.defender if human == ctx.attacker else ctx.attacker
		var surrender_result: ChallengeResult = _build_surrender_result(rival, human)
		await _play_outcome_feedback(surrender_result)
		arena_finished.emit(surrender_result)
		return surrender_result

	# PHASE_INTRO（0.5s）
	await get_tree().create_timer(0.5).timeout
	if ctx == null:
		return ChallengeResult.new()

	# PHASE_INITIAL_ROLL：本轮双方各掷 1 颗标准 1~6 骰（专属骰词条留待后续修正）。
	atk_faces = [_roll_standard_face()]
	def_faces = [_roll_standard_face()]
	EventBus.challenge_phase_changed.emit(&"PHASE_INITIAL_ROLL", {
		"atk": _face_values(atk_faces), "def": _face_values(def_faces)
	})
	await _play_dice_roll_anim()

	# PHASE_TACTICAL_WINDOW（3s 限时；认输已前移到掷骰前，这里只做出千决策）
	await _run_tactical_window()

	# PHASE_RESOLVE + PHASE_OUTRO
	var result: ChallengeResult = _evaluate_final_dice()
	await _play_outcome_feedback(result)
	arena_finished.emit(result)
	return result

# -----------------------------------------------------------------------------
# 阶段实现
# -----------------------------------------------------------------------------

func _setup_stage_ui() -> void:
	_attacker_name.text = "挑战者 · " + ctx.attacker.display_name
	_defender_name.text = "防守方 · " + ctx.defender.display_name
	var property_note: String = "（对方地产 · 底注上浮）" if ctx.is_defender_property else ""
	_header.text = "标准六面骰 · 败方上贡 ¥" + str(LOSS_TRANSFER) + " 并入狱　" + property_note
	_outcome.text = ""
	_tactical_prompt.text = ""
	_surrender_hint.text = ""
	_surrender_button.visible = false
	_timer_bar.value = 100.0
	_clear_choice_buttons()

## 掷骰前认输窗口：仅人类玩家可点，AI 不认输；超时自动进入掷骰。
func _run_surrender_window() -> bool:
	_surrender_requested = false
	_surrender_hint.text = "掷骰前认输窗口（" + str(int(SURRENDER_WINDOW)) + " 秒）："
	_surrender_button.visible = true
	_timer_bar.value = 100.0
	var callback := Callable(self, "_on_surrender_pressed")
	if not _surrender_button.pressed.is_connected(callback):
		_surrender_button.pressed.connect(callback)
	var bar_tween: Tween = create_tween()
	bar_tween.tween_property(_timer_bar, "value", 0.0, SURRENDER_WINDOW)
	var timer := get_tree().create_timer(SURRENDER_WINDOW)
	var state: Dictionary = {"expired": false}
	var on_timeout := func() -> void: state["expired"] = true
	timer.timeout.connect(on_timeout)
	while not _surrender_requested and not bool(state["expired"]):
		await get_tree().process_frame
	if bar_tween.is_running():
		bar_tween.kill()
	if timer.timeout.is_connected(on_timeout):
		timer.timeout.disconnect(on_timeout)
	if _surrender_button.pressed.is_connected(callback):
		_surrender_button.pressed.disconnect(callback)
	_surrender_button.visible = false
	_surrender_hint.text = ""
	return _surrender_requested

func _on_surrender_pressed() -> void:
	_surrender_requested = true

func _play_dice_roll_anim() -> void:
	var tw := create_tween()
	for _i: int in range(6):
		tw.tween_callback(_roll_dice_visual_only)
		tw.tween_interval(0.12)
	tw.tween_callback(_render_dice)
	await tw.finished
	await get_tree().create_timer(0.35).timeout

func _roll_dice_visual_only() -> void:
	for i: int in [0, 2]:
		_set_die_atlas(_dice_atlases[i], randi_range(1, STANDARD_DIE_SIDES), &"none")

func _run_tactical_window() -> PlayerState:
	EventBus.challenge_phase_changed.emit(&"PHASE_TACTICAL_WINDOW", {
		"atk_total": _current_total(ctx.attacker),
		"def_total": _current_total(ctx.defender),
	})
	ctx.set_meta("atk_total", _current_total(ctx.attacker))
	ctx.set_meta("def_total", _current_total(ctx.defender))

	var attacker_leading: bool = _current_total(ctx.attacker) >= _current_total(ctx.defender)
	var leader: PlayerState = ctx.attacker if attacker_leading else ctx.defender
	var follower: PlayerState = ctx.defender if attacker_leading else ctx.attacker

	var leader_action: StringName = await _ask_action(leader, true, false)
	var pressed: bool = false
	if leader_action == CheatActionData.ACTION_PRESS:
		pressed = true
		ctx.stake_multiplier *= 2.0
		_header.text = "标准六面骰 · 败方上贡 ¥" + str(LOSS_TRANSFER) + " 并入狱　【翻倍施压】"
		if leader.is_ai:
			EventBus.portrait_state_requested.emit("smug")
		else:
			EventBus.pawn_emotion_requested.emit(leader.player_id, "happy")
		await get_tree().create_timer(0.25).timeout

	var follower_action: StringName = await _ask_action(follower, false, pressed)
	match follower_action:
		CheatActionData.ACTION_REROLL:
			_apply_reroll(follower)
		CheatActionData.ACTION_TAROT:
			_apply_tarot(follower)
	return null

func _ask_action(actor: PlayerState, is_leader: bool, pressed: bool) -> StringName:
	var options: Array[String] = _build_options(actor, is_leader, pressed)
	var controller: ParticipantController = _ai if actor.is_ai else _human
	if controller == null:
		return CheatActionData.ACTION_NONE
	var chosen: StringName = await controller.ask_tactical_action(
		ctx, actor, is_leader, pressed, options
	)
	var ids: Array[StringName] = []
	for entry: String in options:
		ids.append(ParticipantController.action_id_of(entry))
	return chosen if ids.has(chosen) else CheatActionData.ACTION_NONE

func _build_options(actor: PlayerState, is_leader: bool, _pressed: bool) -> Array[String]:
	var options: Array[String] = []
	if is_leader:
		options.append(CheatActionData.make(
			CheatActionData.ACTION_PRESS, "翻倍施压 ×2.0", "把底注倍率推到 2.0x"
		).to_signal_entry())
	else:
		var reroll_cost: int = int(float(ctx.base_stake) * 0.4)
		if actor.cash >= reroll_cost:
			options.append(CheatActionData.make(
				CheatActionData.ACTION_REROLL,
				"黑金重投 -¥" + str(reroll_cost),
				"注入底池并重掷自己最小的骰子",
				reroll_cost
			).to_signal_entry())
		var tarot_id: String = CheatActionData.find_tarot_in_hand(actor)
		if not tarot_id.is_empty():
			var config: CardConfig = CardSystem.get_card_config(tarot_id)
			options.append(CheatActionData.make(
				CheatActionData.ACTION_TAROT,
				"塔罗出千 · " + (config.card_name if config != null else tarot_id),
				"消耗一张暗黑塔罗改骰",
				0,
				tarot_id
			).to_signal_entry())
	options.append(CheatActionData.make(
		CheatActionData.ACTION_NONE, "直接结算", "按当前点数定胜负"
	).to_signal_entry())
	return options

func _apply_reroll(actor: PlayerState) -> void:
	var cost: int = int(float(ctx.base_stake) * 0.4)
	if actor.cash < cost:
		return
	var old_cash: int = actor.cash
	actor.cash -= cost
	EventBus.money_changed.emit(actor.player_id, old_cash, actor.cash, "黑金买通重投")
	var faces: Array[DieFaceData] = atk_faces if actor == ctx.attacker else def_faces
	var min_index: int = 0
	for i: int in range(faces.size()):
		if faces[i].base_value < faces[min_index].base_value:
			min_index = i
	faces[min_index] = _roll_standard_face()
	_render_dice()

func _apply_tarot(actor: PlayerState) -> void:
	var card_id: String = CheatActionData.find_tarot_in_hand(actor)
	if card_id.is_empty():
		return
	CardSystem.use_card(actor, card_id, -1, {})
	match card_id:
		CheatActionData.TAROT_WHEEL:
			var own: Array[DieFaceData] = atk_faces if actor == ctx.attacker else def_faces
			var rival: Array[DieFaceData] = def_faces if actor == ctx.attacker else atk_faces
			var own_low: int = 0
			var rival_high: int = 0
			for i: int in range(own.size()):
				if own[i].base_value < own[own_low].base_value:
					own_low = i
			for i: int in range(rival.size()):
				if rival[i].base_value > rival[rival_high].base_value:
					rival_high = i
			var tmp: DieFaceData = own[own_low]
			own[own_low] = rival[rival_high]
			rival[rival_high] = tmp
		CheatActionData.TAROT_DEVIL:
			var key: StringName = &"atk_bonus" if actor == ctx.attacker else &"def_bonus"
			ctx.set_meta(key, int(ctx.get_meta(key, 0)) + 4)
			ctx.set_meta(&"devil_pact_user", actor)
		CheatActionData.TAROT_HANGED:
			ctx.set_meta(&"invert_low_wins", true)
	_render_dice()

func _evaluate_final_dice() -> ChallengeResult:
	var res := ChallengeResult.new()
	var atk_sum: int = _sum_faces(atk_faces) + int(ctx.get_meta(&"atk_bonus", 0))
	var def_sum: int = _sum_faces(def_faces) + int(ctx.get_meta(&"def_bonus", 0))
	res.attacker_total = atk_sum
	res.defender_total = def_sum
	var invert_rule: bool = bool(ctx.get_meta(&"invert_low_wins", false))

	if atk_sum == def_sum:
		var devil_user: Object = null
		if ctx.has_meta(&"devil_pact_user"):
			devil_user = ctx.get_meta(&"devil_pact_user")
		if devil_user == ctx.attacker:
			return _build_breach_result(ctx.defender, ctx.attacker, true, false)
		if devil_user == ctx.defender:
			return _build_breach_result(ctx.attacker, ctx.defender, false, true)
		res.tier = ChallengeResult.OutcomeTier.DRAW
		return res

	var atk_wins: bool = (atk_sum < def_sum) if invert_rule else (atk_sum > def_sum)
	res.winner = ctx.attacker if atk_wins else ctx.defender
	res.loser = ctx.defender if atk_wins else ctx.attacker

	var diff: int = absi(atk_sum - def_sum)
	res.tier = (
		ChallengeResult.OutcomeTier.DOMINATION_WIN if diff >= 4
		else ChallengeResult.OutcomeTier.NORMAL_WIN
	)
	# 本轮规则：无论点数差多少，败方固定上贡 ¥500 并被送入监狱。
	res.cash_transfer = mini(LOSS_TRANSFER, maxi(res.loser.cash, 0))
	if res.loser == ctx.attacker:
		res.send_attacker_to_jail = true
	else:
		res.send_defender_to_jail = true
	return res

func _play_outcome_feedback(result: ChallengeResult) -> void:
	EventBus.challenge_phase_changed.emit(&"PHASE_RESOLVE", {
		"tier": int(result.tier), "transfer": result.cash_transfer
	})
	match result.tier:
		ChallengeResult.OutcomeTier.CONTRACT_BREACH:
			_outcome.text = "契约违约！违约方直接入狱"
		ChallengeResult.OutcomeTier.FORFEIT:
			_outcome.text = "主动认输 · " + result.loser.display_name + " 上贡 ¥" + str(result.cash_transfer) + "，战斗取消"
		ChallengeResult.OutcomeTier.DRAW:
			_outcome.text = "平局 · 无人入狱"
		ChallengeResult.OutcomeTier.DOMINATION_WIN:
			_outcome.text = "碾压获胜！" + result.winner.display_name + " 夺走 ¥" + str(result.cash_transfer) + "，" + result.loser.display_name + " 入狱"
		_:
			_outcome.text = result.winner.display_name + " 获胜 · 夺走 ¥" + str(result.cash_transfer) + "，" + result.loser.display_name + " 入狱"
	await get_tree().create_timer(0.8).timeout

# -----------------------------------------------------------------------------
# 战术信号 UI（真人按钮 + 3 秒保底倒计时）
# -----------------------------------------------------------------------------

func _on_tactical_requested(
	request_id: int, _side: String, options: Array[String], timeout_sec: float
) -> void:
	_active_tactical_id = request_id
	_clear_choice_buttons()
	_tactical_prompt.text = "抉择窗口（" + str(timeout_sec) + " 秒）："
	_timer_bar.value = 100.0
	for entry: String in options:
		var parts: PackedStringArray = entry.split("|", true, 1)
		var action: String = parts[0]
		var label: String = parts[1] if parts.size() > 1 else action
		var button := Button.new()
		button.text = label
		button.custom_minimum_size = Vector2(190.0, 44.0)
		var callback := Callable(self, "_on_choice_pressed").bind(action)
		button.pressed.connect(callback)
		_choice_callbacks.append(callback)
		_choice_box.add_child(button)

	if _tactical_tween != null and _tactical_tween.is_running():
		_tactical_tween.kill()
	_tactical_tween = create_tween()
	_tactical_tween.tween_property(_timer_bar, "value", 0.0, timeout_sec)
	_tactical_tween.tween_callback(_on_choice_pressed.bind(""))

func _on_choice_pressed(action: String) -> void:
	if _active_tactical_id < 0:
		return
	var request_id: int = _active_tactical_id
	_active_tactical_id = -1
	if _tactical_tween != null and _tactical_tween.is_running():
		_tactical_tween.kill()
	_clear_choice_buttons()
	_tactical_prompt.text = ""
	EventBus.challenge_tactical_resolved.emit(request_id, action)

func _clear_choice_buttons() -> void:
	for child: Node in _choice_box.get_children():
		_choice_box.remove_child(child)
		child.queue_free()
	_choice_callbacks.clear()

# -----------------------------------------------------------------------------
# 工具
# -----------------------------------------------------------------------------

## 专属骰相关工具保留，供后续规则修正时恢复；本轮战斗统一使用标准 1~6 骰。
func _die_for(player: PlayerState) -> CustomDieResource:
	if player != null and player.challenge_die != null and player.challenge_die.faces.size() > 0:
		return player.challenge_die
	return _fallback_die

func _roll_standard_face() -> DieFaceData:
	var face := DieFaceData.new()
	face.base_value = rng.randi_range(1, STANDARD_DIE_SIDES)
	face.display_label = str(face.base_value)
	return face

func _build_fallback_die() -> CustomDieResource:
	var die := CustomDieResource.new()
	die.die_name = "标准六面骰"
	for value: int in range(1, 7):
		var face := DieFaceData.new()
		face.base_value = value
		face.display_label = str(value)
		die.faces.append(face)
	return die

func _is_double_skull(faces: Array[DieFaceData]) -> bool:
	return (
		faces.size() >= 2
		and faces[0].special_tag == DieFaceData.SpecialTag.SKULL_BACKFIRE
		and faces[1].special_tag == DieFaceData.SpecialTag.SKULL_BACKFIRE
	)

func _sum_faces(faces: Array[DieFaceData]) -> int:
	var total: int = 0
	for face: DieFaceData in faces:
		total += face.base_value
	return total

func _face_values(faces: Array[DieFaceData]) -> Array[int]:
	var values: Array[int] = []
	for face: DieFaceData in faces:
		values.append(face.base_value)
	return values

func _current_total(player: PlayerState) -> int:
	var faces: Array[DieFaceData] = atk_faces if player == ctx.attacker else def_faces
	var key: StringName = &"atk_bonus" if player == ctx.attacker else &"def_bonus"
	return _sum_faces(faces) + int(ctx.get_meta(key, 0))

func _set_die_atlas(atlas: AtlasTexture, value: int, tag: StringName) -> void:
	atlas.region = Rect2(float(clampi(value - 1, 0, 5) * 64), 0.0, 64.0, 64.0)
	var tint: Color = Color.WHITE
	match tag:
		&"CROWN_TAX":
			tint = Color(1.0, 0.86, 0.42)
		&"CRITICAL_BONUS":
			tint = Color(0.55, 0.9, 1.0)
		&"SKULL_BACKFIRE":
			tint = Color(1.0, 0.42, 0.45)
	atlas.set_meta("tint", tint)

func _render_dice() -> void:
	var entries: Array[Array] = [
		[atk_faces[0], _die_a0, _dice_atlases[0]],
		[def_faces[0], _die_d0, _dice_atlases[2]],
	]
	for entry: Array in entries:
		var face: DieFaceData = entry[0]
		var rect: TextureRect = entry[1]
		var atlas: AtlasTexture = entry[2]
		_set_die_atlas(atlas, face.base_value, StringName(DieFaceData.SpecialTag.keys()[face.special_tag]))
		rect.texture = null
		rect.texture = atlas
		rect.self_modulate = atlas.get_meta("tint", Color.WHITE)
	_atk_total.text = "合计 " + str(_sum_faces(atk_faces))
	_def_total.text = "合计 " + str(_sum_faces(def_faces))

func _build_breach_result(
	winner: PlayerState, culprit: PlayerState, attacker_culprit: bool, defender_culprit: bool
) -> ChallengeResult:
	var res := ChallengeResult.new()
	res.tier = ChallengeResult.OutcomeTier.CONTRACT_BREACH
	res.winner = winner
	res.loser = culprit
	res.attacker_total = _sum_faces(atk_faces)
	res.defender_total = _sum_faces(def_faces)
	res.send_attacker_to_jail = attacker_culprit
	res.send_defender_to_jail = defender_culprit
	return res

## 掷骰前主动认输：上贡固定 ¥300，不掷骰、不入狱。
func _build_surrender_result(winner: PlayerState, loser: PlayerState) -> ChallengeResult:
	var res := ChallengeResult.new()
	res.tier = ChallengeResult.OutcomeTier.FORFEIT
	res.winner = winner
	res.loser = loser
	res.cash_transfer = mini(SURRENDER_TRIBUTE, maxi(loser.cash, 0))
	res.attacker_total = 0
	res.defender_total = 0
	return res
