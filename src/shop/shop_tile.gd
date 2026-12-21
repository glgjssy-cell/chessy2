class_name ShopTile
extends Node
## 商店落点结算器（适配本工程：格子是 TileConfig 数据而非 BoardTile 节点）。
## 由 StateLanded 在踩中 SHOP 格时 `await shop_tile.resolve_landed(player)` 调用。
## 玩家出生在商店格不经过落点结算，因此不会触发商店；掷骰走入才触发。

@export var shop_service: ShopService
@export var shop_ui: ShopUI
@export var ai_reserve_cash: int = 300           ## AI 购卡后至少保留的安全现金线
@export var ai_purchase_delay: float = 0.5       ## AI 每次买卡的视觉停顿秒数
## 诱惑挂点 2：代付金额占位值；后续按货架实际卡价调整。
const AI_PAY_AMOUNT: int = 500
## 【当前阶段】AI 与商店的交互尚未实现：青柠踩中商店格视为空白格，直接放行。
## 后续接入 AI 购卡时把此开关置 true，下面 _process_ai_shopping 已按文档备好。
@export var enable_ai_shopping: bool = false

func resolve_landed(player: PlayerState) -> void:
	if player == null:
		return
	if player.is_ai and not enable_ai_shopping:
		# 诱惑挂点 2：青柠进店诱惑玩家代付（概率触发；与常规 AI 购物开关独立）。
		await _try_seduction_ai_pay(player)
		return
	if shop_service == null:
		push_warning("ShopTile: shop_service 未挂载，跳过商店结算。")
		return

	var multiplier: float = 1.0
	if player.has_method("get_shop_price_multiplier"):
		multiplier = float(player.call("get_shop_price_multiplier"))

	var shelf: Array[ShopSlot] = shop_service.generate_shelf(multiplier)
	if shelf.is_empty():
		return

	if player.is_ai:
		await _process_ai_shopping(player, shelf)
	else:
		if shop_ui == null:
			push_warning("ShopTile: shop_ui 未挂载，跳过玩家商店交互。")
			return
		# 诱惑挂点 1：玩家进店被诱惑购买特定卡牌（概率触发，先于正常逛店）。
		await _try_seduction_player_buy(player, shelf)
		shop_ui.open_shop(player, shelf, shop_service)
		# 挂起回合流程，直到玩家点「离开商店」；force_close() 也可安全放行，避免 soft-lock。
		await shop_ui.shop_closed

## 诱惑挂点 1：玩家进店被诱惑购买特定卡牌。诱惑成功（同意）则自动买下货架首张卡。
func _try_seduction_player_buy(player: PlayerState, shelf: Array[ShopSlot]) -> void:
	var result: Dictionary = await SeductionManager.maybe_trigger(
		SeductionManager.EVENT_SHOP_PLAYER_BUY,
		{"player_id": player.player_id, "card_id": (shelf[0].card.card_id if not shelf.is_empty() else "")}
	)
	if not bool(result.get("succeeded", false)) or shelf.is_empty():
		return
	shop_service.try_purchase(player, shelf, 0)

## 诱惑挂点 2：青柠进店诱惑玩家代付。诱惑成功（同意）则由人类玩家为青柠付一笔钱。
func _try_seduction_ai_pay(ai_player: PlayerState) -> void:
	var result: Dictionary = await SeductionManager.maybe_trigger(
		SeductionManager.EVENT_SHOP_AI_PAY,
		{"player_id": ai_player.player_id}
	)
	if not bool(result.get("succeeded", false)):
		return
	if shop_service == null or shop_service.economy == null:
		return
	var human: PlayerState = null
	for candidate: PlayerState in shop_service.economy.players:
		if candidate != null and not candidate.is_ai and not candidate.is_bankrupt:
			human = candidate
			break
	if human == null:
		return
	# 上限取玩家现金，避免代付把玩家直接扣成破产（破产流程由正常玩法负责）。
	var amount: int = mini(AI_PAY_AMOUNT, maxi(human.cash, 0))
	if amount <= 0:
		return
	shop_service.economy.deduct_cash(human, amount, "被青柠诱惑代付")
	shop_service.economy.add_cash(ai_player, amount, "诱惑玩家代付")

func _process_ai_shopping(ai_player: PlayerState, shelf: Array[ShopSlot]) -> void:
	# 按 ai_priority 从高到低排序槽位索引，优先买高价值卡。
	var indices: Array[int] = []
	for i: int in range(shelf.size()):
		indices.append(i)
	indices.sort_custom(func(a: int, b: int) -> bool:
		return shelf[a].card.ai_priority > shelf[b].card.ai_priority
	)

	for idx: int in indices:
		if ai_player.hand_cards.size() >= CardSystem.MAX_HAND_SIZE:
			break
		var slot: ShopSlot = shelf[idx]
		if slot.card.ai_priority < 50:
			continue
		if ai_player.cash - slot.price >= ai_reserve_cash:
			var result: ShopService.RejectReason = shop_service.try_purchase(ai_player, shelf, idx)
			if result == ShopService.RejectReason.NONE:
				await get_tree().create_timer(ai_purchase_delay).timeout
