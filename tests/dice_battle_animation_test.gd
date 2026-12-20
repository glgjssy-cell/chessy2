extends SceneTree
## 战斗像素动画验收：切帧规格、帧事件、脚底锚点、踩背咬合与四类结算分支。
## 运行：godot --headless --path <project> --script res://tests/dice_battle_animation_test.gd

var _failed: bool = false
var _released_left: bool = false


func _on_left_dice_released() -> void:
	_released_left = true


func _initialize() -> void:
	await process_frame
	await _run_tests()
	if not _failed:
		print("[PASS] 战斗动画 6 项自检全部通过")
	quit(1 if _failed else 0)


func _check(condition: bool, message: String) -> void:
	if not condition:
		printerr("[FAIL] " + message)
		_failed = true


func _run_tests() -> void:
	var arena: Control = load("res://scenes/ui/dice_clash_arena.tscn").instantiate() as Control
	root.add_child(arena)
	await process_frame

	var stage: DiceBattleStageDirector = arena.find_child("StageDirector", true, false) as DiceBattleStageDirector
	_check(stage != null, "战斗舞台导演节点缺失")
	if stage == null:
		return
	var left: DiceBattleFighter = stage.left_fighter
	var right: DiceBattleFighter = stage.right_fighter

	# 1. 切帧规格 / 像素过滤 / 脚底锚点。
	var frames: SpriteFrames = left.anim_sprite.sprite_frames
	_check(frames.get_frame_count("combat_idle") == 4, "combat_idle 应为 4 帧")
	_check(frames.get_frame_count("dice_roll") == 4, "dice_roll 应为 4 帧")
	_check(frames.get_frame_count("victory_kick") == 3, "victory_kick 应为 3 帧")
	_check(frames.get_frame_count("victory_trample_loop") == 2, "victory_trample_loop 应为 2 帧")
	_check(frames.get_frame_count("defeat_knockdown") == 3, "defeat_knockdown 应为 3 帧")
	_check(left.anim_sprite.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "战斗小人必须 Nearest 采样")
	_check(is_equal_approx(left.anim_sprite.offset.y, -26.0), "脚底锚点 offset 必须为 (0,-26)")
	_check(is_equal_approx(frames.get_animation_speed("dice_roll"), 9.0), "dice_roll FPS 应为 9")
	print("[TEST] 切帧/过滤/锚点规格正确")

	# 2. 席位分配与默认朝向：左席朝右、右席朝左。
	stage.init_encounter("male", "qingning")
	_check(left.character_id == "male" and right.character_id == "qingning", "角色 ID 解析错误")
	_check(not left.anim_sprite.flip_h and right.anim_sprite.flip_h, "左右席默认朝向错误")
	print("[TEST] 席位角色与默认朝向正确")

	# 3. 掷骰出手帧：dice_spawned 必须在 dice_roll 第 2 帧触发。
	_released_left = false
	left.dice_released.connect(_on_left_dice_released)
	stage.perform_simultaneous_roll()
	await stage.dice_spawned
	_check(left.anim_sprite.frame == 2, "dice_spawned 应在第 2 帧触发")
	await stage.roll_sequence_finished
	_check(_released_left, "dice_released 帧事件未发出")
	_check(not stage.roll_in_progress, "掷骰序列结束后仍标记为进行中")
	print("[TEST] 掷骰出手帧事件同步正确")

	# 4. 左席胜者：踩背偏移 (-13,-2)*S、flip_h 统一、Z 置顶。
	stage.init_encounter("male", "qingning")
	await stage.play_outcome_finisher("NORMAL_WIN", true, false)
	_check(left.anim_sprite.animation == "victory_trample_loop", "左席胜者未进入踩背循环")
	_check(right.anim_sprite.animation == "defeat_trample_loop", "败者未进入受踩循环")
	var s: float = stage.fighter_pixel_scale
	var expected: Vector2 = right.position + Vector2(-13.0 * s, -2.0 * s)
	_check((left.position - expected).length() < 0.01, "踩背偏移不符合 (-13,-2)*S")
	_check(left.anim_sprite.flip_h == right.anim_sprite.flip_h, "败者 flip_h 未与胜者统一")
	_check(left.z_index > right.z_index, "胜者未置顶")
	print("[TEST] 左胜踩背坐标与镜像正确")

	# 5. 右席胜者（碾压）：自动镜像朝左，仍精确踩背。
	stage.init_encounter("female", "qingning")
	await stage.play_outcome_finisher("DOMINATION_WIN", false, false)
	_check(right.anim_sprite.animation == "victory_trample_loop", "右席胜者未进入踩背循环")
	_check(right.anim_sprite.flip_h, "右席胜者应朝左")
	_check(right.anim_sprite.flip_h == left.anim_sprite.flip_h, "右胜时败者未统一镜像")
	var expected_r: Vector2 = left.position + Vector2(13.0 * s, -2.0 * s)
	_check((right.position - expected_r).length() < 0.01, "右胜踩背镜像偏移错误")
	print("[TEST] 右胜碾压镜像与踩背坐标正确")

	# 6. 契约反噬留在原席位自爆 + 平局回待机。
	stage.init_encounter("male", "qingning")
	await stage.play_outcome_finisher("CONTRACT_BREACH", false, true)
	_check(left.anim_sprite.animation == "defeat_trample_loop", "违约者未自爆摔趴")
	_check(right.anim_sprite.animation == "combat_idle", "幸存者应保持待机")
	_check(is_equal_approx(left.position.x, stage.left_seat_pos.x), "违约者不在原席位")
	stage.init_encounter("male", "qingning")
	await stage.play_outcome_finisher("DRAW", false, false)
	_check(left.anim_sprite.animation == "combat_idle" and right.anim_sprite.animation == "combat_idle", "平局未回待机")
	print("[TEST] 契约反噬与平局分支正确")

	arena.queue_free()
