class_name StateLanded
extends TurnState
## 落点结算：特殊功能格 / 无主购买 / 自有升级 / 对手过路费 + 情感对话。
## Phase 3：监狱禁足、命运事件、免租护盾抵消、先对话后扣款（求情折扣）。

func enter(_context: Dictionary = {}) -> void:
	var p: PlayerState = fsm.get_active_player()
	var tile_id: int = p.current_tile_id
	var config: TileConfig = fsm.board_data.get(tile_id) as TileConfig
	var runtime: TileRuntime = fsm.tile_runtimes.get(tile_id) as TileRuntime

	if config == null or runtime == null:
		fsm.transition_to(&"StateTurnEnd")
		return

	match config.tile_type:
		TileConfig.TileType.PRISON:
			await _handle_prison(p)
			return
		TileConfig.TileType.CHANCE:
			await _handle_chance(p)
			return
		TileConfig.TileType.SHOP:
			await _handle_shop(p)
			return
		TileConfig.TileType.PROPERTY:
			pass
		_:
			# START / REST：无事发生
			fsm.transition_to(&"StateTurnEnd")
			return

	var continue_to_end: bool = true
	if runtime.owner_id == -1:
		await _handle_buy(p, config, runtime)
	elif runtime.owner_id == p.player_id:
		await _handle_upgrade(p, config, runtime)
	else:
		continue_to_end = await _handle_toll(p, config, runtime)

	if continue_to_end and fsm.current_state == self:
		fsm.transition_to(&"StateTurnEnd")

## 商店格：仅「掷骰走入并停留」触发（出生不经过本状态）。
## AI 当前按空白格放行；人类打开商店 UI 并 await 至关闭，保证回合不 soft-lock。
func _handle_shop(p: PlayerState) -> void:
	if fsm.shop_tile != null:
		await fsm.shop_tile.resolve_landed(p)
	if fsm.current_state != self:
		return
	fsm.transition_to(&"StateTurnEnd")

## 监狱格：走入即入狱，判定门槛重置为 5；下回合开始由 StateJailRoll 掷骰判定出狱。
## 【青柠例外】掷骰走入监狱格不入狱，按空白格放行并广播事件挂点（事件内容待设计）。
func _handle_prison(p: PlayerState) -> void:
	# 本作 AI 仅青柠一人，与商店格「青柠踩中视为空白格放行」的口径一致。
	# 事件尚未设计完成：先发射挂点信号，后续在信号接收侧接入事件内容即可。
	if p.is_ai:
		EventBus.qingning_prison_tile_landed.emit(p.player_id, p.current_tile_id)
		# 诱惑挂点 6：青柠走到监狱时概率陷害玩家入狱（概率触发，默认关闭）。
		await _try_seduction_frame_player(p)
		if fsm.current_state != self:
			return
		fsm.transition_to(&"StateTurnEnd")
		return

	p.enter_jail()
	EventBus.player_jail_status_updated.emit(p.player_id, true, p.jail_break_threshold)
	await DialogueManager.trigger_and_await(
		DialogueRule.TriggerType.PRISON_STAY,
		{"actor_is_ai": 1 if p.is_ai else 0}
	)
	if fsm.current_state != self:
		return
	fsm.transition_to(&"StateTurnEnd")

## 诱惑挂点 6：青柠踩监狱格时概率陷害一名在场人类玩家入狱。
func _try_seduction_frame_player(p: PlayerState) -> void:
	var result: Dictionary = await SeductionManager.maybe_trigger(
		SeductionManager.EVENT_PRISON_AI_FRAME_PLAYER,
		{"player_id": p.player_id, "tile_id": p.current_tile_id}
	)
	if not bool(result.get("succeeded", false)):
		return
	var victim: PlayerState = null
	for candidate: PlayerState in fsm.players:
		if candidate == null or candidate.is_ai or candidate.is_bankrupt:
			continue
		if candidate.is_in_jail or candidate.is_imprisoned or candidate.skip_turns > 0:
			continue
		victim = candidate
		break
	if victim == null:
		return
	victim.enter_jail()
	EventBus.player_jail_status_updated.emit(victim.player_id, true, victim.jail_break_threshold)
	EventBus.pawn_emotion_requested.emit(victim.player_id, "shock")
	EventBus.portrait_state_requested.emit("taunt_finger")

