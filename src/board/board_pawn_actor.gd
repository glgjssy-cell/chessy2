class_name BoardPawnActor
extends Node2D
## Batch 4：P1 / P2 通用棋盘小人。两张 256x96 精灵表 100% 同构，共用本脚本。
## 单帧 32x48，(16,42) 脚底接地阴影中心；AnimatedSprite2D.centered=true 时 offset=(0,-18)。
## 第 2 行 Col 4~7 为全透明禁区，任何动画都不得引用。

const FRAME_W: int = 32
const FRAME_H: int = 48

const TEX_PLAYER: Texture2D = preload("res://assets/sprites/pawns/pawn_player_sheet.png")
const TEX_RIVAL: Texture2D = preload("res://assets/sprites/pawns/pawn_rival_qingning_sheet.png")

@export var sprite_sheet: Texture2D

@onready var anim_sprite: AnimatedSprite2D = $AnimSprite

var facing_back: bool = false
var facing_left: bool = false


func _ready() -> void:
	anim_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	anim_sprite.centered = true
	# 24(几何中心) - 42(脚底阴影) = -18，使节点位置直接落在格子顶面中心。
	anim_sprite.offset = Vector2(0.0, -18.0)
	if sprite_sheet != null:
		setup_from_sheet(sprite_sheet)


## player_id 1 = P1 负债旅人；其余 = P2 青柠。
func use_player_sheet(player_id: int) -> void:
	setup_from_sheet(TEX_PLAYER if player_id == 1 else TEX_RIVAL)


## 代码零误差切帧：只取每张表的前 4 组双帧动画，跳过 Row 1 Col 4~7 空白区。
func setup_from_sheet(sheet_tex: Texture2D) -> void:
	sprite_sheet = sheet_tex
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")

	var defs: Dictionary = {
		"idle_fr":  {"row": 0, "cols": [0, 1], "fps": 3.0, "loop": true},
		"jump_fr":  {"row": 0, "cols": [2, 3], "fps": 9.0, "loop": false},
		"happy_fr": {"row": 0, "cols": [4, 5], "fps": 5.0, "loop": true},
		"shock_fr": {"row": 0, "cols": [6, 7], "fps": 8.0, "loop": true},
		"idle_br":  {"row": 1, "cols": [0, 1], "fps": 3.0, "loop": true},
		"jump_br":  {"row": 1, "cols": [2, 3], "fps": 9.0, "loop": false},
	}

	for anim_name: String in defs.keys():
		var cfg: Dictionary = defs[anim_name]
		sf.add_animation(anim_name)
		sf.set_animation_speed(anim_name, cfg["fps"])
		sf.set_animation_loop(anim_name, cfg["loop"])
		var row_idx: int = cfg["row"]
		for col_idx: int in cfg["cols"]:
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet_tex
			atlas.region = Rect2(col_idx * FRAME_W, row_idx * FRAME_H, FRAME_W, FRAME_H)
			atlas.filter_clip = true
			sf.add_frame(anim_name, atlas)

	anim_sprite.sprite_frames = sf
	play_idle()


func update_facing_by_delta(move_delta: Vector2) -> void:
	if absf(move_delta.x) > 0.5:
		facing_left = move_delta.x < 0.0
	if absf(move_delta.y) > 0.5:
		facing_back = move_delta.y < 0.0
	anim_sprite.flip_h = facing_left


func play_idle() -> void:
	anim_sprite.flip_h = facing_left
	anim_sprite.play("idle_br" if facing_back else "idle_fr")


## 收租 / 破防吃瘪统一用正面斜侧帧，保留当前左右镜像。
func play_happy() -> void:
	facing_back = false
	anim_sprite.flip_h = facing_left
	anim_sprite.play("happy_fr")


func play_shock() -> void:
	facing_back = false
	anim_sprite.flip_h = facing_left
	anim_sprite.play("shock_fr")


## 过格只平移父节点；贴图内已内置抬升身体 + 留底缩小阴影，禁止额外抛物线 Y 位移。
func step_to_tile(target_local_pos: Vector2, step_duration: float = 0.20) -> void:
	update_facing_by_delta(target_local_pos - position)
	anim_sprite.play("jump_br" if facing_back else "jump_fr")
	var tw := create_tween()
	tw.tween_property(self, "position", target_local_pos, step_duration) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await tw.finished
	play_idle()
