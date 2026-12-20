class_name TileNode
extends Node2D
## 单个格子的 2.5D 表现。节点结构在 .tscn 预置，脚本只注入数据。
## 【DirA 美术接入】五类路面贴图按 TileType 切换；建筑使用 split_tint 双层无损染色；
## 路障使用天鹅绒封街护栏贴图。全部标签迁移为高对比亮色 + 深色描边。
## 【监狱/商店美术接入】SHOP / PRISON 使用专属 64x40 底座格 + 独立 64x64 立体地标建筑，
## 专用建筑不参与地产 split_tint 染色，也不会被 update_ownership_view 隐藏。

signal tile_clicked(tile_id: int)

const BLDG_STEMS: Dictionary = {
	0: "bldg_lv0_flag",
	1: "bldg_lv1_cottage",
	2: "bldg_lv2_shop",
	3: "bldg_lv3_landmark",
}

const TEX_START: Texture2D = preload("res://assets/sprites/tiles/tile_start.png")
const TEX_PROPERTY: Texture2D = preload("res://assets/sprites/tiles/tile_property_base.png")
const TEX_REST: Texture2D = preload("res://assets/sprites/tiles/tile_rest.png")
const TEX_CHANCE: Texture2D = preload("res://assets/sprites/tiles/tile_chance.png")
const TEX_SHOP: Texture2D = preload("res://assets/sprites/tiles/tile_shop.png")
const TEX_PRISON: Texture2D = preload("res://assets/sprites/tiles/tile_jail.png")
## 特殊格 2.5D 地标：商店塔罗秘宝亭 + 半开放式监狱庭院。
const TEX_BLDG_SHOP: Texture2D = preload("res://assets/sprites/buildings/bldg_shop_kiosk.png")
const TEX_BLDG_PRISON: Texture2D = preload("res://assets/sprites/buildings/bldg_jail_courtyard.png")

@onready var _tile_sprite: Sprite2D = $TileSprite
@onready var _owner_marker: Polygon2D = $OwnerMarker
@onready var _select_highlight: Polygon2D = $SelectHighlight
@onready var _building: Node2D = $Building
@onready var _body_sprite: Sprite2D = $Building/BodySprite
@onready var _roof_sprite: Sprite2D = $Building/RoofMaskSprite
@onready var _special_building: Sprite2D = $SpecialBuilding
@onready var _roadblock_sprite: Sprite2D = $RoadblockSprite
@onready var _tile_label: Label = $TileLabel
@onready var _building_label: Label = $BuildingLabel
@onready var _roadblock_label: Label = $RoadblockLabel
@onready var _click_button: Button = $ClickButton

var _tile_id: int = 0
var _highlight_tween: Tween
var _impact_tween: Tween

func setup(config: TileConfig) -> void:
	_tile_id = config.tile_id
	position = config.board_position
	_tile_sprite.texture = _texture_for_type(config.tile_type)
	# 商店/监狱专属 2.5D 地标：与地产 split_tint 建筑互斥，独立一层不受归属逻辑影响。
	var special_texture: Texture2D = _special_texture_for_type(config.tile_type)
	_special_building.texture = special_texture
	_special_building.visible = special_texture != null
	_tile_label.text = _label_for_type(config)
	update_ownership_view(-1, 0, Color.WHITE)
	update_roadblock_view(false)
	_click_button.pressed.connect(_on_click_button_pressed)

func _texture_for_type(tile_type: TileConfig.TileType) -> Texture2D:
	match tile_type:
		TileConfig.TileType.START:
			return TEX_START
		TileConfig.TileType.SHOP:
			return TEX_SHOP
		TileConfig.TileType.CHANCE:
			return TEX_CHANCE
		TileConfig.TileType.PRISON:
			return TEX_PRISON
		TileConfig.TileType.REST:
			return TEX_REST
		_:
			return TEX_PROPERTY