## 命运格：执行随机事件 -> 停留 1.2s 展示浮层 -> 吐槽 -> 破产检查。
func _handle_chance(p: PlayerState) -> void:
	var result: Dictionary = ChanceSystem.execute_random_chance(p, fsm.economy)
	await get_tree().create_timer(1.2).timeout
	if fsm.current_state != self:
		return
	await DialogueManager.trigger_and_await(
		DialogueRule.TriggerType.CHANCE_DRAWN,
		{"actor_is_ai": 1 if p.is_ai else 0}
	)
	if fsm.current_state != self:
		return
	if bool(result.get("player_bankrupted", false)) or p.is_bankrupt:
		fsm.transition_to(&"StateMatchOver")
	else:
		fsm.transition_to(&"StateTurnEnd")

## 情况 A：无主空地。
func _handle_buy(p: PlayerState, config: TileConfig, runtime: TileRuntime) -> void:
	if p.cash < config.base_price:
		# 玩家买不起空地：青柠后倾翘腿竖指嘲讽。
		if not p.is_ai:
			EventBus.portrait_state_requested.emit("taunt_finger")
			EventBus.pawn_emotion_requested.emit(2, "happy")
		return
	var accepted: bool = false
	if p.is_ai:
		await get_tree().create_timer(0.4).timeout
		if fsm.current_state != self:
			return
		accepted = AIController.decide_buy_or_upgrade(p, config.base_price, fsm.ai_profile, false)
	else:
		EventBus.property_decision_requested.emit(p.player_id, config.tile_id, false, config.base_price)
		accepted = bool(await EventBus.property_decision_made)

	if accepted and fsm.current_state == self and fsm.economy.buy_property(p, config, runtime):
		await DialogueManager.trigger_and_await(
			DialogueRule.TriggerType.PROPERTY_BOUGHT,
			{"actor_is_ai": 1 if p.is_ai else 0}
		)

## 情况 B：自有地产升级（最高 3 级）。
func _handle_upgrade(p: PlayerState, config: TileConfig, runtime: TileRuntime) -> void:
	if runtime.building_level >= 3 or p.cash < config.upgrade_cost:
		return
	var accepted: bool = false
	if p.is_ai:
		await get_tree().create_timer(0.4).timeout
		if fsm.current_state != self:
			return
		accepted = AIController.decide_buy_or_upgrade(p, config.upgrade_cost, fsm.ai_profile, true)
	else:
		EventBus.property_decision_requested.emit(p.player_id, config.tile_id, true, config.upgrade_cost)
		accepted = bool(await EventBus.property_decision_made)

	if accepted and fsm.current_state == self and fsm.economy.upgrade_property(p, config, runtime):
		await DialogueManager.trigger_and_await(
			DialogueRule.TriggerType.PROPERTY_BOUGHT,
			{"actor_is_ai": 1 if p.is_ai else 0}
		)
		# 青柠建成 3 级地标：对话结束后切俏皮比耶胜利立绘。
		if p.is_ai and runtime.building_level == 3 and fsm.current_state == self:
			EventBus.portrait_state_requested.emit("victory_peace")
			EventBus.pawn_emotion_requested.emit(p.player_id, "happy")

## 诱惑挂点 3：青柠踩中玩家地产时概率诱惑上贡地产；成功则地产划归青柠并免付本次过路费。
func _try_seduction_tribute_land(p: PlayerState, config: TileConfig, runtime: TileRuntime) -> bool:
	if not p.is_ai:
		return false
	var owner: PlayerState = fsm.find_player(runtime.owner_id)
	if owner == null or owner.is_ai:
		return false
	var result: Dictionary = await SeductionManager.maybe_trigger(
		SeductionManager.EVENT_TOLL_AI_TRIBUTE_LAND,
		{"player_id": p.player_id, "owner_id": owner.player_id, "tile_id": config.tile_id}
	)
	if not bool(result.get("succeeded", false)):
		return false
	# 地产易主：从原主人名下移除，划归青柠。
	owner.owned_tile_ids.erase(config.tile_id)
	if not p.owned_tile_ids.has(config.tile_id):
		p.owned_tile_ids.append(config.tile_id)
	runtime.owner_id = p.player_id
	EventBus.tile_ownership_updated.emit(
		config.tile_id, p.player_id, runtime.building_level, p.pawn_color
	)
	EventBus.portrait_state_requested.emit("smug")
	return true

