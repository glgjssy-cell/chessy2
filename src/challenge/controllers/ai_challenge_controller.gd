class_name AIChallengeController
extends ParticipantController
## 规则型 AI：路过对手时必定发起挑战（本作 AI 仅青柠一人）；
## 战术窗口按点数差与攻击性决定重投 / 施压 / 弃权。

@export_range(0.0, 1.0) var aggression: float = 0.65

func ask_initiate_challenge(
	_mover: PlayerState,
	_target: PlayerState,
	_tile: Object
) -> bool:
	await get_tree().create_timer(0.35).timeout
	# 规则：青柠路过任何可挑战对手都会发起挑战，不再因路费风险或收益不足而放行。
	return true

func ask_tactical_action(
	ctx: ChallengeContext,
	actor: PlayerState,
	is_leader: bool,
	pressed: bool,
	options: Array[String]
) -> StringName:
	await get_tree().create_timer(0.35).timeout

	var ids: Array[StringName] = []
	for entry: String in options:
		ids.append(action_id_of(entry))

	if is_leader:
		if ids.has(CheatActionData.ACTION_PRESS) and randf() < aggression:
			return CheatActionData.ACTION_PRESS
		return CheatActionData.ACTION_NONE

	# 落后方：被翻倍施压且差距悬空时倾向止损；否则尽量重投翻盘。
	if pressed:
		var gap: int = absi(int(ctx.get_meta("atk_total", 0)) - int(ctx.get_meta("def_total", 0)))
		if gap >= 5 and ids.has(CheatActionData.ACTION_FORFEIT) and randf() < 0.7:
			return CheatActionData.ACTION_FORFEIT
	if ids.has(CheatActionData.ACTION_REROLL) and randf() < 0.45 + aggression * 0.3:
		return CheatActionData.ACTION_REROLL
	return CheatActionData.ACTION_NONE
