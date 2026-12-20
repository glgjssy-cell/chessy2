extends SceneTree
## 商店系统冒烟测试：格型、权重货架、资金/手牌/售罄拦截、空池安全跳过、AI 空白格放行。
## 运行：godot --headless --path <project> --script res://tests/shop_smoke_test.gd

const REJECT_NONE: int = 0
const REJECT_INVALID_SLOT: int = 1
const REJECT_ALREADY_SOLD: int = 2
const REJECT_NOT_ENOUGH_MONEY: int = 3
const REJECT_HAND_FULL: int = 4

func _initialize() -> void:
	var failed: bool = false

	# 1. 0/12 格必须是 SHOP。
	var configs: Array[TileConfig] = BoardGenerator.create_loop_board(6)
	if (configs[0].tile_type != TileConfig.TileType.SHOP
		or configs[12].tile_type != TileConfig.TileType.SHOP):
		printerr("[FAIL] 0/12 应为商店格")
		failed = true

	# 2. 装配服务 / 经济 / 玩家（运行期 load，避免自定义主循环编译期 autoload 依赖）。
	var service_script: GDScript = load("res://src/shop/shop_service.gd") as GDScript
	var service: Object = service_script.new()
	var economy_script: GDScript = load("res://src/core/systems/economy_system.gd") as GDScript
	var economy: Object = economy_script.new()
	# 自定义主循环脚本编译期看不到 Autoload，CardSystem 也需运行期 load。
	var card_script: GDScript = load("res://src/core/systems/card_system.gd") as GDScript
	var max_hand: int = int(card_script.get_script_constant_map()["MAX_HAND_SIZE"])
	var human: PlayerState = PlayerState.new(1, "P1", false, Color.RED, 0)
	var players: Array[PlayerState] = [human]
	economy.set("players", players)
	service.set("economy", economy)

	var pool: Array = []
	for path: String in [
		"res://resources/shop/shop_remote_dice.tres",
		"res://resources/shop/shop_roadblock.tres",
		"res://resources/shop/shop_rent_shield.tres",
		"res://resources/shop/shop_wheel_of_fortune.tres",
	]:
		pool.append(load(path))
	# 直接向服务的 typed array 追加，避免 Object.set() 对 typed array 的赋值转换问题。
	var typed_pool: Array = service.get("shop_card_pool")
	for item in pool:
		typed_pool.append(item)

	# 3. 货架生成。
	var shelf: Array = service.call("generate_shelf", 1.0)
	if shelf.size() != 3:
		printerr("[FAIL] 货架槽位数错误 -> ", shelf.size(),
			" pool=", pool.size(), " typed_pool=", typed_pool.size(),
			" first_type=", (pool[0].get_class() if pool.size() > 0 else "none"))
		failed = true
		quit(1)
		return
	elif shelf[0].price <= 0 or shelf[0].card.card_id == "":
		printerr("[FAIL] 货架槽位数据非法")
		failed = true

	# 4. 资金不足拦截。
	human.cash = 0
	if int(service.call("try_purchase", human, shelf, 0)) != REJECT_NOT_ENOUGH_MONEY:
		printerr("[FAIL] 资金不足未拦截")
		failed = true
	if human.cash != 0 or not human.hand_cards.is_empty():
		printerr("[FAIL] 资金不足时状态被改动")
		failed = true

	# 5. 正常购买 + 售罄锁定。
	human.cash = 1000
	var price: int = shelf[0].price
	if int(service.call("try_purchase", human, shelf, 0)) != REJECT_NONE:
		printerr("[FAIL] 正常购买失败")
		failed = true
	if human.cash != 1000 - price or human.hand_cards.size() != 1 or not shelf[0].is_sold:
		printerr("[FAIL] 扣款/发牌/售罄标记错误 cash=", human.cash,
			" cards=", human.hand_cards.size(), " sold=", shelf[0].is_sold)
		failed = true
	if int(service.call("try_purchase", human, shelf, 0)) != REJECT_ALREADY_SOLD:
		printerr("[FAIL] 售罄槽位可重复购买")
		failed = true

	# 6. 手牌上限拦截。
	human.cash = 1000
	for _i: int in range(max_hand - human.hand_cards.size()):
		card_script.call("grant_card", human, "roadblock")
	if int(service.call("try_purchase", human, shelf, 1)) != REJECT_HAND_FULL:
		printerr("[FAIL] 手牌上限未拦截")
		failed = true

	# 7. 空池安全返回（同样直接操作 typed array）。
	typed_pool.clear()
	if not (service.call("generate_shelf", 1.0) as Array).is_empty():
		printerr("[FAIL] 空卡池仍生成货架")
		failed = true

	# 8. AI 踩商店格视为空白格：不弹 UI、不买卡。
	var tile_script: GDScript = load("res://src/shop/shop_tile.gd") as GDScript
	var shop_tile: Object = tile_script.new()
	var ai: PlayerState = PlayerState.new(2, "AI", true, Color.GREEN, 12)
	ai.cash = 1000
	shop_tile.call("resolve_landed", ai)
	if ai.hand_cards.size() != 0 or ai.cash != 1000:
		printerr("[FAIL] AI 不应在商店格消费或拿卡")
		failed = true

	if failed:
		quit(1)
	else:
		print("[PASS] 商店测试：格型 / 货架 / 扣款发牌 / 售罄 / 资金与手牌拦截 / 空池 / AI 放行均正常")
		quit(0)
