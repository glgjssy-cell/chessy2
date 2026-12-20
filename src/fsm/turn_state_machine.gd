class_name TurnStateMachine
extends Node
## 回合有限状态机。持有共享数据（玩家、棋盘配置、经济系统、运行时地产、AI 档案）。
## 状态切换统一走 transition_to()，保证 exit() 一定被调用（信号不会重复绑定）。

@export var initial_state: TurnState

var current_state: TurnState
var states: Dictionary = {}  # StringName -> TurnState

# 共享游戏上下文（由 main_game.gd 注入）
var players: Array[PlayerState] = []
var active_player_index: int = 0
var board_data: Dictionary = {}       # tile_id (int) -> TileConfig
var tile_runtimes: Dictionary = {}    # tile_id (int) -> TileRuntime
var economy: EconomySystem
var ai_profile: CharacterProfile
var challenge_manager: ChallengeManager
## 商店落点结算器（由 main_game 注入）；踩中 SHOP 格时由 StateLanded await 调用。
var shop_tile: ShopTile
var match_started: bool = false

func _ready() -> void:
	for child in get_children():
		if child is TurnState:
			states[child.name] = child
			child.fsm = self

func start_machine() -> void:
	if initial_state != null:
		transition_to(initial_state.name)

func get_active_player() -> PlayerState:
	return players[active_player_index]

## 按 player_id 查玩家（过路费结算需要找地主）。
func find_player(player_id: int) -> PlayerState:
	for player in players:
		if player.player_id == player_id:
			return player
	return null

func transition_to(state_name: StringName, context: Dictionary = {}) -> void:
	if not states.has(state_name):
		push_error("TurnStateMachine: 未找到目标状态 -> " + String(state_name))
		return
	if current_state != null:
		current_state.exit()
	current_state = states[state_name]
	current_state.enter(context)

## 跳过破产玩家，循环查找下一位行动者。
func advance_to_next_player() -> void:
	var count: int = players.size()
	if count == 0:
		return
	for i in range(1, count + 1):
		var next_idx: int = (active_player_index + i) % count
		if not players[next_idx].is_bankrupt:
			active_player_index = next_idx
			return
