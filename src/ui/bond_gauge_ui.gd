class_name BondGaugeUI
extends CanvasLayer
## 竖版纯图片兴奋值槽（屏幕左侧）。
## 全部视觉由 TextureProgressBar + 冠心 Sprite2D + 液面波纹 TextureRect 节点承载，槽上零文字。
## 数据来自 DialogueManager.rival_excitement，经 EventBus.excitement_changed 驱动。

const EXCITEMENT_MIN: float = 0.0
const EXCITEMENT_MAX: float = 100.0
## ui_bond_gauge_fill.png 在 72x288 画布内的液柱几何（见素材规格文档）。
const FILL_TOP_Y: float = 58.0
const FILL_HEIGHT: float = 200.0
const MENISCUS_X: float = 26.0
const MENISCUS_LIFT: float = 5.0

@onready var _gauge: TextureProgressBar = $Root/BondGauge as TextureProgressBar
@onready var _crest: Sprite2D = $Root/BondGauge/CrestStateSprite as Sprite2D
@onready var _meniscus: TextureRect = $Root/BondGauge/MeniscusCap as TextureRect

func _ready() -> void:
	EventBus.excitement_changed.connect(_on_excitement_changed)
	_apply_value(DialogueManager.rival_excitement)

func _on_excitement_changed(new_excitement: int, _delta: int) -> void:
	_apply_value(new_excitement)

## 把 [0, 100] 的兴奋值线性映射到 [0, 100]：0 空槽 / 100 满槽。
func _apply_value(excitement: int) -> void:
	var pct: float = (clampf(float(excitement), EXCITEMENT_MIN, EXCITEMENT_MAX) - EXCITEMENT_MIN) \
		/ (EXCITEMENT_MAX - EXCITEMENT_MIN) * 100.0
	_gauge.value = pct
	# 顶部水晶心 4 阶：0 冷晶暗紫 / 1 微温酒红 / 2 炽热绯红 / 3 满槽爆闪金星光环。
	var frame: int = 0
	if pct >= 100.0:
		frame = 3
	elif pct >= 60.0:
		frame = 2
	elif pct >= 25.0:
		frame = 1
	_crest.frame = frame
	# 液面波纹仅在中间区间显示，贴着液柱顶端浮动。
	var show_cap: bool = pct > 1.0 and pct < 99.5
	_meniscus.visible = show_cap
	if show_cap:
		_meniscus.position = Vector2(
			MENISCUS_X,
			FILL_TOP_Y + (1.0 - pct / 100.0) * FILL_HEIGHT - MENISCUS_LIFT
		)
