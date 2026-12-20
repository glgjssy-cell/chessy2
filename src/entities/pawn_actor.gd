class_name PawnActor
extends BoardPawnActor
## 兼容 BoardView 原有接口的棋子外壳：切帧/朝向/步进全部继承 BoardPawnActor。
## 旧版 Polygon2D 立牌与 Label 已由精灵表替代，player.pawn_color 仅作为阵营色数据保留。

var player_id: int = 0
## 同格多棋子错位：P1 左上、P2 右下，配合 ObjectsLayer 的 Y-Sort 自动前后遮挡。
var slot_offset: Vector2 = Vector2.ZERO
var faction_color: Color = Color.WHITE


func setup(p_player_id: int, p_color: Color, _p_label: String, p_slot_offset: Vector2) -> void:
	player_id = p_player_id
	faction_color = p_color
	slot_offset = p_slot_offset
	use_player_sheet(player_id)


## 逐格跳步：每格 0.20s 线性偏二次缓出，播放 jump 蓄力/腾空两帧后回 idle。
func move_along_path(target_positions: Array[Vector2]) -> void:
	for pos in target_positions:
		await step_to_tile(pos + slot_offset)
