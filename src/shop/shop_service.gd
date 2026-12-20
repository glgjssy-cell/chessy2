class_name ShopService
extends Node
## 商店交易服务：负责按权重生成货架、校验购买条件、原子化扣款发牌。
## 本节点不挂载任何 UI；UI 层严禁直接改 cash / hand_cards，必须走 try_purchase()。
## 适配本工程：资金走 EconomySystem.deduct_cash，发牌走 CardSystem.grant_card。

signal item_purchased(buyer: PlayerState, card_id: String, price: int, slot_index: int)
signal purchase_rejected(buyer: PlayerState, reason: RejectReason)

enum RejectReason {
	NONE,
	INVALID_SLOT,
	ALREADY_SOLD,
	NOT_ENOUGH_MONEY,
	HAND_FULL
}

@export var shop_card_pool: Array[ShopCardData] = []
@export_range(1, 6, 1) var default_slot_count: int = 3

## 由 main_game 注入（项目既有经济系统，负责资金变动与 HUD 广播）。
var economy: EconomySystem

## 按权重生成单次进店的货架列表。池为空或权重全 0 时安全返回空数组。
func generate_shelf(price_multiplier: float = 1.0) -> Array[ShopSlot]:
	var shelf: Array[ShopSlot] = []
	var valid_cards: Array[ShopCardData] = []
	var total_weight: int = 0

	for card_data: ShopCardData in shop_card_pool:
		if card_data == null or card_data.shop_weight <= 0:
			continue
		if card_data.get_card_config() == null:
			push_warning("ShopService: 忽略非法 card_id -> " + card_data.card_id)
			continue
		valid_cards.append(card_data)
		total_weight += card_data.shop_weight

	if total_weight <= 0 or valid_cards.is_empty():
		return shelf

	for _i: int in range(default_slot_count):
		var picked: ShopCardData = _pick_weighted_card(valid_cards, total_weight)
		if picked != null:
			shelf.append(ShopSlot.new(picked, price_multiplier))

	return shelf

## 核心购买接口：人类 UI 点击与（未来的）AI 自动买卡共用此入口。
func try_purchase(buyer: PlayerState, shelf: Array[ShopSlot], slot_index: int) -> RejectReason:
	if buyer == null or slot_index < 0 or slot_index >= shelf.size() or economy == null:
		return RejectReason.INVALID_SLOT

	var slot: ShopSlot = shelf[slot_index]
	if slot.is_sold:
		purchase_rejected.emit(buyer, RejectReason.ALREADY_SOLD)
		return RejectReason.ALREADY_SOLD

	if buyer.hand_cards.size() >= CardSystem.MAX_HAND_SIZE:
		purchase_rejected.emit(buyer, RejectReason.HAND_FULL)
		return RejectReason.HAND_FULL

	if buyer.cash < slot.price:
		purchase_rejected.emit(buyer, RejectReason.NOT_ENOUGH_MONEY)
		return RejectReason.NOT_ENOUGH_MONEY

	# 原子化状态更新：扣款 -> 发牌 -> 标记售罄。
	# 上方已保证 cash >= price，deduct_cash 不会把玩家扣成负数/破产。
	economy.deduct_cash(buyer, slot.price, "商店购买 " + slot.card.get_display_name())
	CardSystem.grant_card(buyer, slot.card.card_id)
	slot.is_sold = true

	item_purchased.emit(buyer, slot.card.card_id, slot.price, slot_index)
	return RejectReason.NONE

func _pick_weighted_card(pool: Array[ShopCardData], total_weight: int) -> ShopCardData:
	var roll: int = randi_range(1, total_weight)
	var acc: int = 0
	for card_data: ShopCardData in pool:
		acc += card_data.shop_weight
		if roll <= acc:
			return card_data
	return pool.back()
