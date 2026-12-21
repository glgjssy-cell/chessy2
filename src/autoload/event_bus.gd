extends Node
## 全局事件总线：解耦「回合逻辑 / 棋盘表现 / UI / 叙事」各层。
## 所有跨节点通信只走这里，禁止状态机直接调用 BoardView、HudPanel 或 DialogueOverlay。

# -----------------------------------------------------------------------------
# Phase 1：核心回合流程信号（保持不变）
# -----------------------------------------------------------------------------

## 新回合开始。UI 用它更新回合文本并刷新点击掷骰提示。
signal turn_started(player_id: int, player_name: String, is_ai: bool)

## 人类玩家请求掷骰（HUD 全屏点击区发出，等待状态机接收）。
signal roll_requested()

## 骰子已结算。UI 用它显示点数。
signal dice_rolled(player_id: int, value: int)

## 请求棋子沿路径移动。BoardView 接收后播放 Tween 动画。
signal pawn_move_requested(player_id: int, path_ids: Array[int])

## 棋子动画播放完毕。StateMoving 接收后推进到落点结算状态。
signal pawn_move_completed(player_id: int, final_tile_id: int)

# -----------------------------------------------------------------------------
# Phase 2：经济与地产信号
# -----------------------------------------------------------------------------

## 现金变动。Phase 2 起携带变动原因，便于 UI 显示流水提示。
## 注意：Phase 1 的占位版本为 3 参数，因无人引用已按规范升级为 4 参数。
signal money_changed(player_id: int, old_cash: int, new_cash: int, reason: String)

## 地产归属/等级变化。供 BoardView 刷新地块标记。
signal tile_ownership_updated(tile_id: int, owner_id: int, building_level: int, owner_color: Color)

## Phase 1 遗留占位信号，保留以兼容任何外部引用；新代码请用 tile_ownership_updated。
signal tile_ownership_changed(tile_id: int, owner_id: int, level: int)

## 请求人类玩家决定是否购买/升级（HUD 弹窗监听）。
signal property_decision_requested(player_id: int, tile_id: int, is_upgrade: bool, cost: int)

## 人类玩家在弹窗上做出选择（StateLanded 用 await 接收）。
signal property_decision_made(accepted: bool)

## 玩家破产（StateMatchOver 发出）。
signal player_bankrupted(player_id: int)

## 对局结束（StateMatchOver 发出，HUD 结算面板监听）。
signal match_ended(winner_id: int, winner_name: String)

# -----------------------------------------------------------------------------
# Phase 2：情感叙事信号
# -----------------------------------------------------------------------------

## AI 情绪变化，由 DialogueManager 匹配规则后发出。
signal character_emotion_changed(player_id: int, emotion: String)

# -----------------------------------------------------------------------------
# Batch 3 / Batch 4：美术联动信号
# -----------------------------------------------------------------------------

## 青柠立绘 8 状态切换：normal / smug / angry / panic / touched /
## victory_peace / taunt_finger / mock_clap。Overlay 与 HUD 头像同步消费。
signal portrait_state_requested(state_id: String)

## 棋盘小人情绪演出：happy / shock / idle（随后自动回 idle）。
signal pawn_emotion_requested(player_id: int, emotion: String)

# -----------------------------------------------------------------------------
# Phase 3：道具卡 / 特殊功能格 / 兴奋值信号
# -----------------------------------------------------------------------------

## 玩家手牌发生变化（发牌、用卡后广播），card_ids 为当前手牌的有序快照。
signal hand_cards_updated(player_id: int, card_ids: Array[String])

## 请求使用一张道具卡。target_param：遥控骰子=点数 1~6，路障卡=目标 tile_id，护盾=-1。
signal card_use_requested(card_id: String, target_param: int)

## 某格路障状态变化（放置 / 被触发后清除）。
signal tile_roadblock_updated(tile_id: int, has_roadblock: bool)

## 玩家状态变化（禁足跳过回合数 / 免租护盾）。
signal player_status_updated(player_id: int, skip_turns: int, has_shield: bool)

## 抽中命运事件，供表现层弹出事件卡片浮层。
signal chance_event_triggered(player_id: int, title: String, description: String)

## 对手兴奋值变化（DialogueManager 广播，供兴奋条与飘字刷新）。
signal excitement_changed(new_excitement: int, delta: int)

## 进入 / 退出路障选格模式（HUD 发，BoardView 监听并高亮可放置格）。
signal roadblock_select_mode_changed(active: bool)
## BoardView 在选格模式下拾取到目标格后回传（HUD 收到后发 card_use_requested）。
signal roadblock_target_picked(tile_id: int)
## 进入 / 退出掷骰前自由行动阶段（StatePreRoll 发，HUD 用它启用手牌栏与点击掷骰）。
signal pre_roll_phase_changed(active: bool)

# -----------------------------------------------------------------------------
# 路过挑战与扩展掷骰博弈
# -----------------------------------------------------------------------------

## 途经他人数格时的「发起挑战 / 放行」询问。request_id 用于丢弃过期回执。
signal challenge_prompt_requested(request_id: int, prompt: Dictionary, timeout_sec: float)
signal challenge_prompt_resolved(request_id: int, accepted: bool)

## 掷骰博弈 3 秒抉择窗口。options 元素格式为 "action_id|按钮文本"。
signal challenge_tactical_requested(request_id: int, side: String, options: Array[String], timeout_sec: float)
signal challenge_tactical_resolved(request_id: int, action: String)

## 挑战阶段广播（浮层演出 / 表现层差分监听）。
signal challenge_phase_changed(phase: String, info: Dictionary)
signal challenge_finished(summary: String)

## 入狱 / 出狱状态变化（HUD 徽章与状态机跳过回合共用）。
signal player_jail_status_updated(player_id: int, is_in_jail: bool, remaining_turns: int)

## 挑战击退 / 入狱后的棋子瞬时归位请求。
signal pawn_teleport_requested(player_id: int, tile_id: int, reason: String)

# -----------------------------------------------------------------------------
# 出狱判定：回合开始时与固定门槛骰对比
# -----------------------------------------------------------------------------

## 出狱判定开始，required_value 为屏幕上那颗判定骰的点数（失败后逐回合 -1）。
signal jail_roll_started(player_id: int, required_value: int, is_ai: bool)
## 人类玩家请求掷出狱骰（与后续正常移动掷骰相互独立）。
signal jail_roll_requested()
## 判定结果：rolled_value >= required_value 即出狱，否则继续服刑。
signal jail_roll_resolved(player_id: int, required_value: int, rolled_value: int, success: bool)

# -----------------------------------------------------------------------------
# 青柠专属事件挂点（事件内容尚未设计完成）
# -----------------------------------------------------------------------------

## 青柠掷骰走入监狱格时广播：当前按空白格放行、不入狱，也不播放入狱对话。
## 后续事件只需 connect 此信号即可挂载，不影响现有回合流转；人类玩家踩中仍走正常入狱流程。
signal qingning_prison_tile_landed(player_id: int, tile_id: int)

## 诱惑事件挂点：某业务时机概率判定通过后、播放诱惑对话前广播。
## event_id 对应 SeductionManager 的 EVENT_* 常量，context 携带该事件所需参数。
signal seduction_event_triggered(event_id: String, context: Dictionary)
