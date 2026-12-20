# Godot 4 大富翁（Web嵌入向）项目代码架构设计

## 1. 设计原则
* **引擎版本基线**：Godot 4.3+（强制使用 `Compatibility` 渲染器与单线程 Web 导出）。
* **逻辑与表现分离**：棋盘拓扑、资产增减、状态流转全部在纯数据/逻辑类中完成；节点动画（`Tween`）和 UI 仅监听信号（`Signal`）并汇报播放完毕。
* **强类型 GDScript**：所有变量、函数参数与返回值强制声明静态类型（Static Typing），提升运行效率并减少代码生成错误。

### 1.1 当前交互约定：点击任意空白掷骰（取代原掷骰按钮）
* 独立 `RollButton` 已从 `scenes/ui/hud_panel.tscn` 移除；背景图 `assets/sprites/ui/bg_tabletop.webp` 中央喷泉已抹除。
* `HudPanel/Root/RollClickCatcher` 是全屏透明点击区，位于 HUD 子节点最底层。仅在「人类回合 + `StatePreRoll` 阶段 + 无模态对话 + 非路障选格 + 无选点/购地/终局弹窗」时切换为 `MOUSE_FILTER_STOP`，其余状态为 `IGNORE`，不影响手牌、地块、弹窗按钮的正常点击。
* 左键按下命中该区域时，`HudPanel` 发出 `EventBus.roll_requested`，`StatePreRoll` 收到后切到 `StateMoving`；旧信号名 `roll_button_pressed` 已废弃。
* 屏幕中央常驻骰子（`DiceFace` + `DiceGlow` + `DiceLabel`），`EventBus.dice_rolled` 触发时在原位播放切帧滚动动画；`RollHintLabel` 在可掷骰时显示「点击任意空白处掷骰」。

---

## 2. 项目目录结构规范 (`res://`)

```text
res://
├── project.godot
├── export_presets.cfg              # Web 导出预设配置
├── assets/                         # 静态美术与音频资源
│   ├── fonts/                      # 裁剪后的轻量级子集字体
│   ├── sprites/                    # 2.5D 等轴测地块、建筑、棋子贴图
│   └── audio/                      # 音效与 BGM
├── data/                           # 静态配置实例 (.tres / .json)
│   ├── boards/                     # 棋盘地图配置 (如 demo_board_24.tres)
│   ├── cards/                      # 道具卡与命运事件配置
│   └── tiles/                      # 独立地块资源实例
├── src/                            # 核心源代码目录
│   ├── autoload/                   # 全局单例 (EventBus, AudioManager, WebBridge)
│   │   ├── event_bus.gd
│   │   └── web_bridge.gd
│   ├── core/                       # 纯数据模型与规则计算（不依赖场景树渲染）
│   │   ├── models/
│   │   │   ├── tile_config.gd      # 单格静态配置 (Resource)
│   │   │   ├── board_config.gd     # 整盘地图配置 (Resource)
│   │   │   ├── tile_runtime.gd     # 单格运行时状态 (归属人、房屋等级、路障)
│   │   │   └── player_state.gd     # 玩家运行时数据 (资金、位置、Buff、手牌)
│   │   └── systems/
│   │       ├── dice_roller.gd      # 随机数与遥控骰子生成器
│   │       └── economy_system.gd   # 买卖、过路费、破产清算纯逻辑
│   ├── fsm/                        # 回合有限状态机
│   │   ├── turn_state.gd           # 状态基类
│   │   ├── turn_state_machine.gd   # 状态机管理器
│   │   └── states/                 # 具体回合阶段状态
│   │       ├── state_turn_start.gd
│   │       ├── state_pre_roll.gd
│   │       ├── state_rolling.gd
│   │       ├── state_moving.gd
│   │       ├── state_landed.gd
│   │       └── state_turn_end.gd
│   ├── entities/                   # 场景可视化实体（表现层）
│   │   ├── board_view.gd           # 棋盘视图管理器（管理所有格子节点坐标）
│   │   ├── tile_node.gd            # 单个格子的 2D 表现节点 (Node2D)
│   │   └── pawn_actor.gd           # 玩家棋子动画控制器 (Node2D + Tween)
│   ├── ai/
│   │   └── ai_controller.gd        # 规则型 AI 决策器
│   └── ui/                         # 界面层 (CanvasLayer)
│       ├── hud_panel.gd            # 顶部/侧边资产栏、手牌栏、中央骰子与全屏点击掷骰
│       └── dialogs/                # 购地弹窗、事件弹窗
└── scenes/                         # 组装后的场景文件 (.tscn)
    ├── main_game.tscn              # 游戏主场景入口
    ├── entities/
    │   ├── tile_node.tscn
    │   └── pawn_actor.tscn
    └── ui/
        └── hud_panel.tscn
```

