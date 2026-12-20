class_name TileConfig
extends Resource
## 单个棋盘的静态配置（Resource，便于 Phase 3 直接存为 .tres 地图）。
## Phase 2 起经济字段正式启用；保留 next_tile_id / board_position / tile_color 供 Phase 1 寻路与渲染。

enum TileType {
	START,     # 起点：途经发放工资
	PROPERTY,  # 可购买地产
	REST,      # 街角休息格：无事发生（Phase 3 默认棋盘不再使用，保留兼容旧地图）
	CHANCE,    # 命运格：踩中随机抽取奖惩事件
	PRISON,    # 监狱禁足格：踩中后下一回合跳过行动
	SHOP       # 商店格：出生不触发，掷骰走入（停留）时进入卡牌商店
}

@export var tile_id: int = 0
@export var tile_name: String = "未命名地块"
@export var tile_type: TileType = TileType.PROPERTY

## 单环棋盘后继格 ID（保留 Phase 1 寻路接口）。
@export var next_tile_id: int = 0

## 表现层坐标（2.5D 等轴测世界偏移）。
@export var board_position: Vector2 = Vector2.ZERO

## 白盒渲染颜色；同街区共用同色，便于识别垄断组。
@export var tile_color: Color = Color.WHITE

# --- 地产经济属性 ---
@export var street_group: int = 0          # 街区组 ID（1~8），相邻 2~3 块为一组
@export var base_price: int = 1000
@export var upgrade_cost: int = 600
@export var tolls: Array[int] = [250, 750, 1800, 3600]  # building_level 0~3 对应过路费