## 情况 C：踩中对手地产。返回 false 表示已转入破产终局。
func _handle_toll(p: PlayerState, config: TileConfig, runtime: TileRuntime) -> bool:
	# 免租护盾：直接抵消本次全部过路费并消耗护盾
	if p.has_rent_shield:
		p.has_rent_shield = false
		EventBus.player_status_updated.emit(p.player_id, p.skip_turns, p.has_rent_shield)
		var shield_owner: PlayerState = fsm.find_player(runtime.owner_id)
		if shield_owner != null and shield_owner.is_ai:
			EventBus.portrait_state_requested.emit("taunt_finger")
			EventBus.pawn_emotion_requested.emit(shield_owner.player_id, "happy")
		EventBus.pawn_emotion_requested.emit(p.player_id, "happy")
		await DialogueManager.trigger_and_await(
			DialogueRule.TriggerType.CARD_USED_AGAINST,
			{"actor_is_ai": 1 if p.is_ai else 0}
		)
		if fsm.current_state != self:
			return false
		return true

	# 诱惑挂点 3：青柠走到玩家地产被收费时，概率诱惑上贡地产（地产易主并跳过过路费）。
	if await _try_seduction_tribute_land(p, config, runtime):
		return true

	var raw_toll: int = fsm.economy.calculate_toll(config, runtime, fsm.board_data, fsm.tile_runtimes)
	var pre_cash: int = p.cash
	var ratio: float = float(raw_toll) / float(maxi(pre_cash, 1))
	var owner: PlayerState = fsm.find_player(runtime.owner_id)

	# 付款方破防 / 收租方得意：棋盘小人先演，再走对话立绘。
	EventBus.pawn_emotion_requested.emit(p.player_id, "shock")
	if owner != null:
		EventBus.pawn_emotion_requested.emit(owner.player_id, "happy")

	# 先对话后扣款：选项可回传 discount_30
	var effect_tag: String = await DialogueManager.trigger_and_await(
		DialogueRule.TriggerType.TOLL_PAID,
		{"actor_is_ai": 1 if p.is_ai else 0, "toll_ratio": ratio}
	)
	if fsm.current_state != self:
		return false

	var actual_toll: int = raw_toll
	if effect_tag == "discount_30":
		actual_toll = int(float(raw_toll) * 0.7)
		# 求情让利：P1 喜悦，青柠回归常态温柔贴片。
		EventBus.portrait_state_requested.emit("touched")
		EventBus.pawn_emotion_requested.emit(p.player_id, "happy")
		if owner != null and owner.is_ai:
			EventBus.pawn_emotion_requested.emit(owner.player_id, "idle")
	elif owner != null and owner.is_ai and not p.is_ai and ratio >= 0.35:
		# 高额榨取：金额越夸张，姿势越张扬。
		EventBus.portrait_state_requested.emit(
			"victory_peace" if ratio >= 0.6 else "taunt_finger"
		)
	elif p.is_ai and p.cash < 1500:
		EventBus.portrait_state_requested.emit("panic")

	# 诱惑挂点 4：玩家被青柠收过路费时，概率诱惑双倍上交。
	if not p.is_ai and owner != null and owner.is_ai:
		var double_result: Dictionary = await SeductionManager.maybe_trigger(
			SeductionManager.EVENT_TOLL_PLAYER_DOUBLE,
			{
				"player_id": p.player_id,
				"owner_id": owner.player_id,
				"tile_id": config.tile_id,
				"base_toll": actual_toll,
			}
		)
		if bool(double_result.get("succeeded", false)):
			actual_toll *= 2
			EventBus.portrait_state_requested.emit("smug")

	if owner != null:
		fsm.economy.add_cash(owner, actual_toll, "收取过路费")
	var survived: bool = fsm.economy.deduct_cash(p, actual_toll, "支付过路费")

	if not survived:
		fsm.transition_to(&"StateMatchOver")
		return false
	return true
