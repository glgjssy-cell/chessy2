extends Node
## 情感对话管理器（Autoload）：条件匹配 + BARK/MODAL 双通道演出。
## Phase 3：MODAL 支持末尾分支选项（兴奋值增减 + 差分回应 + 玩法效果标签回传）。
## MODAL 通道通过 await modal_completed 挂起调用方状态机，直到 UI 通知读完。

signal bark_triggered(speaker_name: String, emotion: String, text: String)
## 兼容 Phase 2：HudPanel 监听它以暂停点击掷骰。
signal modal_started(lines: Array[Dictionary])
## Phase 3：Overlay 监听它构建模态 UI（额外携带分支选项）。
signal modal_started_ex(lines: Array[Dictionary], choices: Array[Dictionary])
signal modal_completed()
## 玩家点击了第 choice_index 个分支选项。
signal modal_choice_selected(choice_index: int)

var rules: Array[DialogueRule] = []
var ai_player_id: int = 2
var ai_display_name: String = "青柠"

## Phase 3：对手兴奋值（0~100 整数，起始 0，越高越上头）；最近一次对话回传的玩法效果标签。
var rival_excitement: int = 0
var last_choice_effect_tag: String = "none"

var _fired_rules: Dictionary = {}     # rule_id -> true
var _cooldowns: Dictionary = {}        # rule_id -> 剩余回合数

## 重新开始整局时由 main_game.gd 调用：Autoload 不随场景重载而重建，必须手动清状态。
func reset_session() -> void:
	_fired_rules.clear()
	_cooldowns.clear()
	rival_excitement = 0
	last_choice_effect_tag = "none"
	EventBus.excitement_changed.emit(rival_excitement, 0)

func tick_cooldowns() -> void:
	for rule_id in _cooldowns.keys():
		var remaining: int = int(_cooldowns[rule_id])
		remaining = maxi(remaining - 1, 0)
		_cooldowns[rule_id] = remaining

## 增减兴奋值并裁剪到 [0, 100]，广播实际变化量供 UI 飘字。
func add_excitement(delta: int) -> void:
	var old_value: int = rival_excitement
	rival_excitement = clampi(rival_excitement + delta, 0, 100)
	var applied_delta: int = rival_excitement - old_value
	if applied_delta != 0:
		EventBus.excitement_changed.emit(rival_excitement, applied_delta)

## 大对话挂点：外部事件（如诱惑对话）直接播放一段带选项的模态对话。
## 只负责把 lines / choices 派发给 HUD 与 Overlay，不做规则匹配、不结算选项；
## 演出结束仍由 Overlay 发 modal_completed，await 本挂点即可等待读完。
func play_modal(lines: Array[Dictionary], choices: Array[Dictionary] = []) -> void:
	modal_started.emit(lines)
	modal_started_ex.emit(lines, choices)

## 触发一条对话。BARK 立即返回 ""；MODAL 挂起直到 modal_completed 发出。
## 返回本次对话回传的玩法效果标签（无选项规则取 default_effect_tag，默认 "none"）。
func trigger_and_await(trigger: DialogueRule.TriggerType, context: Dictionary = {}) -> String:
	var rule: DialogueRule = _pick_rule(trigger, context)
	if rule == null:
		return "none"

	if rule.once_per_game:
		_fired_rules[rule.rule_id] = true
	if rule.cooldown_turns > 0:
		_cooldowns[rule.rule_id] = rule.cooldown_turns

	var first_line: Dictionary = rule.lines[0] if not rule.lines.is_empty() else {}
	var emotion: String = str(first_line.get("emotion", "normal"))
	EventBus.character_emotion_changed.emit(ai_player_id, emotion)
	# Batch 3：5 种基础情绪直接复用为立绘状态；3 种高光姿势由状态机按事件显式广播。
	if emotion in ["normal", "smug", "angry", "panic", "touched"]:
		EventBus.portrait_state_requested.emit(emotion)

	if rule.mode == DialogueRule.Mode.BARK:
		bark_triggered.emit(
			str(first_line.get("speaker_name", "")),
			emotion,
			str(first_line.get("text", ""))
		)
		return "none"

	# ---- MODAL：HUD 与 Overlay 各取所需 ----
	modal_started.emit(rule.lines)
	last_choice_effect_tag = rule.default_effect_tag

	if not rule.choices.is_empty():
		modal_started_ex.emit(rule.lines, rule.choices)
		# 分支选项：等待 Overlay 通知玩家选了哪一项。
		var choice_index: int = await modal_choice_selected
		if choice_index >= 0 and choice_index < rule.choices.size():
			var choice: Dictionary = rule.choices[choice_index]
			add_excitement(int(choice.get("excitement_delta", 0)))
			last_choice_effect_tag = str(choice.get("effect_tag", "none"))
	else:
		modal_started_ex.emit(rule.lines, [])

	await modal_completed
	return last_choice_effect_tag

## 按优先级降序挑第一条匹配规则；新增兴奋值区间过滤。
func _pick_rule(trigger: DialogueRule.TriggerType, context: Dictionary) -> DialogueRule:
	var candidates: Array[DialogueRule] = []
	for rule in rules:
		if rule.trigger_type != trigger:
			continue
		if rule.once_per_game and _fired_rules.has(rule.rule_id):
			continue
		if int(_cooldowns.get(rule.rule_id, 0)) > 0:
			continue

		var actor_is_ai: int = int(context.get("actor_is_ai", -1))
		if rule.actor_is_ai != -1 and rule.actor_is_ai != actor_is_ai:
			continue

		var toll_ratio: float = float(context.get("toll_ratio", 0.0))
		if toll_ratio < rule.min_toll_ratio:
			continue

		if rival_excitement < rule.min_excitement or rival_excitement > rule.max_excitement:
			continue

		candidates.append(rule)

	if candidates.is_empty():
		return null

	candidates.sort_custom(func(a: DialogueRule, b: DialogueRule) -> bool:
		return a.priority > b.priority
	)
	return candidates[0]
