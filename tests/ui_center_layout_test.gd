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

	# --- HUD：右侧资产栏贴右边缘 ---
	failed = _require_anchors(
		_node_block(hud_tscn, "PlayerBarP2"),
		["anchor_left = 1.0", "anchor_right = 1.0"],
		"hud_panel.tscn/PlayerBarP2"
	) or failed
	failed = _require_anchors(
		_node_block(hud_tscn, "HudOpponentCard"),
		["anchor_left = 1.0", "anchor_right = 1.0"],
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
	failed = _require(hud_gd, "get_viewport().size_changed.connect(_on_viewport_size_changed)",
		"hud_panel.gd: 视口变化时刷新骰子动画基准") or failed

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

	if failed:
		printerr("[FAIL] Web 自适应布局：存在未锚定或写死 1280x720 坐标的屏幕居中/贴边控件")
		quit(1)
	else:
		print("[PASS] Web 自适应布局：骰子/弹窗居中、右侧资产栏贴边、手牌栏贴底，均使用视口锚点")
		quit(0)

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
