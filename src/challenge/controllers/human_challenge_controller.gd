class_name HumanChallengeController
extends ParticipantController
## 真人决策：路过询问 5 秒默认放行；战术窗口 3 秒默认直接结算。

const PROMPT_TIMEOUT: float = 5.0
const TACTICAL_TIMEOUT: float = 3.0

func ask_initiate_challenge(
	mover: PlayerState,
	target: PlayerState,
	tile: Object
) -> bool:
	var request_id: int = next_request_id()
	var prompt: Dictionary = {
		"mover_name": mover.display_name,
		"target_name": target.display_name,
		"target_cash": target.cash,
		"tile_id": tile.tile_id if tile is ChallengeTileSite else -1,
		"candidate_index": candidate_index,
		"candidate_total": candidate_total,
	}
	EventBus.challenge_prompt_requested.emit(request_id, prompt, PROMPT_TIMEOUT)
	var answer: Variant = await await_decision(
		EventBus.challenge_prompt_resolved, request_id, false, PROMPT_TIMEOUT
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
		request_id, actor.display_name, options, TACTICAL_TIMEOUT
	)
	var answer: Variant = await await_decision(
		EventBus.challenge_tactical_resolved, request_id, "", TACTICAL_TIMEOUT
	)
	if String(answer).is_empty():
		return CheatActionData.ACTION_NONE
	return action_id_of(String(answer))
