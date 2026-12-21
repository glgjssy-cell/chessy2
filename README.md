# 大富翁 Monopoly（Godot 4 · Web 嵌入向）

基于 `doc/项目代码架构与核心GDScript设计.md`、`doc/第一阶段工作文档.md`、`doc/第二阶段工作文档.md`、`doc/第三阶段工作文档.md` 实现的 **Phase 1 + Phase 2 + Phase 3 完整可运行版本**。

- **Phase 1**：24 格等轴测环形棋盘、人类 vs AI、掷骰跳步回合闭环、Web 单线程导出。
- **Phase 2**：地产经济博弈（购买/升级/过路费/街区垄断翻倍/途经起点发薪/破产清算）+ 人格化对手「青柠」的情感对话（条件匹配、BARK 气泡、阻塞式 VN 模态框）。
- **Phase 3**：策略变数（监狱特殊格 + 遥控骰子/路障卡/免租护盾）+ 深度情感分支（2 选 1 回应、兴奋值增减与飘字、房租折扣与 AI 路障倾向反哺）。当前地图：第 0 格玩家起点、第 12 格青柠出生空白格，第 6/18 格为监狱；无命运格。

已接入 **DirA「鎏金夜色财阀压榨版」** 全套美术资源（18 张核心贴图 + 8 张分层染色遮罩）：等轴测海岛底图、5 类路面格、4 级建筑双层无损染色、封街护栏、黑曜石丝绒九宫格 UI、暗黑塔罗手牌与骰子/徽章图集。仍**无外部音频依赖**；接入参数与配色规范见 `README_DirA_Godot4_Spec.md`。

同时接入 **Batch 3 青柠 8 状态混合立绘**（`src/ui/qingning_portrait_ui.gd`：5 种坐姿贴片 + 3 种独立姿势，底部 VN 立绘与右上角 HUD 头像零增量复用）与 **Batch 4 双角色像素小人**（`src/board/board_pawn_actor.gd`：8×2 精灵表代码切帧、脚底 `(16,42)` 锚点、四向镜像与过格步进）。P2 阵营色已统一为 `#A8DC44`（P1 `#E84E5C`）；验收脚本为 `tests/batch3_batch4_art_test.gd`。

---

## 1. 环境与运行

| 项目 | 要求 |
| --- | --- |
| 引擎 | Godot **4.3+**（本机验证版本：**4.7.2 stable**，非 Mono 构建） |
| 渲染器 | `gl_compatibility`（Compatibility，WebGL2 兼容） |
| 分辨率 | 1280×720，拉伸 `canvas_items` / `expand` |

**直接运行**：用 Godot 打开项目目录，按 `F5`（或运行 `res://scenes/main_game.tscn`）。

**操作流程**：

1. 开局先播放对手「青柠」的 2 句模态开场白，**点击屏幕任意位置**即可推进；末句出现 **2 个态度选项**时必须先点选，选定后再点击屏幕任意位置读完差分回应，才会解锁第一回合（选项直接改变羁绊值 ±10）。
2. 轮到人类（P1，红色棋子）时，**掷骰前**可点底部手牌栏用道具卡：
   - **【遥控骰子】** → 弹 1~6 点面板，选定后本回合精确走对应步数。
   - **【路障卡】** → 棋盘可放置格闪烁，左键点选格子放路障，右键取消；途经者会被强制拦停。
   - **【免租护盾】** → 立即获得 1 层护盾，下次踩中他人地产免付全部过路费。
3. 点右下角 **掷骰子 (Roll)**；AI 回合按钮自动置灰。
4. 踩中无主地产弹出购地确认框；踩中自有地产可升级（最高 Lv.3）；踩中对手地产**先对话后扣款**——求情选「七折」按 70% 结算。
5. 第 0 格为玩家起点，第 12 格是与起点同类的**空白格**（青柠出生点，不重复发薪，仅经过第 0 格才发 ¥2000）；踩中珊瑚橙**监狱格**（6 / 18）即入狱，下回合开始需掷出狱骰判定。
   - **出狱判定**：回合开始时屏幕并排显示「出狱门槛」骰（初始 5 点）与角色掷骰，掷出 ≥ 门槛即可出狱；出狱后本回合仍可正常掷骰前用卡并再次掷骰移动（与出狱骰完全独立）。失败则继续服刑、跳过本回合，且**下回合门槛 -1**（最低 1 点）；人类 6 秒未点击会自动掷骰保底。
