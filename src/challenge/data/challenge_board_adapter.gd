class_name ChallengeBoardAdapter
extends RefCounted
## 棋盘只读适配器：向挑战模块提供「格上玩家」「上一格」「格点包装」三类查询。
## 不持有场景节点，不改变任何既有棋盘数据。

var players: Array[PlayerState] = []
var board_data: Dictionary = {}
var tile_runtimes: Dictionary = {}

func setup(p_players: Array[PlayerState], p_board_data: Dictionary, p_tile_runtimes: Dictionary) -> void:
	players = p_players
	board_data = p_board_data
	tile_runtimes = p_tile_runtimes

func make_site(tile_id: int) -> ChallengeTileSite:
	return ChallengeTileSite.new(tile_id, board_data, tile_runtimes)

## 兼容 tile 对象与裸 tile_id 两种入参。
func get_players_on_tile(tile: Variant) -> Array:
	var tile_id: int = -1
	if tile is int:
		tile_id = tile
	elif tile != null and tile is ChallengeTileSite:
		tile_id = (tile as ChallengeTileSite).tile_id
	elif tile != null:
		tile_id = int(tile.get("tile_id"))
	var result: Array = []
	for player: PlayerState in players:
		if player != null and not player.is_bankrupt and player.current_tile_id == tile_id:
			result.append(player)
	return result

func get_previous_tile_id(tile_id: int) -> int:
	for key: int in board_data.keys():
		var cfg: TileConfig = board_data[key] as TileConfig
		if cfg != null and cfg.next_tile_id == tile_id:
			return cfg.tile_id
	return tile_id

## 击退移动：只改数据坐标，棋子视图由 EventBus.pawn_teleport_requested 同步。
func knockback(player: PlayerState, steps: int) -> void:
	for _i in range(maxi(0, steps)):
		player.current_tile_id = get_previous_tile_id(player.current_tile_id)
	EventBus.pawn_teleport_requested.emit(player.player_id, player.current_tile_id, "knockback")

## 战败入狱：从当前格的下一格沿 next_tile_id 向前遍历，进入第一座监狱（可跨圈）。
## 不包含出发格本身；棋盘无监狱时返回 -1 且不移动棋子。
func send_to_jail_tile(player: PlayerState) -> int:
	var jail_tile_id: int = find_next_prison_tile(player.current_tile_id)
	if jail_tile_id >= 0:
		player.current_tile_id = jail_tile_id
		EventBus.pawn_teleport_requested.emit(player.player_id, jail_tile_id, "jail")
	return jail_tile_id

func find_next_prison_tile(from_tile_id: int) -> int:
	var cursor: int = from_tile_id
	for _i: int in range(board_data.size()):
		var cfg: TileConfig = board_data.get(cursor) as TileConfig
		if cfg == null:
			return -1
		cursor = cfg.next_tile_id
		var next_cfg: TileConfig = board_data.get(cursor) as TileConfig
		if next_cfg == null:
			return -1
		if next_cfg.tile_type == TileConfig.TileType.PRISON:
			return cursor
	return -1
