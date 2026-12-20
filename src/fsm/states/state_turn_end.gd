class_name StateTurnEnd
extends TurnState
## 回合结束：递减对话冷却，短暂停顿后切换玩家回到回合开始。

func enter(_context: Dictionary = {}) -> void:
	DialogueManager.tick_cooldowns()
	await get_tree().create_timer(0.3).timeout
	if fsm.current_state != self:
		return
	fsm.advance_to_next_player()
	fsm.transition_to(&"StateTurnStart")
