class_name DiceBattleStageDirector
extends Node2D
## 双人像素战斗舞台总导演：席位初始化、掷骰/重掷演出、四类结算分支与踩背咬合。
## 严格使用 TRAMPLE_OFFSET_1X=(-13,-2) 与 KICK_STANDOFF_X_1X=-22，按 S=scale.x 缩放；
## 胜者前靴压在败者腰背，双方 flip_h 在踢击阶段统一随进攻方向镜像。

## 角色挥臂到 dice_roll 第 2 帧（骰子离手）时发出，side 为 "left" / "right"。
signal central_dice_spawn_requested(roller_side: String)
## 一次掷骰序列中首次出手帧；供赌桌 UI 启动骰子翻滚并 await。
signal dice_spawned
## 掷骰动画整段结束（含单次重掷）。
signal roll_sequence_finished
## 结算演出全部播完。
signal stage_finisher_completed

const TRAMPLE_OFFSET_1X: Vector2 = Vector2(-13.0, -2.0)
const KICK_STANDOFF_X_1X: float = -22.0

@export var fighter_pixel_scale: float = 3.0
@export var left_seat_pos: Vector2 = Vector2(168.0, 256.0)
@export var right_seat_pos: Vector2 = Vector2(512.0, 256.0)

@onready var left_fighter: DiceBattleFighter = $LeftFighter
@onready var right_fighter: DiceBattleFighter = $RightFighter

var roll_in_progress: bool = false

var _dice_spawn_emitted: bool = false
var _pending_kick_shake: float = 4.0
var _shake_tween: Tween


func _ready() -> void:
	left_fighter.dice_released.connect(_on_fighter_dice_released.bind("left"))
	right_fighter.dice_released.connect(_on_fighter_dice_released.bind("right"))
	left_fighter.kick_impacted.connect(_on_kick_impacted)
	right_fighter.kick_impacted.connect(_on_kick_impacted)
	init_encounter("male", "qingning")


func init_encounter(left_char_id: String, right_char_id: String = "qingning") -> void:
	position = Vector2.ZERO
	roll_in_progress = false
	left_fighter.scale = Vector2(fighter_pixel_scale, fighter_pixel_scale)
	right_fighter.scale = Vector2(fighter_pixel_scale, fighter_pixel_scale)
	left_fighter.position = left_seat_pos
	right_fighter.position = right_seat_pos
	left_fighter.z_index = 10
	right_fighter.z_index = 10
	left_fighter.setup_fighter(left_char_id, false)
	right_fighter.setup_fighter(right_char_id, true)


func perform_simultaneous_roll() -> void:
	roll_in_progress = true
	_dice_spawn_emitted = false
	left_fighter.play_dice_roll()
	right_fighter.play_dice_roll()
	await left_fighter.anim_sprite.animation_finished
	roll_in_progress = false
	roll_sequence_finished.emit()


func perform_single_reroll(is_right_side: bool) -> void:
	roll_in_progress = true
	_dice_spawn_emitted = false
	var actor: DiceBattleFighter = right_fighter if is_right_side else left_fighter
	actor.play_dice_roll()
	await actor.anim_sprite.animation_finished
	roll_in_progress = false
	roll_sequence_finished.emit()


## outcome_type: NORMAL_WIN / DOMINATION_WIN / DRAW / CONTRACT_BREACH / FORFEIT
func play_outcome_finisher(outcome_type: String, left_won: bool, breach_on_left: bool = true) -> void:
	match outcome_type:
		"DRAW", "FORFEIT":
			left_fighter.play_combat_idle()
			right_fighter.play_combat_idle()
			stage_finisher_completed.emit()
		"CONTRACT_BREACH":
			var victim: DiceBattleFighter = left_fighter if breach_on_left else right_fighter
			var survivor: DiceBattleFighter = right_fighter if breach_on_left else left_fighter
			survivor.play_combat_idle()
			_shake_stage(7.0)
			await victim.play_self_backfire_collapse()
			stage_finisher_completed.emit()
		"NORMAL_WIN", "DOMINATION_WIN":
			var winner: DiceBattleFighter = left_fighter if left_won else right_fighter
			var loser: DiceBattleFighter = right_fighter if left_won else left_fighter
			await _execute_kick_and_trample(winner, loser, outcome_type == "DOMINATION_WIN")
			stage_finisher_completed.emit()
		_:
			left_fighter.play_combat_idle()
			right_fighter.play_combat_idle()
			stage_finisher_completed.emit()


func _execute_kick_and_trample(
	winner: DiceBattleFighter, loser: DiceBattleFighter, is_domination: bool
) -> void:
	var dir: float = 1.0 if winner.position.x <= loser.position.x else -1.0
	var win_flip: bool = (dir < 0.0)
	var s: float = fighter_pixel_scale

	winner.z_index = loser.z_index + 1
	winner.anim_sprite.flip_h = win_flip
	_pending_kick_shake = 8.0 if is_domination else 4.0

	# 阶段 1：冲刺贴近至踢击距离，暴击火花刚好炸在败者胸前。
	var kick_pos: Vector2 = loser.position + Vector2(KICK_STANDOFF_X_1X * dir * s, 0.0)
	var dash_tw := create_tween()
	dash_tw.tween_property(winner, "position", kick_pos, 0.14) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await dash_tw.finished

	# 阶段 2：正蹬暴击（F1 震屏）+ 败者被踹飞趴地；双方 flip_h 统一。
	loser.anim_sprite.flip_h = win_flip
	winner.anim_sprite.play("victory_kick")
	loser.anim_sprite.play("defeat_knockdown")

	# 阶段 3：F1->F2 在 0.12s 内跨步滑入踩背位，与败者背部 1px 压扁帧咬合。
	var trample_pos: Vector2 = loser.position + Vector2(
		TRAMPLE_OFFSET_1X.x * dir * s, TRAMPLE_OFFSET_1X.y * s
	)
	var step_tw := create_tween()
	step_tw.tween_interval(0.22)
	step_tw.tween_property(winner, "position", trample_pos, 0.12) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await winner.anim_sprite.animation_finished

	# 阶段 4：无缝切入踩背轻碾 + 比耶/Wink vs 受压发抖的同步结算循环。
	winner.position = trample_pos
	winner.anim_sprite.play("victory_trample_loop")
	loser.anim_sprite.play("defeat_trample_loop")


func _on_fighter_dice_released(roller_side: String) -> void:
	central_dice_spawn_requested.emit(roller_side)
	if not _dice_spawn_emitted:
		_dice_spawn_emitted = true
		dice_spawned.emit()


func _on_kick_impacted() -> void:
	_shake_stage(_pending_kick_shake)


func _shake_stage(amplitude: float) -> void:
	if _shake_tween != null and _shake_tween.is_running():
		_shake_tween.kill()
	position = Vector2.ZERO
	var tw := create_tween()
	tw.tween_property(self, "position", Vector2(amplitude, -amplitude * 0.6), 0.04)
	tw.tween_property(self, "position", Vector2(-amplitude * 0.8, amplitude * 0.5), 0.04)
	tw.tween_property(self, "position", Vector2(amplitude * 0.4, 0.0), 0.04)
	tw.tween_property(self, "position", Vector2.ZERO, 0.04)
	_shake_tween = tw
