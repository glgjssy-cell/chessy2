class_name ChallengeManager
extends Node
## 挑战总控：过场切入、浮层实例挂载、结果应用、信号派发。
## 只通过 ChallengeBoardAdapter / EconomySystem 访问既有数据，绝不切换主场景。

const ARENA_SCENE: PackedScene = preload("res://scenes/ui/dice_clash_arena.tscn")
const DECLINE_TRIBUTE: int = 300

signal encounter_started(mover_id: int, target_id: int, tile_id: int)
signal encounter_finished(result: ChallengeResult)

var board: ChallengeBoardAdapter
var economy: EconomySystem
var human_controller: HumanChallengeController
var ai_controller: AIChallengeController

var _request_seq: int = 0

## 测试注入点：设置后跳过赌桌 UI，直接由 func(ctx: ChallengeContext) -> ChallengeResult 生成结果。
var result_factory: Callable

func setup(
	p_players: Array[PlayerState],
	p_board_data: Dictionary,
	p_tile_runtimes: Dictionary,
	p_economy: EconomySystem,
	p_human: HumanChallengeController,
	p_ai: AIChallengeController
) -> void:
	board = ChallengeBoardAdapter.new()
	board.setup(p_players, p_board_data, p_tile_runtimes)
	economy = p_economy
	human_controller = p_human
	ai_controller = p_ai
	for controller: Node in [p_human, p_ai]:
		if controller.get_parent() == null:
			add_child(controller)
		controller.setup(self)

func next_request_id() -> int:
	_request_seq += 1
	return _request_seq

func make_site(tile_id: int) -> ChallengeTileSite:
	return board.make_site(tile_id)

func controller_for(actor: PlayerState) -> ParticipantController:
	return ai_controller if actor.is_ai else human_controller

## 逐格遭遇处理：同格多人依次询问；每次结算后做在场 / 入狱熔断二次校验。
## 玩家路过青柠：由玩家决定是否发起挑战；
## 青柠路过玩家：青柠决定是否发起，发起后由玩家在「接受挑战 / 上贡认输」间选择。
## 返回 mover 是否在该格实际发生过至少 1 次挑战（含上贡认输，均截停移动）。
func process_tile_encounters(mover: PlayerState, tile: ChallengeTileSite) -> bool:
	var candidates: Array = ChallengeTargetFilter.get_eligible_targets(board, tile, mover)
	if candidates.is_empty():
		return false

	var challenged_any: bool = false
	for candidate_idx: int in range(candidates.size()):
		var target: PlayerState = candidates[candidate_idx]
		# 熔断 1：发起者已离格 / 入狱 / 破产
		if mover.current_tile_id != tile.tile_id or not ChallengeTargetFilter.is_actor_able_to_battle(mover):
			break
		# 熔断 2：候选已离格或新获得豁免
		if (target as PlayerState).current_tile_id != tile.tile_id:
			continue
		if (not ChallengeTargetFilter.is_actor_able_to_battle(target)) or ChallengeTargetFilter.has_challenge_immunity(target):
			continue

		var mover_controls: ParticipantController = controller_for(mover)
		mover_controls.candidate_index = candidate_idx + 1
		mover_controls.candidate_total = candidates.size()
		var wants_challenge: bool = await mover_controls.ask_initiate_challenge(mover, target, tile)
		if not wants_challenge:
			continue  # 放行该角色，继续问同格下一名

		challenged_any = true
		var ctx := ChallengeContext.new(mover, target, tile, _compute_base_stake(tile, target))

		# 青柠(AI) 路过人类玩家：发起后交由玩家选择「接受挑战 / 上贡认输」。
		# 诱惑挂点 5 已移入战斗浮层（DiceClashArena）：进入战斗后由青柠诱惑玩家认输。
		if mover.is_ai and not target.is_ai:
			var accepts: bool = await human_controller.ask_accept_defend(mover, target, tile)
			if not accepts:
				await apply_result_to_board(ctx, _build_decline_result(mover, target))
			else:
				var defend_result: ChallengeResult = await run_encounter(ctx)
				await apply_result_to_board(ctx, defend_result)
		else:
			var result: ChallengeResult = await run_encounter(ctx)
			await apply_result_to_board(ctx, result)

		# 熔断 3：本场挑战导致入狱 / 击退离格，立刻中断同格剩余目标
		if mover.current_tile_id != tile.tile_id or not ChallengeTargetFilter.is_actor_able_to_battle(mover):
			break
	return challenged_any

## 玩家拒绝应战而选择上贡认输：上贡给青柠 ¥300，不掷骰、不入狱。
func _build_decline_result(attacker: PlayerState, defender: PlayerState) -> ChallengeResult:
	var res := ChallengeResult.new()
	res.tier = ChallengeResult.OutcomeTier.FORFEIT
	res.winner = attacker
	res.loser = defender
	res.cash_transfer = mini(DECLINE_TRIBUTE, maxi(defender.cash, 0))
	return res

func _compute_base_stake(tile: ChallengeTileSite, defender: PlayerState) -> int:
	var lap_proxy: int = int(tile.tile_id / 8) if tile != null else 0
	var stake: int = 150 + 50 * lap_proxy
	if tile != null and tile.get_owner_id() == defender.player_id:
		stake = int(round(float(stake) * 1.25))
	return stake

