class_name DiceClashArena
extends Control
## 掷骰博弈子游戏：双方各掷 1 颗标准 1~6 骰，点数高者胜；点数相同则开启新一轮掷骰，没有平局。
## 本轮临时规则：败方上贡 ¥500 并入狱；掷骰前仅人类玩家可主动认输上贡 ¥300。
## 掷骰后不做战术停顿、直接结算；结算演出停留在待机循环，玩家点击「离开战斗」才返回。
## 只在浮层内实例化；不触碰主棋盘节点，不调用 change_scene_to_*。

const DICE_SHEET: Texture2D = preload("res://assets/sprites/ui/icon_dice_faces.png")
const PANEL_TEX: Texture2D = preload("res://assets/sprites/ui/ui_panel_parchment_9p.png")
const STANDARD_DIE_SIDES: int = 6
const LOSS_TRANSFER: int = 500
const SURRENDER_TRIBUTE: int = 300

signal arena_finished(result: ChallengeResult)

var ctx: ChallengeContext
var rng := RandomNumberGenerator.new()
var atk_faces: Array[DieFaceData] = []
var def_faces: Array[DieFaceData] = []
var _fallback_die: CustomDieResource
var _human: ParticipantController
var _ai: ParticipantController
var _dice_atlases: Array[AtlasTexture] = []
var _surrender_requested: bool = false
var _fight_confirmed: bool = false
var _surrender_callback: Callable
var _fight_callback: Callable
## 像素舞台席位：固定左席=人类玩家，右席=AI 对手（导演自动兼容左右双向镜像）。
var _left_player: PlayerState
var _right_player: PlayerState

@onready var _table: PanelContainer = $Root/ContractTablePanel
@onready var _header: Label = $Root/ContractTablePanel/ContentVBox/HeaderStakesBar
@onready var _stage: DiceBattleStageDirector = $Root/ContractTablePanel/ContentVBox/CombatStage/StageDirector
@onready var _attacker_name: Label = $Root/ContractTablePanel/ContentVBox/CombatStage/AttackerName
@onready var _defender_name: Label = $Root/ContractTablePanel/ContentVBox/CombatStage/DefenderName
@onready var _die_a0: TextureRect = $Root/ContractTablePanel/ContentVBox/DiceTrayZone/AttackerDiceBox/DieA0
@onready var _die_a1: TextureRect = $Root/ContractTablePanel/ContentVBox/DiceTrayZone/AttackerDiceBox/DieA1
@onready var _die_d0: TextureRect = $Root/ContractTablePanel/ContentVBox/DiceTrayZone/DefenderDiceBox/DieD0
@onready var _die_d1: TextureRect = $Root/ContractTablePanel/ContentVBox/DiceTrayZone/DefenderDiceBox/DieD1
@onready var _atk_total: Label = $Root/ContractTablePanel/ContentVBox/DiceTrayZone/AttackerDiceBox/AttackerTotal
@onready var _def_total: Label = $Root/ContractTablePanel/ContentVBox/DiceTrayZone/DefenderDiceBox/DefenderTotal
@onready var _outcome: Label = $Root/ContractTablePanel/ContentVBox/OutcomeBanner
@onready var _surrender_hint: Label = $Root/ContractTablePanel/ContentVBox/SurrenderRow/SurrenderHint
@onready var _surrender_button: Button = $Root/ContractTablePanel/ContentVBox/SurrenderRow/SurrenderButton
@onready var _fight_button: Button = $Root/ContractTablePanel/ContentVBox/SurrenderRow/FightButton
@onready var _exit_button: Button = $Root/ContractTablePanel/ContentVBox/ResultExitButton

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

