class_name StateMatchOver
extends TurnState
## 破产终局：清算地产、播放专属模态终局对话、广播胜者，状态机停止流转。

func enter(_context: Dictionary = {}) -> void:
	var loser: PlayerState = fsm.get_active_player()
	# 挑战赔付可能让「非当前行动者」破产，此时由调用方显式指定破产方。
	var forced_loser_id: int = int(_context.get("loser_id", -1))
	if forced_loser_id >= 0:
		var forced: PlayerState = fsm.find_player(forced_loser_id)
		if forced != null:
			loser = forced
	EventBus.player_bankrupted.emit(loser.player_id)
	fsm.economy.liquidate(loser, fsm.tile_runtimes)

	await DialogueManager.trigger_and_await(
		DialogueRule.TriggerType.MATCH_END,
		{"actor_is_ai": 1 if loser.is_ai else 0}
	)
	if fsm.current_state != self:
		return

	var winner: PlayerState = null
	for player in fsm.players:
		if not player.is_bankrupt:
			winner = player
			break
	if winner == null:
		# 理论上不会发生；兜底取另一位玩家，保证 UI 一定能收到结算。
		for player in fsm.players:
			if player.player_id != loser.player_id:
				winner = player
				break

	if winner != null:
		EventBus.match_ended.emit(winner.player_id, winner.display_name)
		# 破产终局：青柠获胜演假意鼓掌，玩家获胜演比耶；小人定格不自动复位。
		EventBus.portrait_state_requested.emit(
			"mock_clap" if winner.is_ai else "victory_peace"
		)
		EventBus.pawn_emotion_requested.emit(winner.player_id, "happy_hold")
		EventBus.pawn_emotion_requested.emit(loser.player_id, "shock_hold")