func run_encounter(ctx: ChallengeContext) -> ChallengeResult:
	if not result_factory.is_null():
		var forced: ChallengeResult = result_factory.call(ctx)
		encounter_finished.emit(forced)
		return forced

	encounter_started.emit(ctx.attacker.player_id, ctx.defender.player_id, ctx.tile.tile_id)
	EventBus.challenge_phase_changed.emit(&"PHASE_INTRO", {
		"attacker_id": ctx.attacker.player_id,
		"defender_id": ctx.defender.player_id,
		"base_stake": ctx.base_stake,
	})

	var arena: Control = ARENA_SCENE.instantiate() as Control
	var parent_layer: Node = get_parent()
	if parent_layer.has_method("mount_arena"):
		parent_layer.call("mount_arena", arena, ctx)
	else:
		add_child(arena)

	var result: ChallengeResult = await arena.run_minigame(ctx, human_controller, ai_controller)
	encounter_finished.emit(result)
	return result

## 结算落地：现金转移 / 卡牌掠夺 / 入狱 / 击退 / 表现层差分，最后安全卸载浮层。
func apply_result_to_board(ctx: ChallengeContext, result: ChallengeResult) -> void:
	_play_result_feedback(ctx, result)
	if result.cash_transfer > 0 and result.winner != null and result.loser != null:
		economy.add_cash(result.winner, result.cash_transfer, "挑战获胜")
		economy.deduct_cash(result.loser, result.cash_transfer, "挑战赔付")

	if not result.stolen_card_id.is_empty() and result.winner != null and result.loser != null:
		var card_id: String = result.stolen_card_id
		if result.loser.hand_cards.has(card_id):
			result.loser.hand_cards.erase(card_id)
			EventBus.hand_cards_updated.emit(
				result.loser.player_id, result.loser.hand_cards.duplicate()
			)
			CardSystem.grant_card(result.winner, card_id)

	if result.send_attacker_to_jail:
		_send_to_jail(ctx.attacker)
	if result.send_defender_to_jail:
		_send_to_jail(ctx.defender)

	if result.knockback_loser_steps > 0 and result.loser != null:
		if ChallengeTargetFilter.is_actor_able_to_battle(result.loser):
			board.knockback(result.loser, result.knockback_loser_steps)

	var summary: String = _summary_of(result)
	EventBus.challenge_finished.emit(summary)
	EventBus.challenge_phase_changed.emit(&"PHASE_OUTRO", {"summary": summary})
	await get_tree().create_timer(0.45).timeout

	var parent_layer: Node = get_parent()
	if parent_layer.has_method("unmount_arena"):
		parent_layer.call("unmount_arena")

func _send_to_jail(player: PlayerState) -> void:
	player.enter_jail()
	player.jail_turns = 2  # 旧计数仅作兼容保留；回合开始改由出狱骰判定
	board.send_to_jail_tile(player)
	EventBus.player_jail_status_updated.emit(player.player_id, true, player.jail_break_threshold)
	EventBus.pawn_emotion_requested.emit(player.player_id, "shock")

func _play_result_feedback(ctx: ChallengeContext, result: ChallengeResult) -> void:
	if result.tier == ChallengeResult.OutcomeTier.CONTRACT_BREACH:
		var culprit: PlayerState = ctx.attacker if result.send_attacker_to_jail else ctx.defender
		if culprit != null and culprit.is_ai:
			EventBus.portrait_state_requested.emit("panic")
		elif culprit != null:
			# 玩家反噬入狱：青柠假意鼓掌祝贺。
			EventBus.portrait_state_requested.emit("mock_clap")
		if culprit != null:
			EventBus.pawn_emotion_requested.emit(culprit.player_id, "shock")
		return

	if result.winner == null:
		return
	var domination: bool = result.tier == ChallengeResult.OutcomeTier.DOMINATION_WIN
	if result.winner.is_ai:
		EventBus.portrait_state_requested.emit("taunt_finger" if domination else "victory_peace")
	if result.loser != null:
		if result.loser.is_ai:
			EventBus.portrait_state_requested.emit("panic" if domination else "angry")
		EventBus.pawn_emotion_requested.emit(result.loser.player_id, "shock_hold")
	EventBus.pawn_emotion_requested.emit(result.winner.player_id, "happy_hold")

func _summary_of(result: ChallengeResult) -> String:
	match result.tier:
		ChallengeResult.OutcomeTier.FORFEIT:
			return "主动认输 · 上贡 ¥" + str(result.cash_transfer) + "（战斗取消）"
		ChallengeResult.OutcomeTier.DRAW:
			return "点数持平 · 无人入狱"
		ChallengeResult.OutcomeTier.NORMAL_WIN:
			return str(result.winner.display_name) + " 获胜 · 夺走 ¥" + str(result.cash_transfer) + "，" + str(result.loser.display_name) + " 入狱"
		ChallengeResult.OutcomeTier.DOMINATION_WIN:
			return str(result.winner.display_name) + " 碾压获胜 · 夺走 ¥" + str(result.cash_transfer) + "，" + str(result.loser.display_name) + " 入狱"
		ChallengeResult.OutcomeTier.CONTRACT_BREACH:
			return "契约违约 · 违约方入狱"
	return "挑战结束"
