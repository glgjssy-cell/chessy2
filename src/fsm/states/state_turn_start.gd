class_name StateTurnStart
extends TurnState
## 回合开始：首次进入播放开局模态寒暄；在狱中则转入出狱判定；资金告急时弹气泡。
## 出狱判定由 StateJailRoll 负责；扭伤等 skip_turns 禁足仍在此跳过回合。

func enter(_context: Dictionary = {}) -> void:
	var p: PlayerState = fsm.get_active_player()

	if not fsm.match_started:
		fsm.match_started = true
		await DialogueManager.trigger_and_await(DialogueRule.TriggerType.MATCH_START, {})
		if fsm.current_state != self:
			return

	# 监狱：回合开始先掷出狱骰，与场上判定骰比较（成功则本回合继续正常行动）。
	if p.is_in_jail:
		fsm.transition_to(&"StateJailRoll")
		return

	# Phase 3：监狱禁足 —— 消耗 1 层 skip_turns，吐槽后跳过本回合
	if p.skip_turns > 0:
		p.skip_turns -= 1
		if p.skip_turns == 0:
			p.is_imprisoned = false
		EventBus.player_status_updated.emit(p.player_id, p.skip_turns, p.has_rent_shield)
		EventBus.turn_started.emit(p.player_id, p.display_name, p.is_ai)
		EventBus.pre_roll_phase_changed.emit(false)
		await DialogueManager.trigger_and_await(
			DialogueRule.TriggerType.PRISON_STAY,
			{"actor_is_ai": 1 if p.is_ai else 0}
		)
		if fsm.current_state != self:
			return
		await get_tree().create_timer(0.8).timeout
		if fsm.current_state != self:
			return
		fsm.transition_to(&"StateTurnEnd")
		return

	if p.cash < 1500:
		await DialogueManager.trigger_and_await(
			DialogueRule.TriggerType.NEAR_BANKRUPT,
			{"actor_is_ai": 1 if p.is_ai else 0}
		)
		if fsm.current_state != self:
			return

	EventBus.turn_started.emit(p.player_id, p.display_name, p.is_ai)
	fsm.transition_to(&"StatePreRoll")
