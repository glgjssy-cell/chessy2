class_name ChanceSystem
extends RefCounted
## Phase 3：命运 / 机会格随机事件池（纯逻辑）。
## 5 个预设事件等概率抽取，广播 chance_event_triggered 供 HUD 弹出事件卡片浮层，
## 并返回结构化结果供状态机触发吐槽 / 破产检查。

## 可随机赠送的道具卡池（拾获装备事件使用）。
const GRANTABLE_CARDS: Array[String] = [
	"remote_dice", "roadblock", "rent_shield",
	"wheel_of_fortune", "devil_pact", "hanged_man"
]

## 抽 1 个命运事件并执行。返回：
##   { "event_id": String, "is_negative": bool, "player_bankrupted": bool }
static func execute_random_chance(player: PlayerState, economy: EconomySystem) -> Dictionary:
	var event_id: String = ""
	var title: String = ""
	var description: String = ""
	var is_negative: bool = false
	var player_bankrupted: bool = false

	match randi_range(0, 4):
		0: # 投资分红
			event_id = "invest_dividend"
			title = "投资分红"
			description = "你年初投的那只稳健基金居然分红了，获得现金 +1500！"
			economy.add_cash(player, 1500, "命运·投资分红")
		1: # 市政罚单
			event_id = "city_fine"
			title = "市政罚单"
			description = "在禁停区摆摊被开了罚单，缴纳 ¥1000。真是不走运……"
			is_negative = true
			player_bankrupted = not economy.deduct_cash(player, 1000, "命运·市政罚单")
		2: # 拾获装备
			event_id = "found_gear"
			title = "拾获装备"
			var card_id: String = GRANTABLE_CARDS[randi_range(0, GRANTABLE_CARDS.size() - 1)]
			var config: CardConfig = CardSystem.get_card_config(card_id)
			var card_name: String = config.card_name if config != null else card_id
			description = "你在路边捡到一张道具卡：【" + card_name + "】，收好了！"
			CardSystem.grant_card(player, card_id)
		3: # 意外扭伤
			event_id = "sprain"
			title = "意外扭伤"
			description = "你一个踉跄扭伤了脚踝，下回合得原地休养（跳过 1 次行动）。"
			is_negative = true
			player.skip_turns = 1
			player.is_hospitalized = true
			EventBus.player_status_updated.emit(
				player.player_id, player.skip_turns, player.has_rent_shield
			)
		4: # 幸运补给
			event_id = "lucky_supply"
			title = "幸运补给"
			description = "一位好心路人送你 ¥600，还塞给你一张【遥控骰子】！"
			economy.add_cash(player, 600, "命运·幸运补给")
			CardSystem.grant_card(player, "remote_dice")

	EventBus.chance_event_triggered.emit(player.player_id, title, description)
	return {
		"event_id": event_id,
		"is_negative": is_negative,
		"player_bankrupted": player_bankrupted,
	}
