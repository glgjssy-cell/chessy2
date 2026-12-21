extends SceneTree
## 诱惑对话架构验收脚本：
## 1) 触发入口复用大对话挂点，台词/回应为占位文本，默认 同意(诱惑)/拒绝(理智)；
## 2) 理智判定成功率 = clamp(100 - 兴奋值, 0, 100)；
## 3) 兴奋 100 时理智选项必失败且锁定不可再选；兴奋 0 时必通过；
## 4) Overlay 静态护栏：理智判定 / 闪红 / 禁用按钮 / 失败不推进。
## 运行：godot --headless --path <project> --script res://tests/seduction_dialogue_test.gd

var _mgr
var _dm
var _failed: bool = false

var _started_count: int = 0
var _started_lines: Array[Dictionary] = []
var _started_choices: Array[Dictionary] = []
var _seduction_started_count: int = 0
var _finished_count: int = 0
var _summary: Dictionary = {}

func _initialize() -> void:
	_mgr = root.get_node("SeductionManager")
	_dm = root.get_node("DialogueManager")
	_dm.modal_started_ex.connect(_on_modal_started_ex)
	_mgr.seduction_started.connect(_on_seduction_started)
	_mgr.seduction_finished.connect(_on_seduction_finished)

	# 触发一段诱惑对话（触发挂点尚未接入，直接调对外入口）。
	_mgr.trigger_seduction()
	await process_frame
	# 模拟玩家选中「同意」并读完回应，释放大对话的 await。
	_dm.modal_choice_selected.emit(0)
	_dm.modal_completed.emit()
	await process_frame

	_run_tests()

func _run_tests() -> void:
	# --- 1) 大对话挂点复用 + 占位内容 ---
	_check(_started_count == 1, "modal_started_ex 应发射 1 次")
	_check(_seduction_started_count == 1, "seduction_started 应发射 1 次")
	_check(_finished_count == 1, "seduction_finished 应发射 1 次")
	_check(_started_lines.size() == 2, "占位台词应有 2 句")
	for line: Dictionary in _started_lines:
		_check(str(line.get("text", "")) == "占位文本", "台词应为占位文本")
	_check(_started_choices.size() == 2, "默认应有 2 个选项")
	_check(str(_started_choices[0].get("choice_text", "")) == "同意", "选项 0 应为同意")
	_check(str(_started_choices[0].get("choice_type", "")) == "seduction", "同意应为诱惑选项")
	_check(str(_started_choices[1].get("choice_text", "")) == "拒绝", "选项 1 应为拒绝")
	_check(str(_started_choices[1].get("choice_type", "")) == "reason", "拒绝应为理智选项")
	for choice: Dictionary in _started_choices:
		_check(str(choice.get("reply_text", "")) == "占位文本", "回应应为占位文本")
	_check(int(_summary.get("accepted_choice_index", -1)) == 0, "摘要应记录选中选项 0")
	if not _failed:
		print("[PASS] 诱惑对话入口复用大对话挂点，占位内容与默认选项正确")

	# --- 2) 成功率公式 ---
	_check(_mgr.reason_success_rate(0) == 100, "兴奋 0 成功率应为 100")
	_check(_mgr.reason_success_rate(30) == 70, "兴奋 30 成功率应为 70")
	_check(_mgr.reason_success_rate(100) == 0, "兴奋 100 成功率应为 0")
	_check(_mgr.reason_success_rate(150) == 0, "成功率应裁剪到 0")
	_check(_mgr.reason_success_rate(-10) == 100, "成功率应裁剪到 100")
	if not _failed:
		print("[PASS] 理智判定成功率公式与裁剪正确")

	# --- 3) 兴奋 100 必失败并锁定；兴奋 0 必通过 ---
	_mgr.reset_session()
	_dm.rival_excitement = 100
	var verdict: Dictionary = _mgr.try_reason_choice(1)
	_check(not bool(verdict.get("accepted", true)), "兴奋 100 时理智选项必失败")
	_check(_mgr.is_choice_locked(1), "判定失败的选项应被锁定")
	var again: Dictionary = _mgr.try_reason_choice(1)
	_check(bool(again.get("locked", false)), "锁定选项再次判定应返回 locked")
	_check(not bool(again.get("accepted", true)), "锁定选项不应再被接受")
	# 新的一次对话：锁定态应随会话重置而清空。
	_mgr.reset_session()
	_check(not _mgr.is_choice_locked(1), "reset_session 后锁定态应清空")
	_dm.rival_excitement = 0
	for i: int in range(20):
		var passed: Dictionary = _mgr.try_reason_choice(1)
		_check(bool(passed.get("accepted", false)), "兴奋 0 时理智选项必通过")
	if not _failed:
		print("[PASS] 理智判定失败锁定 / 兴奋 0 必通过")

	# --- 4) Overlay 静态护栏 ---
	var source: String = FileAccess.get_file_as_string("res://src/ui/dialogue_overlay.gd").replace("\r\n", "\n")
	_check(source.contains("SeductionManager.try_reason_choice"), "Overlay 应调用理智判定")
	_check(source.contains("_flash_red"), "Overlay 应有闪红实现")
	_check(source.contains("button.disabled = true"), "Overlay 失败时应禁用按钮")
	_check(source.contains("choice_type"), "Overlay 应读取 choice_type")
	_check(source.contains("_flash_red()\n\t\t\treturn"), "判定失败后应直接 return 不推进")
	if not _failed:
		print("[PASS] Overlay 闪红 / 锁定 / 失败不推进护栏齐备")

	if _failed:
		quit(1)
	else:
		print("[PASS] 诱惑对话架构验收全部通过")
		quit(0)

func _check(condition: bool, message: String) -> void:
	if not condition:
		printerr("[FAIL] ", message)
		_failed = true

func _on_modal_started_ex(lines: Array[Dictionary], choices: Array[Dictionary]) -> void:
	_started_count += 1
	_started_lines = lines.duplicate(true)
	_started_choices = choices.duplicate(true)

func _on_seduction_started() -> void:
	_seduction_started_count += 1

func _on_seduction_finished(summary: Dictionary) -> void:
	_finished_count += 1
	_summary = summary.duplicate(true)
