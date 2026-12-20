class_name CardConfig
extends Resource
## Phase 3：道具卡的静态配置（Resource，后续可直接存为 .tres）。
## needs_param 决定 UI 使用卡片时是否需要二次选参：
##   - "none"     无需参数（免租护盾）
##   - "dice_1_6" 需要 1~6 的点数（遥控骰子）
##   - "tile_id"  需要目标格 ID（路障卡）

@export var card_id: String = ""
@export var card_name: String = ""
@export var description: String = ""
@export var needs_param: String = "none"

func _init(
	p_card_id: String = "",
	p_card_name: String = "",
	p_description: String = "",
	p_needs_param: String = "none"
) -> void:
	card_id = p_card_id
	card_name = p_card_name
	description = p_description
	needs_param = p_needs_param
