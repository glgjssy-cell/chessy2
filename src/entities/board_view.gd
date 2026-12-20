class_name BoardView
extends Node2D
## 棋盘表现层：只负责「把数据画出来」和「播放移动动画」。
## 与逻辑层的唯一接口是 EventBus 信号，不反向引用状态机。
## Phase 3：路障标记同步 + 路障卡选格模式（高亮可放置格、左键拾取、右键取消）。
## 【DirA 美术接入】内部 1x 局部坐标 + 2x 缩放；地块/建筑/棋子统一挂 ObjectsLayer 开启 Y-Sort。

const TILE_SCENE: PackedScene = preload("res://scenes/entities/tile_node.tscn")
const PAWN_SCENE: PackedScene = preload("res://scenes/entities/pawn_actor.tscn")

var tile_nodes: Dictionary = {}   # tile_id (int) -> TileNode
var pawn_actors: Dictionary = {}  # player_id (int) -> PawnActor
var _roadblock_tiles: Dictionary = {}  # tile_id -> true
var _select_mode: bool = false

## 同格错位：P1 左上、P2 右下；脚底 (16,42) 阴影中心即格子顶面中心，无需额外 Y 位移。
const PAWN_SLOT_P1: Vector2 = Vector2(-7.0, -3.0)
const PAWN_SLOT_P2: Vector2 = Vector2(7.0, 3.0)

@onready var _objects_root: Node2D = $ObjectsLayer

func _ready() -> void:
	EventBus.pawn_move_requested.connect(_on_pawn_move_requested)
	EventBus.pawn_emotion_requested.connect(_on_pawn_emotion_requested)
	EventBus.turn_started.connect(_on_turn_started_pawns)
	EventBus.tile_ownership_updated.connect(_on_tile_ownership_updated)
	EventBus.tile_roadblock_updated.connect(_on_tile_roadblock_updated)
	EventBus.roadblock_select_mode_changed.connect(_on_select_mode_changed)
	EventBus.pawn_teleport_requested.connect(_on_pawn_teleport_requested)
	set_process_unhandled_input(true)

## Phase 2：地产归属/等级变化时同步刷新对应地块表现。
func _on_tile_ownership_updated(
	tile_id: int, owner_id: int, building_level: int, owner_color: Color
) -> void:
	if not tile_nodes.has(tile_id):
		return
	var tile: TileNode = tile_nodes[tile_id] as TileNode
	if tile != null:
		tile.update_ownership_view(owner_id, building_level, owner_color)

## Phase 3：路障放置 / 触发后清除，刷新天鹅绒封街护栏。
func _on_tile_roadblock_updated(tile_id: int, has_roadblock: bool) -> void:
	_roadblock_tiles[tile_id] = has_roadblock
	if not tile_nodes.has(tile_id):
		return
	var tile: TileNode = tile_nodes[tile_id] as TileNode
	if tile != null:
		tile.update_roadblock_view(has_roadblock)
	# 选格模式中刚被占用的格子立刻取消高亮
	if _select_mode and has_roadblock:
		tile.set_selectable(false)

func build_board(configs: Array[TileConfig], players: Array[PlayerState]) -> void:
	for config in configs:
		var tile: TileNode = TILE_SCENE.instantiate() as TileNode
		# 必须先入树再 setup：@onready 子节点只有在 add_child 后才被解析
		_objects_root.add_child(tile)
		tile.setup(config)
		tile.tile_clicked.connect(_on_tile_clicked)
		tile_nodes[config.tile_id] = tile

	var start_pos: Vector2 = configs[0].board_position if not configs.is_empty() else Vector2.ZERO
	for player in players:
		var pawn: PawnActor = PAWN_SCENE.instantiate() as PawnActor
		var label: String = "AI" if player.is_ai else "P" + str(player.player_id)
		# 同格对角错位，2x 缩放后屏幕间距约 28px，Y-Sort 决定前后遮挡。
		var slot: Vector2 = PAWN_SLOT_P1 if player.player_id == 1 else PAWN_SLOT_P2
		_objects_root.add_child(pawn)
		pawn.setup(player.player_id, player.pawn_color, label, slot)
		pawn.position = start_pos + slot
		pawn_actors[player.player_id] = pawn

## 收到移动请求 -> 把 tile_id 路径翻译成坐标路径 -> 播放动画 -> 回发完成信号。
func _on_pawn_move_requested(player_id: int, path_ids: Array[int]) -> void:
	if not pawn_actors.has(player_id):
		push_warning("BoardView: 未找到棋子 player_id=" + str(player_id))
		return

	var pawn: PawnActor = pawn_actors[player_id]
	var positions: Array[Vector2] = []
	for tile_id in path_ids:
		if tile_nodes.has(tile_id):
			positions.append(tile_nodes[tile_id].position)

	var final_tile_id: int = path_ids.back() if not path_ids.is_empty() else 0
	await pawn.move_along_path(positions)
	EventBus.pawn_move_completed.emit(player_id, final_tile_id)

## 挑战击退 / 入狱后的棋子瞬时归位，保持像素小人整数坐标与 NEAREST 过滤。
func _on_pawn_teleport_requested(player_id: int, tile_id: int, _reason: String) -> void:
	if not pawn_actors.has(player_id) or not tile_nodes.has(tile_id):
		return
	var pawn: PawnActor = pawn_actors[player_id] as PawnActor
	var tile: TileNode = tile_nodes[tile_id] as TileNode
	if pawn == null or tile == null:
		return
	pawn.position = tile.position + pawn.slot_offset
	pawn.update_facing_by_delta(Vector2.ZERO)

## 回合结算情绪演出：happy / shock 播放 1.1s 后自动回 idle；*_hold 持续到下一回合。
func _on_pawn_emotion_requested(player_id: int, emotion: String) -> void:
	if not pawn_actors.has(player_id):
		return
	var pawn: PawnActor = pawn_actors[player_id] as PawnActor
	if pawn == null:
		return
	match emotion:
		"happy", "happy_hold":
			pawn.play_happy()
		"shock", "shock_hold":
			pawn.play_shock()
		_:
			pawn.play_idle()
	if emotion.ends_with("_hold"):
		return
	await get_tree().create_timer(1.1).timeout
	if is_instance_valid(pawn) and pawn_actors.get(player_id) == pawn:
		pawn.play_idle()

func _on_turn_started_pawns(_player_id: int, _player_name: String, _is_ai: bool) -> void:
	for pawn in pawn_actors.values():
		var actor: PawnActor = pawn as PawnActor
		if actor != null:
			actor.play_idle()

# -----------------------------------------------------------------------------
# Phase 3：路障选格模式
# -----------------------------------------------------------------------------

func _on_select_mode_changed(active: bool) -> void:
	_select_mode = active
	for tile_id in tile_nodes.keys():
		var tile: TileNode = tile_nodes[tile_id] as TileNode
		if tile == null:
			continue
		var blocked: bool = bool(_roadblock_tiles.get(tile_id, false))
		tile.set_selectable(active and not blocked)

func _on_tile_clicked(tile_id: int) -> void:
	if not _select_mode:
		return
	_exit_select_mode()
	EventBus.roadblock_target_picked.emit(tile_id)

func _unhandled_input(event: InputEvent) -> void:
	if not _select_mode:
		return
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			_exit_select_mode()

func _exit_select_mode() -> void:
	if not _select_mode:
		return
	_on_select_mode_changed(false)
	EventBus.roadblock_select_mode_changed.emit(false)
