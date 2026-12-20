class_name DieFaceData
extends Resource
## 扩展掷骰博弈：角色专属六面骰的单个骰面数据。

enum SpecialTag {
	NONE,           # 普通点数
	CROWN_TAX,      # 皇冠面：获胜时按败方现金比例额外抽税
	CRITICAL_BONUS, # 暴击面：获胜时最终底注倍率 +1
	SKULL_BACKFIRE, # 骷髅面：点数计 0；双骷髅触发契约违约直接入狱
}

@export var base_value: int = 1
@export var special_tag: SpecialTag = SpecialTag.NONE
@export var icon_texture: Texture2D
@export var display_label: String = "1"