---

## 3. 核心数据结构与状态机骨架 (GDScript 4.x)

### 3.1 全局事件总线 (`res://src/autoload/event_bus.gd`)
解耦状态机、棋盘表现与 UI 面板：

```gdscript
extends Node

# 回合流程信号
signal turn_started(player_id: int)
signal dice_roll_requested()
signal dice_rolled(player_id: int, dice_value: int)
signal pawn_move_started(player_id: int, path_tile_ids: Array[int])
signal pawn_step_reached(player_id: int, tile_id: int)
signal pawn_move_finished(player_id: int, final_tile_id: int)
signal turn_ended(player_id: int)

# 经济与地产信号 (Phase 2 扩展使用)
signal money_changed(player_id: int, old_val: int, new_val: int)
signal tile_ownership_changed(tile_id: int, owner_id: int, level: int)
```

### 3.2 棋盘格子静态配置 (`res://src/core/models/tile_config.gd`)
使用自定义 `Resource`，支持在 Godot 编辑器检视器中直接配置地图：

```gdscript
class_name TileConfig
extends Resource

enum TileType {
	START,      # 起点
	EMPTY,      # 普通无事发生格（测试用）
	PROPERTY,   # 可购买地产
	CHANCE,     # 命运/机会格
	JAIL,       # 监狱（禁足格）
	TAX         # 固定扣税/奖金
}

@export var tile_id: int = 0
@export var tile_name: String = "未命名地块"
@export var tile_type: TileType = TileType.EMPTY
@export var next_tile_ids: Array[int] = []  # 默认单环只有 1 个后继 ID，岔路可有多个

# 表现层坐标（2.5D 等轴测屏幕/世界偏移坐标）
@export var board_position: Vector2 = Vector2.ZERO

# 地产经济属性（Phase 2 启用）
@export var group_id: int = 0               # 街区同色组 ID
@export var base_price: int = 1000          # 空地购入价
@export var build_cost: int = 500           # 每次升级费用
@export var tolls: Array[int] = [200, 600, 1500, 3000] # 0~3级过路费
```

### 3.3 玩家运行时状态 (`res://src/core/models/player_state.gd`)

```gdscript
class_name PlayerState
extends RefCounted

var player_id: int = 0
var display_name: String = "Player"
var is_ai: bool = false
var pawn_color: Color = Color.WHITE

var current_tile_id: int = 0
var cash: int = 10000
var is_bankrupt: bool = false
var skip_turns: int = 0
var owned_tile_ids: Array[int] = []

func _init(p_id: int, p_name: String, p_is_ai: bool, p_color: Color, start_tile: int = 0) -> void:
	player_id = p_id
	display_name = p_name
	is_ai = p_is_ai
	pawn_color = p_color
	current_tile_id = start_tile
```

### 3.4 回合状态基类与状态机 (`res://src/fsm/`)

**状态基类 (`turn_state.gd`)：**
```gdscript
class_name TurnState
extends Node

var fsm: TurnStateMachine

func enter(_context: Dictionary = {}) -> void:
	pass

func exit() -> void:
	pass

func handle_action(_action_name: String, _payload: Dictionary = {}) -> void:
	pass
```

