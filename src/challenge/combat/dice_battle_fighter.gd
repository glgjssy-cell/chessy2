class_name DiceBattleFighter
extends Node2D
## 回合制掷骰战斗角色动画组件。
## 三张 256x256 精灵表 4x4 同构切帧，单帧 64x64；脚底阴影中心锁定在局部 (32,58)，
## AnimatedSprite2D.centered=true 时 offset=(0,-26)，故父节点 Y 即精准地面线。
## 帧事件：dice_roll 第 2 帧 emit dice_released；victory_kick 第 1 帧 emit kick_impacted。

signal dice_released
signal kick_impacted

const CELL_SIZE: int = 64

const COMBAT_SHEETS: Dictionary = {
	"male": preload("res://assets/sprites/combat/combat_player_male_sheet.png"),
	"female": preload("res://assets/sprites/combat/combat_player_female_sheet.png"),
	"qingning": preload("res://assets/sprites/combat/combat_rival_qingning_sheet.png"),
}

@onready var anim_sprite: AnimatedSprite2D = $AnimSprite

var character_id: String = "male"
var default_facing_left: bool = false


func _ready() -> void:
	anim_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	anim_sprite.centered = true
	anim_sprite.offset = Vector2(0.0, -26.0)
	if not anim_sprite.frame_changed.is_connected(_on_frame_changed):
		anim_sprite.frame_changed.connect(_on_frame_changed)


## 角色 ID 归一化：支持中文/单字母别名，未知 ID 按席位回退。
func setup_fighter(char_id: String, is_right_seat: bool) -> void:
	var cid: String = char_id.strip_edges().to_lower()
	if cid == "f" or cid == "女" or cid.contains("female"):
		cid = "female"
	elif cid == "m" or cid == "男" or cid == "player" or cid == "human":
		cid = "male"
	elif cid.contains("qingning") or cid.contains("rival"):
		cid = "qingning"
	elif not COMBAT_SHEETS.has(cid):
		cid = "qingning" if is_right_seat else "male"

	character_id = cid
	default_facing_left = is_right_seat
	anim_sprite.flip_h = default_facing_left

	var tex: Texture2D = COMBAT_SHEETS[character_id]
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")

	var defs: Dictionary = {
		"combat_idle":          {"row": 0, "cols": [0, 1, 2, 3], "fps": 5.0, "loop": true},
		"dice_roll":            {"row": 1, "cols": [0, 1, 2, 3], "fps": 9.0, "loop": false},
		"victory_kick":         {"row": 2, "cols": [0, 1, 2],    "fps": 8.0, "loop": false},
		"victory_trample_loop": {"row": 2, "cols": [2, 3],       "fps": 4.5, "loop": true},
		"defeat_knockdown":     {"row": 3, "cols": [0, 1, 2],    "fps": 8.0, "loop": false},
		"defeat_trample_loop":  {"row": 3, "cols": [2, 3],       "fps": 4.5, "loop": true},
	}

	for anim_name: String in defs.keys():
		var cfg: Dictionary = defs[anim_name]
		sf.add_animation(anim_name)
		sf.set_animation_speed(anim_name, cfg["fps"])
		sf.set_animation_loop(anim_name, cfg["loop"])
		var row_idx: int = cfg["row"]
		for col_idx: int in cfg["cols"]:
			var atlas := AtlasTexture.new()
			atlas.atlas = tex
			atlas.region = Rect2(
				float(col_idx * CELL_SIZE), float(row_idx * CELL_SIZE),
				float(CELL_SIZE), float(CELL_SIZE)
			)
			atlas.filter_clip = true
			sf.add_frame(anim_name, atlas)

	anim_sprite.sprite_frames = sf
	play_combat_idle()


func play_combat_idle() -> void:
	anim_sprite.flip_h = default_facing_left
	anim_sprite.play("combat_idle")


## 掷骰动画必须从第 0 帧重播，保证出手帧 dice_released 不漏发。
func play_dice_roll() -> void:
	anim_sprite.flip_h = default_facing_left
	anim_sprite.stop()
	anim_sprite.play("dice_roll")


## 契约反噬：在自己原席位自爆摔趴，随后进入受踩循环。
func play_self_backfire_collapse() -> void:
	anim_sprite.flip_h = default_facing_left
	anim_sprite.play("defeat_knockdown")
	await anim_sprite.animation_finished
	anim_sprite.play("defeat_trample_loop")


func _on_frame_changed() -> void:
	if anim_sprite.animation == "dice_roll" and anim_sprite.frame == 2:
		dice_released.emit()
	elif anim_sprite.animation == "victory_kick" and anim_sprite.frame == 1:
		kick_impacted.emit()
