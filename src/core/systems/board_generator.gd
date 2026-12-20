class_name BoardGenerator
extends RefCounted
## 程序化生成单环等轴测棋盘。
## 24 格 = 玩家商店格(0) + 青柠商店格(12) + 2 监狱(6/18) + 20 地产。
## 0/12 原为双起点，现已改为 SHOP 型商店格：出生不触发，掷骰走入时进店。
## 发薪仍只认 0 号格（保留既有「途经起点发薪」数值），12 号仅作青柠出生点，不重复领薪。
## 3 / 15 号格作为中段高价值地产保留，街区分组与 Phase 2 完全一致。
##
## 【DirA 美术接入】board_position 现在是 BoardView 内部的 1x 局部坐标（顶面菱形几何中心），
## 屏幕偏移由 BoardView.position=(640,164) 与 scale=2 承担，与美术规范 grid_to_local 完全一致。

const TILE_W: float = 64.0
const TILE_H: float = 32.0
## 局部坐标原点即起点格 (0,0)；屏幕锚点见 main_game.tscn 的 BoardView.position。
const BOARD_ORIGIN: Vector2 = Vector2.ZERO

const COLOR_START: Color = Color(1.0, 0.843, 0.0, 1.0)
const COLOR_REST: Color = Color(0.72, 0.92, 0.72, 1.0)   # 保留兼容旧地图
const COLOR_CHANCE: Color = Color(0.63, 0.36, 0.86, 1.0) # 命运格：紫色
const COLOR_PRISON: Color = Color(1.0, 0.55, 0.35, 1.0) # 监狱格：珊瑚橙

## 8 个街区组的代表色（同色即同组，便于玩家识别垄断）。
const GROUP_COLORS: Array[Color] = [
	Color(0.98, 0.78, 0.78, 1.0),
	Color(0.98, 0.88, 0.68, 1.0),
	Color(0.98, 0.96, 0.70, 1.0),
	Color(0.76, 0.94, 0.76, 1.0),
	Color(0.72, 0.90, 0.96, 1.0),
	Color(0.78, 0.82, 0.98, 1.0),
	Color(0.88, 0.78, 0.97, 1.0),
	Color(0.96, 0.82, 0.88, 1.0),
]

## 特殊功能格分布：0/12 双商店格（同时是双方出生点），6/18 监狱；当前地图无命运格。
const HUMAN_START_TILE_ID: int = 0
const RIVAL_START_TILE_ID: int = 12
## 兼容旧引用：出生点 ID 仍是 0/12，但格型已改为 SHOP。
const START_TILE_IDS: Array[int] = [0, 12]
const SHOP_TILE_IDS: Array[int] = [0, 12]
const CHANCE_TILE_IDS: Array[int] = []  # 保留常量兼容外部引用；当前地图不设命运格
const PRISON_TILE_IDS: Array[int] = [6, 18]

## side_length = 每条边的格子数；默认 6 -> 7x7 外框 -> 24 格。
static func create_loop_board(side_length: int = 6) -> Array[TileConfig]:
	var total: int = side_length * 4
	var cells: Array[Vector2i] = _build_perimeter_cells(side_length)
	var board: Array[TileConfig] = []
	var property_count: int = 0
	var total_properties: int = total - START_TILE_IDS.size() - CHANCE_TILE_IDS.size() - PRISON_TILE_IDS.size()

	for i in range(total):
		var cell: Vector2i = cells[i]
		var config := TileConfig.new()
		config.tile_id = i
		config.next_tile_id = (i + 1) % total
		config.board_position = grid_to_local(cell.x, cell.y)

		if SHOP_TILE_IDS.has(i):
			config.tile_type = TileConfig.TileType.SHOP
			config.tile_name = "卡牌商店" if i == HUMAN_START_TILE_ID else "青柠商店"
			config.tile_color = COLOR_START
		elif CHANCE_TILE_IDS.has(i):
			config.tile_type = TileConfig.TileType.CHANCE
			config.tile_name = "命运"
			config.tile_color = COLOR_CHANCE
		elif PRISON_TILE_IDS.has(i):
			config.tile_type = TileConfig.TileType.PRISON
			config.tile_name = "监狱"
			config.tile_color = COLOR_PRISON
		else:
			config.tile_type = TileConfig.TileType.PROPERTY
			# 20 块地产均分为 8 个相邻街区组：3,2,3,2,3,2,3,2
			var group: int = int(float(property_count) * 8.0 / float(total_properties)) + 1
			var price: int = 800 + int(round(float(property_count) * 1600.0 / float(total_properties - 1)))
			config.street_group = group
			config.base_price = price
			config.upgrade_cost = int(round(float(price) * 0.6))
			config.tolls = [
				int(round(float(price) * 0.25)),
				int(round(float(price) * 0.75)),
				int(round(float(price) * 1.8)),
				int(round(float(price) * 3.6)),
			]
			config.tile_name = "地块 #" + str(i) + "（街区" + str(group) + "）"
			config.tile_color = GROUP_COLORS[(group - 1) % GROUP_COLORS.size()]
			property_count += 1

		board.append(config)

	return board

## 顺时针取正方形外框上的整数网格坐标，去重后 4n - 4 个。
static func _build_perimeter_cells(side_length: int) -> Array[Vector2i]:
	var n: int = side_length + 1
	var cells: Array[Vector2i] = []

	for x in range(n):
		cells.append(Vector2i(x, 0))
	for y in range(1, n):
		cells.append(Vector2i(n - 1, y))
	for x in range(n - 2, -1, -1):
		cells.append(Vector2i(x, n - 1))
	for y in range(n - 2, 0, -1):
		cells.append(Vector2i(0, y))

	return cells

## 【DirA 坐标契约】逻辑网格 (i,j) -> BoardView 内部 1x 局部坐标。
## 返回值即该格顶面 64x32 菱形的精确几何中心；BoardView 施加 2x 缩放与 (640,164) 屏幕偏移。
## (0,0) -> 屏幕 (640,164)，环心 (3,3) -> (640,356) 正好环绕底图中央鎏金紫光喷泉。
static func grid_to_local(i: int, j: int) -> Vector2:
	return Vector2(
		float(i - j) * (TILE_W * 0.5),
		float(i + j) * (TILE_H * 0.5)
	)