**状态机管理器 (`turn_state_machine.gd`)：**
```gdscript
class_name TurnStateMachine
extends Node

@export var initial_state: TurnState

var current_state: TurnState
var states: Dictionary = {} # StringName -> TurnState

# 共享游戏上下文引用
var players: Array[PlayerState] = []
var active_player_index: int = 0
var board_data: Dictionary = {} # tile_id (int) -> TileConfig

func _ready() -> void:
	for child in get_children():
		if child is TurnState:
			states[child.name] = child
			child.fsm = self

func start_machine() -> void:
	if initial_state:
		transition_to(initial_state.name)

func get_active_player() -> PlayerState:
	return players[active_player_index]

func transition_to(state_name: StringName, context: Dictionary = {}) -> void:
	if not states.has(state_name):
		push_error("TurnStateMachine: 未找到目标状态 -> " + String(state_name))
		return
	if current_state:
		current_state.exit()
	current_state = states[state_name]
	current_state.enter(context)

func advance_to_next_player() -> void:
	var count: int = players.size()
	for i in range(1, count + 1):
		var next_idx: int = (active_player_index + i) % count
		if not players[next_idx].is_bankrupt:
			active_player_index = next_idx
			return
```

---

## 4. Phase 1 落地对照（2026-12-20）

> 本节记录设计文档与当前实现之间的对应关系，方便后续接手者判断「哪些已落地、哪些是预留」。

### 4.1 已落地的架构要素

| 设计条目 | 当前实现 | 说明 |
| --- | --- | --- |
| `src/autoload/event_bus.gd` | ✅ 已实现 | 额外预留 `money_changed` / `tile_ownership_changed` 信号供 Phase 2 |
| `core/models/tile_config.gd` | ✅ 已实现 | 含 `TileType` 枚举及 Phase 2 经济字段 |
| `core/models/player_state.gd` | ✅ 已实现 | `RefCounted`，含 `cash` / `is_bankrupt` / `owned_tile_ids` 预留字段 |
| `core/systems/*` | ✅ 部分 | 已实现 `board_generator.gd`；`dice_roller.gd` / `economy_system.gd` 待 Phase 2 |
| `fsm/` 状态机 | ✅ 已实现 | 4 个基础状态（比设计稿少了 pre_roll / rolling / landed 的细分，Phase 1 合并为 StateMoving） |
| `entities/board_view.gd` 等 | ✅ 已实现 | 节点结构在 `.tscn` 预置，脚本只做数据注入 |
| `ui/hud_panel` | ✅ 已实现 | 新增 `assets/fonts/cjk_theme.tres` 解决 CJK 渲染 |
| `ai/ai_controller.gd` | ⏳ 预留 | Phase 1 的 AI 仅为定时自动掷骰，无决策逻辑 |
| `data/boards|cards|tiles/` | ⏳ 预留 | 目录已建，Phase 2 填充 `.tres` 配置 |
| Web 单线程导出 | ✅ 已实现 | `export_presets.cfg`；实测无需 COOP/COEP 头 |

### 4.2 接口稳定性约定

- `TileConfig.next_tile_id` 在 Phase 1 为单后继；Phase 2 若需岔路，请扩展为 `next_tile_ids: Array[int]` 并**保留 `next_tile_id` 作为兼容别名**，避免破坏 `StateMoving` 的寻路代码。
- `EventBus` 信号签名在 Phase 1 已冻结；新增阶段请**追加新信号**而非修改已有信号参数。
- 状态切换必须经过 `TurnStateMachine.transition_to()`，以保证 `exit()` 中的信号断开一定执行。

### 4.3 与实现相关的补充说明

- 状态节点在 `scenes/main_game.tscn` 中挂载脚本，不在运行时 `new()`；`fsm` 引用由 `TurnStateMachine._ready()` 遍历子节点注入。
- `BoardView.build_board()` 必须先 `add_child()` 再调用 `setup()`，否则 `@onready` 子节点尚未解析。
- 完整实施记录、验证命令与 Web 导出踩坑见 `README.md` 与 `doc/第一阶段工作文档.md` 第 4 节。

---

## 5. Phase 2 落地对照（2026-12-20）

> 第 4 节中标注「待 Phase 2 / 预留」的条目已在本节落地。完整规范见 `doc/第二阶段工作文档.md`。

### 5.1 架构要素现状

