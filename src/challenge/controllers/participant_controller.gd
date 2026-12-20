class_name ParticipantController
extends Node
## 真人与 AI 的统一决策接口。所有调用签名一致，移动管道无需区分参与者类型。

var manager: Node = null
## 同格多目标时由管理器写入的候选序号（1 起），供路过询问条显示。
var candidate_index: int = 0
var candidate_total: int = 0

func setup(p_manager: Node) -> void:
	manager = p_manager

func next_request_id() -> int:
	return manager.next_request_id() if manager != null else 0

## 途经他人时是否发起挑战。默认不放行（由子类覆盖）。
func ask_initiate_challenge(_mover: PlayerState, _target: PlayerState, _tile: Object) -> bool:
	await get_tree().create_timer(0.2).timeout
	return false

## 3 秒战术窗口：返回 CheatActionData.ACTION_* 之一。
func ask_tactical_action(
	_ctx: ChallengeContext,
	_actor: PlayerState,
	_is_leader: bool,
	_pressed: bool,
	_options: Array[String]
) -> StringName:
	return CheatActionData.ACTION_NONE

## 等待带 request_id 的信号回执；超时返回 fallback，杜绝 await 永久挂起。
func await_decision(sig: Signal, request_id: int, fallback: Variant, seconds: float) -> Variant:
	# 用字典承载可变状态：GDScript lambda 对普通局部量是值捕获，对字典/数组是引用捕获。
	var state: Dictionary = {"received": false, "value": fallback}
	var receiver := func(id: int, value: Variant) -> void:
		if id == request_id:
			state["value"] = value
			state["received"] = true
	sig.connect(receiver)
	var timeout_state: Dictionary = {"expired": false}
	var timer := get_tree().create_timer(maxf(0.05, seconds))
	timer.timeout.connect(func() -> void: timeout_state["expired"] = true)
	while not bool(state["received"]) and not bool(timeout_state["expired"]):
		await get_tree().process_frame
	if sig.is_connected(receiver):
		sig.disconnect(receiver)
	return state["value"]

static func action_id_of(entry: String) -> StringName:
	return StringName(entry.split("|", true, 1)[0])
