class_name StateMoving
extends TurnState
## 掷骰 + 逐格跳步 + 途经挑战管道。
## 关键是「逐格」而非一次性整段动画：只有在每一格落稳后才有机会询问路过挑战，
## 一旦发起挑战即作废剩余步数；挑战若导致入狱/离格，则熔断后续目标与原格落点结算。
## 原有路障截停、途经起点发薪、遥控骰子定点逻辑全部保留。

const PRISON_TOLL_BY_QINGNING: int = 300

@export var allow_challenge_on_final_step: bool = false  # 默认仅「途经（剩余步数 > 0）」触发路过挑战

var _mover_id: int = -1
var _step_done: bool = false
var _move_connected: bool = false
var _start_salary_paid: bool = false
var _challenge_tile_id: int = -1  # 发起挑战的那一格：被移走则不再触发原格落点效果

func enter(_context: Dictionary = {}) -> void:
	var p: PlayerState = fsm.get_active_player()
	_mover_id = p.player_id
	_start_salary_paid = false
	_challenge_tile_id = -1

	# 遥控骰子：1~6 定点生效并消耗；否则正常随机
	var step_count: int = randi_range(1, 6)
	if p.forced_dice_value >= 1 and p.forced_dice_value <= 6:
		step_count = p.forced_dice_value
		p.forced_dice_value = 0
	EventBus.dice_rolled.emit(p.player_id, step_count)

	_move_connected = true
	EventBus.pawn_move_completed.connect(_on_pawn_move_completed)
	await _walk_step_by_step(p, step_count)
	if fsm.current_state != self:
		return

	# 移动结束：只有仍在原格且未入狱/未破产才触发落点结算；否则按异常状态分流。
	var bankrupt: PlayerState = _find_bankrupt_player()
	if bankrupt != null:
		fsm.transition_to(&"StateMatchOver", {"loser_id": bankrupt.player_id})
	elif p.is_in_jail:
		fsm.transition_to(&"StateTurnEnd")
	elif _challenge_tile_id >= 0 and p.current_tile_id != _challenge_tile_id:
		# 挑战中途被击退离开原格：严格跳过原格落的买地 / 过路费 / 事件结算。
		fsm.transition_to(&"StateTurnEnd")
	elif ChallengeTargetFilter.is_actor_able_to_battle(p):
		fsm.transition_to(&"StateLanded")
	else:
		fsm.transition_to(&"StateTurnEnd")

func exit() -> void:
	if _move_connected:
		EventBus.pawn_move_completed.disconnect(_on_pawn_move_completed)
		_move_connected = false

func _walk_step_by_step(p: PlayerState, total_steps: int) -> void:
	for step_idx: int in range(total_steps):
		if not ChallengeTargetFilter.is_actor_able_to_battle(p):
			return
		var cfg: TileConfig = fsm.board_data.get(p.current_tile_id) as TileConfig
		if cfg == null:
			push_error("StateMoving: 无效格子 ID -> " + str(p.current_tile_id))
			return

		var next_tile_id: int = cfg.next_tile_id
		var runtime: TileRuntime = fsm.tile_runtimes.get(next_tile_id) as TileRuntime

		# 每次只请求 1 格动画，落稳后才有挑战询问时机。
		_step_done = false
		var one_step: Array[int] = [next_tile_id]
		EventBus.pawn_move_requested.emit(p.player_id, one_step)
		while not _step_done and fsm.current_state == self:
			await get_tree().process_frame
		if not _step_done or fsm.current_state != self:
			return
		p.current_tile_id = next_tile_id
		var is_passing: bool = step_idx < total_steps - 1

		# 青柠踏入监狱格：若人类玩家仍在狱中，直接夺取其 ¥300。
		await _apply_prison_toll_if_any(p, next_tile_id)
		if fsm.current_state != self:
			return

		# 途经或落在起点：只发一次工资（保留原「经过起点领薪」语义）。
		if next_tile_id == 0 and not _start_salary_paid:
			_start_salary_paid = true
			fsm.economy.add_cash(p, 2000, "途经起点发薪")
			await DialogueManager.trigger_and_await(
				DialogueRule.TriggerType.PASS_START,
				{"actor_is_ai": 1 if p.is_ai else 0}
			)
			if fsm.current_state != self:
				return

		# 路障：被强制截停并清除标记，随后正常进入当前格落点结算。
		if runtime != null and runtime.has_roadblock:
			runtime.has_roadblock = false
			EventBus.tile_roadblock_updated.emit(next_tile_id, false)
			await DialogueManager.trigger_and_await(
				DialogueRule.TriggerType.ROADBLOCK_HIT,
				{"actor_is_ai": 1 if p.is_ai else 0}
			)
			if fsm.current_state != self:
				return
			return

		# 路过挑战管道：无频次锁；同格多人依次询问；发起任意一场即截停。
		if is_passing or allow_challenge_on_final_step:
			if fsm.challenge_manager != null:
				var site: ChallengeTileSite = fsm.challenge_manager.make_site(next_tile_id)
				var did_challenge: bool = await fsm.challenge_manager.process_tile_encounters(p, site)
				if fsm.current_state != self:
					return
				if did_challenge:
					_challenge_tile_id = next_tile_id
					return

## 青柠路过监狱且人类玩家仍在狱中：夺取玩家 ¥300，原告破产则进入终局。
func _apply_prison_toll_if_any(mover: PlayerState, tile_id: int) -> void:
	if not mover.is_ai or mover.character_id != "char_rival_qingning":
		return
	var config: TileConfig = fsm.board_data.get(tile_id) as TileConfig
	if config == null or config.tile_type != TileConfig.TileType.PRISON:
		return

	var victim: PlayerState = null
	for player: PlayerState in fsm.players:
		if player == null or player.is_ai or player.is_bankrupt:
			continue
		if player.is_in_jail or player.is_imprisoned or player.skip_turns > 0:
			victim = player
			break
	if victim == null or victim.cash <= 0:
		return

	fsm.economy.add_cash(mover, PRISON_TOLL_BY_QINGNING, "路过监狱搜刮")
	EventBus.portrait_state_requested.emit("taunt_finger")
	EventBus.pawn_emotion_requested.emit(victim.player_id, "shock")
	var survived: bool = fsm.economy.deduct_cash(
		victim, PRISON_TOLL_BY_QINGNING, "狱中被青柠搜刮"
	)
	if not survived:
		fsm.transition_to(&"StateMatchOver")

func _on_pawn_move_completed(player_id: int, _final_tile_id: int) -> void:
	if player_id == _mover_id:
		_step_done = true

func _find_bankrupt_player() -> PlayerState:
	for player: PlayerState in fsm.players:
		if player != null and player.is_bankrupt:
			return player
	return null