## 商店/监狱格的 2.5D 立体地标；地产等其它格返回 null（由 Building 双层染色负责）。
func _special_texture_for_type(tile_type: TileConfig.TileType) -> Texture2D:
	match tile_type:
		TileConfig.TileType.SHOP:
			return TEX_BLDG_SHOP
		TileConfig.TileType.PRISON:
			# 半开放 courtyard 正面敞开；棋子位于 PawnsLayer 上层，不会被铁栏完整挡住。
			return TEX_BLDG_PRISON
		_:
			return null

## 标签文案与专属美术保持一致；其余格沿用原有编号/起点文案。
func _label_for_type(config: TileConfig) -> String:
	match config.tile_type:
		TileConfig.TileType.SHOP:
			return "SHOP"
		TileConfig.TileType.PRISON:
			return "JAIL"
		_:
			return "START" if config.tile_id == 0 else str(config.tile_id)

## 由 BoardView 监听 EventBus.tile_ownership_updated 后调用。
## 严禁对整张建筑直染：BodySprite 保持纯白保护暖光橱窗/金色尖顶，仅 RoofMask 施加归属色。
func update_ownership_view(owner_id: int, level: int, color: Color) -> void:
	if owner_id == -1:
		_owner_marker.visible = false
		_building.visible = false
		_building_label.visible = false
		return

	_owner_marker.visible = true
	_owner_marker.color = Color(color.r, color.g, color.b, 0.35)
	_building.visible = true

	var safe_level: int = clampi(level, 0, 3)
	var stem: String = BLDG_STEMS[safe_level]
	_body_sprite.texture = load("res://assets/sprites/buildings/split_tint/%s_body.png" % stem)
	_roof_sprite.texture = load("res://assets/sprites/buildings/split_tint/%s_roof_mask.png" % stem)
	_body_sprite.modulate = Color.WHITE
	_roof_sprite.position = Vector2.ZERO
	_roof_sprite.modulate = color

	_building_label.visible = true
	_building_label.text = "★" if safe_level == 0 else "Lv." + str(safe_level)
	_play_upgrade_impact(color)

## 建筑落位砸地感：压扁 -> 0.22s TRANS_BACK 弹回，屋顶短暂提亮 30% 后回落。
func _play_upgrade_impact(color: Color) -> void:
	if _impact_tween != null and _impact_tween.is_running():
		_impact_tween.kill()
	_building.scale = Vector2(1.22, 0.78)
	var bright: Color = Color(
		minf(color.r * 1.3, 1.0), minf(color.g * 1.3, 1.0), minf(color.b * 1.3, 1.0), color.a
	)
	_roof_sprite.modulate = bright
	_impact_tween = create_tween()
	_impact_tween.set_parallel(true)
	_impact_tween.tween_property(_building, "scale", Vector2.ONE, 0.22) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_impact_tween.tween_property(_roof_sprite, "modulate", color, 0.22)

## 路障出现 / 被触发清除时刷新天鹅绒护栏与警示字。
func update_roadblock_view(has_roadblock: bool) -> void:
	_roadblock_sprite.visible = has_roadblock
	_roadblock_label.visible = has_roadblock

## 选格模式：可点击 + 烫金边框闪烁；退出时恢复并停止补间。
func set_selectable(active: bool) -> void:
	_click_button.mouse_filter = (
		Control.MOUSE_FILTER_STOP if active else Control.MOUSE_FILTER_IGNORE
	)
	_select_highlight.visible = active
	if active:
		_start_blink()
	else:
		_stop_blink()

func _start_blink() -> void:
	_stop_blink()
	_select_highlight.modulate.a = 1.0
	_highlight_tween = create_tween().set_loops()
	_highlight_tween.tween_property(_select_highlight, "modulate:a", 0.25, 0.35)
	_highlight_tween.tween_property(_select_highlight, "modulate:a", 1.0, 0.35)

func _stop_blink() -> void:
	if _highlight_tween != null:
		_highlight_tween.kill()
		_highlight_tween = null
	_select_highlight.modulate.a = 1.0

func _on_click_button_pressed() -> void:
	tile_clicked.emit(_tile_id)
