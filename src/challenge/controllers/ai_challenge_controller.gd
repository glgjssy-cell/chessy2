class_name AIChallengeController
extends ParticipantController
## 规则型 AI：路过时把「停在当前格是买空地还是踩高价房」纳入截停权重；
## 战术窗口按点数差、手牌与攻击性决定重投 / 出千 / 施压 / 弃权。

@export_range(0.0, 1.0) var aggression: float = 0.65

func ask_initiate_challenge(
	mover: PlayerState,
	target: PlayerState,
	tile: Object
) -> bool:
	await get_tree().create_timer(0.35).timeout

	var toll_risk_penalty: float = 0.0
	if tile != null and tile.has_method("estimate_toll_for"):
		var toll: int = int(tile.estimate_toll_for(mover))
		if toll > 0:
			toll_risk_penalty = clampf(
				float(toll) / float(maxi(mover.cash, 1)), 0.0, 0.85
			)

	var loot_appeal: float = clampf(float(target.cash) / 1500.0, 0.1, 0.6)
	var empty_land_bonus: float = 0.0
	if tile != null and bool(tile.get("is_purchasable")) == true and tile.get_owner_id() == -1:
		empty_land_bonus = 0.25

	var score: float = aggression * 0.5 + loot_appeal + empty_land_bonus - toll_risk_penalty
	return score >= 0.55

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

	# 落后方：被翻倍施压且差距悬空时倾向止损；否则尽量重投 / 出千翻盘。
	if pressed:
		var gap: int = absi(int(ctx.get_meta("atk_total", 0)) - int(ctx.get_meta("def_total", 0)))
		if gap >= 5 and ids.has(CheatActionData.ACTION_FORFEIT) and randf() < 0.7:
			return CheatActionData.ACTION_FORFEIT
	if ids.has(CheatActionData.ACTION_TAROT) and randf() < aggression:
		return CheatActionData.ACTION_TAROT
	if ids.has(CheatActionData.ACTION_REROLL) and randf() < 0.45 + aggression * 0.3:
		return CheatActionData.ACTION_REROLL
	return CheatActionData.ACTION_NONE
