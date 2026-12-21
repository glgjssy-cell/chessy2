class_name PresetDialogues
extends RefCounted
## 纯代码内置的对手（青柠）台词规则集。
## Phase 2：11 条基础规则；Phase 3 追加分支选项剧情与差分气泡，覆盖全部 TriggerType。

static func build_demo_rules(rival_name: String) -> Array[DialogueRule]:
	var rules: Array[DialogueRule] = []

	# 1. 开局：阻塞式 2 句（平静 -> 得意）+ 末尾态度选择
	# 【临时归零】兴奋值挂点已全部停用（excitement_delta=0），等待后续重新接入。
	# 原语义：越挑衅越上头；恢复时 友好 -10 / 挑衅 +10。
	rules.append(_make(
		"match_start_intro", DialogueRule.TriggerType.MATCH_START, DialogueRule.Mode.MODAL,
		100, true, 0, -1, 0.0,
		[
			_line(rival_name, "normal", "占位文本"),
			_line(rival_name, "smug", "占位文本"),
		],
		0, 100,
		[
			_choice("占位文本", 0, "none", "touched",
				"占位文本"),
			_choice("占位文本", 0, "none", "angry",
				"占位文本"),
		]
	))

	# 2. AI 收取高额过路费：阻塞式重创互动（actor_is_ai=0 表示付款方是人类）
	rules.append(_make(
		"toll_ai_profits", DialogueRule.TriggerType.TOLL_PAID, DialogueRule.Mode.MODAL,
		90, true, 0, 0, 0.35,
		[
			_line(rival_name, "smug", "占位文本"),
			_line(rival_name, "smug", "占位文本"),
		]
	))

	# 3. 宿敌嘲讽：兴奋值 >60（上头）时人类踩中 AI 地产，AI 寸步不让
	rules.append(_make(
		"toll_rival_taunt", DialogueRule.TriggerType.TOLL_PAID, DialogueRule.Mode.BARK,
		97, false, 2, 0, 0.0,
		[_line(rival_name, "angry", "占位文本")],
		61, 100
	))

	# 4. AI 踩中人类高额地产：求情分支（玩家决定是否打七折）
	# 【临时归零】原 delta：七折 -20 / 一分不少 +15；重新接入兴奋值挂点时恢复。
	rules.append(_make(
		"toll_ai_suffers_plea", DialogueRule.TriggerType.TOLL_PAID, DialogueRule.Mode.MODAL,
		92, true, 0, 1, 0.30,
		[
			_line(rival_name, "panic", "占位文本"),
			_line(rival_name, "angry", "占位文本"),
		],
		0, 100,
		[
			_choice("占位文本", 0, "discount_30", "touched",
				"占位文本"),
			_choice("占位文本", 0, "none", "angry",
				"占位文本"),
		]
	))

	# 6. 途经起点领工资：气泡
	rules.append(_make(
		"pass_start_bark", DialogueRule.TriggerType.PASS_START, DialogueRule.Mode.BARK,
		20, false, 2, -1, 0.0,
		[_line(rival_name, "normal", "占位文本")]
	))

	# 7. AI 买地：气泡
	rules.append(_make(
		"ai_bought_bark", DialogueRule.TriggerType.PROPERTY_BOUGHT, DialogueRule.Mode.BARK,
		20, false, 2, 1, 0.0,
		[_line(rival_name, "smug", "占位文本")]
	))

	# 8. 人类买地：气泡（对手略感意外）
	rules.append(_make(
		"human_bought_bark", DialogueRule.TriggerType.PROPERTY_BOUGHT, DialogueRule.Mode.BARK,
		20, false, 2, 0, 0.0,
		[_line(rival_name, "normal", "占位文本")]
	))

	# 9. 常规交租（小额）：气泡
	rules.append(_make(
		"toll_small_bark", DialogueRule.TriggerType.TOLL_PAID, DialogueRule.Mode.BARK,
		10, false, 2, 0, 0.0,
		[_line(rival_name, "smug", "占位文本")]
	))

	# 10. 常规收租（小额）：气泡
	rules.append(_make(
		"toll_paid_small_bark", DialogueRule.TriggerType.TOLL_PAID, DialogueRule.Mode.BARK,
		10, false, 2, 1, 0.0,
		[_line(rival_name, "panic", "占位文本")]
	))

	# 11. 资金告急：气泡
	rules.append(_make(
		"near_bankrupt_bark", DialogueRule.TriggerType.NEAR_BANKRUPT, DialogueRule.Mode.BARK,
		60, false, 2, -1, 0.0,
		[_line(rival_name, "panic", "占位文本")]
	))

	# 12. 终局：AI 获胜
	rules.append(_make(
		"match_end_ai_wins", DialogueRule.TriggerType.MATCH_END, DialogueRule.Mode.MODAL,
		100, true, 0, 0, 0.0,
		[
			_line(rival_name, "smug", "占位文本"),
			_line(rival_name, "touched", "占位文本"),
		]
	))

	# 13. 终局：人类获胜
	rules.append(_make(
		"match_end_human_wins", DialogueRule.TriggerType.MATCH_END, DialogueRule.Mode.MODAL,
		100, true, 0, 1, 0.0,
		[
			_line(rival_name, "angry", "占位文本"),
			_line(rival_name, "touched", "占位文本"),
		]
	))

	# --- Phase 3 新增气泡差分：路障 / 护盾 / 监狱 / 命运 ---
	# 14. 人类踩中路障：AI 得意
	rules.append(_make(
		"roadblock_hit_human_bark", DialogueRule.TriggerType.ROADBLOCK_HIT, DialogueRule.Mode.BARK,
		40, false, 2, 0, 0.0,
		[_line(rival_name, "smug", "占位文本")]
	))
	# 15. AI 踩中路障：恼火
	rules.append(_make(
		"roadblock_hit_ai_bark", DialogueRule.TriggerType.ROADBLOCK_HIT, DialogueRule.Mode.BARK,
		40, false, 2, 1, 0.0,
		[_line(rival_name, "angry", "占位文本")]
	))
	# 16. 人类用护盾躲掉 AI 房租：AI 抓狂
	rules.append(_make(
		"shield_blocks_ai_bark", DialogueRule.TriggerType.CARD_USED_AGAINST, DialogueRule.Mode.BARK,
		45, false, 2, 0, 0.0,
		[_line(rival_name, "angry", "占位文本")]
	))
	# 17. AI 用护盾躲掉人类房租：得意
	rules.append(_make(
		"shield_ai_saves_bark", DialogueRule.TriggerType.CARD_USED_AGAINST, DialogueRule.Mode.BARK,
		45, false, 2, 1, 0.0,
		[_line(rival_name, "smug", "占位文本")]
	))
	# 18. 人类进监狱：幸灾乐祸
	rules.append(_make(
		"prison_human_bark", DialogueRule.TriggerType.PRISON_STAY, DialogueRule.Mode.BARK,
		40, false, 2, 0, 0.0,
		[_line(rival_name, "smug", "占位文本")]
	))
	# 19. AI 进监狱 / 禁足：委屈
	rules.append(_make(
		"prison_ai_bark", DialogueRule.TriggerType.PRISON_STAY, DialogueRule.Mode.BARK,
		40, false, 2, 1, 0.0,
		[_line(rival_name, "panic", "占位文本")]
	))
	# 20. 人类抽中命运：旁观吐槽
	rules.append(_make(
		"chance_human_bark", DialogueRule.TriggerType.CHANCE_DRAWN, DialogueRule.Mode.BARK,
		40, false, 2, 0, 0.0,
		[_line(rival_name, "normal", "占位文本")]
	))
	# 21. AI 抽中命运：祈祷
	rules.append(_make(
		"chance_ai_bark", DialogueRule.TriggerType.CHANCE_DRAWN, DialogueRule.Mode.BARK,
		40, false, 2, 1, 0.0,
		[_line(rival_name, "panic", "占位文本")]
	))

	return rules