| 设计条目 | 当前状态 | 说明 |
| --- | --- | --- |
| `core/systems/economy_system.gd` | ✅ 已实现 | 买卖/升级/过路费/垄断翻倍/破产清算，纯逻辑 + EventBus 广播 |
| `core/models/tile_runtime.gd` | ✅ 已实现 | 静态配置与运行时归属分离 |
| `ai/character_profile.gd` / `ai_controller.gd` | ✅ 已实现 | 安全金阈值 + 升级意愿概率 |
| `narrative/dialogue_rule.gd` | ✅ 新增 | 6 种 TriggerType × BARK/MODAL 双通道 |
| `narrative/preset_dialogues.gd` | ✅ 新增 | 11 条对手台词规则，覆盖全部触发类型 |
| `narrative/dialogue_manager.gd` | ✅ 新增 Autoload | 条件匹配 + 冷却 + once + 优先级 + `await modal_completed` |
| `fsm/` 状态机 | ✅ 扩展为 6 状态 | 新增 `StateLanded` / `StateMatchOver` |
| `ui/dialogue_overlay.gd` | ✅ 新增 | 情绪卡 / 气泡 / VN 模态框（代码构建 Control 树） |
| `ui/hud_panel.gd` | ✅ 扩展 | 双人资产面板 / 购地弹窗 / 终局结算面板 |
| `data/boards|cards|tiles/` | ⏳ 仍预留 | Phase 2 采用代码生成配置，Phase 3 再转 `.tres` |
| Web 单线程导出 | ✅ 保持 | 新增 Autoload 后重新导出验证通过 |

### 5.2 接口变更（相对 Phase 1）

- `EventBus.money_changed` 由 3 参数升级为 4 参数（新增 `reason`）；Phase 1 无人引用，安全升级。
- 新增 `tile_ownership_updated` / `property_decision_requested` / `property_decision_made` / `player_bankrupted` / `match_ended` / `character_emotion_changed`；保留 `tile_ownership_changed` 兼容别名。
- `TileConfig` 枚举收敛为 `{START, PROPERTY, REST}`；`group_id` → `street_group`，`build_cost` → `upgrade_cost`。
- `AIController.decide_buy_or_upgrade()` 增加可选参数 `is_upgrade: bool = false`，三参数调用兼容。

### 5.3 接手注意事项

- `DialogueManager` 是 Autoload，**不随 `reload_current_scene()` 重建**；重开一局必须调用 `reset_session()` 清理 `once_per_game` 与冷却状态。
- 自定义 `SceneTree` 主循环脚本编译期看不到 Autoload 标识符；测试脚本若需引用含 `EventBus` 的类，请用 `load()` 延迟加载。
- 模态对话期间 `HudPanel` 会关闭全屏点击掷骰区；`modal_completed` 后按 `_is_human_turn` 与掷骰前阶段恢复，这是「对话挂起状态机」的 UI 侧保障。

---

## 6. Phase 3 落地对照（2026-12-20）

> 完整任务规范与实施记录见 `doc/第三阶段工作文档.md`。本阶段严格遵循「逻辑层只发 EventBus、表现层只监听」的分层约定。

### 6.1 架构要素现状

