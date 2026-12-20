class_name ShopSlot
extends RefCounted
## 单次进店生成的货架槽位：隔离「静态基础价」与「本次实际售价 / 售罄状态」。

var card: ShopCardData
var price: int = 0
var is_sold: bool = false

func _init(p_card: ShopCardData, price_multiplier: float = 1.0) -> void:
	card = p_card
	price = maxi(1, roundi(float(p_card.base_price) * price_multiplier))
