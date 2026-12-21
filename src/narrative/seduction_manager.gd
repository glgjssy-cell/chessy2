extends Node
## 诱惑对话管理器（Autoload）：复用「大对话」(DialogueManager + DialogueOverlay) 演出。
## 架构：
##   - 玩家选择「同意」(诱惑选项) → 效果生效；选择「拒绝」(理智选项) → 走判定，
##     成功率 = clamp(100 - 兴奋值, 0, 100)%；判定失败闪红并锁定该选项，必须改选。
##   - 文案尚未制作完成，事件挂点统一使用占位文案「占位文案」。
##   - 本轮接入 6 个概率触发挂点；全局开关 enable_hooks 默认关闭，填好文案后置 true 启用。

## 选项字典中 "choice_type" 的取值。缺省视为诱惑（不判定，直接放行）。
const TYPE_SEDUCTION: String = "seduction"
const TYPE_REASON: String = "reason"

## 内容尚未制作完成，统一占位。事件挂点文案用「占位文案」，通用默认用「占位文本」。
const PLACEHOLDER_TEXT: String = "占位文本"
const PLACEHOLDER_COPY: String = "占位文案"

# --- 6 个诱惑事件 ID ---
const EVENT_SHOP_PLAYER_BUY: String = "shop_player_buy"          ## 玩家进店被诱惑购买特定卡牌
const EVENT_SHOP_AI_PAY: String = "shop_ai_pay"                  ## 青柠进店诱惑玩家代付
const EVENT_TOLL_AI_TRIBUTE_LAND: String = "toll_ai_tribute_land" ## 青柠走到玩家地产诱惑上贡地产
const EVENT_TOLL_PLAYER_DOUBLE: String = "toll_player_double"    ## 玩家被青柠收过路费双倍上交
const EVENT_BATTLE_PLAYER_FORFEIT: String = "battle_player_forfeit" ## 玩家战斗被诱惑认输
const EVENT_PRISON_AI_FRAME_PLAYER: String = "prison_ai_frame_player" ## 青柠走到监狱陷害玩家入狱

## 全局开关：文案未定，默认关闭以免占位对话打断现有流程；填好内容后置 true。
@export var enable_hooks: bool = false

## 各事件默认触发概率 [0,1]，可按需调整。
@export_range(0.0, 1.0, 0.01) var chance_shop_player_buy: float = 0.20
@export_range(0.0, 1.0, 0.01) var chance_shop_ai_pay: float = 0.15
@export_range(0.0, 1.0, 0.01) var chance_toll_ai_tribute_land: float = 0.15
@export_range(0.0, 1.0, 0.01) var chance_toll_player_double: float = 0.20
@export_range(0.0, 1.0, 0.01) var chance_battle_player_forfeit: float = 0.20
@export_range(0.0, 1.0, 0.01) var chance_prison_ai_frame_player: float = 0.15

## 测试注入：event_id -> 概率覆盖（enable_hooks 仍须为 true）。用于确定性地强制触发/不触发。
var chance_overrides: Dictionary = {}

## 诱惑对话开始（供 HUD / 表现层挂载后续演出）。
signal seduction_started()
## 本次对话结束，携带结算摘要。
signal seduction_finished(summary: Dictionary)
## 理智选项判定结果：Overlay 据此闪红，HUD 可挂提示。
signal reason_check_verdict(choice_index: int, accepted: bool, success_rate: int)
## 某挂点概率判定通过、即将播放对话时广播（供表现层 / 测试监听）。
signal seduction_event_triggered(event_id: String, context: Dictionary)

## 兴奋值口径取自大对话的 DialogueManager.rival_excitement（0~100）。
var _session_active: bool = false
var _choices: Array[Dictionary] = []
var _locked_indices: Dictionary = {}   # choice_index -> true（本次对话判定失败，禁止再选）
var _accepted_index: int = -1
var _last_success_rate: int = 100

func _ready() -> void:
	DialogueManager.modal_choice_selected.connect(_on_modal_choice_selected)
	reason_check_verdict.connect(_on_reason_check_verdict)

# -----------------------------------------------------------------------------
# 挂点入口：各业务时机调用 maybe_trigger()，await 结果后落地效果。
# -----------------------------------------------------------------------------

## 概率触发一个诱惑事件挂点。
## 返回 {triggered, event_id, accepted_choice_type, succeeded}；
## succeeded=true 表示玩家最终选了诱惑选项（同意），业务侧应落地对应效果。
func maybe_trigger(event_id: String, context: Dictionary = {}) -> Dictionary:
	if not enable_hooks or not _roll_chance(event_id):
		return _result_not_triggered(event_id)
	# 注入 event_id，让 trigger_seduction 选用「占位文案」并让结算摘要带上事件标识。
	context["event_id"] = event_id
	seduction_event_triggered.emit(event_id, context)
	EventBus.seduction_event_triggered.emit(event_id, context)
	var summary: Dictionary = await trigger_seduction(context)
	var accepted_type: String = str(summary.get("accepted_choice_type", "none"))
	return {
		"triggered": true,
		"event_id": event_id,
		"accepted_choice_type": accepted_type,
		"succeeded": accepted_type == TYPE_SEDUCTION,
	}

func _roll_chance(event_id: String) -> bool:
	var chance: float = float(chance_overrides.get(event_id, _default_chance(event_id)))
	return randf() < chance

