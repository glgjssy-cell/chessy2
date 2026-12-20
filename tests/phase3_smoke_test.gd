extends SceneTree
## Phase 3 纯逻辑回归：道具卡 / 命运事件 / 兴奋值裁剪 / 分支规则 / AI 用卡决策。
## 注意：自定义主循环脚本编译期看不到 Autoload 标识符，凡依赖 EventBus 的脚本一律 load() 延迟加载。
## 运行：godot --headless --path <project> --script res://tests/phase3_smoke_test.gd

func _initialize() -> void:
	var failed: bool = false

	var card_script: GDScript = load("res://src/core/systems/card_system.gd") as GDScript
	var cards: Object = card_script.new()
	var chance_script: GDScript = load("res://src/core/systems/chance_system.gd") as GDScript
	var chances: Object = chance_script.new()
	var economy_script: GDScript = load("res://src/core/systems/economy_system.gd") as GDScript
	var economy: Object = economy_script.new()
	var ai_script: GDScript = load("res://src/ai/ai_controller.gd") as GDScript
	var ai: Object = ai_script.new()
	var dm_script: GDScript = load("res://src/narrative/dialogue_manager.gd") as GDScript
	var dm: Node = dm_script.new() as Node

	# --- 1. 道具卡：发牌上限 / 三种效果 / 用卡后出牌 ---
	var human: PlayerState = PlayerState.new(1, "P1", false, Color.RED, 0)
	var tile_runtime: TileRuntime = TileRuntime.new(5)
	var runtimes: Dictionary = {5: tile_runtime}

	cards.call("grant_card", human, "remote_dice")
	cards.call("grant_card", human, "roadblock")
	cards.call("grant_card", human, "rent_shield")
	if human.hand_cards.size() != 3:
		printerr("[FAIL] 初始发牌数量错误: ", human.hand_cards.size())
		failed = true
	# 超过上限 4 张应被拒绝
	cards.call("grant_card", human, "remote_dice")
	cards.call("grant_card", human, "roadblock")
	if human.hand_cards.size() != 4:
		printerr("[FAIL] 手牌上限失效: ", human.hand_cards.size())
		failed = true

	if (not bool(cards.call("use_card", human, "remote_dice", 4, runtimes))
		or human.forced_dice_value != 4):
		printerr("[FAIL] 遥控骰子未固定点数")
		failed = true
	if (not bool(cards.call("use_card", human, "roadblock", 5, runtimes))
		or not tile_runtime.has_roadblock):
		printerr("[FAIL] 路障卡未落地")
		failed = true
	if (not bool(cards.call("use_card", human, "rent_shield", -1, runtimes))
		or not human.has_rent_shield):
		printerr("[FAIL] 免租护盾未生效")
		failed = true
	if human.hand_cards.size() != 1:
		printerr("[FAIL] 用卡后手牌未减少: ", human.hand_cards.size())
		failed = true

	# --- 2. 命运事件：返回结构完整、连续抽取不崩溃 ---
	economy.set("players", [human])
	var chance_player: PlayerState = PlayerState.new(2, "AI", true, Color.BLUE, 0)
	for _i: int in range(12):
		var result: Dictionary = chances.call("execute_random_chance", chance_player, economy)
		if (not result.has("event_id") or not result.has("is_negative")
			or not result.has("player_bankrupted")):
			printerr("[FAIL] 命运事件返回结构缺字段: ", result)
			failed = true
			break

	# --- 3. 兴奋值裁剪与分支规则 ---
	dm.rules = PresetDialogues.build_demo_rules("青柠")
	if dm.rules.size() < 20:
		printerr("[FAIL] Phase 3 对话规则不足 20 条: ", dm.rules.size())
		failed = true
	dm.call("add_excitement", 30)
	if int(dm.get("rival_excitement")) != 30:
		printerr("[FAIL] 兴奋值增加错误")
		failed = true
	dm.call("add_excitement", 1000)
	if int(dm.get("rival_excitement")) != 100:
		printerr("[FAIL] 兴奋值上限裁剪错误")
		failed = true
	dm.call("reset_session")
	dm.call("add_excitement", -1000)
	if int(dm.get("rival_excitement")) != 0:
		printerr("[FAIL] 兴奋值下限裁剪错误")
		failed = true

	var start_rule: DialogueRule = null
	var plea_rule: DialogueRule = null
	var taunt_rule: DialogueRule = null
	for rule: DialogueRule in dm.rules:
		if rule.rule_id == "match_start_intro":
			start_rule = rule
		elif rule.rule_id == "toll_ai_suffers_plea":
			plea_rule = rule
		elif rule.rule_id == "toll_rival_taunt":
			taunt_rule = rule
	if (start_rule == null or start_rule.choices.size() != 2
		or plea_rule == null or plea_rule.choices.size() != 2):
		printerr("[FAIL] 开局 / 求情分支选项数量错误")
		failed = true
	# 宿敌嘲讽规则：兴奋值 >60 触发（min_excitement=61）
	if taunt_rule == null or taunt_rule.min_excitement != 61 or taunt_rule.max_excitement != 100:
		printerr("[FAIL] 宿敌嘲讽兴奋阈值错误")
		failed = true
	# 心软规则已删除，不应再存在
	for rule: DialogueRule in dm.rules:
		if rule.rule_id == "toll_mercy_high_affection":
			printerr("[FAIL] 心软规则未删除")
			failed = true
			break
	var first_choice: Dictionary = plea_rule.choices[0]
	if int(first_choice.get("excitement_delta", 0)) != -20 or str(first_choice.get("effect_tag", "")) != "discount_30":
		printerr("[FAIL] 求情选项字段错误: ", first_choice)
		failed = true

	# --- 4. AI 掷骰前用卡决策 ---
	var ai_p: PlayerState = PlayerState.new(2, "AI", true, Color.BLUE, 0)
	var configs: Array[TileConfig] = BoardGenerator.create_loop_board(6)
	var board: Dictionary = {}
	var ai_runtimes: Dictionary = {}
	for config: TileConfig in configs:
		board[config.tile_id] = config
		ai_runtimes[config.tile_id] = TileRuntime.new(config.tile_id)

	# 4a. 前方两格属于人类 -> 开护盾
	ai_runtimes[1].owner_id = 1
	ai_runtimes[2].owner_id = 1
	ai_p.hand_cards = ["rent_shield"]
	var shield_decision: Dictionary = ai.call(
		"decide_pre_roll_card", ai_p, human, board, ai_runtimes, 0
	)
	if str(shield_decision.get("card_id", "")) != "rent_shield":
		printerr("[FAIL] AI 未在危险地段开护盾: ", shield_decision)
		failed = true

	# 4b. 常规兴奋 -> 积极放路障
	ai_runtimes[1].owner_id = 2
	ai_runtimes[2].owner_id = -1
	ai_p.hand_cards = ["roadblock"]
	var block_decision: Dictionary = ai.call(
		"decide_pre_roll_card", ai_p, human, board, ai_runtimes, 0
	)
	var block_tile: int = int(block_decision.get("param", -1))
	if str(block_decision.get("card_id", "")) != "roadblock" or block_tile < 1 or block_tile > 4:
		printerr("[FAIL] AI 常规兴奋未放路障: ", block_decision)
		failed = true

	# 4c. 兴奋值 >60（上头）-> 优先路障
	var rival_decision: Dictionary = ai.call(
		"decide_pre_roll_card", ai_p, human, board, ai_runtimes, 70
	)
	if str(rival_decision.get("card_id", "")) != "roadblock":
		printerr("[FAIL] AI 高兴奋未优先用路障: ", rival_decision)
		failed = true

	# 4d. 遥控骰子 -> 返回合法步数
	ai_p.hand_cards = ["remote_dice"]
	var dice_decision: Dictionary = ai.call(
		"decide_pre_roll_card", ai_p, human, board, ai_runtimes, 0
	)
	var dice_step: int = int(dice_decision.get("param", 0))
	if (str(dice_decision.get("card_id", "")) != "remote_dice"
		or dice_step < 1 or dice_step > 6):
		printerr("[FAIL] AI 遥控骰子步数非法: ", dice_decision)
		failed = true

	if failed:
		quit(1)
	else:
		print("[PASS] Phase 3 逻辑测试：三张道具卡 / 命运事件池 / 兴奋值裁剪 / 分支规则 / AI 用卡决策均正常")
		quit(0)
