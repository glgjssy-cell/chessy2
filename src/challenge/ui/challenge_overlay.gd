class_name ChallengeOverlay
extends CanvasLayer
## 顶层挑战浮层（layer=30）：路过询问条 + 对撞切入 + 赌桌挂载根。
## 所有节点都在独立 CanvasLayer 内创建/销毁，主棋盘节点状态完整保留。
## 单机游戏：询问条不设倒计时，玩家未做选择前流程一直等待。

const COLOR_GOLD: Color = Color("#FCDE84")
const COLOR_BODY: Color = Color("#F7F1E3")

@onready var _prompt: PanelContainer = $PassPromptPanel
@onready var _prompt_target: Label = $PassPromptPanel/PromptVBox/TargetLabel
@onready var _prompt_detail: Label = $PassPromptPanel/PromptVBox/DetailLabel
@onready var _prompt_index: Label = $PassPromptPanel/PromptVBox/IndexLabel
@onready var _challenge_button: Button = $PassPromptPanel/PromptVBox/ButtonRow/ChallengeButton
@onready var _skip_button: Button = $PassPromptPanel/PromptVBox/ButtonRow/SkipButton
@onready var _cut_in: Control = $VersusCutInRoot
@onready var _cut_attacker: Panel = $VersusCutInRoot/AttackerCutIn
@onready var _cut_defender: Panel = $VersusCutInRoot/DefenderCutIn
@onready var _arena_mount: Control = $ArenaMountRoot

var _active_prompt_id: int = -1
var _cut_tween: Tween
var _prompt_callbacks: Array[Callable] = []

func _ready() -> void:
	layer = 30
	var cjk_theme: Theme = load("res://assets/fonts/cjk_theme.tres") as Theme
	_prompt.theme = cjk_theme
	_cut_in.theme = cjk_theme
	_prompt.visible = false
	_cut_in.visible = false
	_arena_mount.visible = false
	EventBus.challenge_prompt_requested.connect(_on_prompt_requested)
	EventBus.challenge_finished.connect(_on_challenge_finished)

# -----------------------------------------------------------------------------
# 路过确认条：无倒计时，玩家点选前一直等待
# mode == "initiate"：玩家路过 AI，询问是否发起挑战
# mode == "defend"：AI 路过人类玩家，询问接受挑战 / 上贡认输
# -----------------------------------------------------------------------------

func _on_prompt_requested(
	request_id: int, prompt: Dictionary, _timeout_sec: float
) -> void:
	_clear_prompt_callbacks()
	_active_prompt_id = request_id
	var mode: String = str(prompt.get("mode", "initiate"))
	var idx: int = int(prompt.get("candidate_index", 0))
	var total: int = int(prompt.get("candidate_total", 0))
	if mode == "defend":
		var challenger: String = str(prompt.get("mover_name", "对手"))
		_prompt_target.text = challenger + " 向你发起挑战！"
		_prompt_detail.text = (
			"对方现金 ¥" + str(prompt.get("mover_cash", 0))
			+ "　·　途经格 #" + str(prompt.get("tile_id", -1))
		)
		_prompt_index.text = "接受挑战，还是上贡认输？"
		_challenge_button.text = "接受挑战"
		_skip_button.text = "上贡认输"
	else:
		_prompt_target.text = str(prompt.get("target_name", "对手"))
		_prompt_detail.text = (
			"现金 ¥" + str(prompt.get("target_cash", 0)) + "　·　途经格 #" + str(prompt.get("tile_id", -1))
		)
		_prompt_index.text = (
			"目标 " + str(idx) + "/" + str(total) + " · 是否发起挑战？"
			if idx > 0 and total > 0 else "是否发起挑战？"
		)
		_challenge_button.text = "发起挑战"
		_skip_button.text = "放行 / 跳过"
	_prompt.visible = true

	for accepted: bool in [true, false]:
		var button: Button = _challenge_button if accepted else _skip_button
		var callback := Callable(self, "_answer_prompt").bind(accepted)
		if button.pressed.is_connected(callback) == false:
			button.pressed.connect(callback)
			_prompt_callbacks.append(callback)

func _answer_prompt(accepted: bool) -> void:
	if _active_prompt_id < 0:
		return
	var request_id: int = _active_prompt_id
	_active_prompt_id = -1
	_prompt.visible = false
	EventBus.challenge_prompt_resolved.emit(request_id, accepted)

func _clear_prompt_callbacks() -> void:
	var buttons: Array[Button] = [_challenge_button, _skip_button]
	for callback: Callable in _prompt_callbacks:
		for button: Button in buttons:
			if button.pressed.is_connected(callback):
				button.pressed.disconnect(callback)
	_prompt_callbacks.clear()

# -----------------------------------------------------------------------------
# 立绘对撞切入 + 赌桌挂载
# -----------------------------------------------------------------------------

func mount_arena(arena: Control, ctx: ChallengeContext) -> void:
	_arena_mount.visible = true
	_arena_mount.add_child(arena)
	_play_cut_in(ctx)

func _play_cut_in(ctx: ChallengeContext) -> void:
	_cut_in.visible = true
	$VersusCutInRoot/AttackerCutIn/Label.text = ctx.attacker.display_name
	$VersusCutInRoot/DefenderCutIn/Label.text = ctx.defender.display_name
	_cut_attacker.position = Vector2(-420.0, 210.0)
	_cut_defender.position = Vector2(1280.0, 210.0)
	_cut_attacker.modulate.a = 0.0
	_cut_defender.modulate.a = 0.0
	if _cut_tween != null and _cut_tween.is_running():
		_cut_tween.kill()
	_cut_tween = create_tween().set_parallel(true)
	_cut_tween.tween_property(_cut_attacker, "position:x", 250.0, 0.32) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_cut_tween.tween_property(_cut_defender, "position:x", 830.0, 0.32) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_cut_tween.tween_property(_cut_attacker, "modulate:a", 1.0, 0.24)
	_cut_tween.tween_property(_cut_defender, "modulate:a", 1.0, 0.24)
	_cut_tween.chain().tween_interval(0.18)
	_cut_tween.tween_property(_cut_in, "modulate:a", 0.0, 0.2)
	_cut_tween.tween_callback(func() -> void:
		_cut_in.visible = false
		_cut_in.modulate.a = 1.0
	)

func unmount_arena() -> void:
	for child: Node in _arena_mount.get_children():
		if child.name != "DimmerBackdrop":
			_arena_mount.remove_child(child)
			child.queue_free()
	_arena_mount.visible = false
	_cut_in.visible = false

func _on_challenge_finished(_summary: String) -> void:
	_active_prompt_id = -1
	_prompt.visible = false
