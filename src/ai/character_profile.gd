class_name CharacterProfile
extends Resource
## 对手角色档案：决定 AI 的资金安全阈值与升级意愿。

@export var character_id: String = "char_rival_qingning"
@export var display_name: String = "青柠"
@export var min_reserve_cash: int = 1500
@export_range(0.0, 1.0, 0.05) var upgrade_aggressiveness: float = 0.8