6. 途经/落在起点发放 `+2000` 工资；现金跌破 0 触发破产终局对话与结算面板，可点「重新开始」。
7. **同格挑战**：回合内只要与对手位于同一格——无论是途经该格还是最终停留在该格——都会弹出「发起挑战 / 放行」条（玩家自行决定，无倒计时）；青柠与玩家同格时必定发起挑战，由玩家在「接受挑战 / 上贡认输」间选择。放行则继续走完剩余步数；一旦发起挑战则立即停在原地，进入独立浮层里的掷骰赌桌。掷骰前人类玩家可主动认输，上贡 ¥300 且不掷骰、不入狱；否则双方各掷 1 颗标准 1~6 骰，点数高者胜，**点数相同则开启新一轮掷骰，没有平局**；败方被夺走 ¥500 并沿前进方向送入第一座监狱（6 或 18，可跨圈；下回合起按上条出狱判定掷骰）。结算后仍留在原格才触发买地 / 过路费 / 事件落点效果。
   - 掷骰后不再有战术停顿与出千决策（翻倍施压 / 黑金重投 / 塔罗出千 / 直接结算均已取消），点数直接定胜负；结算演出的待机动画会一直播放，玩家点击「离开战斗」后才落地现金转移、入狱与落点结算。专属骰词条与双骷髅规则本轮暂时停用，留待后续修正。
   - 青柠踏入监狱格时，若人类玩家仍在狱中，会夺取玩家 ¥300；被扣至负数即破产。
   - 入狱 / 监狱休眠 / 破产 / 持盾者以及起点（0 / 12）与监狱（6 / 18）安全格上的角色，在候选收集阶段即被静默剔除。

> 新克隆工程请先执行一次 `--headless --import`，生成 `class_name` 全局类缓存。

---

## 2. 目录结构

```text
res://
├── project.godot                 # 渲染器 / 分辨率 / 两个 Autoload / 主场景
├── export_presets.cfg            # Web 单线程导出预设
├── assets/fonts/cjk_theme.tres   # SystemFont + DirA 亮色字体迁移 + 九宫格样式主题
├── assets/sprites/                # DirA 全套贴图（ui/ tiles/ buildings/ split_tint/）
├── data/                         # 预留：boards / cards / tiles（.tres 配置）
├── doc/                          # 架构设计 + 三阶段工作文档（含实施记录）
├── src/
│   ├── autoload/event_bus.gd     # 全局信号总线（Phase 3 新增卡/路障/兴奋值等信号）
│   ├── core/
│   │   ├── models/               # tile_config / player_state / tile_runtime / card_config
│   │   └── systems/              # board_generator / economy_system / card_system / chance_system
│   ├── ai/                       # character_profile / ai_controller（含掷骰前用卡决策）
│   ├── narrative/                # dialogue_rule / preset_dialogues / dialogue_manager(Autoload)
│   ├── fsm/
│   │   ├── turn_state.gd / turn_state_machine.gd
│   │   └── states/               # 7 个状态：TurnStart/PreRoll/Moving/Landed/TurnEnd/MatchOver + 旧 WaitingRoll 文件
│   ├── challenge/                # 路过挑战模块：数据 / 过滤 / 控制器 / Manager / 掷骰赌桌 UI
│   ├── entities/                 # board_view / tile_node（路障标记 + 选格）/ pawn_actor
│   ├── ui/                       # hud_panel（手牌栏 + 浮层）/ dialogue_overlay（选项 + 飘字）/ bond_gauge_ui（左侧竖版羁绊槽节点）
│   └── main_game.gd              # 数据生成 -> 注入 -> 初始发牌 -> 挑战系统装配 -> 启动
├── resources/dice/               # 负债旅人 / 财阀对手两套非对称六面骰 .tres
├── scenes/
│   ├── main_game.tscn            # 场景组装：棋盘 / HUD / 羁绊槽 / Overlay / 挑战浮层 / 暂停菜单 / 状态机子节点
│   ├── entities/                 # tile_node.tscn（含路障/高亮/点击按钮）/ pawn_actor.tscn
│   └── ui/                       # hud_panel.tscn / bond_gauge_ui.tscn / challenge_overlay.tscn / dice_clash_arena.tscn / pause_menu.tscn（ESC 暂停 / 设置）
└── tests/                        # 可重复执行的回归测试（含挑战系统 7 项自检）
```

---

## 3. 架构与数据流

