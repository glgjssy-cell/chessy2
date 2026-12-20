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
var skip_turns: int = 0                 # Phase 3：监狱禁足剩余跳过回合数（Phase 2 已预留）
var owned_tile_ids: Array[int] = []

# --- Phase 3：道具卡与临时 Buff ---
var hand_cards: Array[String] = []       # 手牌 ID 列表，上限 CardSystem.MAX_HAND_SIZE(4)
var forced_dice_value: int = 0           # 1~6 表示本回合遥控点数生效，0 表示正常随机
var has_rent_shield: bool = false        # 免租护盾：抵消下一次踩中他人地产的过路费

# --- 路过挑战 / 扩展掷骰博弈字段 ---
var is_in_jail: bool = false
var jail_turns: int = 0                  # 旧版入狱跳回合计数（保留兼容，出狱判定已改由 jail_break_threshold 驱动）
var jail_break_threshold: int = 5        # 回合开始出狱判定所需最小点数；失败一次 -1，最低 1
var is_imprisoned: bool = false        # 与 skip_turns 同步的休眠豁免标记
var is_challenge_immune: bool = false    # 契约豁免：过滤阶段直接剔除
var challenge_die: CustomDieResource     # 角色专属六面骰（由 main_game 注入）

# --- 人格化叙事字段 ---
var character_id: String = "human"
var current_emotion: String = "normal"
var excitement: int = 0           # 玩家与该角色的兴奋值（0~100）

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

## 进入监狱：重置出狱判定门槛为 5。挑战入狱会另外设置旧的 jail_turns 计数。
func enter_jail() -> void:
	is_in_jail = true
	jail_break_threshold = 5

## 出狱成功：清零监狱状态并复位门槛，保证下次入狱从 5 点重新判定。
func leave_jail() -> void:
	is_in_jail = false
	jail_turns = 0
	jail_break_threshold = 5

## 出狱判定失败：门槛 -1（最低 1 点），下回合按新点数显示判定骰。
func fail_jail_break() -> void:
	jail_break_threshold = maxi(1, jail_break_threshold - 1)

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
		&"imprisoned":
			return is_imprisoned or skip_turns > 0
		_:
			return false
