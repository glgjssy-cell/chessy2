class_name DiceClashArena
extends Control
## 扩展掷骰博弈子游戏：5 阶段单向状态机，全程 8~12 秒，仅 1 次高张力抉择窗口。
## 只在浮层内实例化；不触碰主棋盘节点，不调用 change_scene_to_*。

const DICE_SHEET: Texture2D = preload("res://assets/sprites/ui/icon_dice_faces.png")
const PANEL_TEX: Texture2D = preload("res://assets/sprites/ui/ui_panel_parchment_9p.png")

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

	# PHASE_INTRO（0.5s）
	await get_tree().create_timer(0.5).timeout
	if ctx == null:
		return ChallengeResult.new()

	# PHASE_INITIAL_ROLL（1.2s）：双方各掷 2 颗专属骰。
	var atk_die: CustomDieResource = _die_for(ctx.attacker)
	var def_die: CustomDieResource = _die_for(ctx.defender)
	atk_faces = [atk_die.roll_face(rng), atk_die.roll_face(rng)]
	def_faces = [def_die.roll_face(rng), def_die.roll_face(rng)]
	EventBus.challenge_phase_changed.emit(&"PHASE_INITIAL_ROLL", {
		"atk": _face_values(atk_faces), "def": _face_values(def_faces)
	})
	await _play_dice_roll_anim()

	# 双骷髅立即违约判定。
	if _is_double_skull(atk_faces):
		return _build_breach_result(ctx.defender, ctx.attacker, true, false)
	if _is_double_skull(def_faces):
		return _build_breach_result(ctx.attacker, ctx.defender, false, true)

	# PHASE_TACTICAL_WINDOW（3s 限时，全场唯一交互窗口）
	var forfeit_loser: PlayerState = await _run_tactical_window()
	if forfeit_loser != null:
		var forfeit_winner: PlayerState = (
			ctx.defender if forfeit_loser == ctx.attacker else ctx.attacker
		)
		return _build_forfeit_result(forfeit_winner, forfeit_loser)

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
	_header.text = "赌桌底注 ¥" + str(ctx.base_stake) + "　倍率 ×" + str(ctx.stake_multiplier) + "　" + property_note
	_outcome.text = ""
	_tactical_prompt.text = ""
	_timer_bar.value = 100.0
	_clear_choice_buttons()

func _play_dice_roll_anim() -> void:
	var tw := create_tween()
	for _i: int in range(6):
		tw.tween_callback(_roll_dice_visual_only)
		tw.tween_interval(0.12)
	tw.tween_callback(_render_dice)
	await tw.finished
	await get_tree().create_timer(0.35).timeout

func _roll_dice_visual_only() -> void:
	for i: int in range(4):
		_set_die_atlas(_dice_atlases[i], randi_range(1, 6), &"none")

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
		_header.text = "赌桌底注 ¥" + str(ctx.base_stake) + "　倍率 ×" + str(ctx.stake_multiplier) + "　【翻倍施压】"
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
		CheatActionData.ACTION_FORFEIT:
			return follower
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

func _build_options(actor: PlayerState, is_leader: bool, pressed: bool) -> Array[String]:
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
		if pressed:
			options.append(CheatActionData.make(
				CheatActionData.ACTION_FORFEIT,
				"认怂弃权 · 赔 50%",
				"只赔基础底注一半，止损离场"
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
	faces[min_index] = _die_for(actor).roll_face(rng)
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
		var devil_user: Object = ctx.get_meta(&"devil_pact_user", null)
		if devil_user == ctx.attacker:
			return _build_breach_result(ctx.defender, ctx.attacker, true, false)
		if devil_user == ctx.defender:
			return _build_breach_result(ctx.attacker, ctx.defender, false, true)
		res.tier = ChallengeResult.OutcomeTier.DRAW
		return res

	var atk_wins: bool = (atk_sum < def_sum) if invert_rule else (atk_sum > def_sum)
	res.winner = ctx.attacker if atk_wins else ctx.defender
	res.loser = ctx.defender if atk_wins else ctx.attacker

	if ctx.get_meta(&"devil_pact_user", null) == res.loser:
		if res.loser == ctx.attacker:
			res.send_attacker_to_jail = true
		else:
			res.send_defender_to_jail = true

	var diff: int = absi(atk_sum - def_sum)
	var mult: float = ctx.stake_multiplier
	var winner_faces: Array[DieFaceData] = atk_faces if atk_wins else def_faces
	for face: DieFaceData in winner_faces:
		if face.special_tag == DieFaceData.SpecialTag.CRITICAL_BONUS:
			mult += 1.0

	if diff >= 4:
		res.tier = ChallengeResult.OutcomeTier.DOMINATION_WIN
		mult += 1.0
		if res.loser.hand_cards.size() > 0:
			res.stolen_card_id = res.loser.hand_cards[
				rng.randi_range(0, res.loser.hand_cards.size() - 1)
			]
	else:
		res.tier = ChallengeResult.OutcomeTier.NORMAL_WIN

	var payout: int = int(round(float(ctx.base_stake) * mult))
	for face: DieFaceData in winner_faces:
		if face.special_tag == DieFaceData.SpecialTag.CROWN_TAX:
			payout += mini(int(float(res.loser.cash) * 0.08), ctx.base_stake)
	res.cash_transfer = maxi(0, mini(payout, maxi(res.loser.cash, 0)))
	return res

func _play_outcome_feedback(result: ChallengeResult) -> void:
	EventBus.challenge_phase_changed.emit(&"PHASE_RESOLVE", {
		"tier": int(result.tier), "transfer": result.cash_transfer
	})
	match result.tier:
		ChallengeResult.OutcomeTier.CONTRACT_BREACH:
			_outcome.text = "契约违约！违约方直接入狱"
		ChallengeResult.OutcomeTier.FORFEIT:
			_outcome.text = "认怂弃权 · " + result.loser.display_name + " 赔付 ¥" + str(result.cash_transfer)
		ChallengeResult.OutcomeTier.DRAW:
			_outcome.text = "平局 · 底池退回"
		ChallengeResult.OutcomeTier.DOMINATION_WIN:
			_outcome.text = "契约碾压！" + result.winner.display_name + " 掠夺 ¥" + str(result.cash_transfer) + " + 1 张手牌"
		_:
			_outcome.text = result.winner.display_name + " 获胜 · ¥" + str(result.cash_transfer)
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

func _die_for(player: PlayerState) -> CustomDieResource:
	if player != null and player.challenge_die != null and player.challenge_die.faces.size() > 0:
		return player.challenge_die
	return _fallback_die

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
		[atk_faces[1], _die_a1, _dice_atlases[1]],
		[def_faces[0], _die_d0, _dice_atlases[2]],
		[def_faces[1], _die_d1, _dice_atlases[3]],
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

func _build_forfeit_result(winner: PlayerState, loser: PlayerState) -> ChallengeResult:
	var res := ChallengeResult.new()
	res.tier = ChallengeResult.OutcomeTier.FORFEIT
	res.winner = winner
	res.loser = loser
	res.cash_transfer = int(round(float(ctx.base_stake) * 0.5))
	res.attacker_total = _current_total(ctx.attacker)
	res.defender_total = _current_total(ctx.defender)
	return res