```text
[main_game.gd] 生成数据并注入
   ├─ BoardGenerator -> 24 TileConfig + 24 TileRuntime（2 起点：0 玩家 / 12 青柠；2 监狱：6 / 18；20 地产）
   ├─ PlayerState x2（P1 人类 / P2 青柠 AI）+ 初始发牌（3 张 / 2 张）
   ├─ EconomySystem / CardSystem / ChanceSystem / CharacterProfile / 21 条 DialogueRule
   └─ FSM.start_machine()
                 │
                 ▼
StateTurnStart ──(首次 await 开场 MODAL + 2 选项)──> StatePreRoll
        │                                              │ 人类可用卡 / AI 自动决策
        │ skip_turns>0                                 ▼
        └─ PRISON_STAY 吐槽 ──────────────────> StateMoving
                                                   遥控骰子定点 / 路障截停
                                                   途经起点 +2000 (BARK)
                                                           ▼
                                                    StateLanded
                       监狱=入狱（回合开始掷骰判定出狱） / 起点=空白安全格 / 地产=买地·升级·过路费
                       (过路费先对话 → effect_tag 打折 → 才扣款；护盾直接抵消)
                                                           ▼
                          StateTurnEnd <───────────────────┘
                     tick_cooldowns + 0.3s + 换人
                                                │
                                   破产 ────────> StateMatchOver
                                  清算 -> 终局 MODAL -> match_ended
```

**分层约定：**

1. **逻辑层**（`src/core`、`src/fsm`、`src/ai`）不调用表现层节点，只发 `EventBus` 信号。
2. **表现层**（`src/entities`、`src/ui`）只监听 `EventBus` / `DialogueManager` 信号，不反向引用状态机。
3. **状态切换统一走 `TurnStateMachine.transition_to()`**，保证 `exit()` 一定执行，信号不会重复绑定。
4. **叙事通道**：`DialogueManager.trigger_and_await()` 按 trigger / 冷却 / once / actor / toll_ratio / 兴奋值区间匹配规则并按优先级降序取第一条；BARK 立即返回 `""`，MODAL `await modal_completed` 挂起状态机，末尾带 `choices` 时先 `await modal_choice_selected` 结算兴奋值与 `effect_tag`，最终返回效果标签供经济结算消费。
5. 状态是 `.tscn` 里的子节点，不 `new()`；`fsm` 引用由 `TurnStateMachine._ready()` 注入。
6. **Phase 3 道具链路**：HUD → `card_use_requested` → `StatePreRoll` → `CardSystem.use_card()` → EventBus 状态信号 → 表现层；AI 侧由 `AIController.decide_pre_roll_card()` 直接调 `CardSystem`。
7. **路障选格链路**：HUD → `roadblock_select_mode_changed(true)` → BoardView 高亮 → `roadblock_target_picked(tile_id)` → HUD 转 `card_use_requested("roadblock", tile_id)`；右键由 BoardView 取消。

### 关键实现决策

| 决策 | 原因 |
| --- | --- |
| 格子/棋子/HUD 用 `.tscn` 预置，脚本只 `setup()` 注入 | 编辑器可视可调，接手成本低 |
| `DialogueOverlay` 用代码构建 Control 树 | 遵循 Phase 2 规范，UI 结构随情绪/台词动态变化 |
| 棋盘静态配置 `TileConfig` 与运行时 `TileRuntime` 分离 | 破产清算可重置地产而不改地图 |
| `SystemFont` 主题代替打包字体 | 零外部资源；Web 生产建议换裁剪子集字体 |
| `EconomySystem` 持 `players` 引用 | 用于 `tile_ownership_updated` 携带归属色，保持方法签名简洁 |
| `modal_started_ex` 与 `modal_started` 双信号 | 兼容 Phase 2 的 HUD 监听，避免信号参数个数不匹配；Overlay 消费选项，HUD 只管禁用骰子 |
| 过路费「先对话后扣款」 | 求情折扣必须在转账前生效，否则返利逻辑会变复杂 |
| 路障选格用透明 `Button` 而非手写菱形命中检测 | 利用 Godot 原生输入过滤，右键取消走 `_unhandled_input()`，不侵入逻辑层 |

---

## 4. 验证

```bash
GODOT="J:/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"
P="J:/chessgame1/chess"

# 全量导入 / 解析检查
"$GODOT" --headless --path "$P" --editor --quit

# 回归测试（全部应输出 [PASS]）
"$GODOT" --headless --path "$P" --script res://tests/challenge_system_test.gd
"$GODOT" --headless --path "$P" --script res://tests/board_smoke_test.gd
"$GODOT" --headless --path "$P" --script res://tests/economy_smoke_test.gd
"$GODOT" --headless --path "$P" --script res://tests/fsm_loop_test.gd
"$GODOT" --headless --path "$P" --script res://tests/phase2_loop_test.gd
"$GODOT" --headless --path "$P" --script res://tests/phase3_smoke_test.gd
"$GODOT" --headless --path "$P" --script res://tests/phase3_loop_test.gd
"$GODOT" --headless --path "$P" --script res://tests/batch3_batch4_art_test.gd
"$GODOT" --headless --path "$P" --script res://tests/ui_center_layout_test.gd

# Web 导出
"$GODOT" --headless --path "$P" --export-release qnchess build/web/index.html
```