func run_minigame(
	p_ctx: ChallengeContext,
	p_human: ParticipantController,
	p_ai: ParticipantController
) -> ChallengeResult:
	ctx = p_ctx
	_human = p_human
	_ai = p_ai
	_setup_stage_ui()

	# PHASE_SURRENDER：掷骰前由玩家主动选择认输或开打（无倒计时，等待选择）。
	if await _run_surrender_window():
		if ctx == null:
			return ChallengeResult.new()
		var human: PlayerState = ctx.attacker if not ctx.attacker.is_ai else ctx.defender
		var rival: PlayerState = ctx.defender if human == ctx.attacker else ctx.attacker
		var surrender_result: ChallengeResult = _build_surrender_result(rival, human)
		await _play_outcome_feedback(surrender_result)
		await _wait_for_exit_click()
		arena_finished.emit(surrender_result)
		return surrender_result

	# PHASE_INTRO（0.5s）
	await get_tree().create_timer(0.5).timeout
	if ctx == null:
		return ChallengeResult.new()

	# 掷骰 → 直接结算；点数相同则开启新一轮掷骰，直到分出胜负（无平局）。
	var result: ChallengeResult
	var round_index: int = 0
	while true:
		round_index += 1
		# PHASE_INITIAL_ROLL：每轮双方各掷 1 颗标准 1~6 骰（专属骰词条留待后续修正）。
		atk_faces = [_roll_standard_face()]
		def_faces = [_roll_standard_face()]
		EventBus.challenge_phase_changed.emit(&"PHASE_INITIAL_ROLL", {
			"atk": _face_values(atk_faces),
			"def": _face_values(def_faces),
			"round": round_index,
		})
		await _play_dice_roll_anim()

		result = _evaluate_final_dice()
		if result.tier != ChallengeResult.OutcomeTier.DRAW:
			break
		await _play_tie_reroll_prompt(round_index)

	# PHASE_RESOLVE + 结算待机：玩家点击「离开战斗」后才把 result 交回给管理器落地。
	await _play_outcome_feedback(result)
	await _wait_for_exit_click()
	arena_finished.emit(result)
	return result

# -----------------------------------------------------------------------------
# 阶段实现
# -----------------------------------------------------------------------------

func _setup_stage_ui() -> void:
	# 席位固定：左席人类玩家，右席 AI 对手；青柠主动挑战时仍保持该镜像布局。
	_left_player = ctx.defender if ctx.attacker.is_ai else ctx.attacker
	_right_player = ctx.attacker if ctx.attacker.is_ai else ctx.defender
	if _stage != null:
		_stage.init_encounter(
			_combat_char_id(_left_player), _combat_char_id(_right_player)
		)

	_attacker_name.text = "挑战者 · " + ctx.attacker.display_name
	_defender_name.text = "防守方 · " + ctx.defender.display_name
	var property_note: String = "（对方地产 · 底注上浮）" if ctx.is_defender_property else ""
	_header.text = "标准六面骰 · 败方上贡 ¥" + str(LOSS_TRANSFER) + " 并入狱　" + property_note
	_outcome.text = ""
	_surrender_hint.text = ""
	_surrender_button.visible = false
	_fight_button.visible = false
	_exit_button.visible = false
	_exit_button.disabled = false

## 掷骰前选择窗口：仅人类玩家可点，AI 不认输。无倒计时，
## 玩家在「主动认输」与「开始战斗」之间选择后才继续。
func _run_surrender_window() -> bool:
	_surrender_requested = false
	_fight_confirmed = false
	# 诱惑挂点 5：进入战斗后，青柠（AI 发起方）在战斗界面诱惑玩家认输。
	# 成功则直接按战斗内认输结算，跳过主动认输 / 开打按钮。
	if await _maybe_seduce_forfeit():
		_surrender_requested = true
		return true
	_surrender_hint.text = "掷骰前请选择："
	_surrender_button.visible = true
	_fight_button.visible = true
	_surrender_callback = Callable(self, "_on_surrender_pressed")
	_fight_callback = Callable(self, "_on_fight_pressed")
	if not _surrender_button.pressed.is_connected(_surrender_callback):
		_surrender_button.pressed.connect(_surrender_callback)
	if not _fight_button.pressed.is_connected(_fight_callback):
		_fight_button.pressed.connect(_fight_callback)
	while not _surrender_requested and not _fight_confirmed:
		await get_tree().process_frame
	if _surrender_button.pressed.is_connected(_surrender_callback):
		_surrender_button.pressed.disconnect(_surrender_callback)
	if _fight_button.pressed.is_connected(_fight_callback):
		_fight_button.pressed.disconnect(_fight_callback)
	_surrender_button.visible = false
	_fight_button.visible = false
	_surrender_hint.text = ""
	return _surrender_requested

func _on_surrender_pressed() -> void:
	_surrender_requested = true

func _on_fight_pressed() -> void:
	_fight_confirmed = true

## 诱惑挂点 5 的战斗内入口：仅青柠主动挑战人类玩家时生效。
## 概率判定通过后播放诱惑对话；玩家选「同意」则返回 true，由战斗界面按认输结算。
func _maybe_seduce_forfeit() -> bool:
	if ctx == null or ctx.attacker == null or ctx.defender == null:
		return false
	if not ctx.attacker.is_ai or ctx.defender.is_ai:
		return false
	var sed_result: Dictionary = await SeductionManager.maybe_trigger(
		SeductionManager.EVENT_BATTLE_PLAYER_FORFEIT,
		{
			"mover_id": ctx.attacker.player_id,
			"target_id": ctx.defender.player_id,
			"tile_id": ctx.tile.tile_id if ctx.tile != null else -1,
			"base_stake": ctx.base_stake,
		}
	)
	return bool(sed_result.get("succeeded", false))

