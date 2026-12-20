extends SceneTree
## 棋盘几何冒烟测试：验证 24 格、闭环、坐标唯一、跨圈寻路。
## 运行：godot --headless --path <project> --script res://tests/board_smoke_test.gd

func _initialize() -> void:
	var tiles: Array[TileConfig] = BoardGenerator.create_loop_board(6)
	var failed: bool = false

	if tiles.size() != 24:
		printerr("[FAIL] 期望 24 格，实际 ", tiles.size())
		failed = true

	# 闭环：从 0 沿 next_tile_id 走 24 步应回到 0，且每步 id 连续
	var cursor: int = 0
	for i in range(24):
		if tiles[cursor].tile_id != i:
			printerr("[FAIL] 第 ", i, " 步落在 tile_id=", tiles[cursor].tile_id)
			failed = true
			break
		cursor = tiles[cursor].next_tile_id
	if cursor != 0:
		printerr("[FAIL] 未闭环，终点 tile_id=", cursor)
		failed = true

	# 坐标唯一（无重叠）
	var seen: Dictionary = {}
	for tile in tiles:
		if seen.has(tile.board_position):
			printerr("[FAIL] 坐标重叠于 ", tile.board_position)
			failed = true
		seen[tile.board_position] = true
	if seen.size() != 24:
		printerr("[FAIL] 唯一坐标数=", seen.size())
		failed = true

	# 跨圈寻路：21 号格掷 5 点 -> 22,23,0,1,2
	var path: Array[int] = []
	cursor = 21
	for _i in range(5):
		cursor = tiles[cursor].next_tile_id
		path.append(cursor)
	var expected: Array[int] = [22, 23, 0, 1, 2]
	if path != expected:
		printerr("[FAIL] 跨圈路径错误: ", path)
		failed = true

	if failed:
		quit(1)
	else:
		print("[PASS] 棋盘测试：24 格 / 闭环 / 坐标唯一 / 跨圈寻路均正常")
		quit(0)
