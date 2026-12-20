class_name QingningPortraitUI
extends Control
## Batch 3：青柠混合模式立绘组件。
## 5 种「坐姿母本 + 200x160 局部贴片」表情 + 3 种「600x800 独立动作整图」，共 8 状态。
## 底图与贴片共用左上角原点，贴片偏移严格来自裁切窗口 Rect2(175,134,200,160)。

const TEX_BODY_BASE: Texture2D = preload("res://assets/sprites/characters/qingning/qingning_body_base.webp")

const FULL_POSE_TEXTURES: Dictionary = {
	"victory_peace": preload("res://assets/sprites/characters/qingning/qingning_pose_victory_peace.webp"),
	"taunt_finger": preload("res://assets/sprites/characters/qingning/qingning_pose_taunt_finger.webp"),
	"mock_clap": preload("res://assets/sprites/characters/qingning/qingning_pose_mock_clap.webp"),
}

const FACE_PATCH_TEXTURES: Dictionary = {
	"smug": preload("res://assets/sprites/characters/qingning/qingning_face_smug.webp"),
	"angry": preload("res://assets/sprites/characters/qingning/qingning_face_angry.webp"),
	"panic": preload("res://assets/sprites/characters/qingning/qingning_face_panic.webp"),
	"touched": preload("res://assets/sprites/characters/qingning/qingning_face_touched.webp"),
}

## 右上角头像复用同一套节点树：固定头部裁剪窗口，8 状态零偏移。
const AVATAR_CROP_RECT: Rect2 = Rect2(145.0, 42.0, 270.0, 270.0)
const FACE_PATCH_OFFSET: Vector2 = Vector2(175.0, 134.0)
const PORTRAIT_SIZE: Vector2 = Vector2(600.0, 800.0)

@onready var body_base: TextureRect = $BodyBase
@onready var face_patch: TextureRect = $FacePatch

var current_state: String = "normal"


func _ready() -> void:
	# 禁止继承 BoardView 的 Nearest 采样，高清立绘一律线性 + Mipmap。
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size = PORTRAIT_SIZE
	size = PORTRAIT_SIZE
	body_base.position = Vector2.ZERO
	body_base.size = PORTRAIT_SIZE
	face_patch.position = FACE_PATCH_OFFSET
	face_patch.size = Vector2(200.0, 160.0)
	set_portrait_state("normal")


## state_id: normal / smug / angry / panic / touched /
##           victory_peace / taunt_finger / mock_clap
func set_portrait_state(state_id: String) -> void:
	current_state = state_id
	if FULL_POSE_TEXTURES.has(state_id):
		# 独立动作整图：头部已在图内，贴片必须隐藏，底图绝不隐藏。
		body_base.texture = FULL_POSE_TEXTURES[state_id]
		face_patch.texture = null
		face_patch.visible = false
		return

	body_base.texture = TEX_BODY_BASE
	var patch_tex: Texture2D = FACE_PATCH_TEXTURES.get(state_id, null)
	if patch_tex != null:
		face_patch.texture = patch_tex
		face_patch.visible = true
	else:
		face_patch.texture = null
		face_patch.visible = false


## 把 600x800 立绘按 Rect2(145,42,270,270) 头部窗口缩放进方形头像裁剪框。
func apply_as_hud_avatar_child(target_box_size: Vector2) -> void:
	var s := Vector2(
		target_box_size.x / AVATAR_CROP_RECT.size.x,
		target_box_size.y / AVATAR_CROP_RECT.size.y
	)
	scale = s
	position = Vector2(
		-AVATAR_CROP_RECT.position.x * s.x,
		-AVATAR_CROP_RECT.position.y * s.y
	)