func _play_dice_roll_anim() -> void:
	if _stage == null:
		await _animate_dice_tray()
		return
	# 角色挥臂到 dice_roll 第 2 帧（骰子离手）时才启动中央骰子翻滚，然后等待收势定格。
	_stage.perform_simultaneous_roll()
	await _stage.dice_spawned
	await _animate_dice_tray()
	await _wait_stage_roll_finished()

## 平局不结算：提示后清空点数栏，进入下一轮掷骰。
func _play_tie_reroll_prompt(round_index: int) -> void:
	_outcome.text = "点数相同 · 第 " + str(round_index + 1) + " 轮重新掷骰！"
	EventBus.challenge_phase_changed.emit(&"PHASE_TIE_REROLL", {"round": round_index})
	await get_tree().create_timer(0.8).timeout
	_outcome.text = ""

## 骰子翻滚耗时可能长于角色出手动画，信号先发后 await 会漏接，故按状态轮询。
func _wait_stage_roll_finished() -> void:
	while _stage != null and _stage.roll_in_progress:
		await get_tree().process_frame

func _animate_dice_tray() -> void:
	var tw := create_tween()
	for _i: int in range(6):
		tw.tween_callback(_roll_dice_visual_only)
		tw.tween_interval(0.12)
	tw.tween_callback(_render_dice)
	await tw.finished
	await get_tree().create_timer(0.25).timeout

func _roll_dice_visual_only() -> void:
	for i: int in [0, 2]:
		_set_die_atlas(_dice_atlases[i], randi_range(1, STANDARD_DIE_SIDES), &"none")

func _evaluate_final_dice() -> ChallengeResult:
	var res := ChallengeResult.new()
	var atk_sum: int = _sum_faces(atk_faces) + int(ctx.get_meta(&"atk_bonus", 0))
	var def_sum: int = _sum_faces(def_faces) + int(ctx.get_meta(&"def_bonus", 0))
	res.attacker_total = atk_sum
	res.defender_total = def_sum
	if atk_sum == def_sum:
		res.tier = ChallengeResult.OutcomeTier.DRAW
		return res

	var atk_wins: bool = atk_sum > def_sum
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

	# pixel 舞台结算演出：冲刺踢倒 → 踩背比耶循环 / 契约反噬自爆 / 平局回待机。
	# 循环动画会一直播放，直到 _wait_for_exit_click() 收到玩家点击。
	if _stage != null:
		var left_won: bool = result.winner == _left_player
		var breach_on_left: bool = result.loser == _left_player
		await _stage.play_outcome_finisher(
			_tier_id(result.tier), left_won, breach_on_left
		)
	else:
		await get_tree().create_timer(0.8).timeout

func _tier_id(tier: ChallengeResult.OutcomeTier) -> String:
	match tier:
		ChallengeResult.OutcomeTier.DRAW:
			return "DRAW"
		ChallengeResult.OutcomeTier.NORMAL_WIN:
			return "NORMAL_WIN"
		ChallengeResult.OutcomeTier.DOMINATION_WIN:
			return "DOMINATION_WIN"
		ChallengeResult.OutcomeTier.CONTRACT_BREACH:
			return "CONTRACT_BREACH"
		ChallengeResult.OutcomeTier.FORFEIT:
			return "FORFEIT"
	return "DRAW"

## 结算态停留：演出结束后显示按钮，玩家点击离场前不把结果交给管理器结算。
func _wait_for_exit_click() -> void:
	var state: Dictionary = {"pressed": false}
	var callback := func() -> void:
		state["pressed"] = true
	if not _exit_button.pressed.is_connected(callback):
		_exit_button.pressed.connect(callback)
	_exit_button.visible = true
	_exit_button.disabled = false
	while not bool(state["pressed"]):
		await get_tree().process_frame
	_exit_button.visible = false
	_exit_button.disabled = true
	if _exit_button.pressed.is_connected(callback):
		_exit_button.pressed.disconnect(callback)

# -----------------------------------------------------------------------------
# 工具
# -----------------------------------------------------------------------------

## 解析战斗精灵 ID：人类默认 male，支持 character_id / meta("combat_char_id") 指定 female。
func _combat_char_id(player: PlayerState) -> String:
	if player == null:
		return "male"
	if player.has_meta("combat_char_id"):
		return str(player.get_meta("combat_char_id"))
	var cid: String = player.character_id.strip_edges().to_lower()
	if cid.contains("qingning") or cid.contains("rival"):
		return "qingning"
	if cid.contains("female") or cid.contains("女"):
		return "female"
	return "male"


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
		face.display_label = str(face.base_value)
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