实测结果（2026-12-20）：

- ✅ 编辑器导入无解析错误
- ✅ 棋盘测试：24 格 / 闭环 / 坐标唯一 / 跨圈寻路
- ✅ 经济测试：2 起点(0/12) + 2 监狱(6/18) + 20 地产、地价 800~2400、8 街区、买卖升级、垄断翻倍、破产标记、21 条规则
- ✅ Phase 1 回合测试：12 次掷骰无卡死（已适配 StatePreRoll 与开局选项）
- ✅ Phase 2 联调：16 次掷骰 / 16 回合，经济 + 对话流程无卡死、无信号重复绑定
- ✅ Phase 3 逻辑测试：三张道具卡 / 命运事件池 / 兴奋值裁剪 / 分支规则 / AI 用卡决策
- ✅ Phase 3 集成测试：开局选项 +10 兴奋、遥控骰子锁定 4 点、12 回合无卡死
- ✅ Batch3/4 美术验收：8 状态立绘 / 贴片偏移 / 6 动画 / 脚底锚点 / 阵营贴图
- ✅ Web 自适应布局：骰子/弹窗居中、右侧资产栏贴边、手牌栏贴底，随视口尺寸变化保持正确
- ✅ Web 导出成功，`GODOT_THREADS_ENABLED=false`，无需 COOP/COEP 头

---

## 5. Web 导出注意事项

1. `variant/thread_support=false` 必须用**非 Mono 编辑器**导出；Godot 4 的 .NET 版拒绝 Web 导出。
2. `vram_texture_compression/for_mobile=true` 要求项目开启 `rendering/textures/vram_compression/import_etc2_astc=true`（已配好），否则 Godot 4.7 会给出空错误信息的 `configuration errors`。
3. Godot 4.7 预设需包含 `patches=PackedStringArray()` 与 `script_export_mode=2`。
4. `html/canvas_resize_policy=2` = Adaptive，画布自动适配宿主容器。
5. **居中/贴边 UI 一律用视口锚点**：Web 的 `canvas_items + expand` 会随浏览器宽高比改变逻辑视口尺寸，禁止写死 1280×720 绝对坐标；骰子、购地/结算/商店弹窗必须锚在视口中心，资产栏贴右边缘，手牌栏贴底边。口径与回归检查见 `doc/项目代码架构与核心GDScript设计.md` 第 7 节和 `tests/ui_center_layout_test.gd`。

---

## 6. 接手指引 / 后续阶段

### 可复用接口

- `EventBus.tile_ownership_changed`：Phase 1 遗留别名，新代码请用 `tile_ownership_updated`。
- `CardConfig` / `DialogueRule` 均为 `Resource`：可直接序列化为 `.tres`，把 `CardSystem.get_registry()` 与 `PresetDialogues.build_demo_rules()` 替换为资源加载即可配置化。
- `TileConfig.street_group` / `tolls`：已支撑垄断与升级经济，无需改结构即可扩展地图。
- `DialogueManager.rival_excitement` + `add_excitement()`：兴奋值闭环已落地，可继续挂接更多阈值规则与差分台词。

### 建议的 Phase 4 方向

1. **配置化**：把 24 格、卡牌注册表与对话规则做成 `.tres`，`main_game.gd` 改为从资源加载。
2. **更多角色**：`CharacterProfile` + `PresetDialogues` 已参数化，新增角色只需提供档案与规则集。
3. **羁绊深度**：在现有 ±100 羁绊值上解锁专属剧情、被动增益或合击机制。
4. **卡牌扩充**：在 `CardConfig.needs_param` 增加新参数类型（如目标玩家），并扩展 `CardSystem.use_card()` 的 `match`。
5. **AI 策略增强**：`AIController` 目前是安全金阈值 + 用卡规则型，可加入街区布局评估与卡序博弈。
6. **美术精修**：DirA 等轴测贴图与 UI 套件已接入（规范见 `README_DirA_Godot4_Spec.md`）；后续可补角色立绘与裁剪字体子集。

> 设计约束以 `doc/项目代码架构与核心GDScript设计.md` 为准；阶段实施记录见 `doc/第一阶段工作文档.md`、`doc/第二阶段工作文档.md`、`doc/第三阶段工作文档.md`。
