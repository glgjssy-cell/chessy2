class_name PresetDialogues
extends RefCounted
## 纯代码内置的对手（青柠）台词规则集。
## Phase 2：11 条基础规则；Phase 3 追加分支选项剧情与差分气泡，覆盖全部 TriggerType。

static func build_demo_rules(rival_name: String) -> Array[DialogueRule]:
	var rules: Array[DialogueRule] = []

	# 1. 开局：阻塞式 2 句（平静 -> 得意）+ 末尾态度选择
	rules.append(_make(
		"match_start_intro", DialogueRule.TriggerType.MATCH_START, DialogueRule.Mode.MODAL,
		100, true, 0, -1, 0.0,
		[
			_line(rival_name, "normal", "哦，你来了。棋盘我可是提前研究过好几遍的。"),
			_line(rival_name, "smug", "规则我都懂，今天可不会在棋盘上手下留情哦！"),
		],
		-999, 999,
		[
			_choice("友谊第一，今天开心就好~", 10, "none", "touched",
				"哼哼，算你会说话，那我稍微温柔一点咯。"),
			_choice("准备好破产求饶吧！", -10, "none", "angry",
				"好大的口气！看谁先把谁的地皮买光！"),
		]
	))

	# 2. AI 收取高额过路费：阻塞式重创互动（actor_is_ai=0 表示付款方是人类）
	rules.append(_make(
		"toll_ai_profits", DialogueRule.TriggerType.TOLL_PAID, DialogueRule.Mode.MODAL,
		90, true, 0, 0, 0.35,
		[
			_line(rival_name, "smug", "哇哦，踩中我的黄金地段啦！"),
			_line(rival_name, "smug", "这笔过路费我就笑纳咯~"),
		]
	))

	# 3. 高好感反哺：AI 主动心软减免人类 30% 过路费（无选项，靠 default_effect_tag 回传）
	rules.append(_make(
		"toll_mercy_high_affection", DialogueRule.TriggerType.TOLL_PAID, DialogueRule.Mode.MODAL,
		98, false, 3, 0, 0.25,
		[
			_line(rival_name, "touched", "咳，看你周转挺辛苦的，这次给你算友情价七折好啦！"),
			_line(rival_name, "normal", "别误会，只是今天心情不错而已。"),
		],
		20, 999, [], "rival_mercy_30"
	))

	# 4. 宿敌嘲讽：低好感时人类踩中 AI 地产，AI 寸步不让
	rules.append(_make(
		"toll_rival_taunt", DialogueRule.TriggerType.TOLL_PAID, DialogueRule.Mode.BARK,
		97, false, 2, 0, 0.0,
		[_line(rival_name, "angry", "哼，宿敌见面分外眼红，这租一分都别想少！")],
		-999, -20
	))

	# 5. AI 踩中人类高额地产：求情分支（玩家决定是否打七折）
	rules.append(_make(
		"toll_ai_suffers_plea", DialogueRule.TriggerType.TOLL_PAID, DialogueRule.Mode.MODAL,
		92, true, 0, 1, 0.30,
		[
			_line(rival_name, "panic", "呜……怎么偏偏停在你这块高价地！"),
			_line(rival_name, "angry", "我现金都快见底了，求你高抬贵手……"),
		],
		-999, 999,
		[
			_choice("看在你这么惨的份上，收你七折吧", 20, "discount_30", "touched",
				"诶？！真的假的……谢啦，这份人情我记下了！"),
			_choice("商场上没有情面，一分都不能少！", -15, "none", "angry",
				"魔鬼！大奸商！你给我等着瞧！"),
		]
	))

	# 6. 途经起点领工资：气泡
	rules.append(_make(
		"pass_start_bark", DialogueRule.TriggerType.PASS_START, DialogueRule.Mode.BARK,
		20, false, 2, -1, 0.0,
		[_line(rival_name, "normal", "经过起点就发工资？这种老规矩我倒是不讨厌。")]
	))

	# 7. AI 买地：气泡
	rules.append(_make(
		"ai_bought_bark", DialogueRule.TriggerType.PROPERTY_BOUGHT, DialogueRule.Mode.BARK,
		20, false, 2, 1, 0.0,
		[_line(rival_name, "smug", "这块地的产权，先记在我名下了哦。")]
	))

	# 8. 人类买地：气泡（对手略感意外）
	rules.append(_make(
		"human_bought_bark", DialogueRule.TriggerType.PROPERTY_BOUGHT, DialogueRule.Mode.BARK,
		20, false, 2, 0, 0.0,
		[_line(rival_name, "normal", "眼光不错嘛，那块地我也盯着呢。")]
	))

	# 9. 常规交租（小额）：气泡
	rules.append(_make(
		"toll_small_bark", DialogueRule.TriggerType.TOLL_PAID, DialogueRule.Mode.BARK,
		10, false, 2, 0, 0.0,
		[_line(rival_name, "smug", "小意思，下次记得绕着走。")]
	))

	# 10. 常规收租（小额）：气泡
	rules.append(_make(
		"toll_paid_small_bark", DialogueRule.TriggerType.TOLL_PAID, DialogueRule.Mode.BARK,
		10, false, 2, 1, 0.0,
		[_line(rival_name, "panic", "又交租……我得攒点钱翻盘才行。")]
	))

	# 11. 资金告急：气泡
	rules.append(_make(
		"near_bankrupt_bark", DialogueRule.TriggerType.NEAR_BANKRUPT, DialogueRule.Mode.BARK,
		60, false, 2, -1, 0.0,
		[_line(rival_name, "panic", "等等，我的现金怎么已经这么少了？！")]
	))

	# 12. 终局：AI 获胜
	rules.append(_make(
		"match_end_ai_wins", DialogueRule.TriggerType.MATCH_END, DialogueRule.Mode.MODAL,
		100, true, 0, 0, 0.0,
		[
			_line(rival_name, "smug", "果然，棋盘上的胜负从一开始就定了。"),
			_line(rival_name, "touched", "不过……你陪我下完这一局，倒也挺有意思的。下次再来啊。"),
		]
	))

	# 13. 终局：人类获胜
	rules.append(_make(
		"match_end_human_wins", DialogueRule.TriggerType.MATCH_END, DialogueRule.Mode.MODAL,
		100, true, 0, 1, 0.0,
		[
			_line(rival_name, "angry", "可恶……最后一格居然被你翻盘了。"),
			_line(rival_name, "touched", "哼，别得意！下次我一定会赢回来的……约好了？"),
		]
	))

	# --- Phase 3 新增气泡差分：路障 / 护盾 / 医院 / 命运 ---
	# 14. 人类踩中路障：AI 得意
	rules.append(_make(
		"roadblock_hit_human_bark", DialogueRule.TriggerType.ROADBLOCK_HIT, DialogueRule.Mode.BARK,
		40, false, 2, 0, 0.0,
		[_line(rival_name, "smug", "哎呀，我的路障正好绊住你了吧？乖乖停下~")]
	))
	# 15. AI 踩中路障：恼火
	rules.append(_make(
		"roadblock_hit_ai_bark", DialogueRule.TriggerType.ROADBLOCK_HIT, DialogueRule.Mode.BARK,
		40, false, 2, 1, 0.0,
		[_line(rival_name, "angry", "谁啊！在我必经之路上放路障？！可恶！")]
	))
	# 16. 人类用护盾躲掉 AI 房租：AI 抓狂
	rules.append(_make(
		"shield_blocks_ai_bark", DialogueRule.TriggerType.CARD_USED_AGAINST, DialogueRule.Mode.BARK,
		45, false, 2, 0, 0.0,
		[_line(rival_name, "angry", "什么？！我的房租居然被一层护盾全挡下来了！")]
	))
	# 17. AI 用护盾躲掉人类房租：得意
	rules.append(_make(
		"shield_ai_saves_bark", DialogueRule.TriggerType.CARD_USED_AGAINST, DialogueRule.Mode.BARK,
		45, false, 2, 1, 0.0,
		[_line(rival_name, "smug", "多亏这层护盾，你的租金我一分都不用付咯~")]
	))
	# 18. 人类进医院：幸灾乐祸
	rules.append(_make(
		"hospital_human_bark", DialogueRule.TriggerType.HOSPITAL_STAY, DialogueRule.Mode.BARK,
		40, false, 2, 0, 0.0,
		[_line(rival_name, "smug", "进医院啦？好好休养，下回合见咯~")]
	))
	# 19. AI 进医院 / 禁足：委屈
	rules.append(_make(
		"hospital_ai_bark", DialogueRule.TriggerType.HOSPITAL_STAY, DialogueRule.Mode.BARK,
		40, false, 2, 1, 0.0,
		[_line(rival_name, "panic", "脚好痛……下回合我一定加倍讨回来！")]
	))
	# 20. 人类抽中命运：旁观吐槽
	rules.append(_make(
		"chance_human_bark", DialogueRule.TriggerType.CHANCE_DRAWN, DialogueRule.Mode.BARK,
		40, false, 2, 0, 0.0,
		[_line(rival_name, "normal", "命运格？希望别又让你捡到大便宜。")]
	))
	# 21. AI 抽中命运：祈祷
	rules.append(_make(
		"chance_ai_bark", DialogueRule.TriggerType.CHANCE_DRAWN, DialogueRule.Mode.BARK,
		40, false, 2, 1, 0.0,
		[_line(rival_name, "panic", "又是命运格……老天爷，这次可得站我这边！")]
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
	affection_delta: int,
	effect_tag: String,
	reply_emotion: String,
	reply_text: String
) -> Dictionary:
	return {
		"choice_text": choice_text,
		"affection_delta": affection_delta,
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
	min_affection: int = -999,
	max_affection: int = 999,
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
	rule.min_affection = min_affection
	rule.max_affection = max_affection
	rule.choices = choices
	rule.default_effect_tag = default_effect_tag
	return rule