| 设计条目 | 当前状态 | 说明 |
| --- | --- | --- |
| `autoload/event_bus.gd` | ✅ 扩展 | 新增 8 个 Phase 3 信号（6 个规范信号 + 2 个选格/阶段辅助信号） |
| `core/models/card_config.gd` | ✅ 新增 | 道具卡静态配置 Resource，`needs_param` 驱动 UI 二次选参 |
| `core/models/tile_config.gd` | ✅ 扩展 | `TileType` 新增 `CHANCE` / `PRISON`，`REST` 保留兼容旧地图 |
| `core/models/tile_runtime.gd` | ✅ 扩展 | 新增 `has_roadblock`（临时路障标记） |
| `core/models/player_state.gd` | ✅ 扩展 | 新增 `hand_cards` / `forced_dice_value` / `has_rent_shield`；`skip_turns` 沿用 Phase 2 预留字段 |
| `core/systems/card_system.gd` | ✅ 新增 | 静态注册表 + 发牌/用卡，手牌上限 `MAX_HAND_SIZE = 4` |
| `core/systems/chance_system.gd` | ✅ 新增 | 5 个命运事件等概率执行，回传结构化结果 |
| `core/systems/board_generator.gd` | ✅ 调整 | 24 格 = 2 起点(0 玩家 / 12 青柠空白格) + 2 监狱(6/18) + 20 地产；战败入狱沿 `next_tile_id` 向前取第一座监狱 |
| `narrative/dialogue_rule.gd` | ✅ 扩展 | `TriggerType` 6→10；新增兴奋值区间与 `choices` / `default_effect_tag` |
| `narrative/dialogue_manager.gd` | ✅ 扩展 | `rival_excitement` / `last_choice_effect_tag` / 分支流程 / 返回 `String` |
| `narrative/preset_dialogues.gd` | ✅ 扩展 | 11→20 条规则：开局态度、求情打折、高兴奋（>60）宿敌嘲讽、差分气泡 |
| `ai/ai_controller.gd` | ✅ 扩展 | 新增 `decide_pre_roll_card()`：护盾/路障/遥控骰子三段式决策 |
| `fsm/` 状态机 | ✅ 扩展为 7 状态 | `StateWaitingRoll` → `StatePreRoll`，其余状态均插入 Phase 3 分支 |
| `entities/tile_node.gd` | ✅ 扩展 | 路障警示图标、选格高亮闪烁、透明点击按钮 |
| `entities/board_view.gd` | ✅ 扩展 | 路障可视化同步、选格模式（左键拾取 / 右键取消） |
| `ui/hud_panel.gd` | ✅ 扩展 | 手牌栏、点数面板、状态徽章、命运浮层（代码构建 Control 树） |
| `ui/dialogue_overlay.gd` | ✅ 扩展 | 羁绊飘字、分支选项按钮 + 差分回应（羁绊槽见 `ui/bond_gauge_ui.gd` / `scenes/ui/bond_gauge_ui.tscn`） |
| `ui/bond_gauge_ui.gd` | ✅ 新增 | 左侧竖版纯图片羁绊槽：`TextureProgressBar` + 冠心 `Sprite2D` + 液面 `TextureRect` 节点，零文字 |
| Web 单线程导出 | ✅ 保持 | Phase 3 全部完成后重新导出验证通过 |

### 6.2 接口变更（相对 Phase 2）

- `EventBus` 新增：`hand_cards_updated` / `card_use_requested` / `tile_roadblock_updated` / `player_status_updated` / `chance_event_triggered` / `excitement_changed`；另加两个实现辅助信号 `roadblock_select_mode_changed` / `roadblock_target_picked` / `pre_roll_phase_changed`（共 9 个新增信号）。
- `DialogueManager.trigger_and_await()` 返回值由 `void` 改为 `String`，返回玩法效果标签；原有 `await` 调用方式不需要改动。
- `DialogueManager` 新增 `modal_started_ex(lines, choices)` 专供 Overlay 消费；`modal_started(lines)` 保留给 HUD，避免信号参数不兼容。
- `TileConfig.TileType` 追加 `CHANCE` / `PRISON`；`REST` 枚举值保留，旧地图仍可渲染。
- 状态名 `StateWaitingRoll` 改为 `StatePreRoll`（`.tscn` 已替换脚本挂载）；旧脚本文件保留以兼容历史引用。

### 6.3 数据流与关键约定

