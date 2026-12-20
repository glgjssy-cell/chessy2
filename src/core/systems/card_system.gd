class_name CardSystem
extends RefCounted
## Phase 3：道具卡 registry + 发牌 / 用卡逻辑（纯逻辑，UI 反馈走 EventBus）。
## 三种基础卡均为静态注册表配置；手牌上限 MAX_HAND_SIZE。

const MAX_HAND_SIZE: int = 4

const ID_REMOTE_DICE: String = "remote_dice"
const ID_ROADBLOCK: String = "roadblock"
const ID_RENT_SHIELD: String = "rent_shield"
# 暗黑塔罗：在掷骰博弈的战术窗口消耗，不在掷骰前使用。
const ID_WHEEL_OF_FORTUNE: String = "wheel_of_fortune"
const ID_DEVIL_PACT: String = "devil_pact"
const ID_HANGED_MAN: String = "hanged_man"

## 静态注册表：card_id -> CardConfig。每次调用生成新实例，避免调用方意外改脏全局配置。
static func get_registry() -> Dictionary:
	var registry: Dictionary = {}
	registry[ID_REMOTE_DICE] = CardConfig.new(
		ID_REMOTE_DICE,
		"遥控骰子",
		"掷骰前指定本回合固定点数（1~6）",
		"dice_1_6"
	)
	registry[ID_ROADBLOCK] = CardConfig.new(
		ID_ROADBLOCK,
		"路障卡",
		"在指定格子放置路障，途经者强制停下",
		"tile_id"
	)
	registry[ID_RENT_SHIELD] = CardConfig.new(
		ID_RENT_SHIELD,
		"免租护盾",
		"抵消下一次踩中他人地产的全部过路费（同时提供挑战豁免）",
		"none"
	)
	registry[ID_WHEEL_OF_FORTUNE] = CardConfig.new(
		ID_WHEEL_OF_FORTUNE,
		"命运之轮",
		"挑战战术窗口：交换自己最低骰与对手最高骰",
		"challenge"
	)
	registry[ID_DEVIL_PACT] = CardConfig.new(
		ID_DEVIL_PACT,
		"恶魔契约",
		"挑战战术窗口：总点数 +4；未获胜则违约入狱",
		"challenge"
	)
	registry[ID_HANGED_MAN] = CardConfig.new(
		ID_HANGED_MAN,
		"倒吊人",
		"挑战战术窗口：本局点数小者获胜",
		"challenge"
	)
	return registry

## 取单张卡配置；未知 card_id 返回 null。
static func get_card_config(card_id: String) -> CardConfig:
	return get_registry().get(card_id) as CardConfig

## 发牌：手牌未满且 card_id 合法时加入手牌并广播，返回是否发放成功。
static func grant_card(player: PlayerState, card_id: String) -> bool:
	if player.hand_cards.size() >= MAX_HAND_SIZE:
		return false
	if get_card_config(card_id) == null:
		return false
	player.hand_cards.append(card_id)
	EventBus.hand_cards_updated.emit(player.player_id, player.hand_cards.duplicate())
	return true

## 用卡：校验手牌与参数 -> 应用效果 -> 移除 1 张 -> 广播。返回是否成功。
## tile_runtimes: tile_id(int) -> TileRuntime，仅路障卡使用。
static func use_card(
	player: PlayerState,
	card_id: String,
	param: int,
	tile_runtimes: Dictionary
) -> bool:
	if not player.hand_cards.has(card_id):
		return false

	var applied: bool = false
	match card_id:
		ID_REMOTE_DICE:
			if param >= 1 and param <= 6:
				player.forced_dice_value = param
				applied = true
		ID_ROADBLOCK:
			if tile_runtimes.has(param):
				var runtime: TileRuntime = tile_runtimes[param] as TileRuntime
				if runtime != null and not runtime.has_roadblock:
					runtime.has_roadblock = true
					EventBus.tile_roadblock_updated.emit(param, true)
					applied = true
		ID_RENT_SHIELD:
			if not player.has_rent_shield:
				player.has_rent_shield = true
				EventBus.player_status_updated.emit(
					player.player_id, player.skip_turns, player.has_rent_shield
				)
				applied = true
		ID_WHEEL_OF_FORTUNE, ID_DEVIL_PACT, ID_HANGED_MAN:
			# 暗黑塔罗的实际效果由 DiceClashArena 在战术窗口结算；此处只负责消耗手牌。
			applied = true

	if applied:
		player.hand_cards.erase(card_id)
		EventBus.hand_cards_updated.emit(player.player_id, player.hand_cards.duplicate())
	return applied
