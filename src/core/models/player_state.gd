class_name PlayerState
extends RefCounted
## 玩家运行时纯数据。Phase 2 起携带资金、地产与角色情感状态。

var player_id: int = 0
var display_name: String = "Player"
var is_ai: bool = false
var pawn_color: Color = Color.WHITE

var current_tile_id: int = 0
var cash: int = 8000
var is_bankrupt: bool = false
var skip_turns: int = 0                 # Phase 3：医院禁足剩余跳过回合数（Phase 2 已预留）
var owned_tile_ids: Array[int] = []

# --- Phase 3：道具卡与临时 Buff ---
var hand_cards: Array[String] = []       # 手牌 ID 列表，上限 CardSystem.MAX_HAND_SIZE(4)
var forced_dice_value: int = 0           # 1~6 表示本回合遥控点数生效，0 表示正常随机
var has_rent_shield: bool = false        # 免租护盾：抵消下一次踩中他人地产的过路费

# --- 路过挑战 / 扩展掷骰博弈字段 ---
var is_in_jail: bool = false
var jail_turns: int = 0                  # 入狱后需跳过的回合数
var is_hospitalized: bool = false        # 与 skip_turns 同步的休眠豁免标记
var is_challenge_immune: bool = false    # 契约豁免：过滤阶段直接剔除
var challenge_die: CustomDieResource     # 角色专属六面骰（由 main_game 注入）

# --- 人格化叙事字段 ---
var character_id: String = "human"
var current_emotion: String = "normal"
var affection: int = 0            # 玩家与该角色的情感羁绊值

func _init(
	p_id: int,
	p_name: String,
	p_is_ai: bool,
	p_color: Color,
	start_tile_id: int = 0
) -> void:
	player_id = p_id
	display_name = p_name
	is_ai = p_is_ai
	pawn_color = p_color
	current_tile_id = start_tile_id

## 挑战豁免状态查询（ChallengeTargetFilter 统一入口）。
## shield_barrier 映射现有的免租护盾：持有护盾者在路过挑战中同样享有豁免。
func has_status(status: StringName) -> bool:
	match status:
		&"challenge_immunity":
			return is_challenge_immune
		&"shield_barrier":
			return has_rent_shield
		&"in_jail":
			return is_in_jail
		&"hospitalized":
			return is_hospitalized or skip_turns > 0
		_:
			return false
