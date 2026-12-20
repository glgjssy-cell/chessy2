class_name ShopCardData
extends Resource
## 商店货架卡牌的静态配置（纯数据 Resource，不含场景节点与交易逻辑）。
## 卡牌本体复用项目已有的 CardSystem 注册表：card_id 必须是 CardSystem 中的合法 ID。
## 当前阶段商店卡只是「已有卡牌的占位」，价格/权重/AI 意愿是本系统独有的数值。

@export var card_id: String = ""
@export_range(0, 99999, 1) var base_price: int = 100
## 商店刷新权重，0 表示不参与刷新。
@export_range(0, 1000, 1) var shop_weight: int = 10
## AI 购买意愿分；>=50 且资金安全时购买。AI 交互暂未启用，先留配置位。
@export_range(0, 100, 1) var ai_priority: int = 50

## 取卡牌展示配置（名称/描述），来自项目既有 CardSystem 注册表。
func get_card_config() -> CardConfig:
	return CardSystem.get_card_config(card_id)

func get_display_name() -> String:
	var config: CardConfig = get_card_config()
	return config.card_name if config != null else card_id

func get_description() -> String:
	var config: CardConfig = get_card_config()
	return config.description if config != null else ""
