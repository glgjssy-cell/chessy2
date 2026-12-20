class_name MainGame
extends Node2D
## 主场景入口：只做「数据生成 -> 注入 -> 启动」。
## Phase 2 增加经济系统、TileRuntime、AI 档案与对话规则的装配。
## Phase 3 增加道具卡初始发牌与兴奋值重置；状态机首状态仍为 StateTurnStart，掷骰前走 StatePreRoll。

@onready var board_view: BoardView = $BoardView
@onready var hud_panel: HudPanel = $HudPanel
@onready var challenge_layer: CanvasLayer = $ChallengeOverlayLayer
@onready var challenge_manager: ChallengeManager = $ChallengeOverlayLayer/ChallengeManager
@onready var shop_ui: ShopUI = $ShopOverlayLayer/ShopUI
@onready var fsm: TurnStateMachine = $TurnStateMachine

func _ready() -> void:
	randomize()
	# Autoload 不随场景重载重建，必须手动清理对话的 once / 冷却状态。
	DialogueManager.reset_session()

	# 1. 棋盘静态配置 + 运行时地产状态
	var configs: Array[TileConfig] = BoardGenerator.create_loop_board(6)
	var board_data: Dictionary = {}
	var tile_runtimes: Dictionary = {}
	for config in configs:
		board_data[config.tile_id] = config
		tile_runtimes[config.tile_id] = TileRuntime.new(config.tile_id)

	# 2. 玩家：P1 人类，P2 人格化对手「青柠」
	var players: Array[PlayerState] = []
	# 【DirA + Batch3】归属色与建筑屋顶遮罩调制色统一：P1 绯红珊瑚 #E84E5C / P2 青柠绿 #A8DC44。
	players.append(PlayerState.new(1, "Player 1", false, Color("#E84E5C"), 0))
	# 青柠从第 12 格（与起点同类的空白安全格）出生；玩家仍从第 0 格出生。
	var rival: PlayerState = PlayerState.new(
		2, "青柠", true, Color("#A8DC44"), BoardGenerator.RIVAL_START_TILE_ID
	)
	rival.character_id = "char_rival_qingning"
	players.append(rival)

	# 角色专属非对称骰：负债旅人高爆高风险 / 财阀对手高下限特权。
	players[0].challenge_die = load("res://resources/dice/die_vagabond.tres") as CustomDieResource
	rival.challenge_die = load("res://resources/dice/die_plutocrat.tres") as CustomDieResource

	# 3. 经济系统与 AI 档案
	var economy: EconomySystem = EconomySystem.new()
	economy.players = players
	var ai_profile: CharacterProfile = CharacterProfile.new()
	ai_profile.character_id = "char_rival_qingning"
	ai_profile.display_name = "青柠"
	ai_profile.min_reserve_cash = 1500
	ai_profile.upgrade_aggressiveness = 0.8

	# 3.5 商店系统装配：货架服务 + 落点结算器。
	# 卡牌暂用已有卡牌占位（ShopCardData.card_id 指向 CardSystem 注册表）。
	var shop_service: ShopService = ShopService.new()
	shop_service.name = "ShopService"
	shop_service.economy = economy
	for path: String in [
		"res://resources/shop/shop_remote_dice.tres",
		"res://resources/shop/shop_roadblock.tres",
		"res://resources/shop/shop_rent_shield.tres",
		"res://resources/shop/shop_wheel_of_fortune.tres",
	]:
		var card_data: ShopCardData = load(path) as ShopCardData
		if card_data != null:
			shop_service.shop_card_pool.append(card_data)
	add_child(shop_service)

	var shop_tile: ShopTile = ShopTile.new()
	shop_tile.name = "ShopTile"
	shop_tile.shop_service = shop_service
	shop_tile.shop_ui = shop_ui
	add_child(shop_tile)

	# 4. 对话规则与角色档案注入
	DialogueManager.rules = PresetDialogues.build_demo_rules("青柠")
	DialogueManager.ai_player_id = 2
	DialogueManager.ai_display_name = "青柠"

	# 5. 表现层构建 + 逻辑层注入
	board_view.build_board(configs, players)
	hud_panel.tile_configs = board_data
	EventBus.money_changed.emit(1, 8000, players[0].cash, "初始资金")
	EventBus.money_changed.emit(2, 8000, players[1].cash, "初始资金")

	# 6. Phase 3：初始发牌 + 兴奋值重置（Autoload 跨场景重载必须手动清）
	var human: PlayerState = players[0]
	# 手牌上限保持 4：P1 携带遥控骰子 + 三张暗黑塔罗；P2 携带路障 + 恶魔契约。
	# 免租护盾与路障仍可通过命运格获得，Phase 3 既有流程完全不变。
	for card_id: String in [
		"remote_dice", "wheel_of_fortune", "devil_pact", "hanged_man"
	]:
		CardSystem.grant_card(human, card_id)
	for card_id: String in ["roadblock", "devil_pact"]:
		CardSystem.grant_card(rival, card_id)
	DialogueManager.rival_excitement = 0

	# 7. 挑战子系统装配：决策控制器 + 棋盘只读适配器，全程浮层内运行。
	var human_controller := HumanChallengeController.new()
	human_controller.name = "HumanChallengeController"
	var ai_controller := AIChallengeController.new()
	ai_controller.name = "AIChallengeController"
	ai_controller.aggression = 0.65
	challenge_manager.setup(
		players, board_data, tile_runtimes, economy, human_controller, ai_controller
	)

	fsm.players = players
	fsm.board_data = board_data
	fsm.tile_runtimes = tile_runtimes
	fsm.economy = economy
	fsm.ai_profile = ai_profile
	fsm.challenge_manager = challenge_manager
	fsm.shop_tile = shop_tile
	fsm.initial_state = fsm.get_node("StateTurnStart") as TurnState

	# 8. 启动回合流转
	fsm.start_machine()
