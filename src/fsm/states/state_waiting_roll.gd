class_name StateWaitingRoll
extends TurnState
## 等待掷骰：AI 延迟 0.6 秒自动进入移动；人类等待 HUD 的掷骰请求信号。

var _waiting_for_click: bool = false

func enter(_context: Dictionary = {}) -> void:
	var p: PlayerState = fsm.get_active_player()
	if p.is_ai:
		await get_tree().create_timer(0.6).timeout
		# 防止定时器在状态已被切换后仍触发一次跳转
		if fsm.current_state == self:
			fsm.transition_to(&"StateMoving")
	else:
		_waiting_for_click = true
		EventBus.roll_requested.connect(_on_roll_requested)

func exit() -> void:
	if _waiting_for_click:
		EventBus.roll_requested.disconnect(_on_roll_requested)
		_waiting_for_click = false

func _on_roll_requested() -> void:
	if fsm.current_state == self:
		fsm.transition_to(&"StateMoving")
