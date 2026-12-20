class_name StateJailRoll
extends TurnState
## 回合开始 · 出狱判定：场上出现一颗「所需点数」判定骰，角色另掷一颗 1~6 骰做比较。
## 掷出 >= 判定点数即出狱，并且本回合照常进入 StatePreRoll / StateMoving 再掷一次移动骰；
## 失败则继续服刑、跳过本回合，且下回合判定点数 -1（最低 1）。

const REQUIRED_MIN: int = 1
const REQUIRED_MAX: int = 6
const AI_ROLL_DELAY: float = 0.9
const HUMAN_AUTO_ROLL_DELAY: float = 6.0  # 人类不点击时的保底，避免状态机挂起
const SUCCESS_HOLD: float = 1.3
const FAIL_HOLD: float = 0.8

var _request_connected: bool = false
var _roll_requested: bool = false
var _resolved: bool = false

func enter(_context: Dictionary = {}) -> void:
	var p: PlayerState = fsm.get_active_player()
	_resolved = false
	_roll_requested = false
	var required: int = clampi(p.jail_break_threshold, REQUIRED_MIN, REQUIRED_MAX)
	p.jail_break_threshold = required

	EventBus.turn_started.emit(p.player_id, p.display_name, p.is_ai)
	EventBus.pre_roll_phase_changed.emit(false)
	EventBus.jail_roll_started.emit(p.player_id, required, p.is_ai)

	if p.is_ai:
		await get_tree().create_timer(AI_ROLL_DELAY).timeout
	else:
		_request_connected = true
		EventBus.jail_roll_requested.connect(_on_jail_roll_requested)
		# 等待点击或保底超时；用帧轮询而非在信号回调里 await，避免协程状态被释放。
		var safety: SceneTreeTimer = get_tree().create_timer(HUMAN_AUTO_ROLL_DELAY)
		while not _roll_requested and fsm.current_state == self and safety.time_left > 0.0:
			await get_tree().process_frame

	if fsm.current_state != self:
		return
	await _resolve_roll(p, required)

func exit() -> void:
	if _request_connected:
		EventBus.jail_roll_requested.disconnect(_on_jail_roll_requested)
		_request_connected = false

func _on_jail_roll_requested() -> void:
	if fsm.current_state == self:
		_roll_requested = true

func _resolve_roll(p: PlayerState, required: int) -> void:
	if _resolved:
		return
	_resolved = true
	# 出狱骰独立随机，不消费遥控骰子等移动骰相关状态。
	var rolled: int = randi_range(1, 6)
	var success: bool = rolled >= required
	EventBus.jail_roll_resolved.emit(p.player_id, required, rolled, success)

	if success:
		p.leave_jail()
		EventBus.player_jail_status_updated.emit(p.player_id, false, p.jail_break_threshold)
		await get_tree().create_timer(SUCCESS_HOLD).timeout
		if fsm.current_state != self:
			return
		# 出狱成功：本回合仍可正常掷骰前用卡 + 掷骰移动。
		fsm.transition_to(&"StatePreRoll")
		return

	# 失败：门槛递减并立即广播，UI 的判定骰在下回合按新点数显示。
	p.fail_jail_break()
	EventBus.player_jail_status_updated.emit(p.player_id, true, p.jail_break_threshold)
	await DialogueManager.trigger_and_await(
		DialogueRule.TriggerType.PRISON_STAY,
		{"actor_is_ai": 1 if p.is_ai else 0}
	)
	if fsm.current_state != self:
		return
	await get_tree().create_timer(FAIL_HOLD).timeout
	if fsm.current_state != self:
		return
	fsm.transition_to(&"StateTurnEnd")