func _default_chance(event_id: String) -> float:
	match event_id:
		EVENT_SHOP_PLAYER_BUY:
			return chance_shop_player_buy
		EVENT_SHOP_AI_PAY:
			return chance_shop_ai_pay
		EVENT_TOLL_AI_TRIBUTE_LAND:
			return chance_toll_ai_tribute_land
		EVENT_TOLL_PLAYER_DOUBLE:
			return chance_toll_player_double
		EVENT_BATTLE_PLAYER_FORFEIT:
			return chance_battle_player_forfeit
		EVENT_PRISON_AI_FRAME_PLAYER:
			return chance_prison_ai_frame_player
	return 0.0

func _result_not_triggered(event_id: String) -> Dictionary:
	return {
		"triggered": false,
		"event_id": event_id,
		"accepted_choice_type": "none",
		"succeeded": false,
	}

# -----------------------------------------------------------------------------
# 触发入口
# -----------------------------------------------------------------------------

## 触发一段诱惑对话。await 本调用可拿到结算摘要。
## 复用大对话挂点：DialogueManager.play_modal() → modal_started_ex → DialogueOverlay。
func trigger_seduction(context: Dictionary = {}) -> Dictionary:
	_begin_session()
	var event_id: String = str(context.get("event_id", ""))
	var copy: String = PLACEHOLDER_COPY if not event_id.is_empty() else PLACEHOLDER_TEXT
	var lines: Array[Dictionary] = _build_placeholder_lines(copy)
	_choices = _build_default_choices(copy)
	seduction_started.emit()
	DialogueManager.play_modal(lines, _choices)
	await DialogueManager.modal_completed
	var summary: Dictionary = _build_summary()
	summary["event_id"] = event_id
	seduction_finished.emit(summary)
	_session_active = false
	return summary

func is_session_active() -> bool:
	return _session_active

# -----------------------------------------------------------------------------
# 判定与锁定
# -----------------------------------------------------------------------------

## 理智选项成功率：兴奋越高越难守住理智。裁剪到 [0, 100]。
func reason_success_rate(excitement: int) -> int:
	return clampi(100 - excitement, 0, 100)

## 理智选项判定：Overlay 在点击理智选项时调用。
## 返回 {accepted, locked, success_rate, choice_type}。
## accepted=false 时该选项已被锁定，Overlay 应闪红并禁用按钮，停留在选项界面。
func try_reason_choice(index: int) -> Dictionary:
	var rate: int = reason_success_rate(DialogueManager.rival_excitement)
	if _locked_indices.has(index):
		return {
			"accepted": false,
			"locked": true,
			"success_rate": rate,
			"choice_type": TYPE_REASON,
		}
	var accepted: bool = randf() * 100.0 < float(rate)
	if not accepted:
		_locked_indices[index] = true
	reason_check_verdict.emit(index, accepted, rate)
	return {
		"accepted": accepted,
		"locked": not accepted,
		"success_rate": rate,
		"choice_type": TYPE_REASON,
	}

## 查询某选项在本次对话内是否被锁定（Overlay 刷新按钮态 / 测试用）。
func is_choice_locked(index: int) -> bool:
	return _locked_indices.has(index)

## 读取当前会话的选项快照（测试 / 后续内容接入用）。
func get_session_choices() -> Array[Dictionary]:
	return _choices.duplicate(true)

# -----------------------------------------------------------------------------
# 占位内容：后续替换即可，不影响架构。
# -----------------------------------------------------------------------------

func _build_placeholder_lines(copy: String) -> Array[Dictionary]:
	return [
		{"speaker_name": "青柠", "emotion": "normal", "text": copy},
		{"speaker_name": "青柠", "emotion": "smug", "text": copy},
	]

func _build_default_choices(copy: String) -> Array[Dictionary]:
	return [
		_choice("同意", TYPE_SEDUCTION, "touched", copy),
		_choice("拒绝", TYPE_REASON, "normal", copy),
	]

func _choice(choice_text: String, choice_type: String, reply_emotion: String, reply_text: String) -> Dictionary:
	return {
		"choice_text": choice_text,
		"choice_type": choice_type,
		"excitement_delta": 0,   # 兴奋值挂点暂未接入，保持 0
		"effect_tag": "none",
		"reply_emotion": reply_emotion,
		"reply_text": reply_text,
	}

# -----------------------------------------------------------------------------
# 内部状态
# -----------------------------------------------------------------------------

## 重开一局 / 测试用：清空本次对话的判定锁定与结算状态。
func reset_session() -> void:
	_session_active = false
	_locked_indices.clear()
	_accepted_index = -1
	_last_success_rate = 100

func _begin_session() -> void:
	reset_session()
	_session_active = true

func _on_reason_check_verdict(_choice_index: int, _accepted: bool, success_rate: int) -> void:
	_last_success_rate = success_rate

func _on_modal_choice_selected(index: int) -> void:
	if not _session_active:
		return
	_accepted_index = index

func _build_summary() -> Dictionary:
	var choice_type_text: String = "none"
	if _accepted_index >= 0 and _accepted_index < _choices.size():
		choice_type_text = str(_choices[_accepted_index].get("choice_type", "none"))
	return {
		"accepted_choice_index": _accepted_index,
		"accepted_choice_type": choice_type_text,
		"success_rate": _last_success_rate,
	}
