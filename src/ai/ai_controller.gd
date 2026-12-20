class_name AIController
extends RefCounted
## 规则型 AI 决策器：以安全金阈值为核心，升级再叠加意愿概率。

## 返回是否执行购买/升级。
## is_upgrade 为可选参数（Phase 1 规范签名的自然扩展），升级时额外掷意愿概率。
static func decide_buy_or_upgrade(
	ai_player: PlayerState,
	cost: int,
	profile: CharacterProfile,
	is_upgrade: bool = false
) -> bool:
	if ai_player.cash - cost < profile.min_reserve_cash:
		return false
	if is_upgrade and randf() > profile.upgrade_aggressiveness:
		return false
	return true

## Phase 3：掷骰前道具决策。返回空字典表示不用卡；
## 用卡时返回 { "card_id": String, "param": int }（param 语义同 CardSystem.use_card）。
## excitement > 60（青柠上头）时优先用路障拦截宿敌。
static func decide_pre_roll_card(
	ai: PlayerState,
	human: PlayerState,
	board_configs: Dictionary,
	tile_runtimes: Dictionary,
	excitement: int
) -> Dictionary:
	# 敌对优先：兴奋值 >60 时先考虑路障拦截
	if excitement > 60 and ai.hand_cards.has(CardSystem.ID_ROADBLOCK):
		var hostile_block: int = _pick_roadblock_tile(
			human.current_tile_id, board_configs, tile_runtimes, ai
		)
		if hostile_block != -1:
			return {"card_id": CardSystem.ID_ROADBLOCK, "param": hostile_block}

	# 免租护盾：前方 6 格内有 2 块以上人类地产
	if ai.hand_cards.has(CardSystem.ID_RENT_SHIELD) and not ai.has_rent_shield:
		var human_land_count: int = 0
		for tile_id in _forward_tiles(ai.current_tile_id, 6, board_configs):
			var runtime: TileRuntime = tile_runtimes.get(tile_id) as TileRuntime
			if runtime != null and runtime.owner_id == human.player_id:
				human_land_count += 1
		if human_land_count >= 2:
			return {"card_id": CardSystem.ID_RENT_SHIELD, "param": -1}

	# 路障：常规积极拦截
	if ai.hand_cards.has(CardSystem.ID_ROADBLOCK):
		var block_tile: int = _pick_roadblock_tile(
			human.current_tile_id, board_configs, tile_runtimes, ai
		)
		if block_tile != -1:
			return {"card_id": CardSystem.ID_ROADBLOCK, "param": block_tile}

	# 遥控骰子：优先踩无主高价值空地，否则选一个避开监狱/人类收费房的安全步数
	if ai.hand_cards.has(CardSystem.ID_REMOTE_DICE) and ai.forced_dice_value == 0:
		var step: int = _pick_remote_dice_step(ai, human, board_configs, tile_runtimes)
		if step != 0:
			return {"card_id": CardSystem.ID_REMOTE_DICE, "param": step}

	return {}

## 沿 next_tile_id 推算前方 steps 步的落点 ID 列表。
static func _forward_tiles(start_id: int, steps: int, board_configs: Dictionary) -> Array[int]:
	var result: Array[int] = []
	var cursor: int = start_id
	for _i in range(steps):
		var cfg: TileConfig = board_configs.get(cursor) as TileConfig
		if cfg == null:
			break
		cursor = cfg.next_tile_id
		result.append(cursor)
	return result

## 选路障目标格：优先拦在 AI 自己的地产上，否则取前方第一个空格。
static func _pick_roadblock_tile(
	human_start_id: int,
	board_configs: Dictionary,
	tile_runtimes: Dictionary,
	ai: PlayerState
) -> int:
	var forward: Array[int] = _forward_tiles(human_start_id, 4, board_configs)
	var fallback: int = -1
	for tile_id in forward:
		var runtime: TileRuntime = tile_runtimes.get(tile_id) as TileRuntime
		if runtime == null or runtime.has_roadblock:
			continue
		if runtime.owner_id == ai.player_id:
			return tile_id
		if fallback == -1:
			fallback = tile_id
	return fallback

## 选遥控骰子点数：优先高价值无主空地，否则取避开监狱与人类收费房的首个安全步数。
static func _pick_remote_dice_step(
	ai: PlayerState,
	human: PlayerState,
	board_configs: Dictionary,
	tile_runtimes: Dictionary
) -> int:
	var safe_step: int = 0
	var steps: Array[int] = _forward_tiles(ai.current_tile_id, 6, board_configs)
	for i in range(steps.size()):
		var step: int = i + 1
		var tile_id: int = steps[i]
		var config: TileConfig = board_configs.get(tile_id) as TileConfig
		var runtime: TileRuntime = tile_runtimes.get(tile_id) as TileRuntime
		if config == null or runtime == null:
			continue

		var dangerous: bool = config.tile_type == TileConfig.TileType.PRISON
		if (config.tile_type == TileConfig.TileType.PROPERTY
			and runtime.owner_id == human.player_id and runtime.building_level >= 1):
			dangerous = true
		if dangerous:
			continue

		if (config.tile_type == TileConfig.TileType.PROPERTY
			and runtime.owner_id == -1 and config.base_price >= 1200
			and ai.cash - config.base_price >= 1500):
			return step
		if safe_step == 0:
			safe_step = step
	return safe_step
