class_name ChallengeTileSite
extends RefCounted
## 棋盘格适配层：把本工程「TileConfig + TileRuntime」拆分的格子包装成挑战系统使用的单一 tile 对象。
## 不修改任何既有格子类，仅供 ChallengeTargetFilter / AI 决策读取。

var tile_id: int = 0
var config: TileConfig
var runtime: TileRuntime
var board_data: Dictionary = {}
var tile_runtimes: Dictionary = {}

## 全局安全区：原起点(现商店格)保护格与监狱格。位于此处的角色在候选收集阶段被直接剔除。
var is_safe_zone: bool = false
var is_purchasable: bool = false

func _init(
	p_tile_id: int,
	p_board_data: Dictionary,
	p_tile_runtimes: Dictionary
) -> void:
	tile_id = p_tile_id
	board_data = p_board_data
	tile_runtimes = p_tile_runtimes
	config = p_board_data.get(tile_id) as TileConfig
	runtime = p_tile_runtimes.get(tile_id) as TileRuntime
	if config != null:
		is_safe_zone = (
			config.tile_type == TileConfig.TileType.START
			or config.tile_type == TileConfig.TileType.SHOP
			or config.tile_type == TileConfig.TileType.PRISON
		)
		is_purchasable = config.tile_type == TileConfig.TileType.PROPERTY

func get_owner_id() -> int:
	return runtime.owner_id if runtime != null else -1

## AI 路过决策用：停在本格要交多少过路费。
## 这里内联复刻 EconomySystem 的垄断翻倍规则，避免数据层反向依赖经济系统类。
func estimate_toll_for(_player: PlayerState) -> int:
	if config == null or runtime == null:
		return 0
	var level: int = clampi(runtime.building_level, 0, config.tolls.size() - 1)
	var base_toll: int = int(config.tolls[level])
	if runtime.owner_id == -1 or config.street_group == 0:
		return base_toll
	var group_count: int = 0
	var owned_count: int = 0
	for key: int in board_data.keys():
		var other: TileConfig = board_data[key] as TileConfig
		if other == null or other.street_group != config.street_group:
			continue
		group_count += 1
		var other_runtime: TileRuntime = tile_runtimes.get(key) as TileRuntime
		if other_runtime != null and other_runtime.owner_id == runtime.owner_id:
			owned_count += 1
	if group_count >= 2 and owned_count == group_count:
		return base_toll * 2
	return base_toll
