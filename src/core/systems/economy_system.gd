class_name EconomySystem
extends RefCounted
## 纯逻辑经济系统：现金增减、买卖升级、过路费与垄断加成、破产标记。
## 不依赖任何场景节点；所有 UI 反馈通过 EventBus 发射。

var players: Array[PlayerState] = []

## 增加现金并广播变动。
func add_cash(player: PlayerState, amount: int, reason: String) -> void:
	var old_cash: int = player.cash
	player.cash += amount
	EventBus.money_changed.emit(player.player_id, old_cash, player.cash, reason)

## 扣减现金并广播变动；扣成负数即标记破产，返回 false 表示触发破产。
func deduct_cash(player: PlayerState, amount: int, reason: String) -> bool:
	var old_cash: int = player.cash
	player.cash -= amount
	EventBus.money_changed.emit(player.player_id, old_cash, player.cash, reason)
	if player.cash < 0:
		player.is_bankrupt = true
		return false
	return true

## 计算过路费：基础租金取 building_level 对应档位；
## 若同一 street_group 的地产全部归同一人且数量 >= 2，则翻倍。
func calculate_toll(
	config: TileConfig,
	runtime: TileRuntime,
	all_configs: Dictionary,
	all_runtimes: Dictionary
) -> int:
	var level: int = clampi(runtime.building_level, 0, config.tolls.size() - 1)
	var base_toll: int = config.tolls[level]
	if runtime.owner_id == -1 or config.street_group == 0:
		return base_toll

	var group_count: int = 0
	var owned_count: int = 0
	for tile_id in all_configs.keys():
		var other_config: TileConfig = all_configs[tile_id] as TileConfig
		if other_config == null or other_config.street_group != config.street_group:
			continue
		group_count += 1
		var other_runtime: TileRuntime = all_runtimes[tile_id] as TileRuntime
		if other_runtime != null and other_runtime.owner_id == runtime.owner_id:
			owned_count += 1

	if group_count >= 2 and owned_count == group_count:
		return base_toll * 2
	return base_toll

## 购入无主地产。
func buy_property(player: PlayerState, config: TileConfig, runtime: TileRuntime) -> bool:
	if runtime.owner_id != -1 or player.cash < config.base_price:
		return false
	if not deduct_cash(player, config.base_price, "购入 " + config.tile_name):
		return false
	runtime.owner_id = player.player_id
	runtime.building_level = 0
	player.owned_tile_ids.append(config.tile_id)
	EventBus.tile_ownership_updated.emit(
		config.tile_id, player.player_id, runtime.building_level, player.pawn_color
	)
	return true

## 升级自有地产（0 级空地 -> 1~3 级房屋）。
func upgrade_property(player: PlayerState, config: TileConfig, runtime: TileRuntime) -> bool:
	if runtime.owner_id != player.player_id:
		return false
	if runtime.building_level >= 3 or player.cash < config.upgrade_cost:
		return false
	if not deduct_cash(player, config.upgrade_cost, "升级 " + config.tile_name):
		return false
	runtime.building_level += 1
	EventBus.tile_ownership_updated.emit(
		config.tile_id, player.player_id, runtime.building_level, player.pawn_color
	)
	return true

## 破产清算：收回该玩家全部地产。
func liquidate(player: PlayerState, all_runtimes: Dictionary) -> void:
	for tile_id in player.owned_tile_ids:
		var runtime: TileRuntime = all_runtimes[tile_id] as TileRuntime
		if runtime != null:
			runtime.reset_ownership()
			EventBus.tile_ownership_updated.emit(tile_id, -1, 0, Color.WHITE)
	player.owned_tile_ids.clear()

## 按 player_id 找出玩家，供 UI 显示归属色等场景使用。
func find_player(player_id: int) -> PlayerState:
	for player in players:
		if player.player_id == player_id:
			return player
	return null
