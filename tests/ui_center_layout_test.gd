extends SceneTree
## Web 自适应布局回归（源码静态检查）：屏幕居中/贴边控件必须用视口锚点，
## 不得写死 1280x720 绝对坐标。这里不实例化场景，避免自定义主循环下 Autoload 未注入。
## 运行：godot --headless --path <project> --script res://tests/ui_center_layout_test.gd

const HUD_TSCN: String = "res://scenes/ui/hud_panel.tscn"
const HUD_GD: String = "res://src/ui/hud_panel.gd"
const SHOP_TSCN: String = "res://scenes/ui/shop_ui.tscn"
const CHALLENGE_TSCN: String = "res://scenes/ui/challenge_overlay.tscn"

func _initialize() -> void:
	var failed: bool = false
	var hud_tscn: String = _read(HUD_TSCN)
	var hud_gd: String = _read(HUD_GD)
	var shop_tscn: String = _read(SHOP_TSCN)
	var challenge_tscn: String = _read(CHALLENGE_TSCN)

	# --- HUD：屏幕中央骰子组 + 居中弹窗 ---
	for node_name: String in [
		"DiceGlow", "DiceFace", "DiceLabel", "RollHintLabel",
		"PropertyPanel", "MatchEndPanel"
	]:
		failed = _require_center(_node_block(hud_tscn, node_name), "hud_panel.tscn/" + node_name) or failed

	# --- HUD：青柠角色 UI 以金钱框中心锚在右半屏中心（0.75W），偏移左右对称 ---
	failed = _require_anchors(
		_node_block(hud_tscn, "PlayerBarP2"),
		["anchor_left = 0.75", "anchor_right = 0.75",
			"offset_left = -128.0", "offset_right = 128.0"],
		"hud_panel.tscn/PlayerBarP2"
	) or failed
	failed = _require_anchors(
		_node_block(hud_tscn, "HudOpponentCard"),
		["anchor_left = 0.75", "anchor_right = 0.75"],
		"hud_panel.tscn/HudOpponentCard"
	) or failed

	# --- HUD：代码构建的浮层必须走同一个中心锚点 helper ---
	for call: String in [
		"_set_center_anchor(_dice_panel",
		"_set_center_anchor(_chance_panel",
		"_set_center_anchor(_jail_panel"
	]:
		failed = _require(hud_gd, call, "hud_panel.gd: " + call) or failed
	failed = _require(hud_gd, "control.anchor_left = 0.5", "hud_panel.gd: helper 中心锚点") or failed
	failed = _require(hud_gd, "_hand_hint.anchor_top = 1.0", "hud_panel.gd: 手牌提示贴底") or failed
	failed = _require(hud_gd, "_hand_box.anchor_top = 1.0", "hud_panel.gd: 手牌栏贴底") or failed
	# --- 骰子动画：只改锚点 offset，禁止写 Control.position ---
	# 写 position 会按当前父控件尺寸反算 offset；Web 下 get_viewport().size
	# 是画布像素尺寸，与 canvas_items + expand 的控件逻辑尺寸不一致，会永久破坏锚点。
	failed = _require(hud_gd, "_dice_base_offset = Vector2(", "hud_panel.gd: 缓存骰子锚点偏移") or failed
	failed = _require(hud_gd, "face.offset_top = _dice_base_offset.y", "hud_panel.gd: 抖动走 offset") or failed
	failed = _forbid(hud_gd, "face.position =", "骰子动画写 position 会破坏锚点") or failed
	failed = _forbid(hud_gd, "get_viewport().size", "骰子动画用画布像素尺寸反推锚点基准") or failed

	# --- 商店弹窗 / 挑战提示同样必须居中 ---
	failed = _require_center(_node_block(shop_tscn, "Modal"), "shop_ui.tscn/Modal") or failed
	failed = _require_center(
		_node_block(challenge_tscn, "PassPromptPanel"),
		"challenge_overlay.tscn/PassPromptPanel"
	) or failed
	for node_name: String in ["AttackerCutIn", "DefenderCutIn"]:
		failed = _require_center(
			_node_block(challenge_tscn, node_name), "challenge_overlay.tscn/" + node_name
		) or failed

	# --- 回归护栏：这些旧绝对坐标一旦回来就判失败 ---
	for stale: String in [
		"offset_left = 598.0",    # DiceFace
		"offset_left = 560.0",    # DiceGlow / DiceLabel
		"offset_left = 440.0",    # PropertyPanel
		"offset_left = 390.0",    # MatchEndPanel
		"offset_left = 148.0",    # Shop Modal
		"offset_left = 250.0",    # AttackerCutIn
		"offset_left = 830.0"     # DefenderCutIn
	]:
		failed = _forbid(hud_tscn + shop_tscn + challenge_tscn, stale, "旧写死坐标: " + stale) or failed

	# --- 运行时验证：不同父控件尺寸下骰子必须保持锚点中心，滚动后也不能漂移 ---
	failed = await _runtime_dice_center_check() or failed

	if failed:
		printerr("[FAIL] Web 自适应布局：存在未锚定或写死 1280x720 坐标的屏幕居中/贴边控件")
		quit(1)
	else:
		print("[PASS] Web 自适应布局：骰子/弹窗居中、青柠 UI 右半屏居中、手牌栏贴底，均使用视口锚点")
		quit(0)

