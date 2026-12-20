extends SceneTree
## Phase 2 纯逻辑冒烟测试：棋盘属性分配、经济买卖升级、垄断翻倍、破产、规则数量。
## 运行：godot --headless --path <project> --script res://tests/economy_smoke_test.gd

func _initialize() -> void:
	var failed: bool = false
	var configs: Array[TileConfig] = BoardGenerator.create_loop_board(6)

	var shops: int = 0
	var chances: int = 0
	var prisons: int = 0
	var properties: int = 0
	var groups: Dictionary = {}
	var min_price: int = 999999
	var max_price: int = 0
	for config in configs:
		match config.tile_type:
			TileConfig.TileType.SHOP:
				shops += 1
			TileConfig.TileType.CHANCE:
				chances += 1
			TileConfig.TileType.PRISON:
				prisons += 1
			TileConfig.TileType.PROPERTY:
				properties += 1
				groups[config.street_group] = true
				min_price = mini(min_price, config.base_price)
				max_price = maxi(max_price, config.base_price)

	if shops != 2 or chances != 0 or prisons != 2 or properties != 20:
		printerr("[FAIL] 格型数量错误 shop=", shops, " chance=", chances,
			" prison=", prisons, " prop=", properties)
		failed = true
	# 0/12 现为双商店格（出生点），6/18 为监狱。
	if (configs[0].tile_type != TileConfig.TileType.SHOP
		or configs[12].tile_type != TileConfig.TileType.SHOP
		or configs[6].tile_type != TileConfig.TileType.PRISON
		or configs[18].tile_type != TileConfig.TileType.PRISON):
		printerr("[FAIL] 特殊格位置错误：0/12 应为商店格，6/18 应为监狱")
		failed = true
	if groups.size() != 8 or min_price != 800 or max_price != 2400:
		printerr("[FAIL] 街区/地价错误 groups=", groups.size(), " price=", min_price, "~", max_price)
		failed = true

	# 运行时数据与玩家
	var board_data: Dictionary = {}
	var runtimes: Dictionary = {}
	for config in configs:
		board_data[config.tile_id] = config
		runtimes[config.tile_id] = TileRuntime.new(config.tile_id)

	var p1: PlayerState = PlayerState.new(1, "P1", false, Color.RED, 0)
	var p2: PlayerState = PlayerState.new(2, "AI", true, Color.BLUE, 0)
	var players: Array[PlayerState] = []
	players.append(p1)
	players.append(p2)

	# 注意：自定义主循环脚本编译期看不到 Autoload 标识符；EconomySystem 必须 load() 延迟加载，
	# 否则会因依赖脚本提前编译而报 "Identifier not found: EventBus"。
	var economy_script: GDScript = load("res://src/core/systems/economy_system.gd") as GDScript
	var economy: Object = economy_script.new()
	economy.set("players", players)

	# 购入 + 升级
	var target: TileConfig = configs[1]
	var cash_before: int = p1.cash
	if not bool(economy.call("buy_property", p1, target, runtimes[1])):
		printerr("[FAIL] 购地失败")
		failed = true
	if p1.cash != cash_before - target.base_price or runtimes[1].owner_id != 1:
		printerr("[FAIL] 购地扣款或归属错误")
		failed = true
	if not bool(economy.call("upgrade_property", p1, target, runtimes[1])) or runtimes[1].building_level != 1:
		printerr("[FAIL] 升级失败")
		failed = true

	# 同街区垄断翻倍：买齐 street_group == 1 的地产
	var group_tiles: Array[TileConfig] = []
	for config in configs:
		if config.tile_type == TileConfig.TileType.PROPERTY and config.street_group == 1:
			group_tiles.append(config)
	for config in group_tiles:
		if runtimes[config.tile_id].owner_id == -1:
			economy.call("buy_property", p1, config, runtimes[config.tile_id])
	var toll: int = int(economy.call(
		"calculate_toll", group_tiles[0], runtimes[group_tiles[0].tile_id], board_data, runtimes
	))
	var level: int = runtimes[group_tiles[0].tile_id].building_level
	var expected_toll: int = group_tiles[0].tolls[level] * 2
	if toll != expected_toll:
		printerr("[FAIL] 垄断翻倍错误 toll=", toll, " expected=", expected_toll)
		failed = true

	# 破产标记
	if bool(economy.call("deduct_cash", p2, p2.cash + 1, "测试破产")) or not p2.is_bankrupt:
		printerr("[FAIL] 破产标记未生效")
		failed = true

	# 对话规则数量与触发类型覆盖
	var rules: Array[DialogueRule] = PresetDialogues.build_demo_rules("青柠")
	if rules.size() < 10:
		printerr("[FAIL] 对话规则不足 10 条")
		failed = true

	if failed:
		quit(1)
	else:
		print("[PASS] 经济测试：24 格(2商店/0命运/2监狱/20地产) / 买卖升级 / 垄断翻倍 / 破产 / 对话规则均正常")
		quit(0)
