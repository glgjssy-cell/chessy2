class_name TurnState
extends Node
## 回合状态基类。具体状态作为 TurnStateMachine 的子节点存在，
## 由编辑器场景挂载脚本 —— 状态机不需要 new()，这是 Godot 原生做法。

var fsm: TurnStateMachine

func enter(_context: Dictionary = {}) -> void:
	pass

func exit() -> void:
	pass

func handle_action(_action_name: String, _payload: Dictionary = {}) -> void:
	pass