## 运行时回归：静态锚点检查通过不代表运行时正确。
## 旧实现在 _ready 写 face.position 反推基准，尺寸一变就把骰子永久推离中心。
func _runtime_dice_center_check() -> bool:
	var bus: Node = load("res://src/autoload/event_bus.gd").new()
	bus.name = "EventBus"
	root.add_child(bus)
	var dm: Node = load("res://src/narrative/dialogue_manager.gd").new()
	dm.name = "DialogueManager"
	root.add_child(dm)
	var hud: Node = load("res://scenes/ui/hud_panel.tscn").instantiate()
	root.add_child(hud)
	await process_frame
	await process_frame
	var hud_root: Control = hud.get_node("Root") as Control
	var face: TextureRect = hud.get_node("Root/DiceFace") as TextureRect
	var failed: bool = false
	# DiceFace 比锚点中心上移 20px（下方 DiceLabel 占位），属原有设计。
	var expected_offset: Vector2 = Vector2(0.0, -20.0)
	for size: Vector2 in [Vector2(1280.0, 720.0), Vector2(1600.0, 900.0), Vector2(1024.0, 768.0)]:
		hud_root.size = size
		await process_frame
		var center: Vector2 = face.get_global_rect().get_center()
		var expected: Vector2 = size * 0.5 + expected_offset
		if center.distance_to(expected) > 1.0:
			printerr("[FAIL] 骰子运行时未居中: 父控件=", size, " 实际=", center, " 期望=", expected)
			failed = true
	# 掷骰演出结束后同样不能漂移
	bus.dice_rolled.emit(1, 4)
	await create_timer(1.2).timeout
	var after: Vector2 = face.get_global_rect().get_center()
	var expected_after: Vector2 = hud_root.size * 0.5 + expected_offset
	if after.distance_to(expected_after) > 1.0:
		printerr("[FAIL] 骰子滚动后未回中心: 实际=", after, " 期望=", expected_after)
		failed = true
	return failed

func _read(path: String) -> String:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		printerr("[FAIL] 无法读取 ", path)
		return ""
	return file.get_as_text()

func _node_block(text: String, node_name: String) -> String:
	var marker: String = "[node name=\"" + node_name + "\""
	var start: int = text.find(marker)
	if start < 0:
		return ""
	var next: int = text.find("[node ", start + marker.length())
	if next < 0:
		return text.substr(start)
	return text.substr(start, next - start)

func _require(text: String, needle: String, label: String) -> bool:
	if text.find(needle) < 0:
		printerr("[FAIL] ", label)
		return true
	return false

func _forbid(text: String, needle: String, label: String) -> bool:
	if text.find(needle) >= 0:
		printerr("[FAIL] ", label)
		return true
	return false

func _require_anchors(block: String, needles: Array[String], label: String) -> bool:
	if block.is_empty():
		printerr("[FAIL] 找不到节点 ", label)
		return true
	var failed: bool = false
	for needle: String in needles:
		failed = _require(block, needle, label + " 缺少 " + needle) or failed
	return failed

func _require_center(block: String, label: String) -> bool:
	return _require_anchors(block, [
		"anchor_left = 0.5", "anchor_top = 0.5",
		"anchor_right = 0.5", "anchor_bottom = 0.5"
	], label)
