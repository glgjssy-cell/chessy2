class_name HumanChallengeController
extends ParticipantController
## 真人决策：单机游戏，所有询问都不设倒计时，玩家未选择前一直等待。

func ask_initiate_challenge(
	mover: PlayerState,
	target: PlayerState,
	tile: Object
) -> bool:
	var request_id: int = next_request_id()
	var prompt: Dictionary = {
		"mode": "initiate",
		"mover_name": mover.display_name,
		"target_name": target.display_name,
		"target_cash": target.cash,
		"tile_id": tile.tile_id if tile is ChallengeTileSite else -1,
		"candidate_index": candidate_index,
		"candidate_total": candidate_total,
	}
	EventBus.challenge_prompt_requested.emit(request_id, prompt, 0.0)
	var answer: Variant = await await_decision(
		EventBus.challenge_prompt_resolved, request_id, false
	)
	return bool(answer)

## AI（青柠）路过人类玩家：由玩家选择「接受挑战」或「上贡认输」。
func ask_accept_defend(
	mover: PlayerState,
	defender: PlayerState,
	tile: Object
) -> bool:
	var request_id: int = next_request_id()
	var prompt: Dictionary = {
		"mode": "defend",
		"mover_name": mover.display_name,
		"target_name": defender.display_name,
		"mover_cash": mover.cash,
		"tile_id": tile.tile_id if tile is ChallengeTileSite else -1,
	}
	EventBus.challenge_prompt_requested.emit(request_id, prompt, 0.0)
	var answer: Variant = await await_decision(
		EventBus.challenge_prompt_resolved, request_id, false
	)
	return bool(answer)

func ask_tactical_action(
	_ctx: ChallengeContext,
	actor: PlayerState,
	_is_leader: bool,
	_pressed: bool,
	options: Array[String]
) -> StringName:
	var request_id: int = next_request_id()
	EventBus.challenge_tactical_requested.emit(
		request_id, actor.display_name, options, 0.0
	)
	var answer: Variant = await await_decision(
		EventBus.challenge_tactical_resolved, request_id, ""
	)
	if String(answer).is_empty():
		return CheatActionData.ACTION_NONE
	return action_id_of(String(answer))