1. **道具卡链路**：HUD 按钮 → `card_use_requested(card_id, param)` → `StatePreRoll._on_card_use_requested()` → `CardSystem.use_card()` → 对应 `EventBus` 状态信号 → HUD / BoardView 刷新。AI 侧由 `AIController.decide_pre_roll_card()` 直接调 `CardSystem`，不经过信号。
2. **路障选格**：HUD 发 `roadblock_select_mode_changed(true)` → BoardView 高亮无路障格 → `TileNode.tile_clicked` → BoardView 发 `roadblock_target_picked(tile_id)` → HUD 转 `card_use_requested("roadblock", tile_id)`。右键取消走 BoardView 的 `_unhandled_input()`。
3. **路障截停**：`StateMoving` 推算路径时逐格检查 `has_roadblock`，命中即截断路径、清标记、发 `tile_roadblock_updated(false)`，棋子只走到该格再结算落点。
4. **先对话后扣款**：`StateLanded._handle_toll()` 先算原价与现金占比，再 `await trigger_and_await(TOLL_PAID, ...)`，依据返回的 `discount_30` 打七折后才真正转账。
5. **兴奋值闭环**：选项点击 → Overlay 发 `modal_choice_selected(index)` → Manager 调 `add_excitement()`（裁剪到 `[0,100]`）并广播 `excitement_changed` → `BondGaugeUI` 刷新左侧竖版羁绊槽（纯图片，零文字；`[0,100]` 线性映射到 `[0,100]`），Overlay 显示增减飘字；同时反哺 AI 的路障倾向（兴奋值 >60 时优先拦截）。

### 6.4 接手注意事项

- `DialogueManager.rival_excitement` 同样不随场景重建清零：重开一局由 `main_game.gd` 调 `reset_session()` 统一重置，并广播一次 `excitement_changed(0, 0)` 让 UI 复位。
- 分支选项按钮在代码中命名为 `ChoiceButton0/1`，手牌按钮为 `CardButton_<card_id>`，点数按钮为 `DiceButton_<1~6>`，便于自动化测试定位。
- `TileNode` 的 `ClickButton` 平时 `MOUSE_FILTER_IGNORE`，只在选格模式切换为 `STOP`；新增可点击格子时必须同步处理高亮与过滤状态。
- 测试脚本若要引用含 `EventBus` 的类（CardSystem / ChanceSystem / EconomySystem / AIController / DialogueManager），仍须 `load()` 延迟加载，参见 `tests/phase3_smoke_test.gd`。

---

## 7. Web 自适应 UI 定位口径（防回归，2026-12-20）

> 问题复盘：网页导出使用 `canvas_items + expand`，浏览器窗口宽高比变化会改变**逻辑视口尺寸**。此前骰子、购地/结算弹窗、商店弹窗等仍写死 1280×720 下的绝对坐标，导致在网页模式下偏离屏幕中心。棋盘已通过 `BoardView._center_board_on_viewport()` 跟随视口中心，UI 必须采用同一口径。

### 7.1 强制规则

1. **屏幕居中控件**：锚点必须全为 `0.5`，`offset_*` 相对视口中心写死，禁止写死 1280×720 下的 `offset_left/top`。
   - 已落地：`hud_panel.tscn` 的 `DiceGlow` / `DiceFace` / `DiceLabel` / `RollHintLabel` / `PropertyPanel` / `MatchEndPanel`；`hud_panel.gd` 代码构建的 `_dice_panel` / `_chance_panel` / `_jail_panel`（统一走 `_set_center_anchor()`）；`shop_ui.tscn` 的 `Modal`；`challenge_overlay.tscn` 的 `PassPromptPanel` / `AttackerCutIn` / `DefenderCutIn`。
2. **贴边控件**：按目标边设置锚点，offset 相对该边计算，不得依赖设计分辨率的另一维。
   - 左上：`PlayerBarP1` / `TurnLabel` / 状态徽章；右上：`PlayerBarP2` / `HudOpponentCard`；左下：手牌提示与手牌栏；底边宽：`DialogueOverlay._modal_root`。
3. **动画基准点**：骰子滚动动画的 `_dice_base_pos` 必须由 `anchor × viewport_size + offset` 求出，并在 `viewport.size_changed` 时刷新；不能缓存 `position`，否则窗口变化后骰子会跳回旧坐标。
4. **回归检查**：新增或移动任何“居中/贴边”控件时，必须同步更新 `tests/ui_center_layout_test.gd`；该脚本静态检查锚点与旧绝对坐标，缺失即视为未完成。

### 7.2 一句话口径

> **Web 模式下没有“1280×720 的固定屏幕坐标”，只有“相对视口的锚点 + offset”；凡是要居中或贴边的 UI，一律用锚点。**

