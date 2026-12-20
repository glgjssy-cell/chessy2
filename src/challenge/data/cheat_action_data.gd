class_name CheatActionData
extends Resource
## 掷骰后唯一一次抉择窗口的可选操作定义。

const ACTION_NONE: StringName = &"none"
const ACTION_REROLL: StringName = &"black_gold_reroll"
const ACTION_PRESS: StringName = &"double_press"
const ACTION_FORFEIT: StringName = &"forfeit"

@export var action_type: StringName = ACTION_NONE
@export var display_name: String = ""
@export var description: String = ""
@export var cash_cost: int = 0
@export var required_card_id: String = ""

static func make(
	p_type: StringName,
	p_label: String,
	p_desc: String,
	p_cost: int = 0,
	p_card_id: String = ""
) -> CheatActionData:
	var data := CheatActionData.new()
	data.action_type = p_type
	data.display_name = p_label
	data.description = p_desc
	data.cash_cost = p_cost
	data.required_card_id = p_card_id
	return data

## UI 传输格式："action_id|按钮文本"，便于信号只传 Array[String]。
func to_signal_entry() -> String:
	return String(action_type) + "|" + display_name
