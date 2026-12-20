class_name StateTurnStart
extends TurnState
## 回合开始：首次进入播放开局模态寒暄；医院禁足时跳过本回合；资金告急时弹气泡。
## Phase 3：禁足分支播放 HOSPITAL_STAY 吐槽后直接进入 StateTurnEnd。

func enter(_context: Dictionary = {}) -> void:
	var p: PlayerState = fsm.get_active_player()

	if not fsm.match_started:
		fsm.match_started = true
		await DialogueManager.trigger_and_await(DialogueRule.TriggerType.MATCH_START, {})
		if fsm.current_state != self:
			return

	# 挑战入狱：消耗 1 层 jail_turns 并跳过本回合，出狱后恢复可挑战状态。
	if p.is_in_jail:
		p.jail_turns = maxi(0, p.jail_turns - 1)
		if p.jail_turns == 0:
			p.is_in_jail = false
		EventBus.player_jail_status_updated.emit(p.player_id, p.is_in_jail, p.jail_turns)
		EventBus.turn_started.emit(p.player_id, p.display_name, p.is_ai)
		EventBus.pre_roll_phase_changed.emit(false)
		await DialogueManager.trigger_and_await(
			DialogueRule.TriggerType.HOSPITAL_STAY,
			{"actor_is_ai": 1 if p.is_ai else 0}
		)
		if fsm.current_state != self:
			return
		await get_tree().create_timer(0.8).timeout
		if fsm.current_state != self:
			return
		fsm.transition_to(&"StateTurnEnd")
		return

	# Phase 3：医院禁足 —— 消耗 1 层 skip_turns，吐槽后跳过本回合
	if p.skip_turns > 0:
		p.skip_turns -= 1
		if p.skip_turns == 0:
			p.is_hospitalized = false
		EventBus.player_status_updated.emit(p.player_id, p.skip_turns, p.has_rent_shield)
		EventBus.turn_started.emit(p.player_id, p.display_name, p.is_ai)
		EventBus.pre_roll_phase_changed.emit(false)
		await DialogueManager.trigger_and_await(
			DialogueRule.TriggerType.HOSPITAL_STAY,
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