static func _line(speaker_name: String, emotion: String, text: String) -> Dictionary:
	return {
		"speaker_name": speaker_name,
		"emotion": emotion,
		"text": text,
	}

## Phase 3：构造一个分支选项字典。
static func _choice(
	choice_text: String,
	excitement_delta: int,
	effect_tag: String,
	reply_emotion: String,
	reply_text: String
) -> Dictionary:
	return {
		"choice_text": choice_text,
		"excitement_delta": excitement_delta,
		"effect_tag": effect_tag,
		"reply_emotion": reply_emotion,
		"reply_text": reply_text,
	}

static func _make(
	rule_id: String,
	trigger: DialogueRule.TriggerType,
	mode: DialogueRule.Mode,
	priority: int,
	once_per_game: bool,
	cooldown_turns: int,
	actor_is_ai: int,
	min_toll_ratio: float,
	lines: Array[Dictionary],
	min_excitement: int = 0,
	max_excitement: int = 100,
	choices: Array[Dictionary] = [],
	default_effect_tag: String = "none"
) -> DialogueRule:
	var rule := DialogueRule.new()
	rule.rule_id = rule_id
	rule.trigger_type = trigger
	rule.mode = mode
	rule.priority = priority
	rule.once_per_game = once_per_game
	rule.cooldown_turns = cooldown_turns
	rule.actor_is_ai = actor_is_ai
	rule.min_toll_ratio = min_toll_ratio
	rule.lines = lines
	rule.min_excitement = min_excitement
	rule.max_excitement = max_excitement
	rule.choices = choices
	rule.default_effect_tag = default_effect_tag
	return rule
