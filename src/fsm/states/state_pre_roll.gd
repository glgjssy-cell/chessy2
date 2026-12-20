class_name StatePreRoll
extends TurnState
## Phase 3：掷骰前自由行动阶段。
## 人类：解锁手牌栏与掷骰按钮，可用 1~N 张道具卡后再掷骰。
## AI：0.4s 后调用 AIController.decide_pre_roll_card 自动决策，展示 0.5s 后进入移动。

var _card_request_connected: bool = false
var _roll_connected: bool = false

func enter(_context: Dictionary = {}) -> void:
	var p: PlayerState = fsm.get_active_player()
	EventBus.pre_roll_phase_changed.emit(true)

	if p.is_ai:
		await get_tree().create_timer(0.4).timeout
		if fsm.current_state != self:
			return
		var human: PlayerState = _find_human()
		if human != null:
			var decision: Dictionary = AIController.decide_pre_roll_card(
				p,
				human,
				fsm.board_data,
				fsm.tile_runtimes,
				DialogueManager.rival_affection
			)
			if not decision.is_empty():
				var card_id: String = str(decision.get("card_id", ""))
				var param: int = int(decision.get("param", -1))
				if CardSystem.use_card(p, card_id, param, fsm.tile_runtimes):
					# 留出时间让玩家看清 AI 放了路障或开了护盾
					await get_tree().create_timer(0.5).timeout
					if fsm.current_state != self:
						return
		await get_tree().create_timer(0.4).timeout
		if fsm.current_state == self:
			fsm.transition_to(&"StateMoving")
	else:
		_card_request_connected = true
		EventBus.card_use_requested.connect(_on_card_use_requested)
		_roll_connected = true
		EventBus.roll_button_pressed.connect(_on_roll_button_pressed)

func exit() -> void:
	EventBus.pre_roll_phase_changed.emit(false)
	if _card_request_connected:
		EventBus.card_use_requested.disconnect(_on_card_use_requested)
		_card_request_connected = false
	if _roll_connected:
		EventBus.roll_button_pressed.disconnect(_on_roll_button_pressed)
		_roll_connected = false

func _on_card_use_requested(card_id: String, target_param: int) -> void:
	if fsm.current_state != self:
		return
	var p: PlayerState = fsm.get_active_player()
	if p.is_ai:
		return
	CardSystem.use_card(p, card_id, target_param, fsm.tile_runtimes)

func _on_roll_button_pressed() -> void:
	if fsm.current_state == self:
		fsm.transition_to(&"StateMoving")

func _find_human() -> PlayerState:
	for player: PlayerState in fsm.players:
		if not player.is_ai:
			return player
	return null
