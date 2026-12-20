extends SceneTree
## Batch 3 / Batch 4 美术接入验收：立绘 8 状态、贴片偏移、像素小人 6 动画与禁区帧。
## 运行：godot --headless --path <project> --script res://tests/batch3_batch4_art_test.gd

const PORTRAIT_SCENE: PackedScene = preload("res://scenes/ui/qingning_portrait_ui.tscn")
const PAWN_SCENE: PackedScene = preload("res://scenes/entities/pawn_actor.tscn")

const BASE_PATH: String = "res://assets/sprites/characters/qingning/"
const PAWN_PATH: String = "res://assets/sprites/pawns/"

const FACE_STATES: Array[String] = ["smug", "angry", "panic", "touched"]
const POSE_STATES: Array[String] = ["victory_peace", "taunt_finger", "mock_clap"]


func _initialize() -> void:
	var failed: bool = false

	# --- Batch 3：8 状态立绘 ---
	var portrait: QingningPortraitUI = PORTRAIT_SCENE.instantiate() as QingningPortraitUI
	root.add_child(portrait)
	# SceneTree 脚本中 _ready / @onready 在首帧才完成，等一帧再断言。
	await process_frame

	if portrait.texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS:
		printerr("[FAIL] 立绘根节点未使用 Linear+Mipmaps 过滤")
		failed = true
	if portrait.face_patch.position != Vector2(175.0, 134.0):
		printerr("[FAIL] 贴片偏移错误: ", portrait.face_patch.position)
		failed = true

	var states: Array[String] = ["normal"]
	states.append_array(FACE_STATES)
	states.append_array(POSE_STATES)
	for state: String in states:
		portrait.set_portrait_state(state)
		var expected_path: String = BASE_PATH + "qingning_body_base.webp"
		var expected_patch: bool = false
		if POSE_STATES.has(state):
			expected_path = BASE_PATH + "qingning_pose_" + state + ".webp"
		elif FACE_STATES.has(state):
			expected_patch = true
		var body_ok: bool = portrait.body_base.texture != null \
			and portrait.body_base.texture.resource_path == expected_path
		var patch_ok: bool = portrait.face_patch.visible == expected_patch \
			and (portrait.face_patch.texture != null) == expected_patch
		if not body_ok or not patch_ok or not portrait.body_base.visible:
			printerr("[FAIL] 状态 ", state, " 组合错误: body=", expected_path,
				" patch=", portrait.face_patch.visible)
			failed = true

	# --- Batch 4：双角色像素小人 ---
	var pawn: PawnActor = PAWN_SCENE.instantiate() as PawnActor
	root.add_child(pawn)
	await process_frame
	pawn.setup(1, Color("#E84E5C"), "P1", Vector2(-7.0, -3.0))
	if pawn.sprite_sheet == null or not pawn.sprite_sheet.resource_path.ends_with("pawn_player_sheet.png"):
		printerr("[FAIL] P1 贴图未加载")
		failed = true
	if pawn.anim_sprite.offset != Vector2(0.0, -18.0):
		printerr("[FAIL] 脚底锚点 offset 错误: ", pawn.anim_sprite.offset)
		failed = true
	if pawn.anim_sprite.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
		printerr("[FAIL] 像素小人未使用 Nearest 采样")
		failed = true

	var sf: SpriteFrames = pawn.anim_sprite.sprite_frames
	var expected_anims: Array[String] = [
		"idle_fr", "jump_fr", "happy_fr", "shock_fr", "idle_br", "jump_br"
	]
	for anim: String in expected_anims:
		if sf == null or not sf.has_animation(anim):
			printerr("[FAIL] 缺少动画 ", anim)
			failed = true
			continue
		if sf.get_frame_count(anim) != 2:
			printerr("[FAIL] 动画 ", anim, " 帧数=", sf.get_frame_count(anim))
			failed = true
		for i: int in range(sf.get_frame_count(anim)):
			var atlas: AtlasTexture = sf.get_frame_texture(anim, i) as AtlasTexture
			if atlas == null or atlas.region.size != Vector2(32.0, 48.0):
				printerr("[FAIL] 动画 ", anim, " 第 ", i, " 帧尺寸错误")
				failed = true
				continue
			# Row 1 Col 4~7 必须全空，绝不能被任何动画引用。
			if atlas.region.position.y >= 48.0 and atlas.region.position.x >= 128.0:
				printerr("[FAIL] 动画 ", anim, " 引用了第二行透明禁区帧")
				failed = true

	var jump_tex: AtlasTexture = sf.get_frame_texture("jump_fr", 1) as AtlasTexture
	if jump_tex != null and jump_tex.region != Rect2(96.0, 0.0, 32.0, 48.0):
		printerr("[FAIL] jump_fr 腾空帧裁切错误: ", jump_tex.region)
		failed = true

	pawn.setup(2, Color("#A8DC44"), "AI", Vector2(7.0, 3.0))
	if pawn.sprite_sheet == null or not pawn.sprite_sheet.resource_path.ends_with("pawn_rival_qingning_sheet.png"):
		printerr("[FAIL] P2 青柠贴图未加载")
		failed = true

	portrait.queue_free()
	pawn.queue_free()

	if failed:
		quit(1)
	else:
		print("[PASS] Batch3/4 美术验收：8 状态立绘 / 贴片偏移 / 6 动画 / 脚底锚点 / 阵营贴图均正常")
		quit(0)
